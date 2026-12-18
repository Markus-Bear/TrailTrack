package com.github.markusbear.trailtrack.walk;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.ArgumentMatchers.isNull;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.verifyNoInteractions;
import static org.mockito.Mockito.when;
import static org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.jwt;

import com.github.markusbear.trailtrack.security.WithApiSecurity;
import java.time.Duration;
import java.time.Instant;
import java.util.List;
import java.util.Map;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.webmvc.test.autoconfigure.WebMvcTest;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.test.context.bean.override.mockito.MockitoBean;
import org.springframework.test.web.servlet.assertj.MockMvcTester;
import org.springframework.test.web.servlet.assertj.MvcTestResult;
import org.springframework.web.server.ResponseStatusException;

@WebMvcTest(WalkController.class)
@WithApiSecurity
@DisplayName("WalkController")
class WalkControllerTest {

    private static final String NEXT_WEEK = Instant.now().plus(Duration.ofDays(7)).toString();
    private static final WalkResponse WALK = new WalkResponse(70L, 9L, "Glenbarrow - Waterfall Loop",
            "Saturday waterfall walk", null, Instant.now().plus(Duration.ofDays(7)), "Glenbarrow car park", 12,
            WalkStatus.SCHEDULED, "Mary", 1, 0, 11, RsvpStatus.GOING, true);

    @Autowired
    private MockMvcTester mvc;

    @MockitoBean
    private WalkService walkService;

    @MockitoBean
    private WalkBrowseService browseService;

    @MockitoBean
    private WalkRsvpService rsvpService;

    private MvcTestResult create(String json) {
        return mvc.post().uri("/api/walks").contentType(MediaType.APPLICATION_JSON).content(json)
                .with(jwt().jwt(token -> token.subject("5"))).exchange();
    }

    private static String walk(String title, String when, Integer max, String meetingPoint, String description) {
        return """
                {"trailId": 9, "title": %s, "scheduledAt": %s, "maxAttendees": %s,
                 "meetingPoint": %s, "description": %s, "clientRef": "0d7c5c1a-3f5e-4d1b-8a64-5b1f0c9e2a77"}
                """.formatted(quote(title), quote(when), max, quote(meetingPoint), quote(description));
    }

    private static String quote(String text) {
        return text == null ? "null" : "\"" + text + "\"";
    }

    @Test
    @DisplayName("POST /api/walks creates the walk for the logged-in user and returns 201")
    void createReturnsCreated() {
        when(walkService.create(eq(5L), any())).thenReturn(new WalkService.CreateResult(WALK, true));

        var response = create(walk("Saturday waterfall walk", NEXT_WEEK, 12, "Glenbarrow car park", null));

        assertThat(response).hasStatus(201);
        assertThat(response).bodyJson().extractingPath("$.id").isEqualTo(70);
        assertThat(response).bodyJson().extractingPath("$.organisedByMe").isEqualTo(true);
    }

    @Test
    @DisplayName("a walk that was already created returns 200")
    void repeatedCreateReturnsOk() {
        when(walkService.create(eq(5L), any())).thenReturn(new WalkService.CreateResult(WALK, false));

        assertThat(create(walk("Saturday waterfall walk", NEXT_WEEK, null, "The car park", null))).hasStatusOk();
    }

    @Test
    @DisplayName("creating a walk without a login token returns 401")
    void createRequiresToken() {
        var response = mvc.post().uri("/api/walks").contentType(MediaType.APPLICATION_JSON)
                .content(walk("Walk", NEXT_WEEK, null, null, null)).exchange();

        assertThat(response).hasStatus(401);
        verify(walkService, never()).create(any(Long.class), any());
    }

