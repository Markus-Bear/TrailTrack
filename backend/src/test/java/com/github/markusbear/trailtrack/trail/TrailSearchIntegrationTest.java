package com.github.markusbear.trailtrack.trail;

import static org.assertj.core.api.Assertions.assertThat;

import com.jayway.jsonpath.JsonPath;
import java.util.List;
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
import org.springframework.boot.webmvc.test.autoconfigure.AutoConfigureMockMvc;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.test.web.servlet.assertj.MockMvcTester;
import org.springframework.transaction.annotation.Transactional;

/**
 * Runs the PostGIS queries against the real database, with test trails off
 * the Cork coast, far from the imported Laois trails. Each test's changes are
 * rolled back.
 */
@SpringBootTest
@AutoConfigureMockMvc
@Transactional
@DisplayName("Trail search, end to end")
class TrailSearchIntegrationTest {

    private static final GeometryFactory WGS84 = new GeometryFactory(new PrecisionModel(), 4326);
    private static final String HERE = "lat=51.6&lon=-8.5";

    @Autowired
    private MockMvcTester mvc;

    @Autowired
    private TrailRepository trailRepository;

    @Autowired
    private JdbcTemplate jdbcTemplate;

    private void trail(int sourceId, String name, String difficulty,
                       double lon1, double lat1, double lon2, double lat2) {
        LineString line = WGS84.createLineString(
                new Coordinate[] {new Coordinate(lon1, lat1), new Coordinate(lon2, lat2)});
        MultiLineString geom = WGS84.createMultiLineString(new LineString[] {line});
        Trail trail = new Trail();
        trail.setSourceTrailId(sourceId);
        trail.setName(name);
        trail.setDifficulty(difficulty);
        trail.setGeom(geom);
        trailRepository.saveAndFlush(trail);
    }

    @BeforeEach
    void setUp() {
        // About 0.7 km and 27 km east of the searcher at 51.6, -8.5.
        trail(-11, "Search Test Near Loop", "Easy", -8.49, 51.6, -8.48, 51.61);
        trail(-12, "Search Test Far Walk", "Challenging", -8.10, 51.6, -8.09, 51.61);
    }

    @Test
    @DisplayName("near me lists only trails inside the radius, with their distance")
    void nearMeRespectsRadius() {
        var response = mvc.get().uri("/api/trails/search?" + HERE + "&radiusKm=10").exchange();

        assertThat(response).hasStatusOk();
        assertThat(response).bodyJson().extractingPath("$[*].name").asArray()
                .containsExactly("Search Test Near Loop");
        assertThat(response).bodyJson().extractingPath("$[0].distanceKm").asNumber().satisfies(
                km -> assertThat(km.doubleValue()).isBetween(0.6, 0.8));
    }

    @Test
    @DisplayName("a wider radius finds more trails, nearest first")
    void widerRadiusNearestFirst() {
        var response = mvc.get().uri("/api/trails/search?" + HERE + "&radiusKm=50").exchange();

        assertThat(response).bodyJson().extractingPath("$[*].name").asArray()
                .containsExactly("Search Test Near Loop", "Search Test Far Walk");
    }

    @Test
    @DisplayName("name search ignores case and can be combined with near me")
    void nameSearchIgnoresCase() {
        assertThat(mvc.get().uri("/api/trails/search?q={q}", "far WALK").exchange()).bodyJson()
                .extractingPath("$[*].name").asArray().containsExactly("Search Test Far Walk");
        assertThat(mvc.get().uri("/api/trails/search?q=far&" + HERE + "&radiusKm=10").exchange()).bodyJson()
                .extractingPath("$").asArray().isEmpty();
    }

    @Test
    @DisplayName("only one of lat and lon returns 400")
    void halfAPositionIsRejected() {
        assertThat(mvc.get().uri("/api/trails/search?lat=51.6").exchange()).hasStatus(400);
    }

    @Test
    @DisplayName("the spatial index for distance searches exists")
    void spatialIndexExists() {
        Integer count = jdbcTemplate.queryForObject(
                "SELECT count(*) FROM pg_indexes WHERE indexname = 'idx_trails_geom_geography'", Integer.class);
        assertThat(count).isEqualTo(1);
    }

    private List<String> names(String query) throws Exception {
        var response = mvc.get().uri("/api/trails/search?q=search test&" + query).exchange();
        assertThat(response).hasStatusOk();
        return JsonPath.read(response.getResponse().getContentAsString(), "$[*].name");
    }

    @Test
    @DisplayName("trails can be searched by one difficulty, by several or by none")
    void difficultyFilter() throws Exception {
        trail(-13, "Search Test Middle Way", "Moderate", -8.10, 51.6, -8.09, 51.61);
        trail(-14, "Search Test Unrated Way", null, -8.10, 51.6, -8.09, 51.61);

        assertThat(names("difficulty=Easy")).containsExactly("Search Test Near Loop");
        assertThat(names("difficulty=Easy&difficulty=challenging"))
                .containsExactly("Search Test Far Walk", "Search Test Near Loop");
        assertThat(names("difficulty=Easy,Moderate"))
                .containsExactly("Search Test Middle Way", "Search Test Near Loop");
        assertThat(names("difficulty=")).hasSize(4);
        assertThat(mvc.get().uri("/api/trails/search?difficulty=Easy").exchange()).bodyJson()
                .extractingPath("$[*].difficulty").asArray().containsOnly("Easy");
    }

    @Test
    @DisplayName("difficulty can be combined with a name and with near me")
    void difficultyWithNameAndDistance() throws Exception {
        assertThat(mvc.get().uri("/api/trails/search?q=far&difficulty=Easy").exchange()).bodyJson()
                .extractingPath("$").asArray().isEmpty();
        assertThat(names(HERE + "&radiusKm=50&difficulty=Challenging")).containsExactly("Search Test Far Walk");
        assertThat(names(HERE + "&radiusKm=10&difficulty=Challenging")).isEmpty();
    }

    @Test
    @DisplayName("trails of other difficulties do not use up the 50 results")
    void difficultyIsFilteredBeforeTheLimit() throws Exception {
        for (int i = 0; i < 55; i++) {
            trail(-100 - i, "Search Test Crowd " + i, "Moderate", -8.49, 51.6, -8.48, 51.61);
        }

        assertThat(names("difficulty=Easy")).containsExactly("Search Test Near Loop");
        assertThat(names(HERE + "&radiusKm=50&difficulty=Challenging")).containsExactly("Search Test Far Walk");
    }

    @Test
    @DisplayName("an unknown difficulty returns 400")
    void unknownDifficultyIsRejected() {
        assertThat(mvc.get().uri("/api/trails/search?difficulty=Extreme").exchange()).hasStatus(400);
    }
}
