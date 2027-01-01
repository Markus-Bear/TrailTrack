package com.github.markusbear.trailtrack.report;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.assertj.core.api.Assertions.within;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyDouble;
import static org.mockito.ArgumentMatchers.anyLong;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import com.github.markusbear.trailtrack.trail.SnappedPoint;
import com.github.markusbear.trailtrack.trail.Trail;
import com.github.markusbear.trailtrack.trail.TrailNotFoundException;
import com.github.markusbear.trailtrack.trail.TrailRepository;
import com.github.markusbear.trailtrack.user.User;
import com.github.markusbear.trailtrack.user.UserRepository;
import java.time.Duration;
import java.time.Instant;
import java.time.temporal.ChronoUnit;
import java.util.Map;
import java.util.Optional;
import java.util.UUID;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;
import org.springframework.transaction.PlatformTransactionManager;
import org.springframework.transaction.support.TransactionTemplate;
import org.springframework.web.ErrorResponseException;

@DisplayName("ReportService")
class ReportServiceTest {

    private static final UUID CLIENT_REF = UUID.fromString("6f1c2b1e-8a43-4f4e-9d61-2c3b1a5e7f90");

    private ConditionReportRepository reportRepository;
    private TrailRepository trailRepository;
    private UserRepository userRepository;
    private ReportService service;
    private Trail trail;
    private User hiker;

    @BeforeEach
    void setUp() {
        reportRepository = mock(ConditionReportRepository.class);
        trailRepository = mock(TrailRepository.class);
        userRepository = mock(UserRepository.class);
        service = new ReportService(reportRepository, trailRepository, userRepository,
                new TransactionTemplate(mock(PlatformTransactionManager.class)));

        trail = new Trail();
        trail.setId(12L);
        hiker = new User();
        hiker.setId(5L);
        when(trailRepository.findById(12L)).thenReturn(Optional.of(trail));
        when(userRepository.findById(5L)).thenReturn(Optional.of(hiker));
        when(reportRepository.findByClientRef(any())).thenReturn(Optional.empty());
        when(reportRepository.save(any())).thenAnswer(call -> {
            ConditionReport saved = call.getArgument(0);
            saved.setId(99L);
            return saved;
        });
    }

    private ConditionReport stored(User owner) {
        ConditionReport report = new ConditionReport();
        report.setId(99L);
        report.setTrail(trail);
        report.setUser(owner);
        report.setConditionType(ConditionType.MUD);
        report.setSeverity(Severity.MODERATE);
        report.setStatus(ReportStatus.OPEN);
        report.setReportedAt(Instant.now());
        report.setClientRef(CLIENT_REF);
        return report;
    }

    @Test
    @DisplayName("stores a new report as OPEN against the trail and the user")
    void storesNewReport() {
        ReportService.SubmitResult result = service.submit(12L, 5L,
                new SubmitReportRequest(ConditionType.MUD, Severity.HIGH, "  Deep mud by the bridge ", CLIENT_REF, null, null));

        assertThat(result.created()).isTrue();
        assertThat(result.report().trailId()).isEqualTo(12L);
        assertThat(result.report().status()).isEqualTo(ReportStatus.OPEN);
        assertThat(result.report().severity()).isEqualTo(Severity.HIGH);
        assertThat(result.report().note()).isEqualTo("Deep mud by the bridge");
        assertThat(result.report().reportedAt()).isNotNull();

        ArgumentCaptor<ConditionReport> saved = ArgumentCaptor.forClass(ConditionReport.class);
        verify(reportRepository).save(saved.capture());
        assertThat(saved.getValue().getUser()).isSameAs(hiker);
        assertThat(saved.getValue().getClientRef()).isEqualTo(CLIENT_REF);
    }

    private record Snapped(Double getLatitude, Double getLongitude, Double getDistanceMetres)
            implements SnappedPoint {
    }

