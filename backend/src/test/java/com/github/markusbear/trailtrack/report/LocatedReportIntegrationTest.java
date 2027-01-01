package com.github.markusbear.trailtrack.report;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import com.github.markusbear.trailtrack.moderation.ModerationService;
import com.github.markusbear.trailtrack.trail.Trail;
import com.github.markusbear.trailtrack.trail.TrailDetailService;
import com.github.markusbear.trailtrack.trail.TrailNetworkService;
import com.github.markusbear.trailtrack.trail.TrailRepository;
import com.github.markusbear.trailtrack.trail.TrailFeatureCollection;
import com.github.markusbear.trailtrack.trail.TrailSearchService;
import com.github.markusbear.trailtrack.trail.TrailService;
import com.github.markusbear.trailtrack.user.User;
import com.github.markusbear.trailtrack.user.UserRepository;
import com.github.markusbear.trailtrack.user.UserRole;
import java.time.Duration;
import java.time.Instant;
import java.util.List;
import java.util.UUID;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.locationtech.jts.geom.Coordinate;
import org.locationtech.jts.geom.GeometryFactory;
import org.locationtech.jts.geom.LineString;
import org.locationtech.jts.geom.MultiLineString;
import org.locationtech.jts.geom.PrecisionModel;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.ErrorResponseException;

// Runs against the real database with three made-up routes in County Kerry,
// away from the imported trails; each test's changes are rolled back.
@SpringBootTest
@Transactional
@DisplayName("Located reports, end to end")
class LocatedReportIntegrationTest {

    private static final GeometryFactory WGS84 = new GeometryFactory(new PrecisionModel(), 4326);
    private static final double LAT = 52.0;
    private static final double LON = -9.6;
    private static final double METRES_PER_DEGREE_LAT = 111_320;
    private static final double METRES_PER_DEGREE_LON = 111_320 * Math.cos(Math.toRadians(LAT));

    @Autowired
    private TrailRepository trailRepository;

    @Autowired
    private UserRepository userRepository;

    @Autowired
    private TrailNetworkService networkService;

    @Autowired
    private ReportService reportService;

    @Autowired
    private ConditionReportRepository reportRepository;

    @Autowired
    private ReportVoteRepository voteRepository;

    @Autowired
    private ReportVoteService voteService;

    @Autowired
    private TrailDetailService trailDetailService;

    @Autowired
    private TrailSearchService trailSearchService;

    @Autowired
    private ModerationService moderationService;

    @Autowired
    private TrailService trailService;

    private long main;
    private long sharing;
    private long crossing;
    private long userId;
    private long otherUserId;
    private long thirdUserId;

    // A route through the given points, in metres east and north of LAT, LON.
    private long route(int sourceId, String name, double... eastNorth) {
        Coordinate[] coordinates = new Coordinate[eastNorth.length / 2];
        for (int i = 0; i < coordinates.length; i++) {
            coordinates[i] = new Coordinate(LON + eastNorth[2 * i] / METRES_PER_DEGREE_LON,
                    LAT + eastNorth[2 * i + 1] / METRES_PER_DEGREE_LAT);
        }
        Trail trail = new Trail();
        trail.setSourceTrailId(sourceId);
        trail.setName(name);
        trail.setGeom(new MultiLineString(new LineString[] {WGS84.createLineString(coordinates)}, WGS84));
        return trailRepository.saveAndFlush(trail).getId();
    }

    // A location in metres east and north of LAT, LON.
    private static ReportLocation at(double east, double north) {
        return new ReportLocation(LAT + north / METRES_PER_DEGREE_LAT, LON + east / METRES_PER_DEGREE_LON);
    }

    private ReportResponse report(long trailId, ConditionType type, ReportLocation location) {
        return report(trailId, type, Severity.HIGH, location);
    }

    private ReportResponse report(long trailId, ConditionType type, Severity severity, ReportLocation location) {
        return report(userId, trailId, type, severity, location);
    }

    private ReportResponse report(long reporterId, long trailId, ConditionType type, Severity severity,
                                  ReportLocation location) {
        return reportService.submit(trailId, reporterId,
                new SubmitReportRequest(type, severity, null, UUID.randomUUID(), location, null)).report();
    }

