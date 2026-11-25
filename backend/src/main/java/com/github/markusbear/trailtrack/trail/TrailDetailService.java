package com.github.markusbear.trailtrack.trail;

import com.github.markusbear.trailtrack.report.ConditionReportRepository;
import com.github.markusbear.trailtrack.report.ConditionType;
import com.github.markusbear.trailtrack.report.ReportResponse;
import com.github.markusbear.trailtrack.report.ReportStatus;
import java.time.Instant;
import java.util.Comparator;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.stream.Stream;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/**
 * A single trail with its recent condition reports and the routes it shares
 * path with.
 */
@Service
public class TrailDetailService {

    /** The most recent reports returned with a trail. */
    static final int MAX_RECENT_REPORTS = 20;

    private final TrailRepository trailRepository;
    private final ConditionReportRepository reportRepository;
    private final TrailNetworkService networkService;

    public TrailDetailService(TrailRepository trailRepository, ConditionReportRepository reportRepository,
                              TrailNetworkService networkService) {
        this.trailRepository = trailRepository;
        this.reportRepository = reportRepository;
        this.networkService = networkService;
    }

    /**
     * @param trailId the trail's id
     * @return the trail's details, current conditions, the reports that have
     *         not expired and the routes it shares path with
     * @throws TrailNotFoundException if there is no such trail
     */
    @Transactional(readOnly = true)
    public TrailDetailResponse getTrailDetail(long trailId) {
        Trail trail = trailRepository.findById(trailId).orElseThrow(() -> new TrailNotFoundException(trailId));
        Instant now = Instant.now();
        Instant since = now.minus(ConditionType.LONGEST_LIFETIME);
        // The trail's own reports, plus located reports from routes sharing the same path there.
        List<ReportResponse> newestFirst = Stream.concat(
                        reportRepository.findRecentForTrail(trailId, since, ReportStatus.REMOVED).stream(),
                        reportRepository.findLocatedOnSharedPath(trailId, since, ReportStatus.REMOVED.name())
                                .stream())
                .map(ReportResponse::from)
                .sorted(Comparator.comparing(ReportResponse::reportedAt).reversed())
                .toList();
        List<ReportResponse> recent = newestFirst.stream()
                .filter(report -> report.conditionType().isCurrent(report.reportedAt(), now))
                .limit(MAX_RECENT_REPORTS)
                .toList();

        return new TrailDetailResponse(trail.getId(), trail.getName(), trail.getDifficulty(), trail.getGrade(),
                trail.getTrailType(), trail.getLengthKm(), trail.getTimeToComplete(), trail.getDescription(),
                trail.getWebsite(),
                WaymarkColour.fromDescription(trail.getWaymarking()).name().toLowerCase(Locale.ROOT),
                currentConditions(newestFirst, now), recent, networkService.sharedPaths(trailId));
    }

    /**
     * The newest report of each condition type that has not expired. A CLEAR
     * report means the trail was fine at that time, so reports older than
     * the newest CLEAR are left out, even once that CLEAR has expired.
     *
     * @param newestFirst one trail's reports, newest first
     * @param now the time to check expiry against
     * @return at most one report per condition type, newest first
     */
    static List<ReportResponse> currentConditions(List<ReportResponse> newestFirst, Instant now) {
        Map<ConditionType, ReportResponse> latest = new LinkedHashMap<>();
        for (ReportResponse report : newestFirst) {
            if (report.conditionType().isCurrent(report.reportedAt(), now)) {
                latest.putIfAbsent(report.conditionType(), report);
            }
            if (report.conditionType() == ConditionType.CLEAR) {
                break;
            }
        }
        return List.copyOf(latest.values());
    }
}
