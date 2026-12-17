package com.github.markusbear.trailtrack.trail;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.mockito.ArgumentMatchers.anyLong;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.when;

import com.github.markusbear.trailtrack.report.ConditionType;
import com.github.markusbear.trailtrack.report.ReportResponse;
import com.github.markusbear.trailtrack.report.ReportStatus;
import com.github.markusbear.trailtrack.report.Severity;
import java.time.Instant;
import java.util.Collections;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;

@DisplayName("TrailDetailService")
class TrailDetailServiceTest {

    @Test
    @DisplayName("returns the trail's details with its waymark colour, conditions, at most 20 reports and the routes it shares path with")
    void returnsTrailDetails() {
        TrailRepository trails = mock(TrailRepository.class);
        TrailConditionService conditions = mock(TrailConditionService.class);
        TrailNetworkService network = mock(TrailNetworkService.class);
        Trail trail = new Trail();
        trail.setId(9L);
        trail.setName("Glenbarrow - Waterfall Loop");
        trail.setDifficulty("Moderate");
        trail.setWaymarking("Blue arrow on white background");
        when(trails.findById(9L)).thenReturn(Optional.of(trail));
        ReportResponse mud = new ReportResponse(3L, 9L, ConditionType.MUD, Severity.LOW, null, ReportStatus.OPEN,
                Instant.now(), "Glenbarrow - Waterfall Loop", null);
        when(conditions.conditionsOf(List.of(9L))).thenReturn(Map.of(9L,
                new TrailConditions(List.of(mud), Collections.nCopies(25, mud))));
        when(network.sharedPaths(9L)).thenReturn(List.of(new SharedPath(10L, "Glenbarrow - Eco Walk", 2.5)));

        TrailDetailResponse detail = new TrailDetailService(trails, conditions, network).getTrailDetail(9L);

        assertThat(detail.name()).isEqualTo("Glenbarrow - Waterfall Loop");
        assertThat(detail.waymarkColour()).isEqualTo("blue");
        assertThat(detail.currentConditions()).containsExactly(mud);
        assertThat(detail.recentReports()).hasSize(20);
        assertThat(detail.sharedPaths()).extracting(SharedPath::name).containsExactly("Glenbarrow - Eco Walk");
    }

    @Test
    @DisplayName("an unknown trail is rejected")
    void unknownTrailIsRejected() {
        TrailRepository trails = mock(TrailRepository.class);
        when(trails.findById(anyLong())).thenReturn(Optional.empty());

        assertThatThrownBy(() -> new TrailDetailService(trails, mock(TrailConditionService.class),
                mock(TrailNetworkService.class))
                .getTrailDetail(999L))
                .isInstanceOf(TrailNotFoundException.class);
    }
}
