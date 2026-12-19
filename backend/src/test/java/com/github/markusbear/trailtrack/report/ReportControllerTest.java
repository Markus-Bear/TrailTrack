package com.github.markusbear.trailtrack.report;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyLong;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.verifyNoInteractions;
import static org.mockito.Mockito.when;
import static org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.jwt;

import com.github.markusbear.trailtrack.security.WithApiSecurity;
import com.github.markusbear.trailtrack.trail.TrailNotFoundException;
import java.time.Instant;
import java.util.List;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.webmvc.test.autoconfigure.WebMvcTest;
import org.springframework.http.MediaType;
import org.springframework.test.context.bean.override.mockito.MockitoBean;
import org.springframework.test.web.servlet.assertj.MockMvcTester;

@WebMvcTest(ReportController.class)
@WithApiSecurity
@DisplayName("ReportController")
class ReportControllerTest {

    private static final String VALID = """
            {"conditionType": "MUD", "severity": "MODERATE", "note": "Muddy after rain",
             "clientRef": "6f1c2b1e-8a43-4f4e-9d61-2c3b1a5e7f90"}
            """;
    private static final ReportResponse REPORT = new ReportResponse(99L, 12L, ConditionType.MUD,
            Severity.MODERATE, "Muddy after rain", ReportStatus.OPEN, Instant.now(), "Glenbarrow - Waterfall Loop",
            new ReportLocation(53.123, -7.45));

    @Autowired
    private MockMvcTester mvc;

    @MockitoBean
    private ReportService reportService;

    private MockMvcTester.MockMvcRequestBuilder post(String json) {
        return mvc.post().uri("/api/trails/12/reports").contentType(MediaType.APPLICATION_JSON).content(json)
                .with(jwt().jwt(token -> token.subject("5")));
    }

    @Test
    @DisplayName("POST /api/trails/{id}/reports returns 201 with the stored report")
    void submitReturnsCreated() {
        when(reportService.submit(eq(12L), eq(5L), any()))
                .thenReturn(new ReportService.SubmitResult(REPORT, true));

        var response = post(VALID).exchange();

        assertThat(response).hasStatus(201);
        assertThat(response).bodyJson().extractingPath("$.id").isEqualTo(99);
        assertThat(response).bodyJson().extractingPath("$.status").isEqualTo("OPEN");
        assertThat(response).bodyJson().extractingPath("$.location.latitude").isEqualTo(53.123);
        assertThat(response).bodyJson().extractingPath("$.trailName").isEqualTo("Glenbarrow - Waterfall Loop");
        assertThat(response).bodyJson().doesNotHavePath("$.user");
    }

    @Test
    @DisplayName("each invalid field is rejected with 400, with a message for the field where it has one")
    void invalidFieldsAreRejected() {
        var outOfRange = post("""
                {"conditionType": "MUD", "severity": "LOW", "clientRef": "6f1c2b1e-8a43-4f4e-9d61-2c3b1a5e7f90",
                 "location": {"latitude": 95, "longitude": -7.4}}
                """).exchange();
        assertThat(outOfRange).hasStatus(400);
        assertThat(outOfRange).bodyJson().extractingPath("$.errors['location.latitude']")
                .isEqualTo("Latitude must be between -90 and 90");

        var noLongitude = post("""
                {"conditionType": "MUD", "severity": "LOW", "clientRef": "6f1c2b1e-8a43-4f4e-9d61-2c3b1a5e7f90",
                 "location": {"latitude": 53.1}}
                """).exchange();
        assertThat(noLongitude).hasStatus(400);
        assertThat(noLongitude).bodyJson().extractingPath("$.errors['location.longitude']")
                .isEqualTo("Longitude is required");

        var noType = post("""
                {"severity": "LOW", "clientRef": "6f1c2b1e-8a43-4f4e-9d61-2c3b1a5e7f90"}
                """).exchange();
        assertThat(noType).hasStatus(400);
        assertThat(noType).bodyJson().extractingPath("$.errors.conditionType").isEqualTo("Condition type is required");

        assertThat(post("""
                {"conditionType": "FLOODING", "clientRef": "6f1c2b1e-8a43-4f4e-9d61-2c3b1a5e7f90"}
                """).exchange()).as("a problem without a severity").hasStatus(400);
        assertThat(post("""
                {"conditionType": "SNOW", "severity": "LOW", "clientRef": "6f1c2b1e-8a43-4f4e-9d61-2c3b1a5e7f90"}
                """).exchange()).as("an unknown condition type").hasStatus(400);
        verifyNoInteractions(reportService);
    }

    @Test
    @DisplayName("a retried report returns 200 with the report already stored")
    void retryReturnsOk() {
        when(reportService.submit(anyLong(), anyLong(), any()))
                .thenReturn(new ReportService.SubmitResult(REPORT, false));

        assertThat(post(VALID).exchange()).hasStatusOk();
    }

    @Test
    @DisplayName("reporting without a login token returns 401")
    void submitRequiresToken() {
        var response = mvc.post().uri("/api/trails/12/reports")
                .contentType(MediaType.APPLICATION_JSON).content(VALID).exchange();

        assertThat(response).hasStatus(401);
    }

    @Test
    @DisplayName("CLEAR and CLOSURE reports need no severity")
    void clearAndClosureNeedNoSeverity() {
        when(reportService.submit(anyLong(), anyLong(), any()))
                .thenReturn(new ReportService.SubmitResult(REPORT, true));

        for (String type : List.of("CLEAR", "CLOSURE")) {
            var response = post("""
                    {"conditionType": "%s", "clientRef": "6f1c2b1e-8a43-4f4e-9d61-2c3b1a5e7f90"}
                    """.formatted(type)).exchange();

            assertThat(response).as(type).hasStatus(201);
        }
    }

    @Test
    @DisplayName("a report for an unknown trail returns 404")
    void unknownTrailReturnsNotFound() {
        when(reportService.submit(anyLong(), anyLong(), any())).thenThrow(new TrailNotFoundException(12L));

        assertThat(post(VALID).exchange()).hasStatus(404);
    }
}
