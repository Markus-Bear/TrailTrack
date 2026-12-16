package com.github.markusbear.trailtrack.web;

import java.util.Map;
import org.springframework.http.HttpStatus;
import org.springframework.http.ProblemDetail;
import org.springframework.web.ErrorResponseException;

/**
 * Thrown when one field of a request cannot be accepted. Returned to the
 * client as 400 Bad Request in the same form as other validation failures,
 * with an "errors" map of field name to message.
 */
public class InvalidFieldException extends ErrorResponseException {

    /**
     * @param field the name of the field
     * @param message what is wrong with it, shown to the user
     */
    public InvalidFieldException(String field, String message) {
        super(HttpStatus.BAD_REQUEST, problem(field, message), null);
    }

    private static ProblemDetail problem(String field, String message) {
        ProblemDetail problem = ProblemDetail.forStatusAndDetail(HttpStatus.BAD_REQUEST, "Some fields are invalid");
        problem.setProperty("errors", Map.of(field, message));
        return problem;
    }
}
