package com.github.markusbear.trailtrack.walk;

import org.springframework.http.HttpStatus;
import org.springframework.http.ProblemDetail;
import org.springframework.web.ErrorResponseException;

/**
 * Thrown when a request names a walk that does not exist. Returned to the
 * client as 404 Not Found.
 */
public class WalkNotFoundException extends ErrorResponseException {

    public WalkNotFoundException(long walkId) {
        super(HttpStatus.NOT_FOUND,
                ProblemDetail.forStatusAndDetail(HttpStatus.NOT_FOUND, "No walk with id " + walkId),
                null);
    }
}