    private TrailFeatureCollection.Properties onMap(long trailId) {
        return trailService.getTrailSummaries().features().stream()
                .filter(feature -> feature.id() == trailId)
                .findFirst().orElseThrow().properties();
    }

    private ReportResponse worstOnMap(long trailId) {
        return onMap(trailId).worstCondition();
    }

    private ReportResponse worstInSearch(String name) {
        return trailSearchService.search(name, null, null, null, null).getFirst().worstCondition();
    }

    @BeforeEach
    void setUp() {
        // 1 km east to west.
        main = route(-21, "Located Test Main", 0, 0, 1000, 0);
        // Runs 3 m beside the main route from 250 m to 750 m east.
        sharing = route(-22, "Located Test Sharing", 200, 300, 250, 3, 750, 3, 800, 300);
        // Crosses the main route at right angles 900 m east.
        crossing = route(-23, "Located Test Crossing", 900, -200, 900, 200);
        networkService.rebuild();

        userId = user("located-test@example.com");
        otherUserId = user("located-other@example.com");
        thirdUserId = user("located-third@example.com");
    }

    // An account two days old, so its closures count.
    private long user(String email) {
        User user = new User();
        user.setEmail(email);
        user.setPasswordHash("not-a-real-hash");
        user.setDisplayName("Located Tester");
        user.setRole(UserRole.HIKER);
        user.setCreatedAt(Instant.now().minus(Duration.ofDays(2)));
        return userRepository.save(user).getId();
    }

    @Test
    @DisplayName("a location 20 m off the trail is stored snapped onto the trail line")
    void locationIsSnapped() {
        ReportResponse report = report(main, ConditionType.FALLEN_TREE, at(100, 20));

        double northOfLine = (report.location().latitude() - LAT) * METRES_PER_DEGREE_LAT;
        double east = (report.location().longitude() - LON) * METRES_PER_DEGREE_LON;
        assertThat(northOfLine).isBetween(-0.5, 0.5);
        assertThat(east).isBetween(99.0, 101.0);
    }

    @Test
    @DisplayName("a location 150 m from the trail is rejected")
    void locationTooFarIsRejected() {
        assertThatThrownBy(() -> report(main, ConditionType.MUD, at(100, 150)))
                .isInstanceOfSatisfying(ErrorResponseException.class,
                        e -> assertThat(e.getStatusCode().value()).isEqualTo(400));
    }

    @Test
    @DisplayName("a report located on a shared stretch also appears on the route that shares it")
    void reportOnSharedStretchAppearsOnBothRoutes() {
        ReportResponse report = report(main, ConditionType.FALLEN_TREE, at(500, 1));

        var shown = trailDetailService.getTrailDetail(sharing);

        assertThat(shown.recentReports()).singleElement().satisfies(r -> {
            assertThat(r.id()).isEqualTo(report.id());
            assertThat(r.trailName()).isEqualTo("Located Test Main");
        });
        assertThat(shown.currentConditions()).extracting(ReportResponse::id).containsExactly(report.id());
        assertThat(trailDetailService.getTrailDetail(main).recentReports())
                .extracting(ReportResponse::id).containsExactly(report.id());
    }

    @Test
    @DisplayName("search shows a report on shared path for every route its trail page shows it on")
    void searchAgreesWithTrailPage() {
        ReportResponse report = report(main, ConditionType.FALLEN_TREE, at(500, 1));

        assertThat(worstInSearch("Located Test Main").id()).isEqualTo(report.id());
        assertThat(worstInSearch("Located Test Sharing").id()).isEqualTo(report.id());
        assertThat(worstInSearch("Located Test Crossing")).isNull();
    }

    @Test
    @DisplayName("a newer, smaller problem elsewhere hides a worse one on neither of the routes that share the path")
    void worseProblemElsewhereStays() {
        ReportResponse worse = report(main, ConditionType.FALLEN_TREE, Severity.HIGH, at(300, 0));
        ReportResponse smaller = report(sharing, ConditionType.FALLEN_TREE, Severity.LOW, at(700, 3));
        report(main, ConditionType.FALLEN_TREE, Severity.LOW, null);

        assertThat(trailDetailService.getTrailDetail(main).currentConditions()).hasSize(3)
                .first().extracting(ReportResponse::id).isEqualTo(worse.id());
        assertThat(trailDetailService.getTrailDetail(sharing).currentConditions())
                .extracting(ReportResponse::id).containsExactly(worse.id(), smaller.id());
        assertThat(worstInSearch("Located Test Sharing").id()).isEqualTo(worse.id());
    }

