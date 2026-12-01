package com.github.markusbear.trailtrack.trail;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyLong;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.when;

import com.github.markusbear.trailtrack.report.ConditionReport;
import com.github.markusbear.trailtrack.report.ConditionReportRepository;
import com.github.markusbear.trailtrack.report.ConditionType;
import com.github.markusbear.trailtrack.report.ReportResponse;
import com.github.markusbear.trailtrack.report.ReportStatus;
import com.github.markusbear.trailtrack.report.Severity;
import java.time.Duration;
import java.time.Instant;
import java.util.List;
import java.util.Optional;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;

@DisplayName("TrailDetailService")
class TrailDetailServiceTest {

    private static final Instant NOW = Instant.parse("2026-10-24T10:00:00Z");

    private static ReportResponse report(long id, ConditionType type, String time) {
        return new ReportResponse(id, 9L, type, type == ConditionType.CLEAR ? null : Severity.LOW, null,
                ReportStatus.OPEN, Instant.parse(time), "Glenbarrow - Waterfall Loop", null);
    }

    @Test
    @DisplayName("current conditions are the newest report of each condition type")
    void currentConditionsAreNewestPerType() {
        List<ReportResponse> newestFirst = List.of(
                report(4, ConditionType.MUD, "2026-10-23T10:00:00Z"),
                report(3, ConditionType.FALLEN_TREE, "2026-10-22T10:00:00Z"),
                report(2, ConditionType.MUD, "2026-10-21T10:00:00Z"));

        assertThat(TrailDetailService.currentConditions(newestFirst, NOW)).extracting(ReportResponse::id)
                .containsExactly(4L, 3L);
    }

    @Test
    @DisplayName("a CLEAR report replaces the conditions reported before it")
    void clearReplacesOlderConditions() {
        List<ReportResponse> newestFirst = List.of(
                report(4, ConditionType.MUD, "2026-10-23T10:00:00Z"),
                report(3, ConditionType.CLEAR, "2026-10-22T10:00:00Z"),
                report(2, ConditionType.FLOODING, "2026-10-21T10:00:00Z"));

        assertThat(TrailDetailService.currentConditions(newestFirst, NOW)).extracting(ReportResponse::id)
                .containsExactly(4L, 3L);
    }

    @Test
    @DisplayName("an expired report is left out, while an older report with a longer lifetime stays")
    void expiredReportsAreLeftOut() {
        List<ReportResponse> newestFirst = List.of(
                report(3, ConditionType.FLOODING, "2026-10-20T10:00:00Z"),
                report(2, ConditionType.CLOSURE, "2026-10-10T10:00:00Z"));

        assertThat(TrailDetailService.currentConditions(newestFirst, NOW)).extracting(ReportResponse::id)
                .containsExactly(2L);
    }

    @Test
    @DisplayName("an expired CLEAR report still ends the conditions reported before it")
    void expiredClearStillEndsOlderConditions() {
        List<ReportResponse> newestFirst = List.of(
                report(3, ConditionType.CLEAR, "2026-10-14T10:00:00Z"),
                report(2, ConditionType.CLOSURE, "2026-10-10T10:00:00Z"));

        assertThat(TrailDetailService.currentConditions(newestFirst, NOW)).isEmpty();
    }

    @Test
    @DisplayName("returns the trail's details with its waymark colour and the routes it shares path with")
    void returnsTrailDetails() {
        TrailRepository trails = mock(TrailRepository.class);
        ConditionReportRepository reports = mock(ConditionReportRepository.class);
        TrailNetworkService network = mock(TrailNetworkService.class);
        Trail trail = new Trail();
        trail.setId(9L);
        trail.setName("Glenbarrow - Waterfall Loop");
        trail.setDifficulty("Moderate");
        trail.setWaymarking("Blue arrow on white background");
        when(trails.findById(9L)).thenReturn(Optional.of(trail));
        when(reports.findRecentForTrail(eq(9L), any(), eq(ReportStatus.REMOVED))).thenReturn(List.of());
        when(network.sharedPaths(9L)).thenReturn(List.of(new SharedPath(10L, "Glenbarrow - Eco Walk", 2.5)));

        TrailDetailResponse detail = new TrailDetailService(trails, reports, network).getTrailDetail(9L);

        assertThat(detail.name()).isEqualTo("Glenbarrow - Waterfall Loop");
        assertThat(detail.waymarkColour()).isEqualTo("blue");
        assertThat(detail.recentReports()).isEmpty();
        assertThat(detail.currentConditions()).isEmpty();
        assertThat(detail.sharedPaths()).extracting(SharedPath::name).containsExactly("Glenbarrow - Eco Walk");
    }

    @Test
    @DisplayName("located reports from routes on the same path are merged with the trail's own, newest first")
    void sharedPathReportsAreMerged() {
        TrailRepository trails = mock(TrailRepository.class);
        ConditionReportRepository reports = mock(ConditionReportRepository.class);
        Trail trail = new Trail();
        trail.setId(9L);
        trail.setName("Glenbarrow - Waterfall Loop");
        when(trails.findById(9L)).thenReturn(Optional.of(trail));
        Trail other = new Trail();
        other.setId(10L);
        other.setName("Glenbarrow - Eco Walk");
        when(reports.findRecentForTrail(eq(9L), any(), eq(ReportStatus.REMOVED)))
                .thenReturn(List.of(stored(1L, trail, ConditionType.MUD, 5)));
        when(reports.findLocatedOnSharedPath(eq(9L), any(), eq("REMOVED")))
                .thenReturn(List.of(stored(2L, other, ConditionType.FALLEN_TREE, 1)));

        TrailDetailResponse detail = new TrailDetailService(trails, reports, mock(TrailNetworkService.class))
                .getTrailDetail(9L);

        assertThat(detail.recentReports()).extracting(ReportResponse::id).containsExactly(2L, 1L);
        assertThat(detail.recentReports().getFirst().trailName()).isEqualTo("Glenbarrow - Eco Walk");
        assertThat(detail.currentConditions()).extracting(ReportResponse::conditionType)
                .containsExactly(ConditionType.FALLEN_TREE, ConditionType.MUD);
    }

    private static ConditionReport stored(long id, Trail trail,
                                          ConditionType type, int hoursAgo) {
        ConditionReport report = new ConditionReport();
        report.setId(id);
        report.setTrail(trail);
        report.setConditionType(type);
        report.setSeverity(Severity.HIGH);
        report.setStatus(ReportStatus.OPEN);
        report.setReportedAt(Instant.now().minus(Duration.ofHours(hoursAgo)));
        return report;
    }

    @Test
    @DisplayName("an unknown trail is rejected")
    void unknownTrailIsRejected() {
        TrailRepository trails = mock(TrailRepository.class);
        when(trails.findById(anyLong())).thenReturn(Optional.empty());

        assertThatThrownBy(() -> new TrailDetailService(trails, mock(ConditionReportRepository.class),
                mock(TrailNetworkService.class))
                .getTrailDetail(999L))
                .isInstanceOf(TrailNotFoundException.class);
    }
}
