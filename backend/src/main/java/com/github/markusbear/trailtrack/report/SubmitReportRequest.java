package com.github.markusbear.trailtrack.report;

import jakarta.validation.Valid;
import jakarta.validation.constraints.AssertTrue;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;
import java.time.Instant;
import java.util.UUID;

/**
 * Body of a condition report.
 *
 * @param conditionType what the hiker found
 * @param severity how bad it is; required unless the condition is CLEAR or
 *        CLOSURE, which is always HIGH
 * @param note extra detail, up to 500 characters; required for OTHER
 * @param clientRef a UUID the app creates once per report
 * @param location optional: where on the trail the problem is; ignored for CLEAR
 * @param reportedAt optional: when the hiker made the report, if it is sent
 *        later, e.g. after having no signal; the time it arrives by default
 */
public record SubmitReportRequest(
        @NotNull(message = "Condition type is required")
        ConditionType conditionType,

        Severity severity,

        @Size(max = 500, message = "Note must be at most 500 characters")
        String note,

        @NotNull(message = "Client reference is required")
        UUID clientRef,

        @Valid
        ReportLocation location,

        Instant reportedAt) {

    /** Clear reports have no severity and closures are always HIGH; every other condition needs one. */
    @AssertTrue(message = "Severity is required unless the trail is clear or closed")
    public boolean isSeverityGivenUnlessClear() {
        return conditionType == null || conditionType == ConditionType.CLEAR
                || conditionType == ConditionType.CLOSURE || severity != null;
    }
}
