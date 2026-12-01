package com.github.markusbear.trailtrack.report;

import java.time.Duration;
import java.time.Instant;
import java.util.Arrays;
import java.util.Comparator;

/**
 * What a hiker found on the trail, with how long a report of it stays
 * current.
 */
public enum ConditionType {
    CLEAR(7),
    MUD(7),
    FLOODING(3),
    FALLEN_TREE(14),
    STORM_DAMAGE(14),
    CLOSURE(30),
    FORESTRY_WORK(30),
    LIVESTOCK(3),
    OTHER(7);

    /** The longest lifetime of any type: no older report is current. */
    public static final Duration LONGEST_LIFETIME = Arrays.stream(values())
            .map(ConditionType::lifetime)
            .max(Comparator.naturalOrder())
            .orElseThrow();

    private final Duration lifetime;

    ConditionType(int lifetimeDays) {
        this.lifetime = Duration.ofDays(lifetimeDays);
    }

    /**
     * @return how long after it is received a report of this type stays
     *         current
     */
    public Duration lifetime() {
        return lifetime;
    }

    /**
     * @param reportedAt when the report was received
     * @param now the time to check against
     * @return true if the report has not yet reached the end of its lifetime
     */
    public boolean isCurrent(Instant reportedAt, Instant now) {
        return now.isBefore(reportedAt.plus(lifetime));
    }
}
