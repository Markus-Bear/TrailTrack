package com.github.markusbear.trailtrack.ratelimit;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.when;

import com.github.markusbear.trailtrack.ratelimit.RateLimitProperties.Limit;
import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.util.Map;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.http.HttpHeaders;

@DisplayName("RateLimiter")
class RateLimiterTest {

    private static final Instant START = Instant.parse("2027-01-02T10:00:00Z");

    private final Clock clock = mock(Clock.class);
    private final RateLimiter limiter = new RateLimiter(Map.of(
            LimitedAction.REPORT, new Limit(2, Duration.ofHours(1)),
            LimitedAction.LOGIN, new Limit(1, Duration.ofMinutes(15))), clock);

    @BeforeEach
    void setUp() {
        at(Duration.ZERO);
    }

    private void at(Duration afterStart) {
        when(clock.instant()).thenReturn(START.plus(afterStart));
    }

    @Test
    @DisplayName("the limit is allowed; the next request is refused, saying how long to wait")
    void refusesOverTheLimit() {
        limiter.count(LimitedAction.REPORT, "tom");
        at(Duration.ofMinutes(20));
        limiter.count(LimitedAction.REPORT, "tom");

        assertThatThrownBy(() -> limiter.count(LimitedAction.REPORT, "tom"))
                .isInstanceOfSatisfying(TooManyRequestsException.class, e -> {
                    assertThat(e.getStatusCode().value()).isEqualTo(429);
                    assertThat(e.getBody().getDetail())
                            .isEqualTo("You have done this too many times. Please try again in 40 minutes");
                    assertThat(e.getHeaders().getFirst(HttpHeaders.RETRY_AFTER)).isEqualTo("2400");
                });
    }

    @Test
    @DisplayName("requests are allowed again once the time is over, however many were refused")
    void startsAgain() {
        limiter.count(LimitedAction.LOGIN, "tom");
        for (int minute = 1; minute < 15; minute++) {
            at(Duration.ofMinutes(minute));
            assertThatThrownBy(() -> limiter.count(LimitedAction.LOGIN, "tom"))
                    .isInstanceOf(TooManyRequestsException.class);
        }

        at(Duration.ofMinutes(15));
        limiter.count(LimitedAction.LOGIN, "tom");
    }

    @Test
    @DisplayName("each client and each action has its own count")
    void countsSeparately() {
        limiter.count(LimitedAction.LOGIN, "tom");
        limiter.count(LimitedAction.LOGIN, "ann");
        limiter.count(LimitedAction.REPORT, "tom");
    }

    @Test
    @DisplayName("a wait of seconds is given as a minute")
    void shortWaitIsAMinute() {
        assertThat(new TooManyRequestsException(Duration.ofSeconds(5)).getBody().getDetail())
                .endsWith("try again in a minute");
        assertThat(new TooManyRequestsException(Duration.ofSeconds(61)).getBody().getDetail())
                .endsWith("try again in 2 minutes");
    }
}
