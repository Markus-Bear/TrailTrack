package com.github.markusbear.trailtrack.ratelimit;

import com.github.markusbear.trailtrack.ratelimit.RateLimitProperties.Limit;
import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.util.Map;
import java.util.concurrent.ConcurrentHashMap;

/**
 * Counts requests in fixed periods: a client's period starts with its first
 * request and the count starts again once it is over. The counts are
 * kept in memory, so they are per server and lost when it restarts.
 */
public class RateLimiter {

    /** Finished periods are cleared out once there are this many. */
    private static final int MAX_PERIODS = 10_000;

    private final Map<LimitedAction, Limit> limits;
    private final Clock clock;
    private final Map<Client, Period> periods = new ConcurrentHashMap<>();

    public RateLimiter(Map<LimitedAction, Limit> limits, Clock clock) {
        this.limits = limits;
        this.clock = clock;
    }

    /**
     * Counts one request.
     *
     * @param action what is being done
     * @param client who is doing it, e.g. their user id or address
     * @throws TooManyRequestsException if the client has reached the limit
     */
    public void count(LimitedAction action, String client) {
        Limit limit = limits.get(action);
        Instant now = clock.instant();
        if (periods.size() >= MAX_PERIODS) {
            periods.values().removeIf(period -> !now.isBefore(period.end()));
        }
        Period period = periods.compute(new Client(action, client), (key, current) ->
                current == null || !now.isBefore(current.end())
                        ? new Period(now.plus(limit.per()), 1)
                        : new Period(current.end(), current.requests() + 1));
        if (period.requests() > limit.max()) {
            throw new TooManyRequestsException(Duration.between(now, period.end()));
        }
    }

    private record Client(LimitedAction action, String id) {
    }

    private record Period(Instant end, int requests) {
    }
}
