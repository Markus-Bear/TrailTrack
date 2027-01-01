package com.github.markusbear.trailtrack.ratelimit;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.jwt;

import com.github.markusbear.trailtrack.auth.AuthController;
import com.github.markusbear.trailtrack.auth.AuthService;
import com.github.markusbear.trailtrack.report.ReportController;
import com.github.markusbear.trailtrack.report.ReportService;
import com.github.markusbear.trailtrack.report.ReportVoteController;
import com.github.markusbear.trailtrack.report.ReportVoteService;
import com.github.markusbear.trailtrack.security.WithApiSecurity;
import com.github.markusbear.trailtrack.walk.WalkBrowseService;
import com.github.markusbear.trailtrack.walk.WalkController;
import com.github.markusbear.trailtrack.walk.WalkRsvpService;
import com.github.markusbear.trailtrack.walk.WalkService;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.webmvc.test.autoconfigure.WebMvcTest;
import org.springframework.http.HttpHeaders;
import org.springframework.http.HttpMethod;
import org.springframework.http.MediaType;
import org.springframework.test.annotation.DirtiesContext;
import org.springframework.test.context.bean.override.mockito.MockitoBean;
import org.springframework.test.web.servlet.assertj.MockMvcTester;
import org.springframework.test.web.servlet.assertj.MvcTestResult;

@WebMvcTest(controllers = {AuthController.class, ReportController.class, ReportVoteController.class,
        WalkController.class}, properties = {
        "trailtrack.rate-limit.enabled=true",
        "trailtrack.rate-limit.actions.register.max=1",
        "trailtrack.rate-limit.actions.login.max=1",
        "trailtrack.rate-limit.actions.report.max=1",
        "trailtrack.rate-limit.actions.vote.max=1",
        "trailtrack.rate-limit.actions.create-walk.max=1",
        "trailtrack.rate-limit.actions.rsvp.max=2"})
@WithApiSecurity
@DirtiesContext(classMode = DirtiesContext.ClassMode.BEFORE_EACH_TEST_METHOD)
@DisplayName("Rate limits on the API")
class RateLimitConfigTest {

    @Autowired
    private MockMvcTester mvc;

    @MockitoBean
    private AuthService authService;

    @MockitoBean
    private ReportService reportService;

    @MockitoBean
    private ReportVoteService voteService;

    @MockitoBean
    private WalkService walkService;

    @MockitoBean
    private WalkBrowseService browseService;

    @MockitoBean
    private WalkRsvpService rsvpService;

    private MvcTestResult asUser(String user, HttpMethod method, String path) {
        return mvc.method(method).uri(path).contentType(MediaType.APPLICATION_JSON).content("{}")
                .with(jwt().jwt(token -> token.subject(user))).exchange();
    }

    private MvcTestResult asGuest(String address, String path) {
        return mvc.post().uri(path).contentType(MediaType.APPLICATION_JSON).content("{}").with(request -> {
            request.setRemoteAddr(address);
            return request;
        }).exchange();
    }

    @Test
    @DisplayName("a user over the limit gets 429 with a message and Retry-After; others are not affected")
    void usersAreLimitedByAccount() {
        for (String path : new String[] {"/api/trails/9/reports", "/api/walks"}) {
            // Refused for its empty body, which counts too.
            assertThat(asUser("5", HttpMethod.POST, path)).hasStatus(400);

            var refused = asUser("5", HttpMethod.POST, path);
            assertThat(refused).hasStatus(429);
            assertThat(refused).containsHeader(HttpHeaders.RETRY_AFTER);
            assertThat(refused).bodyJson().extractingPath("$.detail").asString().contains("try again in 60 minutes");

            assertThat(asUser("6", HttpMethod.POST, path)).hasStatus(400);
        }
    }

    @Test
    @DisplayName("signing up and logging in are limited by network address")
    void guestsAreLimitedByAddress() {
        for (String path : new String[] {"/api/auth/register", "/api/auth/login"}) {
            assertThat(asGuest("203.0.113.7", path)).hasStatus(400);
            assertThat(asGuest("203.0.113.7", path)).hasStatus(429);
            assertThat(asGuest("203.0.113.8", path)).hasStatus(400);
        }
    }

    @Test
    @DisplayName("a login token does not bring another allowance to sign up or log in")
    void tokensDoNotLiftTheAddressLimit() {
        for (String path : new String[] {"/api/auth/register", "/api/auth/login"}) {
            assertThat(asUser("5", HttpMethod.POST, path)).hasStatus(400);
            assertThat(asUser("5", HttpMethod.POST, path)).hasStatus(429);
            assertThat(asUser("6", HttpMethod.POST, path)).hasStatus(429);
        }
    }

    @Test
    @DisplayName("answers about reports have a limit of their own, whichever report they are about")
    void votesAreLimited() {
        assertThat(asUser("5", HttpMethod.POST, "/api/trails/9/reports")).hasStatus(400);
        assertThat(asUser("5", HttpMethod.PUT, "/api/reports/1/vote")).hasStatus(400);
        assertThat(asUser("5", HttpMethod.PUT, "/api/reports/2/vote")).hasStatus(429);
        assertThat(asUser("6", HttpMethod.PUT, "/api/reports/2/vote")).hasStatus(400);
    }

    @Test
    @DisplayName("answering and leaving walks share one limit, while reading walks has none")
    void answersShareALimit() {
        assertThat(asUser("5", HttpMethod.DELETE, "/api/walks/70/rsvp")).hasStatusOk();
        assertThat(asUser("5", HttpMethod.PUT, "/api/walks/70/rsvp")).hasStatus(400);
        assertThat(asUser("5", HttpMethod.DELETE, "/api/walks/70/rsvp")).hasStatus(429);

        for (int i = 0; i < 5; i++) {
            assertThat(asUser("5", HttpMethod.GET, "/api/walks/mine")).hasStatusOk();
        }
    }
}
