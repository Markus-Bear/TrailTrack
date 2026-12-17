package com.github.markusbear.trailtrack.report;

/**
 * A report that also applies to another route, as its location is on path the
 * two routes share.
 */
public interface SharedReportRow {

    /** @return the other route the report applies to */
    Long getTrailId();

    Long getReportId();
}
