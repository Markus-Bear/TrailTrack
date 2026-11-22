package com.github.markusbear.trailtrack.trail;

import static org.assertj.core.api.Assertions.assertThat;

import java.util.List;
import java.util.Set;
import java.util.stream.Collectors;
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
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.transaction.annotation.Transactional;

/**
 * Builds the network on the real database with three made-up routes in
 * County Kerry, away from the imported trails; each test's changes are
 * rolled back.
 */
@SpringBootTest
@Transactional
@DisplayName("TrailNetworkService, end to end")
class TrailNetworkIntegrationTest {

    private static final GeometryFactory WGS84 = new GeometryFactory(new PrecisionModel(), 4326);
    private static final double LAT = 52.0;
    private static final double LON = -9.6;
    private static final double METRES_PER_DEGREE_LAT = 111_320;
    private static final double METRES_PER_DEGREE_LON = 111_320 * Math.cos(Math.toRadians(LAT));

    @Autowired
    private TrailRepository trailRepository;

    @Autowired
    private TrailNetworkService networkService;

    @Autowired
    private JdbcTemplate jdbcTemplate;

    private long main;
    private long sharing;
    private long crossing;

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

    @BeforeEach
    void buildNetwork() {
        // 1 km east to west.
        main = route(-11, "Network Test Main", 0, 0, 1000, 0);
        // Comes down from the north, runs 3 m beside the main route for
        // 500 m, then leaves again.
        sharing = route(-12, "Network Test Sharing", 200, 300, 250, 3, 750, 3, 800, 300);
        // Crosses the main route at right angles.
        crossing = route(-13, "Network Test Crossing", 900, -200, 900, 200);
        networkService.rebuild();
    }

    private List<Set<Long>> routeSetsOfSegmentsUsedBy(long trailId) {
        return jdbcTemplate.queryForList("""
                SELECT segment_id FROM trail_segment_routes WHERE trail_id = ?
                """, Long.class, trailId).stream()
                .map(segment -> Set.copyOf(jdbcTemplate.queryForList(
                        "SELECT trail_id FROM trail_segment_routes WHERE segment_id = ?", Long.class, segment)))
                .toList();
    }

    private double lengthOfSegments(long trailId, Set<Long> routes) {
        return jdbcTemplate.queryForList("""
                SELECT s.id, s.length_m FROM trail_segments s
                JOIN trail_segment_routes r ON r.segment_id = s.id
                WHERE r.trail_id = ?
                """, trailId).stream()
                .filter(row -> Set.copyOf(jdbcTemplate.queryForList(
                        "SELECT trail_id FROM trail_segment_routes WHERE segment_id = ?", Long.class,
                        row.get("id"))).equals(routes))
                .mapToDouble(row -> ((Number) row.get("length_m")).doubleValue())
                .sum();
    }

    @Test
    @DisplayName("two routes drawn 3 m apart share one set of segments about as long as the shared path")
    void routesDrawnApartShareSegments() {
        double shared = lengthOfSegments(main, Set.of(main, sharing));

        assertThat(shared).isBetween(470.0, 540.0);
        assertThat(lengthOfSegments(sharing, Set.of(main, sharing))).isEqualTo(shared);
    }

    @Test
    @DisplayName("a route that only crosses another shares no segment with it")
    void crossingIsNotShared() {
        assertThat(routeSetsOfSegmentsUsedBy(crossing)).allSatisfy(routes ->
                assertThat(routes).containsExactly(crossing));
    }

    @Test
    @DisplayName("the segments of a route add up to the route's length")
    void segmentsCoverTheRoute() {
        double total = jdbcTemplate.queryForObject("""
                SELECT sum(s.length_m) FROM trail_segments s
                JOIN trail_segment_routes r ON r.segment_id = s.id WHERE r.trail_id = ?
                """, Double.class, main);

        assertThat(total).isBetween(990.0, 1010.0);
    }

    @Test
    @DisplayName("a route lists the routes it shares path with and how much, but not one that only crosses it")
    void sharedPathsListsSharingRoutes() {
        assertThat(networkService.sharedPaths(main)).singleElement().satisfies(path -> {
            assertThat(path.trailId()).isEqualTo(sharing);
            assertThat(path.name()).isEqualTo("Network Test Sharing");
            assertThat(path.lengthKm()).isEqualTo(0.5);
        });
        assertThat(networkService.sharedPaths(crossing)).isEmpty();
    }

    @Test
    @DisplayName("rebuilding replaces the network instead of adding to it")
    void rebuildReplacesTheNetwork() {
        Set<Long> before = Set.copyOf(jdbcTemplate.queryForList("SELECT id FROM trail_segments", Long.class));

        networkService.rebuild();

        Set<Long> after = Set.copyOf(jdbcTemplate.queryForList("SELECT id FROM trail_segments", Long.class));
        assertThat(after).hasSameSizeAs(before).doesNotContainAnyElementsOf(before);
        assertThat(routeSetsOfSegmentsUsedBy(main).stream().flatMap(Set::stream).collect(Collectors.toSet()))
                .contains(main, sharing).doesNotContain(crossing);
    }
}
