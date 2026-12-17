package com.github.markusbear.trailtrack.trail;

import com.github.markusbear.trailtrack.report.ReportResponse;
import java.util.List;

/**
 * A trail's conditions, from its own reports and the located reports of other
 * routes on the same path.
 *
 * @param current the newest report of each condition type, newest first
 * @param recent every report that has not expired, newest first
 */
public record TrailConditions(List<ReportResponse> current, List<ReportResponse> recent) {
}
