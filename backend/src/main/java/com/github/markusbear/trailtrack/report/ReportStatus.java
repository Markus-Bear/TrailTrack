package com.github.markusbear.trailtrack.report;

/**
 * Where a report is in its life. New reports are OPEN and an administrator
 * can set REMOVED. The other statuses are not set yet: they are kept for
 * moderation and trail maintainers.
 */
public enum ReportStatus {
    OPEN,
    CORROBORATED,
    ACKNOWLEDGED,
    RESOLVED,
    EXPIRED,
    REMOVED
}