    @Test
    @DisplayName("a report without a location is stored without one, and nothing is snapped")
    void reportWithoutLocation() {
        ReportService.SubmitResult result = service.submit(12L, 5L,
                new SubmitReportRequest(ConditionType.MUD, Severity.HIGH, null, CLIENT_REF, null, null));

        assertThat(result.report().location()).isNull();
        verify(trailRepository, never()).snapToTrail(anyLong(), anyDouble(), anyDouble());
    }

    @Test
    @DisplayName("a location near the trail is stored snapped onto the trail line")
    void locationIsSnappedOntoTheTrail() {
        when(trailRepository.snapToTrail(12L, -7.4502, 53.1227)).thenReturn(Optional.of(new Snapped(53.1226, -7.4501, 12.0)));

        ReportService.SubmitResult result = service.submit(12L, 5L, new SubmitReportRequest(
                ConditionType.FALLEN_TREE, Severity.HIGH, null, CLIENT_REF, new ReportLocation(53.1227, -7.4502), null));

        assertThat(result.report().location()).isEqualTo(new ReportLocation(53.1226, -7.4501));
        ArgumentCaptor<ConditionReport> saved = ArgumentCaptor.forClass(ConditionReport.class);
        verify(reportRepository).save(saved.capture());
        assertThat(saved.getValue().getHazardLocation().getY()).isEqualTo(53.1226);
        assertThat(saved.getValue().getHazardLocation().getX()).isEqualTo(-7.4501);
        assertThat(saved.getValue().getHazardLocation().getSRID()).isEqualTo(4326);
    }

    @Test
    @DisplayName("a location exactly 100 m from the trail is accepted")
    void locationAtTheLimitIsAccepted() {
        when(trailRepository.snapToTrail(anyLong(), anyDouble(), anyDouble()))
                .thenReturn(Optional.of(new Snapped(53.1, -7.4, 100.0)));

        ReportService.SubmitResult result = service.submit(12L, 5L, new SubmitReportRequest(
                ConditionType.MUD, Severity.LOW, null, CLIENT_REF, new ReportLocation(53.1, -7.4), null));

        assertThat(result.report().location()).isNotNull();
    }

    @Test
    @DisplayName("a location more than 100 m from the trail is rejected with 400 and nothing is stored")
    void locationTooFarIsRejected() {
        when(trailRepository.snapToTrail(anyLong(), anyDouble(), anyDouble()))
                .thenReturn(Optional.of(new Snapped(53.1, -7.4, 100.5)));

        assertThatThrownBy(() -> service.submit(12L, 5L, new SubmitReportRequest(
                ConditionType.MUD, Severity.LOW, null, CLIENT_REF, new ReportLocation(53.2, -7.4), null)))
                .isInstanceOfSatisfying(ErrorResponseException.class, e -> {
                    assertThat(e.getStatusCode().value()).isEqualTo(400);
                    assertThat(e.getBody().getProperties()).containsEntry("errors",
                            Map.of("location", "The location must be within 100 m of the trail"));
                });
        verify(reportRepository, never()).save(any());
    }

    @Test
    @DisplayName("an OTHER report without a note is rejected with 400 on the note and nothing is stored")
    void otherNeedsNote() {
        for (String note : new String[] {null, "  "}) {
            assertThatThrownBy(() -> service.submit(12L, 5L,
                    new SubmitReportRequest(ConditionType.OTHER, Severity.LOW, note, CLIENT_REF, null, null)))
                    .isInstanceOfSatisfying(ErrorResponseException.class, e -> assertThat(e.getBody().getProperties())
                            .containsEntry("errors", Map.of("note", "Say what the problem is in the note")));
        }
        verify(reportRepository, never()).save(any());
    }

    @Test
    @DisplayName("a CLEAR report is stored without a severity and a CLOSURE always as HIGH")
    void clearHasNoSeverityAndClosureIsHigh() {
        ReportService.SubmitResult clear = service.submit(12L, 5L,
                new SubmitReportRequest(ConditionType.CLEAR, Severity.HIGH, null, CLIENT_REF, null, null));
        ReportService.SubmitResult closure = service.submit(12L, 5L,
                new SubmitReportRequest(ConditionType.CLOSURE, Severity.LOW, null, UUID.randomUUID(), null, null));

        assertThat(clear.report().severity()).isNull();
        assertThat(closure.report().severity()).isEqualTo(Severity.HIGH);
    }

