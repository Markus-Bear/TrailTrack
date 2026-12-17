package com.github.markusbear.trailtrack.trail;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.verifyNoInteractions;
import static org.mockito.Mockito.when;

import com.github.markusbear.trailtrack.report.ConditionReport;
import com.github.markusbear.trailtrack.report.ConditionReportRepository;
import com.github.markusbear.trailtrack.report.ConditionType;
import com.github.markusbear.trailtrack.report.ReportResponse;
import com.github.markusbear.trailtrack.report.ReportStatus;
import com.github.markusbear.trailtrack.report.Severity;
import com.github.markusbear.trailtrack.report.SharedReportRow;
import java.time.Duration;
import java.time.Instant;
import java.util.List;
import java.util.Map;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;

@DisplayName("TrailConditionService")
class TrailConditionServiceTest {

    private static final Instant NOW = Instant.parse("2026-10-24T10:00:00Z");

    private static ReportResponse report(long id, ConditionType type, String time) {
        return new ReportResponse(id, 9L, type, type == ConditionType.CLEAR ? null : Severity.LOW, null,
                ReportStatus.OPEN, Instant.parse(time), "Glenbarrow - Waterfall Loop", null);
    }

    private record Shared(Long getTrailId, Long getReportId) implements SharedReportRow {
    }

    private final ConditionReportRepository reports = mock(ConditionReportRepository.class);
    private final TrailConditionService service = new TrailConditionService(reports);

    private static ConditionReport stored(long id, long trailId, ConditionType type, Duration age) {
        Trail trail = new Trail();
        trail.setId(trailId);
        trail.setName("Trail " + trailId);
        ConditionReport report = new ConditionReport();
        report.setId(id);
        report.setTrail(trail);
        report.setConditionType(type);
        report.setStatus(ReportStatus.OPEN);
        report.setReportedAt(Instant.now().minus(age));
        return report;
    }

    @Test
    @DisplayName("current conditions are the newest report of each condition type")
    void currentConditionsAreNewestPerType() {
        List<ReportResponse> newestFirst = List.of(
                report(4, ConditionType.MUD, "2026-10-23T10:00:00Z"),
                report(3, ConditionType.FALLEN_TREE, "2026-10-22T10:00:00Z"),
                report(2, ConditionType.MUD, "2026-10-21T10:00:00Z"));

        assertThat(TrailConditionService.currentConditions(newestFirst, NOW)).extracting(ReportResponse::id)
                .containsExactly(4L, 3L);
    }

    @Test
    @DisplayName("a CLEAR report replaces the conditions reported before it")
    void clearReplacesOlderConditions() {
        List<ReportResponse> newestFirst = List.of(
                report(4, ConditionType.MUD, "2026-10-23T10:00:00Z"),
                report(3, ConditionType.CLEAR, "2026-10-22T10:00:00Z"),
                report(2, ConditionType.FLOODING, "2026-10-21T10:00:00Z"));

        assertThat(TrailConditionService.currentConditions(newestFirst, NOW)).extracting(ReportResponse::id)
                .containsExactly(4L, 3L);
    }

    @Test
    @DisplayName("an expired report is left out, while an older report with a longer lifetime stays")
    void expiredReportsAreLeftOut() {
        List<ReportResponse> newestFirst = List.of(
                report(3, ConditionType.FLOODING, "2026-10-20T10:00:00Z"),
                report(2, ConditionType.CLOSURE, "2026-10-10T10:00:00Z"));

        assertThat(TrailConditionService.currentConditions(newestFirst, NOW)).extracting(ReportResponse::id)
                .containsExactly(2L);
    }

    @Test
    @DisplayName("an expired CLEAR report still ends the conditions reported before it")
    void expiredClearStillEndsOlderConditions() {
        List<ReportResponse> newestFirst = List.of(
                report(3, ConditionType.CLEAR, "2026-10-14T10:00:00Z"),
                report(2, ConditionType.CLOSURE, "2026-10-10T10:00:00Z"));

        assertThat(TrailConditionService.currentConditions(newestFirst, NOW)).isEmpty();
    }

    @Test
    @DisplayName("each trail gets its own reports, without expired ones and with no conditions from before a CLEAR")
    void trailsAreKeptApart() {
        when(reports.findRecentForTrails(eq(List.of(9L, 10L, 11L)), any(), eq(ReportStatus.REMOVED)))
                .thenReturn(List.of(
                        stored(5L, 9L, ConditionType.FLOODING, Duration.ofDays(4)),
                        stored(4L, 10L, ConditionType.CLEAR, Duration.ofDays(8)),
                        stored(3L, 9L, ConditionType.CLOSURE, Duration.ofDays(10)),
                        stored(2L, 10L, ConditionType.CLOSURE, Duration.ofDays(12))));

        Map<Long, TrailConditions> conditions = service.conditionsOf(List.of(9L, 10L, 11L));

        assertThat(conditions.get(9L).current()).extracting(ReportResponse::id).containsExactly(3L);
        assertThat(conditions.get(10L).current()).isEmpty();
        assertThat(conditions.get(10L).recent()).extracting(ReportResponse::id).containsExactly(2L);
        assertThat(conditions.get(11L).current()).isEmpty();
    }

    @Test
    @DisplayName("reports on shared path are merged with each trail's own, newest first")
    void sharedPathReportsAreMerged() {
        when(reports.findRecentForTrails(any(), any(), eq(ReportStatus.REMOVED)))
                .thenReturn(List.of(stored(1L, 9L, ConditionType.MUD, Duration.ofHours(5))));
        when(reports.findLocatedOnSharedPaths(eq(List.of(9L, 10L)), any(), eq("REMOVED")))
                .thenReturn(List.of(new Shared(9L, 2L), new Shared(10L, 2L)));
        when(reports.findAllById(List.of(2L)))
                .thenReturn(List.of(stored(2L, 11L, ConditionType.FALLEN_TREE, Duration.ofHours(1))));

        Map<Long, TrailConditions> conditions = service.conditionsOf(List.of(9L, 10L));

        assertThat(conditions.get(9L).current()).extracting(ReportResponse::id).containsExactly(2L, 1L);
        assertThat(conditions.get(9L).recent()).extracting(ReportResponse::trailName)
                .containsExactly("Trail 11", "Trail 9");
        assertThat(conditions.get(10L).current()).extracting(ReportResponse::id).containsExactly(2L);
    }

    @Test
    @DisplayName("no trails means no conditions, without asking the database")
    void noTrails() {
        assertThat(service.conditionsOf(List.of())).isEmpty();
        verifyNoInteractions(reports);
    }
}