    @Test
    @DisplayName("a newer report at the same spot replaces the older one, whichever route it was made on")
    void newerReportAtTheSameSpotReplaces() {
        report(main, ConditionType.FALLEN_TREE, Severity.HIGH, at(500, 0));
        ReportResponse newer = report(sharing, ConditionType.FALLEN_TREE, Severity.LOW, at(540, 3));

        assertThat(trailDetailService.getTrailDetail(main).currentConditions())
                .extracting(ReportResponse::id).containsExactly(newer.id());
        assertThat(trailDetailService.getTrailDetail(sharing).currentConditions())
                .extracting(ReportResponse::id).containsExactly(newer.id());
    }

    @Test
    @DisplayName("a report taken down by an administrator is gone from routes sharing its path and from search")
    void removedReportIsGoneEverywhere() {
        ReportResponse report = report(main, ConditionType.FALLEN_TREE, at(500, 1));
        assertThat(trailDetailService.getTrailDetail(sharing).currentConditions()).hasSize(1);
        assertThat(worstInSearch("Located Test Main").id()).isEqualTo(report.id());

        moderationService.removeReport(report.id(), 999);

        assertThat(trailDetailService.getTrailDetail(sharing).currentConditions()).isEmpty();
        assertThat(trailDetailService.getTrailDetail(sharing).recentReports()).isEmpty();
        assertThat(worstInSearch("Located Test Main")).isNull();
    }

    @Test
    @DisplayName("a report on a stretch that is not shared, or with no location, stays on its own route")
    void reportElsewhereStaysOnItsRoute() {
        report(main, ConditionType.FALLEN_TREE, at(100, 0));
        report(main, ConditionType.MUD, null);

        assertThat(trailDetailService.getTrailDetail(sharing).recentReports()).isEmpty();
        assertThat(trailDetailService.getTrailDetail(main).recentReports()).hasSize(2);
    }

    @Test
    @DisplayName("a report located where another route only crosses does not appear on that route")
    void reportAtCrossingIsNotShared() {
        report(main, ConditionType.FLOODING, at(900, 0));

        assertThat(trailDetailService.getTrailDetail(crossing).recentReports()).isEmpty();
    }

    @Test
    @DisplayName("a located CLEAR report is not shared with other routes")
    void clearIsNotShared() {
        report(main, ConditionType.CLEAR, at(500, 0));

        assertThat(trailDetailService.getTrailDetail(sharing).recentReports()).isEmpty();
    }

    @Test
    @DisplayName("a CLEAR report ends its route's older reports on the routes sharing the path too")
    void clearEndsOlderReportsOnEveryRoute() {
        report(main, ConditionType.FALLEN_TREE, at(500, 1));
        report(main, ConditionType.CLEAR, null);

        assertThat(trailDetailService.getTrailDetail(sharing).currentConditions()).isEmpty();
        assertThat(trailDetailService.getTrailDetail(sharing).recentReports()).isEmpty();
        assertThat(worstInSearch("Located Test Sharing")).isNull();

        ReportResponse newer = report(main, ConditionType.FLOODING, at(500, 1));

        assertThat(trailDetailService.getTrailDetail(sharing).currentConditions())
                .extracting(ReportResponse::id).containsExactly(newer.id());
    }

    @Test
    @DisplayName("a problem seen before a CLEAR report but sent after it stays ended on every route sharing the path")
    void lateReportDoesNotUndoNewerClear() {
        report(main, ConditionType.CLEAR, null, null);
        Instant beforeClear = Instant.now().minus(Duration.ofHours(2));

        reportService.submit(main, userId, new SubmitReportRequest(ConditionType.FALLEN_TREE, Severity.HIGH, null,
                UUID.randomUUID(), at(500, 0), beforeClear));

        assertThat(worstOnMap(main).conditionType()).isEqualTo(ConditionType.CLEAR);
        assertThat(worstOnMap(sharing)).isNull();
    }

