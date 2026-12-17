package com.github.markusbear.trailtrack.trail;

import com.github.markusbear.trailtrack.report.ReportResponse;
import java.util.List;

/**
 * A trail's conditions, from its own reports and the located reports of other
 * routes on the same path.
 *
 * @param current the conditions now, closures first, then the highest severity, then the newest
 * @param recent every report that has not expired, newest first
 */
public record TrailConditions(List<ReportResponse> current, List<ReportResponse> recent) {
}
