package com.github.markusbear.trailtrack.ratelimit;

import java.time.Duration;
import org.springframework.http.HttpHeaders;
import org.springframework.http.HttpStatus;
import org.springframework.http.ProblemDetail;
import org.springframework.web.ErrorResponseException;

/**
 * Thrown when a client does something too often. Returned as 429 Too Many
 * Requests, with a Retry-After header in seconds.
 */
public class TooManyRequestsException extends ErrorResponseException {

    private final Duration wait;

    /**
     * @param wait how long until the client can try again
     */
    public TooManyRequestsException(Duration wait) {
        super(HttpStatus.TOO_MANY_REQUESTS,
                ProblemDetail.forStatusAndDetail(HttpStatus.TOO_MANY_REQUESTS, message(wait)), null);
        this.wait = wait;
    }

    @Override
    public HttpHeaders getHeaders() {
        HttpHeaders headers = new HttpHeaders();
        headers.set(HttpHeaders.RETRY_AFTER, String.valueOf(Math.max(1, wait.toSeconds())));
        return headers;
    }

    private static String message(Duration wait) {
        long minutes = wait.plusSeconds(59).toMinutes();
        return "You have done this too many times. Please try again in "
                + (minutes <= 1 ? "a minute" : minutes + " minutes");
    }
}
