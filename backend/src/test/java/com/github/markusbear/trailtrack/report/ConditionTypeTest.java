package com.github.markusbear.trailtrack.report;

import static org.assertj.core.api.Assertions.assertThat;

import java.time.Duration;
import java.time.Instant;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;

@DisplayName("ConditionType")
class ConditionTypeTest {

    private static final Instant REPORTED = Instant.parse("2026-11-01T09:00:00Z");

    @Test
    @DisplayName("each condition type has the lifetime agreed for it, the longest being 30 days")
    void lifetimesByType() {
        assertThat(ConditionType.FLOODING.lifetime()).isEqualTo(Duration.ofDays(3));
        assertThat(ConditionType.LIVESTOCK.lifetime()).isEqualTo(Duration.ofDays(3));
        assertThat(ConditionType.MUD.lifetime()).isEqualTo(Duration.ofDays(7));
        assertThat(ConditionType.CLEAR.lifetime()).isEqualTo(Duration.ofDays(7));
        assertThat(ConditionType.OTHER.lifetime()).isEqualTo(Duration.ofDays(7));
        assertThat(ConditionType.FALLEN_TREE.lifetime()).isEqualTo(Duration.ofDays(14));
        assertThat(ConditionType.STORM_DAMAGE.lifetime()).isEqualTo(Duration.ofDays(14));
        assertThat(ConditionType.CLOSURE.lifetime()).isEqualTo(Duration.ofDays(30));
        assertThat(ConditionType.FORESTRY_WORK.lifetime()).isEqualTo(Duration.ofDays(30));
        assertThat(ConditionType.LONGEST_LIFETIME).isEqualTo(Duration.ofDays(30));
    }

    @Test
    @DisplayName("every report is current until just before its lifetime ends and expired from then on")
    void reportsExpireWhenTheirLifetimeEnds() {
        for (ConditionType type : ConditionType.values()) {
            Instant end = REPORTED.plus(type.lifetime());

            assertThat(type.isCurrent(REPORTED, end.minusSeconds(1))).as("%s just before", type).isTrue();
            assertThat(type.isCurrent(REPORTED, end)).as("%s at the end", type).isFalse();
            assertThat(type.isCurrent(REPORTED, end.plusSeconds(1))).as("%s after", type).isFalse();
        }
    }
}