    @Test
    @DisplayName("each invalid field is rejected with 400 and its own message")
    void invalidFieldsAreRejected() {
        String past = Instant.now().minus(Duration.ofHours(1)).toString();

        assertThat(create(walk(" ", NEXT_WEEK, null, null, null))).bodyJson()
                .extractingPath("$.errors.title").isEqualTo("Title is required");
        assertThat(create(walk("x".repeat(101), NEXT_WEEK, null, null, null))).bodyJson()
                .extractingPath("$.errors.title").isEqualTo("Title must be at most 100 characters");
        assertThat(create(walk("Walk", past, null, null, null))).bodyJson()
                .extractingPath("$.errors.scheduledAt").isEqualTo("The walk must be in the future");
        assertThat(create(walk("Walk", null, null, null, null))).bodyJson()
                .extractingPath("$.errors.scheduledAt").isEqualTo("Date and time are required");
        assertThat(create(walk("Walk", NEXT_WEEK, 1, null, null))).bodyJson()
                .extractingPath("$.errors.maxAttendees").isEqualTo("A walk needs room for at least 2 people");
        assertThat(create(walk("Walk", NEXT_WEEK, null, " ", null))).bodyJson()
                .extractingPath("$.errors.meetingPoint").isEqualTo("Meeting point is required");
        assertThat(create(walk("Walk", NEXT_WEEK, null, "x".repeat(201), null))).bodyJson()
                .extractingPath("$.errors.meetingPoint").isEqualTo("Meeting point must be at most 200 characters");
        assertThat(create(walk("Walk", NEXT_WEEK, null, null, "x".repeat(1001)))).bodyJson()
                .extractingPath("$.errors.description").isEqualTo("Description must be at most 1000 characters");
        assertThat(create("""
                {"title": "Walk", "scheduledAt": "%s"}
                """.formatted(NEXT_WEEK))).bodyJson()
                .extractingPath("$.errors").isEqualTo(Map.of("trailId", "Trail is required",
                        "meetingPoint", "Meeting point is required", "clientRef", "Client reference is required"));
        verify(walkService, never()).create(any(Long.class), any());
    }

    @Test
    @DisplayName("text with a control character is rejected with 400 and its field, but line breaks are allowed")
    void controlCharactersAreRejected() {
        when(walkService.create(eq(5L), any())).thenReturn(new WalkService.CreateResult(WALK, true));

        var response = create(walk("Walk\\u0000", NEXT_WEEK, null, "The car park", null));

        assertThat(response).hasStatus(400);
        assertThat(response).bodyJson().extractingPath("$.errors.title")
                .isEqualTo("Must not contain control characters");
        assertThat(create(walk("Walk", NEXT_WEEK, null, "The car park", "Two lines\\nand a\\ttab")))
                .hasStatus(201);
        verify(walkService).create(eq(5L), any());
    }

    @Test
    @DisplayName("GET /api/walks/{id} works without a login and never lists attendees")
    void getWorksForGuests() {
        when(walkService.get(70L, null)).thenReturn(WALK);

        var response = mvc.get().uri("/api/walks/70").exchange();

        assertThat(response).hasStatusOk();
        assertThat(response).bodyJson().extractingPath("$.going").isEqualTo(1);
        assertThat(response).bodyJson().doesNotHavePath("$.attendees");
        verify(walkService).get(eq(70L), isNull());
    }

    @Test
    @DisplayName("GET /api/walks/{id} passes a logged-in caller's id, for their own RSVP")
    void getPassesCaller() {
        when(walkService.get(70L, 5L)).thenReturn(WALK);

        var response = mvc.get().uri("/api/walks/70").with(jwt().jwt(token -> token.subject("5"))).exchange();

        assertThat(response).hasStatusOk();
        assertThat(response).bodyJson().extractingPath("$.myRsvp").isEqualTo("GOING");
    }

