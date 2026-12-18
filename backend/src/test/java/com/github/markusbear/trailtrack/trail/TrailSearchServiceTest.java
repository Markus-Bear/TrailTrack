package com.github.markusbear.trailtrack.trail;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyBoolean;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import com.github.markusbear.trailtrack.report.ConditionType;
import com.github.markusbear.trailtrack.report.ReportResponse;
import com.github.markusbear.trailtrack.report.ReportStatus;
import com.github.markusbear.trailtrack.report.Severity;
import java.time.Instant;
import java.util.List;
import java.util.Map;
import java.util.Set;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.web.server.ResponseStatusException;

@DisplayName("TrailSearchService")
class TrailSearchServiceTest {

    private record Row(Long getId, String getName, String getDifficulty, Double getLengthKm, String getWaymarking,
                       Double getDistanceMetres) implements TrailSearchRow {
    }

    private static final TrailConditions NONE = new TrailConditions(List.of(), List.of());

    private TrailRepository trails;
    private TrailConditionService conditions;
    private TrailSearchService service;

    @BeforeEach
    void setUp() {
        trails = mock(TrailRepository.class);
        conditions = mock(TrailConditionService.class);
        service = new TrailSearchService(trails, conditions);
    }

    @Test
    @DisplayName("search text matches anywhere in a name, with LIKE wildcards treated literally")
    void likePatternEscapesWildcards() {
        assertThat(TrailSearchService.likePattern(" glen ")).isEqualTo("%glen%");
        assertThat(TrailSearchService.likePattern("100%_x")).isEqualTo("%100\\%\\_x%");
        assertThat(TrailSearchService.likePattern(null)).isEqualTo("%");
        assertThat(TrailSearchService.likePattern("  ")).isEqualTo("%");
    }

    @Test
    @DisplayName("a name-only search lists trails A to Z with no distance")
    void nameOnlySearch() {
        when(trails.searchByName(eq("%glen%"), eq(true), any())).thenReturn(List.of(
                new Row(9L, "Glenbarrow - Waterfall Loop", "Moderate", 3.0, "Blue arrow on white background", null)));
        when(conditions.conditionsOf(List.of(9L))).thenReturn(Map.of(9L, NONE));

        List<TrailSearchResult> results = service.search("glen", null, null, null, null);

        assertThat(results).singleElement().satisfies(r -> {
            assertThat(r.name()).isEqualTo("Glenbarrow - Waterfall Loop");
            assertThat(r.waymarkColour()).isEqualTo("blue");
            assertThat(r.distanceKm()).isNull();
            assertThat(r.worstCondition()).isNull();
        });
        verify(trails, never()).searchNear(any(Double.class), any(Double.class), any(Double.class), anyString(),
                anyBoolean(), any());
    }

    @Test
    @DisplayName("a search near a position uses the radius in metres and returns distances in kilometres")
    void nearSearch() {
        when(trails.searchNear(eq(-7.44), eq(53.15), eq(5000.0), eq("%"), eq(true), any())).thenReturn(List.of(
                new Row(9L, "Glenbarrow - Waterfall Loop", "Moderate", 3.0, null, 1234.0)));
        when(conditions.conditionsOf(List.of(9L))).thenReturn(Map.of(9L, NONE));

        List<TrailSearchResult> results = service.search(null, 53.15, -7.44, 5.0, null);

        assertThat(results.getFirst().distanceKm()).isEqualTo(1.234);
    }

    @Test
    @DisplayName("each result carries its trail's worst condition and how many more there are")
    void attachesWorstCondition() {
        ReportResponse mud = new ReportResponse(3L, 9L, ConditionType.MUD, Severity.HIGH, null, ReportStatus.OPEN,
                Instant.now(), "Glenbarrow - Waterfall Loop", null);
        ReportResponse closure = new ReportResponse(2L, 9L, ConditionType.CLOSURE, Severity.HIGH, null,
                ReportStatus.OPEN, Instant.now().minusSeconds(60), "Glenbarrow - Waterfall Loop", null);
        when(trails.searchByName(eq("%"), eq(true), any())).thenReturn(List.of(
                new Row(9L, "Glenbarrow - Waterfall Loop", "Moderate", 3.0, null, null),
                new Row(10L, "Glenbarrow - Eco Walk", "Easy", 2.0, null, null)));
        when(conditions.conditionsOf(List.of(9L, 10L))).thenReturn(Map.of(
                9L, new TrailConditions(List.of(closure, mud), List.of(mud, closure)), 10L, NONE));

        List<TrailSearchResult> results = service.search(null, null, null, null, null);

        assertThat(results.get(0).worstCondition()).isEqualTo(closure);
        assertThat(results.get(0).moreConditions()).isEqualTo(1);
        assertThat(results.get(1).worstCondition()).isNull();
        assertThat(results.get(1).moreConditions()).isZero();
    }

    @Test
    @DisplayName("lat without lon, a position out of range or not a number, or a bad radius is rejected with 400")
    void rejectsBadParameters() {
        assertThatThrownBy(() -> service.search(null, 53.0, null, null, null))
                .isInstanceOfSatisfying(ResponseStatusException.class,
                        e -> assertThat(e.getStatusCode().value()).isEqualTo(400));
        assertThatThrownBy(() -> service.search(null, 95.0, -7.0, null, null))
                .isInstanceOf(ResponseStatusException.class);
        assertThatThrownBy(() -> service.search(null, 53.0, -7.0, 0.0, null))
                .isInstanceOf(ResponseStatusException.class);
        assertThatThrownBy(() -> service.search(null, 53.0, -7.0, 500.0, null))
                .isInstanceOf(ResponseStatusException.class);
        assertThatThrownBy(() -> service.search(null, Double.NaN, -7.0, null, null))
                .isInstanceOf(ResponseStatusException.class);
        assertThatThrownBy(() -> service.search(null, 53.0, Double.NaN, null, null))
                .isInstanceOf(ResponseStatusException.class);
        assertThatThrownBy(() -> service.search(null, 53.0, -7.0, Double.NaN, null))
                .isInstanceOf(ResponseStatusException.class);
    }

    @Test
    @DisplayName("difficulties are matched in any case and an unknown one is rejected with 400")
    void difficulties() {
        when(trails.searchByName("%", false, Set.of("easy", "challenging"))).thenReturn(List.of(
                new Row(10L, "Glenbarrow - Eco Walk", "Easy", 2.0, null, null)));
        when(conditions.conditionsOf(List.of(10L))).thenReturn(Map.of(10L, NONE));

        assertThat(service.search(null, null, null, null, List.of("Easy", " CHALLENGING", "easy"))).hasSize(1);
        assertThatThrownBy(() -> service.search(null, null, null, null, List.of("Easy", "Extreme")))
                .isInstanceOfSatisfying(ResponseStatusException.class,
                        e -> assertThat(e.getStatusCode().value()).isEqualTo(400));
    }
}
