package com.github.markusbear.trailtrack.ratelimit;

import java.time.Duration;
import java.util.Map;
import org.springframework.boot.context.properties.ConfigurationProperties;

/**
 * The limits, from trailtrack.rate-limit.* in application.properties.
 *
 * @param enabled whether requests are limited at all
 * @param actions the limit of each action
 */
@ConfigurationProperties("trailtrack.rate-limit")
public record RateLimitProperties(boolean enabled, Map<LimitedAction, Limit> actions) {

    /**
     * @throws IllegalArgumentException if an action has no limit
     */
    public RateLimitProperties {
        for (LimitedAction action : LimitedAction.values()) {
            if (actions == null || !actions.containsKey(action)) {
                throw new IllegalArgumentException("There is no rate limit for " + action);
            }
        }
    }

    /**
     * @param max how many requests are allowed
     * @param per the time they are counted over
     */
    public record Limit(int max, Duration per) {
    }
}
