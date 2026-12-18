package com.github.markusbear.trailtrack.trail;

import com.github.markusbear.trailtrack.report.ReportResponse;
import java.util.List;

/**
 * A trail's conditions, from its own reports and the located reports of other
 * routes on the same path.
 *
 * @param current the conditions now, closures first, then the highest severity, then the newest
 * @param recent every report that has not expired, newest first
 * @param closureReporters how many different users have reported a closure that
 *        still applies to the trail
 */
public record TrailConditions(List<ReportResponse> current, List<ReportResponse> recent, int closureReporters) {

    /** One user's report could be wrong or made up, so a closure needs two. */
    static final int REPORTERS_TO_CLOSE = 2;

    /**
     * @param current the conditions now
     * @param recent every report that has not expired
     */
    public TrailConditions(List<ReportResponse> current, List<ReportResponse> recent) {
        this(current, recent, 0);
    }

    /**
     * @return whether enough different users have reported the trail closed for
     *         it to be shown as closed
     */
    public boolean closed() {
        return closureReporters >= REPORTERS_TO_CLOSE;
    }
}
