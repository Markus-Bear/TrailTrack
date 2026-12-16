package com.github.markusbear.trailtrack.report;

import org.springframework.http.HttpStatus;
import org.springframework.http.ProblemDetail;
import org.springframework.web.ErrorResponseException;

/**
 * Thrown when a request names a condition report that does not exist.
 * Returned to the client as 404 Not Found.
 */
public class ReportNotFoundException extends ErrorResponseException {

    public ReportNotFoundException(long reportId) {
        super(HttpStatus.NOT_FOUND,
                ProblemDetail.forStatusAndDetail(HttpStatus.NOT_FOUND, "No report with id " + reportId),
                null);
    }
}
