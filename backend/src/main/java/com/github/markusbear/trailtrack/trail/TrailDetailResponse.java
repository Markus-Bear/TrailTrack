package com.github.markusbear.trailtrack.trail;

import com.github.markusbear.trailtrack.report.ReportResponse;
import java.util.List;

/**
 * Everything shown on a trail's detail page.
 *
 * @param id the trail's id
 * @param name the trail name
 * @param difficulty Easy, Moderate or Challenging
 * @param grade the register's grade, may be null
 * @param trailType e.g. "Looped Walk", may be null
 * @param lengthKm the length in kilometres, may be null
 * @param timeToComplete e.g. "1 hour", may be null
 * @param description the register's description, may be null
 * @param website a page about the trail, may be null
 * @param waymarkColour colour of the route's signs, e.g. "blue", or "unknown"
 * @param currentConditions the conditions now, closures first, then the highest
 *        severity, then the newest
 * @param recentReports the reports that have not expired, newest first
 * @param sharedPaths the other routes that use part of the same path, the
 *        longest shared length first
 * @param closed whether enough different users have reported the trail closed
 *        for it to be shown as closed
 * @param closureReporters the most different users who have reported a closure
 *        at one spot on the trail
 * @param openReporters how many different users have said the trail is open
 *        again since it was confirmed closed: 0 or 1
 */
public record TrailDetailResponse(Long id, String name, String difficulty, String grade, String trailType,
                                  Double lengthKm, String timeToComplete, String description, String website,
                                  String waymarkColour, List<ReportResponse> currentConditions,
                                  List<ReportResponse> recentReports, List<SharedPath> sharedPaths,
                                  boolean closed, int closureReporters, int openReporters) {
}
