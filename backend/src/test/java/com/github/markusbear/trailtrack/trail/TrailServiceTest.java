package com.github.markusbear.trailtrack.trail;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.when;

import com.github.markusbear.trailtrack.report.ConditionType;
import com.github.markusbear.trailtrack.report.ReportResponse;
import com.github.markusbear.trailtrack.report.ReportStatus;
import com.github.markusbear.trailtrack.report.Severity;
import java.time.Instant;
import java.util.Collection;
import java.util.List;
import java.util.Map;
import java.util.stream.Collectors;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;

@DisplayName("TrailService")
class TrailServiceTest {

    private record Summary(Long getId, String getName, String getDifficulty, Double getLengthKm,
                           String getWaymarking, Double getTrailheadLon, Double getTrailheadLat,
                           Integer getSiteId, String getGeometry) implements TrailSummary {
    }

    private static Summary summary(long id, String name, String waymarking, Integer siteId) {
        return new Summary(id, name, "Moderate", 2.0, waymarking, -7.1271, 53.0035, siteId,
                "{\"type\":\"MultiLineString\"}");
    }

    private static final TrailConditions NONE = new TrailConditions(List.of(), List.of());

    private static TrailFeatureCollection serve(Summary... summaries) {
        return serve(Map.of(), summaries);
    }

    // Trails missing from conditions have none.
    private static TrailFeatureCollection serve(Map<Long, TrailConditions> byTrail, Summary... summaries) {
        TrailRepository repository = mock(TrailRepository.class);
        when(repository.findAllSummaries(TrailService.DISPLAY_TOLERANCE_DEGREES, TrailService.SITE_RADIUS_METRES))
                .thenReturn(List.of(summaries));
        TrailConditionService conditions = mock(TrailConditionService.class);
        when(conditions.conditionsOf(any())).thenAnswer(call -> call.<Collection<Long>>getArgument(0).stream()
                .collect(Collectors.toMap(id -> id, id -> byTrail.getOrDefault(id, NONE))));
        return new TrailService(repository, conditions).getTrailSummaries();
    }

    private static ReportResponse report(long id, ConditionType type, Severity severity) {
        return new ReportResponse(id, 1L, type, severity, null, ReportStatus.OPEN, Instant.now(), "Walk A", null);
    }

    @Test
    @DisplayName("maps each trail summary to a GeoJSON feature")
    void mapsEachSummaryToAFeature() {
        TrailFeatureCollection result = serve(
                summary(1, "Glenbarrow - Eco Walk", "White arrow on red background", 0));

        assertThat(result.type()).isEqualTo("FeatureCollection");
        assertThat(result.features()).singleElement().satisfies(f -> {
            assertThat(f.type()).isEqualTo("Feature");
            assertThat(f.id()).isEqualTo(1L);
            assertThat(f.properties().name()).isEqualTo("Glenbarrow - Eco Walk");
            assertThat(f.properties().difficulty()).isEqualTo("Moderate");
            assertThat(f.properties().waymarkColour()).isEqualTo("red");
            assertThat(f.properties().trailhead()).containsExactly(-7.1271, 53.0035);
            assertThat(f.geometry()).isEqualTo("{\"type\":\"MultiLineString\"}");
        });
    }

    @Test
    @DisplayName("each trail carries its worst current condition, how many more it has and whether it is closed")
    void eachTrailCarriesItsWorstCondition() {
        ReportResponse closure = report(5, ConditionType.CLOSURE, Severity.LOW);
        ReportResponse mud = report(6, ConditionType.MUD, Severity.HIGH);

        TrailFeatureCollection result = serve(Map.of(1L, new TrailConditions(List.of(closure, mud), List.of(), 2, 0)),
                summary(1, "Walk A", null, 3),
                summary(2, "Walk B", null, 3));

        assertThat(result.features().get(0).properties().worstCondition()).isEqualTo(closure);
        assertThat(result.features().get(0).properties().moreConditions()).isEqualTo(1);
        assertThat(result.features().get(0).properties().closed()).isTrue();
        assertThat(result.features().get(0).properties().closureReporters()).isEqualTo(2);
        assertThat(result.features().get(1).properties().worstCondition()).isNull();
        assertThat(result.features().get(1).properties().moreConditions()).isZero();
        assertThat(result.features().get(1).properties().closed()).isFalse();
    }

    @Test
    @DisplayName("trails sharing a trailhead get the same site, named after their common prefix")
    void trailsSharingATrailheadGetTheSameSiteNamedAfterTheirCommonPrefix() {
        TrailFeatureCollection result = serve(
                summary(1, "Oughaval Woods - Beech Way Walk", null, 3),
                summary(2, "Oughaval Woods - Mass Rock Walk", null, 3),
                summary(3, "Slieve Bloom Way", null, 4));

        var props = result.features().stream().map(TrailFeatureCollection.Feature::properties).toList();
        assertThat(props.get(0).siteId()).isEqualTo(props.get(1).siteId()).isNotEqualTo(props.get(2).siteId());
        assertThat(props.get(0).siteName()).isEqualTo("Oughaval Woods");
        assertThat(props.get(2).siteName()).isEqualTo("Slieve Bloom Way");
    }

    @Test
    @DisplayName("a trail without a trailhead is a site of its own")
    void aTrailWithoutATrailheadIsItsOwnSite() {
        TrailFeatureCollection result = serve(
                summary(1, "Walk A", null, null),
                summary(2, "Walk B", null, null));

        assertThat(result.features().get(0).properties().siteId())
                .isNotEqualTo(result.features().get(1).properties().siteId());
    }

    @Test
    @DisplayName("site name is the words all trail names start with, or the first name if none")
    void siteNameUsesTheWordsAllNamesStartWith() {
        assertThat(TrailService.siteName(List.of("Durrow Leafy Loop Short", "Durrow Leafy Loop Long")))
                .isEqualTo("Durrow Leafy Loop");
        assertThat(TrailService.siteName(List.of(
                "Granstown Wood and Lake Nature Reserve Lake Trail",
                "Granstown Wood and Lake Nature Reserve Woodland Trail")))
                .isEqualTo("Granstown Wood and Lake Nature Reserve");
        assertThat(TrailService.siteName(List.of("Alpha Walk", "Beta Walk"))).isEqualTo("Alpha Walk");
    }
}