    @Test
    @DisplayName("a CLEAR report taken down by an administrator no longer ends anything")
    void removedClearEndsNothing() {
        ReportResponse tree = report(main, ConditionType.FALLEN_TREE, at(500, 1));
        ReportResponse clear = report(main, ConditionType.CLEAR, null);

        moderationService.removeReport(clear.id(), 999);

        assertThat(trailDetailService.getTrailDetail(sharing).currentConditions())
                .extracting(ReportResponse::id).containsExactly(tree.id());
    }

    @Test
    @DisplayName("a CLEAR report on one route does not end the reports made on another")
    void clearOnAnotherRouteLeavesTheReport() {
        ReportResponse tree = report(main, ConditionType.FALLEN_TREE, at(500, 1));
        report(sharing, ConditionType.CLEAR, null);

        assertThat(trailDetailService.getTrailDetail(main).currentConditions())
                .extracting(ReportResponse::id).containsExactly(tree.id());
    }

    @Test
    @DisplayName("a closure at one spot of a shared stretch closes both routes, and each route's CLEAR ends only "
            + "its own reports once two users say it is open")
    void closureOnSharedStretch() {
        report(main, ConditionType.CLOSURE, Severity.LOW, at(500, 1));
        report(main, ConditionType.CLOSURE, Severity.HIGH, at(520, 1));
        report(otherUserId, main, ConditionType.CLOSURE, null, at(100, 0));

        // The same user twice, and a second user at another spot, is not enough.
        assertThat(worstOnMap(sharing).conditionType()).isEqualTo(ConditionType.CLOSURE);
        assertThat(worstOnMap(sharing).severity()).isEqualTo(Severity.HIGH);
        assertThat(onMap(main).closed()).isFalse();
        assertThat(onMap(main).closureReporters()).isEqualTo(1);
        assertThat(onMap(sharing).closed()).isFalse();

        ReportResponse second = report(otherUserId, sharing, ConditionType.CLOSURE, null, at(500, 3));

        assertThat(onMap(main).closed()).isTrue();
        assertThat(onMap(sharing).closed()).isTrue();
        assertThat(onMap(sharing).closureReporters()).isEqualTo(2);
        assertThat(onMap(crossing).closed()).isFalse();
        assertThat(trailSearchService.search("Located Test Sharing", null, null, null, null).getFirst().closed())
                .isTrue();

        // One user saying it is open is not enough.
        report(main, ConditionType.CLEAR, null);

        assertThat(onMap(main).closed()).isTrue();
        assertThat(onMap(sharing).closed()).isTrue();
        assertThat(trailDetailService.getTrailDetail(main).openReporters()).isEqualTo(1);

        // A second user ends the closures made on the main route. The one made on the sharing route
        // stays on both, as the main route's CLEAR is not about it.
        report(thirdUserId, main, ConditionType.CLEAR, null, null);

        assertThat(onMap(main).closed()).isFalse();
        assertThat(worstOnMap(main).id()).isEqualTo(second.id());
        assertThat(onMap(sharing).closed()).isFalse();
        assertThat(worstOnMap(sharing).id()).isEqualTo(second.id());

        report(thirdUserId, sharing, ConditionType.CLEAR, null, null);

        assertThat(worstOnMap(main).conditionType()).isEqualTo(ConditionType.CLEAR);
        assertThat(worstOnMap(sharing).conditionType()).isEqualTo(ConditionType.CLEAR);
    }

    @Test
    @DisplayName("a closure confirmed on one route stays on the route sharing its spot after one CLEAR, "
            + "and a second CLEAR opens both")
    void sharedClosureNeedsTwoClears() {
        report(main, ConditionType.CLOSURE, null, at(500, 1));
        report(otherUserId, main, ConditionType.CLOSURE, null, at(510, 1));
        assertThat(onMap(sharing).closed()).isTrue();

        report(thirdUserId, main, ConditionType.CLEAR, null, null);

        assertThat(onMap(main).closed()).isTrue();
        assertThat(onMap(sharing).closed()).isTrue();
        assertThat(trailDetailService.getTrailDetail(sharing).openReporters()).isEqualTo(1);

        report(main, ConditionType.CLEAR, null);

        assertThat(onMap(main).closed()).isFalse();
        assertThat(onMap(sharing).closed()).isFalse();
        assertThat(trailDetailService.getTrailDetail(sharing).currentConditions()).isEmpty();
        assertThat(trailDetailService.getTrailDetail(sharing).recentReports()).isEmpty();
    }

