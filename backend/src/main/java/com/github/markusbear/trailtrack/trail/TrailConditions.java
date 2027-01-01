package com.github.markusbear.trailtrack.trail;

import com.github.markusbear.trailtrack.report.ReportResponse;
import java.util.List;

/**
 * A trail's conditions, from its own reports and the located reports of other
 * routes on the same path.
 *
 * @param current the conditions now: closures first, the best confirmed first,
 *        then the highest severity, then the newest
 * @param recent every report that has not expired, newest first
 * @param closureReporters the most different users who have reported a
 *        closure at one spot on the trail or said it is still there, counting
 *        only accounts that were a day old at the time
 * @param openReporters how many different users have said the trail is open
 *        again since it was confirmed closed: 0 or 1, as two open it
 */
public record TrailConditions(List<ReportResponse> current, List<ReportResponse> recent, int closureReporters,
                              int openReporters) {

    /** One user could be wrong or making it up, so confirming a problem and ending a confirmed one needs two. */
    static final int REPORTERS_TO_CLOSE = 2;

    /**
     * @param current the conditions now
     * @param recent every report that has not expired
     */
    public TrailConditions(List<ReportResponse> current, List<ReportResponse> recent) {
        this(current, recent, 0, 0);
    }

    /**
     * @return whether enough different users have reported a closure at one
     *         spot for the trail to be shown as closed
     */
    public boolean closed() {
        return closureReporters >= REPORTERS_TO_CLOSE;
    }
}
