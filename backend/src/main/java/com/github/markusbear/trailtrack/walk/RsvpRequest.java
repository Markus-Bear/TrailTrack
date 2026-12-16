package com.github.markusbear.trailtrack.walk;

import jakarta.validation.constraints.AssertTrue;
import jakarta.validation.constraints.NotNull;

/**
 * Body of a request to answer a walk.
 *
 * @param status GOING or INTERESTED
 */
public record RsvpRequest(
        @NotNull(message = "Status is required")
        RsvpStatus status) {

    /** An RSVP is cancelled by deleting it, not by sending CANCELLED. */
    @AssertTrue(message = "Status must be GOING or INTERESTED")
    public boolean isStatusAnAnswer() {
        return status != RsvpStatus.CANCELLED;
    }
}
