package com.github.markusbear.trailtrack.walk;

import static org.assertj.core.api.Assertions.assertThat;

import com.github.markusbear.trailtrack.trail.Trail;
import com.github.markusbear.trailtrack.trail.TrailRepository;
import com.jayway.jsonpath.JsonPath;
import java.time.Duration;
import java.time.Instant;
import java.util.UUID;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.webmvc.test.autoconfigure.AutoConfigureMockMvc;
import org.springframework.http.HttpHeaders;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.assertj.MockMvcTester;
import org.springframework.test.web.servlet.assertj.MvcTestResult;
import org.springframework.transaction.annotation.Transactional;

/**
 * Runs against the real database with a trail and user made for the test;
 * each test's changes are rolled back.
 */
@SpringBootTest
@AutoConfigureMockMvc
@Transactional
@DisplayName("Community walks, end to end")
class WalkFlowIntegrationTest {

    @Autowired
    private MockMvcTester mvc;

    @Autowired
    private TrailRepository trailRepository;

    private long trailId;
    private String token;

    @BeforeEach
    void setUp() throws Exception {
        Trail trail = new Trail();
        trail.setSourceTrailId(-31);
        trail.setName("Walk Test Loop");
        trailId = trailRepository.save(trail).getId();

        token = register("Walk Organiser", "walk-flow-test@example.com");
    }

    private String register(String name, String email) throws Exception {
        MvcTestResult registered = mvc.post().uri("/api/auth/register").contentType(MediaType.APPLICATION_JSON)
                .content("""
                        {"displayName": "%s", "email": "%s", "password": "correct horse"}
                        """.formatted(name, email))
                .exchange();
        return JsonPath.read(registered.getResponse().getContentAsString(), "$.accessToken");
    }

    private MvcTestResult create(long trail) {
        return mvc.post().uri("/api/walks")
                .header(HttpHeaders.AUTHORIZATION, "Bearer " + token)
                .contentType(MediaType.APPLICATION_JSON)
                .content("""
                        {"trailId": %d, "title": "Sunday loop", "scheduledAt": "%s", "maxAttendees": 8,
                         "meetingPoint": "The car park", "clientRef": "%s"}
                        """.formatted(trail, Instant.now().plus(Duration.ofDays(5)), UUID.randomUUID()))
                .exchange();
    }

    @Test
    @DisplayName("a created walk is stored with its organiser going, and anyone can read it")
    void createdWalkCanBeRead() throws Exception {
        MvcTestResult created = create(trailId);
        assertThat(created).hasStatus(201);
        int id = JsonPath.read(created.getResponse().getContentAsString(), "$.id");

        var asGuest = mvc.get().uri("/api/walks/{id}", id).exchange();
        assertThat(asGuest).hasStatusOk();
        assertThat(asGuest).bodyJson().extractingPath("$.trailName").isEqualTo("Walk Test Loop");
        assertThat(asGuest).bodyJson().extractingPath("$.organiserName").isEqualTo("Walk Organiser");
        assertThat(asGuest).bodyJson().extractingPath("$.going").isEqualTo(1);
        assertThat(asGuest).bodyJson().extractingPath("$.placesLeft").isEqualTo(7);
        assertThat(asGuest).bodyJson().extractingPath("$.myRsvp").isNull();
        assertThat(asGuest).bodyJson().extractingPath("$.organisedByMe").isEqualTo(false);

        var asOrganiser = mvc.get().uri("/api/walks/{id}", id)
                .header(HttpHeaders.AUTHORIZATION, "Bearer " + token).exchange();
        assertThat(asOrganiser).bodyJson().extractingPath("$.myRsvp").isEqualTo("GOING");
        assertThat(asOrganiser).bodyJson().extractingPath("$.organisedByMe").isEqualTo(true);
    }

    @Test
    @DisplayName("the meeting point is shown to anyone logged in, but not to guests")
    void meetingPointNeedsLogin() throws Exception {
        MvcTestResult created = create(trailId);
        assertThat(created).bodyJson().extractingPath("$.meetingPoint").isEqualTo("The car park");
        int id = JsonPath.read(created.getResponse().getContentAsString(), "$.id");

        var asGuest = mvc.get().uri("/api/walks/{id}", id).exchange();
        assertThat(asGuest).hasStatusOk();
        assertThat(asGuest).bodyJson().extractingPath("$.meetingPoint").isNull();

        var asSomeoneNotJoined = mvc.get().uri("/api/walks/{id}", id)
                .header(HttpHeaders.AUTHORIZATION, "Bearer " + register("Walk Reader", "walk-flow-reader@example.com"))
                .exchange();
        assertThat(asSomeoneNotJoined).bodyJson().extractingPath("$.myRsvp").isNull();
        assertThat(asSomeoneNotJoined).bodyJson().extractingPath("$.meetingPoint").isEqualTo("The car park");
    }

    @Test
    @DisplayName("a walk on a trail that does not exist returns 404")
    void unknownTrailReturnsNotFound() {
        assertThat(create(Long.MAX_VALUE)).hasStatus(404);
    }
}
