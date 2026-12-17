package com.github.markusbear.trailtrack.trail;

import com.github.markusbear.trailtrack.report.ConditionReport;
import com.github.markusbear.trailtrack.report.ConditionReportRepository;
import com.github.markusbear.trailtrack.report.ConditionType;
import com.github.markusbear.trailtrack.report.ReportResponse;
import com.github.markusbear.trailtrack.report.ReportStatus;
import com.github.markusbear.trailtrack.report.SharedReportRow;
import java.time.Instant;
import java.util.ArrayList;
import java.util.Collection;
import java.util.Comparator;
import java.util.HashMap;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.function.Function;
import java.util.stream.Collectors;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/**
 * Works out the conditions of trails from the reports that apply to them.
 */
@Service
public class TrailConditionService {

    private final ConditionReportRepository reportRepository;

    public TrailConditionService(ConditionReportRepository reportRepository) {
        this.reportRepository = reportRepository;
    }

    /**
     * @param trailIds the trails
     * @return the conditions of each trail, by its id
     */
    @Transactional(readOnly = true)
    public Map<Long, TrailConditions> conditionsOf(Collection<Long> trailIds) {
        if (trailIds.isEmpty()) {
            return Map.of();
        }
        Instant now = Instant.now();
        Instant since = now.minus(ConditionType.LONGEST_LIFETIME);
        Map<Long, List<ReportResponse>> reports = new HashMap<>();
        trailIds.forEach(id -> reports.put(id, new ArrayList<>()));

        for (ConditionReport own : reportRepository.findRecentForTrails(trailIds, since, ReportStatus.REMOVED)) {
            reports.get(own.getTrail().getId()).add(ReportResponse.from(own));
        }
        List<SharedReportRow> shared = reportRepository.findLocatedOnSharedPaths(trailIds, since,
                ReportStatus.REMOVED.name());
        Map<Long, ReportResponse> sharedById = reportRepository
                .findAllById(shared.stream().map(SharedReportRow::getReportId).distinct().toList()).stream()
                .map(ReportResponse::from)
                .collect(Collectors.toMap(ReportResponse::id, Function.identity()));
        shared.forEach(row -> reports.get(row.getTrailId()).add(sharedById.get(row.getReportId())));

        return reports.entrySet().stream()
                .collect(Collectors.toMap(Map.Entry::getKey, entry -> conditions(entry.getValue(), now)));
    }

    private static TrailConditions conditions(List<ReportResponse> reports, Instant now) {
        List<ReportResponse> newestFirst = reports.stream()
                .sorted(Comparator.comparing(ReportResponse::reportedAt).reversed())
                .toList();
        return new TrailConditions(currentConditions(newestFirst, now), newestFirst.stream()
                .filter(report -> report.conditionType().isCurrent(report.reportedAt(), now))
                .toList());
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