    @Test
    @DisplayName("GET /api/walks works without a login and passes each filter on")
    void browseWorksForGuests() {
        when(browseService.upcoming(true, 9L, 53.1, -7.4, 10.0)).thenReturn(List.of(new WalkSummary(70L, 9L,
                "Glenbarrow - Waterfall Loop", "Saturday waterfall walk", Instant.now().plus(Duration.ofDays(2)),
                "Mary", 3, 9, 1.2)));

        var response = mvc.get().uri("/api/walks?thisWeek=true&trailId=9&lat=53.1&lon=-7.4&radiusKm=10").exchange();

        assertThat(response).hasStatusOk();
        assertThat(response).bodyJson().extractingPath("$[0].title").isEqualTo("Saturday waterfall walk");
        assertThat(response).bodyJson().extractingPath("$[0].distanceKm").isEqualTo(1.2);
        assertThat(response).bodyJson().doesNotHavePath("$[0].attendees");
    }

    @Test
    @DisplayName("GET /api/walks with no filters lists every upcoming walk")
    void browseWithoutFilters() {
        when(browseService.upcoming(false, null, null, null, null)).thenReturn(List.of());

        assertThat(mvc.get().uri("/api/walks").exchange()).hasStatusOk();
        verify(browseService).upcoming(false, null, null, null, null);
    }

    @Test
    @DisplayName("GET /api/walks/mine lists the logged-in user's walks and returns 401 to guests")
    void mineNeedsLogin() {
        when(browseService.mine(5L)).thenReturn(List.of(new MyWalk(70L, 9L, "Glenbarrow - Waterfall Loop",
                "Saturday waterfall walk", Instant.now().plus(Duration.ofDays(2)), WalkStatus.CANCELLED, "Mary", 3,
                9, RsvpStatus.GOING, false)));

        assertThat(mvc.get().uri("/api/walks/mine").exchange()).hasStatus(401);
        verifyNoInteractions(browseService, walkService);

        var response = mvc.get().uri("/api/walks/mine").with(jwt().jwt(token -> token.subject("5"))).exchange();
        assertThat(response).hasStatusOk();
        assertThat(response).bodyJson().extractingPath("$[0].status").isEqualTo("CANCELLED");
        assertThat(response).bodyJson().extractingPath("$[0].myRsvp").isEqualTo("GOING");
    }

    @Test
    @DisplayName("bad browse parameters return 400")
    void badBrowseParametersReturnBadRequest() {
        when(browseService.upcoming(false, null, 53.0, null, null))
                .thenThrow(new ResponseStatusException(HttpStatus.BAD_REQUEST, "lat and lon must be given together"));

        assertThat(mvc.get().uri("/api/walks?lat=53.0").exchange()).hasStatus(400);
    }

    @Test
    @DisplayName("an answer must be GOING or INTERESTED")
    void invalidAnswersAreRejected() {
        for (String body : List.of("{}", "{\"status\": \"CANCELLED\"}", "{\"status\": \"MAYBE\"}")) {
            assertThat(mvc.put().uri("/api/walks/70/rsvp").contentType(MediaType.APPLICATION_JSON).content(body)
                    .with(jwt().jwt(token -> token.subject("5"))).exchange()).hasStatus(400);
        }
        verifyNoInteractions(rsvpService);
    }

    @Test
    @DisplayName("joining, leaving, cancelling and the attendee list all return 401 without a login token")
    void walkActionsRequireToken() {
        assertThat(mvc.put().uri("/api/walks/70/rsvp").contentType(MediaType.APPLICATION_JSON)
                .content("{\"status\": \"GOING\"}").exchange()).hasStatus(401);
        assertThat(mvc.delete().uri("/api/walks/70/rsvp").exchange()).hasStatus(401);
        assertThat(mvc.post().uri("/api/walks/70/cancel").exchange()).hasStatus(401);
        assertThat(mvc.get().uri("/api/walks/70/attendees").exchange()).hasStatus(401);
        verifyNoInteractions(rsvpService);
    }

    @Test
    @DisplayName("an unknown walk returns 404")
    void unknownWalkReturnsNotFound() {
        when(walkService.get(404L, null)).thenThrow(new WalkNotFoundException(404L));

        assertThat(mvc.get().uri("/api/walks/404").exchange()).hasStatus(404);
    }
}