    @Test
    @DisplayName("a CLEAR report is stored without a location, even one far from the trail")
    void clearReportHasNoLocation() {
        ReportService.SubmitResult result = service.submit(12L, 5L, new SubmitReportRequest(
                ConditionType.CLEAR, null, null, CLIENT_REF, new ReportLocation(52.0, -9.0), null));

        assertThat(result.report().location()).isNull();
        verify(trailRepository, never()).snapToTrail(anyLong(), anyDouble(), anyDouble());
    }

    private SubmitReportRequest madeAt(Instant reportedAt) {
        return new SubmitReportRequest(ConditionType.MUD, Severity.LOW, null, CLIENT_REF, null, reportedAt);
    }

    @Test
    @DisplayName("a report sent later keeps the time it was made")
    void lateReportKeepsItsTime() {
        Instant yesterday = Instant.now().minus(Duration.ofDays(1));

        assertThat(service.submit(12L, 5L, madeAt(yesterday)).report().reportedAt()).isEqualTo(yesterday);
    }

    @Test
    @DisplayName("a report without a time, or from a phone whose clock is ahead, counts from when it arrives")
    void missingOrFutureTimeIsNow() {
        for (Instant time : new Instant[] {null, Instant.now().plus(Duration.ofHours(3))}) {
            assertThat(service.submit(12L, 5L, madeAt(time)).report().reportedAt())
                    .isCloseTo(Instant.now(), within(5, ChronoUnit.SECONDS));
        }
    }

    @Test
    @DisplayName("a report made more than 30 days ago is rejected with 400 and nothing is stored")
    void tooOldIsRejected() {
        assertThatThrownBy(() -> service.submit(12L, 5L, madeAt(Instant.now().minus(Duration.ofDays(31)))))
                .isInstanceOfSatisfying(ErrorResponseException.class, e -> assertThat(e.getBody().getProperties())
                        .containsEntry("errors", Map.of("reportedAt", "The report is more than 30 days old")));
        verify(reportRepository, never()).save(any());
    }

    @Test
    @DisplayName("a retry with the same clientRef returns the stored report instead of saving a copy")
    void retryReturnsStoredReport() {
        when(reportRepository.findByClientRef(CLIENT_REF)).thenReturn(Optional.of(stored(hiker)));

        ReportService.SubmitResult result = service.submit(12L, 5L,
                new SubmitReportRequest(ConditionType.MUD, Severity.MODERATE, null, CLIENT_REF, null, null));

        assertThat(result.created()).isFalse();
        assertThat(result.report().id()).isEqualTo(99L);
        verify(reportRepository, never()).save(any());
    }

    @Test
    @DisplayName("a clientRef already used by another user is rejected with 409")
    void clientRefOfAnotherUserIsRejected() {
        User someoneElse = new User();
        someoneElse.setId(6L);
        when(reportRepository.findByClientRef(CLIENT_REF)).thenReturn(Optional.of(stored(someoneElse)));

        assertThatThrownBy(() -> service.submit(12L, 5L,
                new SubmitReportRequest(ConditionType.MUD, Severity.MODERATE, null, CLIENT_REF, null, null)))
                .isInstanceOfSatisfying(ErrorResponseException.class,
                        e -> assertThat(e.getStatusCode().value()).isEqualTo(409));
    }

    @Test
    @DisplayName("a report for an unknown trail is rejected")
    void unknownTrailIsRejected() {
        when(trailRepository.findById(404L)).thenReturn(Optional.empty());

        assertThatThrownBy(() -> service.submit(404L, 5L,
                new SubmitReportRequest(ConditionType.MUD, Severity.MODERATE, null, CLIENT_REF, null, null)))
                .isInstanceOf(TrailNotFoundException.class);
        verify(reportRepository, never()).save(any());
    }
}
