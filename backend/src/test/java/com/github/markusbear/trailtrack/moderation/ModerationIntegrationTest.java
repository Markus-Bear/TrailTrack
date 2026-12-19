package com.github.markusbear.trailtrack.moderation;

import static org.assertj.core.api.Assertions.assertThat;

import com.github.markusbear.trailtrack.auth.JwtService;
import com.github.markusbear.trailtrack.trail.Trail;
import com.github.markusbear.trailtrack.trail.TrailRepository;
import com.github.markusbear.trailtrack.user.User;
import com.github.markusbear.trailtrack.user.UserRole;
import com.jayway.jsonpath.JsonPath;
import jakarta.persistence.EntityManager;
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

// Runs against the real database with a trail, two users and an
// administrator's token; each test's changes are rolled back.
@SpringBootTest
@AutoConfigureMockMvc
@Transactional
@DisplayName("Taking down walks and reports, end to end")
class ModerationIntegrationTest {

    @Autowired
    private MockMvcTester mvc;

    @Autowired
    private TrailRepository trailRepository;

    @Autowired
    private JwtService jwtService;

    @Autowired
    private EntityManager entityManager;

    private long trailId;
    private String mary;
    private String tom;
    private String admin;

    private String register(String name) throws Exception {
        MvcTestResult registered = mvc.post().uri("/api/auth/register").contentType(MediaType.APPLICATION_JSON)
                .content("""
                        {"displayName": "%s", "email": "moderation-%s@example.com", "password": "correct horse"}
                        """.formatted(name, name.toLowerCase()))
                .exchange();
        return JsonPath.read(registered.getResponse().getContentAsString(), "$.accessToken");
    }

    private MvcTestResult call(HttpMethod method, String path, String token, String json) {
        var request = mvc.method(method).uri(path);
        if (token != null) {
            request = request.header(HttpHeaders.AUTHORIZATION, "Bearer " + token);
        }
        return json == null ? request.exchange()
                : request.contentType(MediaType.APPLICATION_JSON).content(json).exchange();
    }

    private static int id(MvcTestResult created) throws Exception {
        return JsonPath.read(created.getResponse().getContentAsString(), "$.id");
    }

    private int walk() throws Exception {
        return id(call(HttpMethod.POST, "/api/walks", mary, """
                {"trailId": %d, "title": "Rude title", "description": "Rude text", "meetingPoint": "Rude place",
                 "scheduledAt": "%s", "clientRef": "%s"}
                """.formatted(trailId, Instant.now().plus(Duration.ofDays(3)), UUID.randomUUID())));
    }

    private void removeWalk(int walk) {
        assertThat(call(HttpMethod.DELETE, "/api/admin/walks/" + walk, admin, null)).hasStatus(204);
        // The test is one transaction, so the change is not yet visible to plain SQL.
        entityManager.flush();
    }

    @BeforeEach
    void setUp() throws Exception {
        Trail trail = new Trail();
        trail.setSourceTrailId(-61);
        trail.setName("Moderation Test Loop");
        trailId = trailRepository.save(trail).getId();
        mary = register("Mary");
        tom = register("Tom");
        // Accounts a day old, so their CLEAR reports end other users' reports.
        entityManager.createQuery("UPDATE User u SET u.createdAt = :then")
                .setParameter("then", Instant.now().minus(Duration.ofDays(2)))
                .executeUpdate();
        entityManager.clear();
        User administrator = new User();
        administrator.setId(999L);
        administrator.setRole(UserRole.ADMIN);
        admin = jwtService.issueToken(administrator).value();
    }

    @Test
    @DisplayName("a removed walk is not listed or joined; nobody can read its text, not even its organiser")
    void removedWalkIsHidden() throws Exception {
        int walk = walk();
        call(HttpMethod.PUT, "/api/walks/" + walk + "/rsvp", tom, "{\"status\": \"GOING\"}");

        removeWalk(walk);

        assertThat(call(HttpMethod.GET, "/api/walks?trailId=" + trailId, null, null)).bodyJson()
                .extractingPath("$").asArray().isEmpty();
        for (String reader : new String[] {null, tom, mary}) {
            var read = call(HttpMethod.GET, "/api/walks/" + walk, reader, null);
            assertThat(read).hasStatusOk();
            assertThat(read).bodyJson().extractingPath("$.status").isEqualTo("REMOVED");
            assertThat(read).bodyJson().extractingPath("$.trailName").isEqualTo("Moderation Test Loop");
            assertThat(read).bodyJson().extractingPath("$.organiserName").isEqualTo("Hidden");
            assertThat(read).bodyText().doesNotContain("Rude").doesNotContain("Mary");
        }
        for (String reader : new String[] {tom, mary}) {
            assertThat(call(HttpMethod.GET, "/api/walks/" + walk + "/attendees", reader, null)).hasStatus(409);
        }
        assertThat(call(HttpMethod.PUT, "/api/walks/" + walk + "/rsvp", tom, "{\"status\": \"INTERESTED\"}"))
                .hasStatus(409);
    }

