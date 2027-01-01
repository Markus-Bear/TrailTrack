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
 * @param reporters how many different users have reported this problem at this
 *        spot or said it is still there, counting only accounts that were a
 *        day old at the time; 0 until it is listed with a trail's conditions
 * @param lastConfirmedAt when a user last said it is still there, or null
 * @param saidGone how many different users have said it is gone since: 0 or 1,
 *        as two end a problem that two have reported
 */
public record ReportResponse(Long id, Long trailId, ConditionType conditionType, Severity severity,
                             String note, ReportStatus status, Instant reportedAt, String trailName,
                             ReportLocation location, int reporters, Instant lastConfirmedAt, int saidGone) {

    /** A report nobody else has said anything about. */
    public ReportResponse(Long id, Long trailId, ConditionType conditionType, Severity severity, String note,
                          ReportStatus status, Instant reportedAt, String trailName, ReportLocation location) {
        this(id, trailId, conditionType, severity, note, status, reportedAt, trailName, location, 0, null, 0);
    }

    /**
     * @param reporters how many different users have reported it
     * @param lastConfirmedAt when a user last said it is still there, or null
     * @param saidGone how many different users have said it is gone
     * @return this report with what others have said about it
     */
    public ReportResponse with(int reporters, Instant lastConfirmedAt, int saidGone) {
        return new ReportResponse(id, trailId, conditionType, severity, note, status, reportedAt, trailName,
                location, reporters, lastConfirmedAt, saidGone);
    }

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
