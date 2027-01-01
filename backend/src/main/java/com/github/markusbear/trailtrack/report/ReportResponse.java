package com.github.markusbear.trailtrack.report;

import java.time.Instant;

/**
 * A condition report as returned by the API. Does not identify the reporter.
 *
 * @param id the report's id
 * @param trailId the trail it is about
 * @param conditionType what was found
 * @param severity how bad it is: null for CLEAR, always HIGH for CLOSURE
 * @param note optional extra detail
 * @param status OPEN for new reports
 * @param reportedAt when the hiker made it
 * @param trailName the name of the trail it is about
 * @param location where on the trail the problem is, or null
 */
public record ReportResponse(Long id, Long trailId, ConditionType conditionType, Severity severity,
                             String note, ReportStatus status, Instant reportedAt, String trailName,
                             ReportLocation location) {

    /**
     * @param report a stored report
     * @return its public details, without the reporter
     */
    public static ReportResponse from(ConditionReport report) {
        return new ReportResponse(report.getId(), report.getTrail().getId(), report.getConditionType(),
                report.getConditionType() == ConditionType.CLOSURE ? Severity.HIGH : report.getSeverity(),
                report.getNote(), report.getStatus(), report.getReportedAt(),
                report.getTrail().getName() == null ? null : report.getTrail().getName().trim(),
                report.getHazardLocation() == null ? null
                        : new ReportLocation(report.getHazardLocation().getY(), report.getHazardLocation().getX()));
    }
}
