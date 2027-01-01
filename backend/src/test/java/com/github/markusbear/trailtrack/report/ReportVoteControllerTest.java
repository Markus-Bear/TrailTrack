package com.github.markusbear.trailtrack.report;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.Mockito.verifyNoInteractions;
import static org.mockito.Mockito.when;
import static org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.jwt;

import com.github.markusbear.trailtrack.security.WithApiSecurity;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.webmvc.test.autoconfigure.WebMvcTest;
import org.springframework.http.MediaType;
import org.springframework.test.context.bean.override.mockito.MockitoBean;
import org.springframework.test.web.servlet.assertj.MockMvcTester;

@WebMvcTest(ReportVoteController.class)
@WithApiSecurity
@DisplayName("ReportVoteController")
class ReportVoteControllerTest {

    @Autowired
    private MockMvcTester mvc;

    @MockitoBean
    private ReportVoteService voteService;

    private MockMvcTester.MockMvcRequestBuilder put(String json) {
        return mvc.put().uri("/api/reports/7/vote").contentType(MediaType.APPLICATION_JSON).content(json);
    }

    @Test
    @DisplayName("PUT /api/reports/{id}/vote stores the caller's answer and says whether it counts")
    void storesTheAnswer() {
        when(voteService.vote(7, 5, true)).thenReturn(true);

        var response = put("{\"stillThere\": true}").with(jwt().jwt(token -> token.subject("5"))).exchange();

        assertThat(response).hasStatusOk();
        assertThat(response).bodyJson().extractingPath("$.counted").isEqualTo(true);
    }

    @Test
    @DisplayName("a missing answer returns 400 and a missing login 401")
    void refusesIncompleteRequests() {
        assertThat(put("{}").with(jwt().jwt(token -> token.subject("5"))).exchange()).hasStatus(400);
        assertThat(put("{\"stillThere\": true}").exchange()).hasStatus(401);
        verifyNoInteractions(voteService);
    }
}