    @Test
    @DisplayName("answers from the trail page close and reopen every route sharing the spot")
    void answersApplyToEveryRoute() {
        long closure = report(main, ConditionType.CLOSURE, null, at(500, 1)).id();
        assertThat(onMap(sharing).closed()).isFalse();

        assertThat(voteService.vote(closure, otherUserId, true)).isTrue();

        assertThat(onMap(main).closed()).isTrue();
        assertThat(onMap(sharing).closed()).isTrue();
        assertThat(worstInSearch("Located Test Sharing").lastConfirmedAt()).isNotNull();

        voteService.vote(closure, thirdUserId, false);
        assertThat(onMap(sharing).closed()).isTrue();
        assertThat(trailDetailService.getTrailDetail(sharing).openReporters()).isEqualTo(1);

        // The reporter's own answer is the second.
        voteService.vote(closure, userId, false);
        assertThat(onMap(main).worstCondition()).isNull();
        assertThat(onMap(sharing).worstCondition()).isNull();
        assertThatThrownBy(() -> voteService.vote(closure, otherUserId, true))
                .isInstanceOfSatisfying(ErrorResponseException.class,
                        e -> assertThat(e.getStatusCode().value()).isEqualTo(409));
    }

    @Test
    @DisplayName("a user has one answer per report and a new one replaces it")
    void newAnswerReplacesTheOld() {
        long tree = report(main, ConditionType.FALLEN_TREE, at(500, 1)).id();

        voteService.vote(tree, otherUserId, true);
        voteService.vote(tree, otherUserId, true);
        assertThat(worstOnMap(sharing).reporters()).isEqualTo(2);

        // Taking the confirmation back leaves one reporter, so this answer ends it.
        voteService.vote(tree, otherUserId, false);
        assertThat(worstOnMap(main)).isNull();
        assertThat(worstOnMap(sharing)).isNull();
    }

    @Test
    @DisplayName("a report made over 30 days ago stays while users say it is still there, on every route")
    void confirmedReportOutlivesTheLongestLifetime() {
        long closure = report(main, ConditionType.CLOSURE, null, at(500, 1)).id();
        voteService.vote(closure, otherUserId, true);
        ConditionReport stored = reportRepository.findById(closure).orElseThrow();
        stored.setReportedAt(Instant.now().minus(Duration.ofDays(30).plusHours(6)));
        reportRepository.saveAndFlush(stored);
        ReportVote vote = voteRepository.findForReports(List.of(closure)).getFirst();
        vote.setVotedAt(Instant.now().minus(Duration.ofHours(12)));
        voteRepository.saveAndFlush(vote);

        assertThat(worstOnMap(main).id()).isEqualTo(closure);
        assertThat(worstOnMap(sharing).id()).isEqualTo(closure);

        vote.setStillThere(false);
        voteRepository.saveAndFlush(vote);
        assertThat(worstOnMap(main)).isNull();
        assertThat(worstOnMap(sharing)).isNull();
    }

    @Test
    @DisplayName("a report taken down, a CLEAR report and an unknown report take no answers")
    void someReportsTakeNoAnswers() {
        long tree = report(main, ConditionType.FALLEN_TREE, at(500, 1)).id();
        moderationService.removeReport(tree, 1);
        long clear = report(main, ConditionType.CLEAR, null).id();

        assertThatThrownBy(() -> voteService.vote(tree, otherUserId, true))
                .isInstanceOf(ReportNotFoundException.class);
        assertThatThrownBy(() -> voteService.vote(-1, otherUserId, true))
                .isInstanceOf(ReportNotFoundException.class);
        assertThatThrownBy(() -> voteService.vote(clear, otherUserId, true))
                .isInstanceOfSatisfying(ErrorResponseException.class,
                        e -> assertThat(e.getStatusCode().value()).isEqualTo(409));
    }
}