    @Test
    @DisplayName("people who joined a removed walk still see it in their own list, without its text")
    void removedWalkStaysInOwnList() throws Exception {
        int walk = walk();
        call(HttpMethod.PUT, "/api/walks/" + walk + "/rsvp", tom, "{\"status\": \"GOING\"}");
        removeWalk(walk);

        var mine = call(HttpMethod.GET, "/api/walks/mine", tom, null);

        assertThat(mine).bodyJson().extractingPath("$[0].status").isEqualTo("REMOVED");
        assertThat(mine).bodyJson().extractingPath("$[0].organiserName").isEqualTo("Hidden");
        assertThat(mine).bodyText().doesNotContain("Rude").doesNotContain("Mary");
    }

    @Test
    @DisplayName("an organiser cannot bring the text of a removed walk back by cancelling it")
    void organiserCannotUndoRemoval() throws Exception {
        int walk = walk();
        removeWalk(walk);

        assertThat(call(HttpMethod.POST, "/api/walks/" + walk + "/cancel", mary, null)).hasStatus(409);
        assertThat(call(HttpMethod.GET, "/api/walks/" + walk, mary, null)).bodyText().doesNotContain("Rude");
    }

    @Test
    @DisplayName("a walk its organiser cancelled keeps its text")
    void cancelledWalkKeepsText() throws Exception {
        int walk = walk();
        call(HttpMethod.POST, "/api/walks/" + walk + "/cancel", mary, null);

        assertThat(call(HttpMethod.GET, "/api/walks/" + walk, tom, null)).bodyJson()
                .extractingPath("$.title").isEqualTo("Rude title");
    }

    @Test
    @DisplayName("removing a false CLEAR report brings back the condition it had hidden")
    void removedReportNoLongerCounts() throws Exception {
        String reports = "/api/trails/" + trailId + "/reports";
        call(HttpMethod.POST, reports, mary, """
                {"conditionType": "FLOODING", "severity": "HIGH", "clientRef": "%s"}
                """.formatted(UUID.randomUUID()));
        int clear = id(call(HttpMethod.POST, reports, tom, """
                {"conditionType": "CLEAR", "clientRef": "%s"}
                """.formatted(UUID.randomUUID())));
        assertThat(call(HttpMethod.GET, "/api/trails/" + trailId, null, null)).bodyJson()
                .extractingPath("$.currentConditions[*].conditionType").asArray().containsExactly("CLEAR");

        assertThat(call(HttpMethod.DELETE, "/api/admin/reports/" + clear, admin, null)).hasStatus(204);

        var trail = call(HttpMethod.GET, "/api/trails/" + trailId, null, null);
        assertThat(trail).bodyJson().extractingPath("$.currentConditions[*].conditionType")
                .asArray().containsExactly("FLOODING");
        assertThat(trail).bodyJson().extractingPath("$.recentReports[*].conditionType")
                .asArray().containsExactly("FLOODING");
    }

    @Test
    @DisplayName("only an administrator can remove anything and an unknown walk or report returns 404")
    void onlyAdministrators() throws Exception {
        int walk = walk();
        for (String path : new String[] {"/api/admin/walks/" + walk, "/api/admin/reports/1"}) {
            assertThat(call(HttpMethod.DELETE, path, null, null)).hasStatus(401);
            assertThat(call(HttpMethod.DELETE, path, mary, null)).hasStatus(403);
        }
        assertThat(call(HttpMethod.GET, "/api/walks/" + walk, mary, null)).bodyJson()
                .extractingPath("$.status").isEqualTo("SCHEDULED");

        assertThat(call(HttpMethod.DELETE, "/api/admin/walks/" + Long.MAX_VALUE, admin, null)).hasStatus(404);
        assertThat(call(HttpMethod.DELETE, "/api/admin/reports/" + Long.MAX_VALUE, admin, null)).hasStatus(404);
    }
}
