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
    @DisplayName("each condition type has the lifetime agreed for it")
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
    }

    @Test
    @DisplayName("the longest lifetime is 30 days")
    void longestLifetime() {
        assertThat(ConditionType.LONGEST_LIFETIME).isEqualTo(Duration.ofDays(30));
    }

    @Test
    @DisplayName("a flooding report is current just before 3 days and expired from 3 days on")
    void floodingExpiresAfterThreeDays() {
        Instant end = REPORTED.plus(Duration.ofDays(3));

        assertThat(ConditionType.FLOODING.isCurrent(REPORTED, end.minusSeconds(1))).isTrue();
        assertThat(ConditionType.FLOODING.isCurrent(REPORTED, end)).isFalse();
        assertThat(ConditionType.FLOODING.isCurrent(REPORTED, end.plusSeconds(1))).isFalse();
    }

    @Test
    @DisplayName("a closure report is current just before 30 days and expired from 30 days on")
    void closureExpiresAfterThirtyDays() {
        Instant end = REPORTED.plus(Duration.ofDays(30));

        assertThat(ConditionType.CLOSURE.isCurrent(REPORTED, end.minusSeconds(1))).isTrue();
        assertThat(ConditionType.CLOSURE.isCurrent(REPORTED, end)).isFalse();
    }

    @Test
    @DisplayName("after 4 days a closure is still current but flooding has expired")
    void typesExpireAtDifferentTimes() {
        Instant fourDaysLater = REPORTED.plus(Duration.ofDays(4));

        assertThat(ConditionType.CLOSURE.isCurrent(REPORTED, fourDaysLater)).isTrue();
        assertThat(ConditionType.FLOODING.isCurrent(REPORTED, fourDaysLater)).isFalse();
    }
}
