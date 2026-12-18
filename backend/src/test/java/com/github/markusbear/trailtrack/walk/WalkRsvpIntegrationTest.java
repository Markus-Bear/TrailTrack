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
import org.springframework.http.HttpMethod;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.assertj.MockMvcTester;
import org.springframework.test.web.servlet.assertj.MvcTestResult;
import org.springframework.transaction.annotation.Transactional;

// Runs against the real database with a trail, three users and a walk with
// room for two; each test's changes are rolled back.
@SpringBootTest
@AutoConfigureMockMvc
@Transactional
@DisplayName("Joining and cancelling walks, end to end")
class WalkRsvpIntegrationTest {

    @Autowired
    private MockMvcTester mvc;

    @Autowired
    private TrailRepository trailRepository;

    private String organiser;
    private String tom;
    private String ann;
    private int walkId;

    private String register(String name) throws Exception {
        MvcTestResult registered = mvc.post().uri("/api/auth/register").contentType(MediaType.APPLICATION_JSON)
                .content("""
                        {"displayName": "%s", "email": "rsvp-%s@example.com", "password": "correct horse"}
                        """.formatted(name, name.toLowerCase()))
                .exchange();
        return JsonPath.read(registered.getResponse().getContentAsString(), "$.accessToken");
    }

    private MvcTestResult call(HttpMethod method, String path, String token, String json) {
        var request = mvc.method(method).uri("/api/walks" + path)
                .header(HttpHeaders.AUTHORIZATION, "Bearer " + token);
        return json == null ? request.exchange()
                : request.contentType(MediaType.APPLICATION_JSON).content(json).exchange();
    }

    private MvcTestResult respond(String token, String status) {
        return call(HttpMethod.PUT, "/" + walkId + "/rsvp", token, "{\"status\": \"" + status + "\"}");
    }

    private MvcTestResult attendees(String token) {
        return call(HttpMethod.GET, "/" + walkId + "/attendees", token, null);
    }

    @BeforeEach
    void setUp() throws Exception {
        Trail trail = new Trail();
        trail.setSourceTrailId(-51);
        trail.setName("Rsvp Test Loop");
        long trailId = trailRepository.save(trail).getId();
        organiser = register("Mary");
        tom = register("Tom");
        ann = register("Ann");
        MvcTestResult created = call(HttpMethod.POST, "", organiser, """
                {"trailId": %d, "title": "Small walk", "scheduledAt": "%s", "maxAttendees": 2,
                 "meetingPoint": "The car park", "clientRef": "%s"}
                """.formatted(trailId, Instant.now().plus(Duration.ofDays(3)), UUID.randomUUID()));
        walkId = JsonPath.read(created.getResponse().getContentAsString(), "$.id");
    }

    @Test
    @DisplayName("the last place can be taken, is refused to the next person and can be taken again once given up")
    void lastPlace() {
        var joined = respond(tom, "GOING");
        assertThat(joined).hasStatusOk();
        assertThat(joined).bodyJson().extractingPath("$.going").isEqualTo(2);
        assertThat(joined).bodyJson().extractingPath("$.placesLeft").isEqualTo(0);
        assertThat(joined).bodyJson().extractingPath("$.myRsvp").isEqualTo("GOING");

        var refused = respond(ann, "GOING");
        assertThat(refused).hasStatus(409);
        assertThat(refused).bodyJson().extractingPath("$.detail").isEqualTo("This walk is full");

        var left = call(HttpMethod.DELETE, "/" + walkId + "/rsvp", tom, null);
        assertThat(left).hasStatusOk();
        assertThat(left).bodyJson().extractingPath("$.going").isEqualTo(1);
        assertThat(respond(ann, "GOING")).hasStatusOk();
    }

    @Test
    @DisplayName("only the organiser and people going can see the attendee list, not those only interested")
    void attendeeListIsPrivate() {
        assertThat(mvc.get().uri("/api/walks/{id}/attendees", walkId).exchange()).hasStatus(401);
        assertThat(attendees(tom)).hasStatus(403);
        assertThat(attendees(organiser)).hasStatusOk();

        respond(tom, "INTERESTED");
        assertThat(attendees(tom)).hasStatus(403);

        respond(tom, "GOING");
        assertThat(attendees(tom)).bodyJson().extractingPath("$[*].displayName")
                .asArray().containsExactly("Mary", "Tom");

        call(HttpMethod.DELETE, "/" + walkId + "/rsvp", tom, null);
        assertThat(attendees(tom)).hasStatus(403);
        assertThat(attendees(organiser)).bodyJson().extractingPath("$[*].displayName")
                .asArray().containsExactly("Mary");
    }

    @Test
    @DisplayName("only the organiser can cancel; answers are kept and nobody else can join")
    void onlyOrganiserCancels() {
        respond(tom, "GOING");
        assertThat(call(HttpMethod.POST, "/" + walkId + "/cancel", tom, null)).hasStatus(403);

        var cancelled = call(HttpMethod.POST, "/" + walkId + "/cancel", organiser, null);
        assertThat(cancelled).hasStatusOk();
        assertThat(cancelled).bodyJson().extractingPath("$.status").isEqualTo("CANCELLED");
        assertThat(cancelled).bodyJson().extractingPath("$.going").isEqualTo(2);
        assertThat(respond(ann, "INTERESTED")).hasStatus(409);
    }
}
