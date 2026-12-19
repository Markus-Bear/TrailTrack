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
import com.github.markusbear.trailtrack.report.ReportLocation;
import com.github.markusbear.trailtrack.report.ReportResponse;
import com.github.markusbear.trailtrack.report.ReportStatus;
import com.github.markusbear.trailtrack.report.Severity;
import com.github.markusbear.trailtrack.report.SharedReportRow;
import com.github.markusbear.trailtrack.trail.TrailConditionService.Counted;
import com.github.markusbear.trailtrack.user.User;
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

    // A report of the given severity, hoursAgo before NOW, metresNorth of a point on the trail or without a location.
    private static ReportResponse report(long id, ConditionType type, Severity severity, int hoursAgo,
                                         Integer metresNorth) {
        return new ReportResponse(id, 9L, type, severity, null, ReportStatus.OPEN,
                NOW.minus(Duration.ofHours(hoursAgo)), "Glenbarrow - Waterfall Loop",
                metresNorth == null ? null : new ReportLocation(53.12 + metresNorth / 111_195.0, -7.45));
    }

    private static List<Long> current(ReportResponse... newestFirst) {
        return TrailConditionService.currentConditions(List.of(newestFirst), NOW).stream()
                .map(ReportResponse::id).toList();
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
        User reporter = new User();
        reporter.setId(100 + id);
        reporter.setCreatedAt(Instant.EPOCH);
        report.setUser(reporter);
        return report;
    }

    @Test
    @DisplayName("a newer report without a location replaces an older one of the same type without a location")
    void newerReportReplacesOlder() {
        assertThat(current(
                report(3, ConditionType.MUD, Severity.LOW, 1, null),
                report(2, ConditionType.FALLEN_TREE, Severity.LOW, 2, null),
                report(1, ConditionType.MUD, Severity.HIGH, 3, null))).containsExactly(3L, 2L);
    }

    @Test
    @DisplayName("a newer report replaces an older one of the same type up to 100 m away, but not further away")
    void sameSpotIsWithin100Metres() {
        assertThat(current(
                report(2, ConditionType.FALLEN_TREE, Severity.LOW, 1, 99),
                report(1, ConditionType.FALLEN_TREE, Severity.HIGH, 2, 0))).containsExactly(2L);
        assertThat(current(
                report(2, ConditionType.FALLEN_TREE, Severity.LOW, 1, 101),
                report(1, ConditionType.FALLEN_TREE, Severity.HIGH, 2, 0))).containsExactly(1L, 2L);
    }

    @Test
    @DisplayName("reports with and without a location never replace each other")
    void locatedAndUnlocatedReportsBothStay() {
        assertThat(current(
                report(3, ConditionType.FALLEN_TREE, Severity.LOW, 1, null),
                report(2, ConditionType.FALLEN_TREE, Severity.LOW, 2, 0),
                report(1, ConditionType.FALLEN_TREE, Severity.LOW, 3, null))).containsExactly(3L, 2L);
    }

    @Test
    @DisplayName("a different condition at the same spot is not replaced")
    void otherTypesAtTheSameSpotStay() {
        assertThat(current(
                report(2, ConditionType.MUD, Severity.LOW, 1, 0),
                report(1, ConditionType.FALLEN_TREE, Severity.LOW, 2, 0))).containsExactly(2L, 1L);
    }

    @Test
    @DisplayName("a report that was replaced does not replace another one further along")
    void replacedReportReplacesNothing() {
        assertThat(current(
                report(3, ConditionType.MUD, Severity.LOW, 1, 0),
                report(2, ConditionType.MUD, Severity.LOW, 2, 80),
                report(1, ConditionType.MUD, Severity.LOW, 3, 160))).containsExactly(3L, 1L);
    }

    @Test
    @DisplayName("the highest severity is first, then the newest of those that are as bad")
    void worstIsFirst() {
        assertThat(current(
                report(5, ConditionType.MUD, Severity.LOW, 1, null),
                report(4, ConditionType.LIVESTOCK, Severity.MODERATE, 2, null),
                report(3, ConditionType.FALLEN_TREE, Severity.HIGH, 3, null),
                report(2, ConditionType.OTHER, Severity.MODERATE, 4, null),
                report(1, ConditionType.FLOODING, Severity.HIGH, 5, null))).containsExactly(3L, 1L, 4L, 2L, 5L);
    }

    @Test
    @DisplayName("closures come before every other condition, whatever their severity")
    void closuresAreFirst() {
        assertThat(current(
                report(4, ConditionType.FALLEN_TREE, Severity.HIGH, 1, null),
                report(3, ConditionType.CLOSURE, Severity.LOW, 2, 500),
                report(2, ConditionType.LIVESTOCK, Severity.MODERATE, 3, null),
                report(1, ConditionType.CLOSURE, Severity.MODERATE, 4, 0))).containsExactly(1L, 3L, 4L, 2L);
    }

    @Test
    @DisplayName("a CLEAR report is the only condition until a newer problem is reported")
    void clearIsCurrentUntilANewerProblem() {
        ReportResponse flooding = report(1, ConditionType.FLOODING, Severity.HIGH, 3, null);
        ReportResponse clear = report(2, ConditionType.CLEAR, null, 2, null);
        ReportResponse mud = report(3, ConditionType.MUD, Severity.LOW, 1, null);

        assertThat(current(clear, flooding)).containsExactly(2L);
        assertThat(current(mud, clear, flooding)).containsExactly(3L);
    }

    @Test
    @DisplayName("a CLEAR report does not come back once the newer problem has expired")
    void clearDoesNotComeBack() {
        assertThat(current(
                report(2, ConditionType.FLOODING, Severity.HIGH, 4 * 24, null),
                report(1, ConditionType.CLEAR, null, 5 * 24, null))).isEmpty();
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
    @DisplayName("a problem on shared path leaves out the trail's own older CLEAR report")
    void sharedPathReportLeavesOutClear() {
        when(reports.findRecentForTrails(any(), any(), eq(ReportStatus.REMOVED)))
                .thenReturn(List.of(stored(1L, 9L, ConditionType.CLEAR, Duration.ofHours(5))));
        when(reports.findLocatedOnSharedPaths(eq(List.of(9L)), any(), eq("REMOVED")))
                .thenReturn(List.of(new Shared(9L, 2L)));
        when(reports.findAllById(List.of(2L)))
                .thenReturn(List.of(stored(2L, 11L, ConditionType.FALLEN_TREE, Duration.ofHours(1))));

        TrailConditions conditions = service.conditionsOf(List.of(9L)).get(9L);

        assertThat(conditions.current()).extracting(ReportResponse::id).containsExactly(2L);
        assertThat(conditions.recent()).extracting(ReportResponse::id).containsExactly(2L, 1L);
    }

    // A report on another trail, as shared over a path.
    private static ReportResponse on(long trailId, ReportResponse report) {
        return new ReportResponse(report.id(), trailId, report.conditionType(), report.severity(), report.note(),
                report.status(), report.reportedAt(), "Trail " + trailId, report.location());
    }

    private static Counted by(long userId, ReportResponse report) {
        return new Counted(report, userId, true);
    }

    private static Counted byNewAccount(long userId, ReportResponse report) {
        return new Counted(report, userId, false);
    }

    private static ReportResponse closure(long id, int hoursAgo, Integer metresNorth) {
        return report(id, ConditionType.CLOSURE, Severity.HIGH, hoursAgo, metresNorth);
    }

    private static ReportResponse clear(long id, int hoursAgo) {
        return report(id, ConditionType.CLEAR, null, hoursAgo, null);
    }

    private static TrailConditions on9(Counted... reports) {
        return TrailConditionService.conditions(9L, List.of(reports), NOW);
    }

    @Test
    @DisplayName("a trail is closed once two different trusted users report a closure at the same spot")
    void closureNeedsTwoUsersAtOneSpot() {
        Counted first = by(7, closure(1, 5, 0));
        Counted again = by(7, closure(2, 4, 20));
        Counted farAway = by(8, closure(3, 3, 300));

        assertThat(on9(first, again, farAway).closureReporters()).isEqualTo(1);
        assertThat(on9(first, again, farAway).closed()).isFalse();
        assertThat(on9(first, farAway, byNewAccount(9, closure(4, 2, 50))).closed()).isFalse();
        TrailConditions confirmed = on9(first, farAway, by(9, closure(4, 2, 50)));
        assertThat(confirmed.closureReporters()).isEqualTo(2);
        assertThat(confirmed.closed()).isTrue();
        // The confirmed spot's newest closure comes before the newer one that is not confirmed.
        assertThat(confirmed.current()).extracting(ReportResponse::id).containsExactly(4L, 3L);
    }

    @Test
    @DisplayName("a closure without a location counts with every closure on its own trail")
    void unlocatedClosureCountsEverywhereOnItsTrail() {
        Counted shared = by(7, on(11, closure(1, 5, 0)));

        assertThat(on9(shared, by(8, closure(2, 4, null))).closed()).isTrue();
        assertThat(on9(by(7, closure(1, 5, null)), by(8, closure(2, 4, null))).closed()).isTrue();
        assertThat(on9(shared, by(8, on(12, closure(2, 4, 500)))).closed()).isFalse();
    }

    @Test
    @DisplayName("a CLEAR ends the reports made on its own trail before it, wherever they show")
    void clearEndsOnlyItsOwnTrailsReports() {
        Counted sharedClosure = by(7, on(11, closure(1, 5, 0)));
        Counted mud = by(8, report(2, ConditionType.MUD, Severity.LOW, 4, null));
        Counted clearHere = by(9, clear(3, 3));

        TrailConditions afterOwnClear = on9(sharedClosure, mud, clearHere);
        assertThat(afterOwnClear.current()).extracting(ReportResponse::id).containsExactly(1L);
        assertThat(afterOwnClear.recent()).extracting(ReportResponse::id).containsExactly(3L, 2L, 1L);

        Counted clearThere = by(10, on(11, clear(4, 2)));
        TrailConditions afterBoth = on9(sharedClosure, mud, clearHere, clearThere);
        assertThat(afterBoth.current()).extracting(ReportResponse::id).containsExactly(3L);
        // The other trail's CLEAR is about that trail, so it is not listed here.
        assertThat(afterBoth.recent()).extracting(ReportResponse::id).containsExactly(3L, 2L, 1L);
    }

    @Test
    @DisplayName("a confirmed closure opens again only on CLEAR reports from two different trusted users")
    void confirmedClosureNeedsTwoClears() {
        Counted first = by(7, closure(1, 6, 0));
        Counted second = by(8, closure(2, 5, 10));

        TrailConditions oneSaysOpen = on9(first, second, by(9, clear(3, 4)));
        assertThat(oneSaysOpen.closed()).isTrue();
        assertThat(oneSaysOpen.openReporters()).isEqualTo(1);

        TrailConditions stillOne = on9(first, second, by(9, clear(3, 4)), byNewAccount(10, clear(4, 3)),
                by(9, clear(5, 2)));
        assertThat(stillOne.closed()).isTrue();
        assertThat(stillOne.openReporters()).isEqualTo(1);

        TrailConditions open = on9(first, second, by(9, clear(3, 4)), by(11, clear(6, 1)));
        assertThat(open.closed()).isFalse();
        assertThat(open.current()).extracting(ReportResponse::id).containsExactly(6L);

        // A closure nobody else confirmed is ended by one CLEAR.
        assertThat(on9(first, by(9, clear(3, 4))).current()).extracting(ReportResponse::id).containsExactly(3L);
    }

    @Test
    @DisplayName("no trails means no conditions, without asking the database")
    void noTrails() {
        assertThat(service.conditionsOf(List.of())).isEmpty();
        verifyNoInteractions(reports);
    }
}
