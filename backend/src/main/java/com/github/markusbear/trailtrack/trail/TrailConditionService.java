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
import java.util.HashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.function.Function;
import java.util.stream.Collectors;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/**
 * Works out the conditions of trails from the reports that apply to them.
 */
@Service
public class TrailConditionService {

    /** Reports of the same condition at most this far apart are about the same problem. */
    static final double SAME_SPOT_METRES = 100;

    /** Closures come first, whatever their severity. Only CLEAR has no severity. */
    private static final Comparator<ReportResponse> WORST_FIRST = Comparator
            .comparing((ReportResponse report) -> report.conditionType() == ConditionType.CLOSURE)
            .thenComparing(ReportResponse::severity, Comparator.nullsFirst(Comparator.naturalOrder()))
            .thenComparing(ReportResponse::reportedAt)
            .reversed();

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
        // Who made each report, which is never sent out.
        Map<Long, Long> reporters = new HashMap<>();

        for (ConditionReport own : reportRepository.findRecentForTrails(trailIds, since, ReportStatus.REMOVED)) {
            reports.get(own.getTrail().getId()).add(ReportResponse.from(own));
            reporters.put(own.getId(), own.getUser().getId());
        }
        List<SharedReportRow> shared = reportRepository.findLocatedOnSharedPaths(trailIds, since,
                ReportStatus.REMOVED.name());
        List<ConditionReport> sharedReports = reportRepository
                .findAllById(shared.stream().map(SharedReportRow::getReportId).distinct().toList());
        sharedReports.forEach(report -> reporters.put(report.getId(), report.getUser().getId()));
        Map<Long, ReportResponse> sharedById = sharedReports.stream()
                .map(ReportResponse::from)
                .collect(Collectors.toMap(ReportResponse::id, Function.identity()));
        shared.forEach(row -> reports.get(row.getTrailId()).add(sharedById.get(row.getReportId())));

        return reports.entrySet().stream()
                .collect(Collectors.toMap(Map.Entry::getKey, entry -> conditions(entry.getValue(), now,
                        report -> reporters.get(report.id()))));
    }

    private static TrailConditions conditions(List<ReportResponse> reports, Instant now,
                                              Function<ReportResponse, Long> reporterOf) {
        List<ReportResponse> newestFirst = reports.stream()
                .sorted(Comparator.comparing(ReportResponse::reportedAt).reversed())
                .toList();
        return new TrailConditions(currentConditions(newestFirst, now), newestFirst.stream()
                .filter(report -> report.conditionType().isCurrent(report.reportedAt(), now))
                .toList(), closureReporters(newestFirst, now, reporterOf));
    }

    /**
     * Counts the different users who reported a trail closed, in closures that
     * have not expired and are newer than the trail's newest CLEAR report. Two
     * reports from one user count once.
     *
     * @param newestFirst one trail's reports, newest first
     * @param now the time to check expiry against
     * @param reporterOf finds the id of the user who made a report
     * @return the number of different users
     */
    static int closureReporters(List<ReportResponse> newestFirst, Instant now,
                                Function<ReportResponse, Long> reporterOf) {
        Set<Long> reporters = new HashSet<>();
        for (ReportResponse report : newestFirst) {
            if (report.conditionType() == ConditionType.CLEAR) {
                break;
            }
            if (report.conditionType() == ConditionType.CLOSURE
                    && report.conditionType().isCurrent(report.reportedAt(), now)) {
                reporters.add(reporterOf.apply(report));
            }
        }
        return reporters.size();
    }

    /**
     * The problems on a trail that have not expired, or the newest report if
     * it says the trail is clear. A newer report replaces an older one of the
     * same type if both are at about the same spot or neither has a location.
     * A CLEAR report means the trail was fine at that time, so reports older
     * than the newest CLEAR are left out, even once that CLEAR has expired.
     *
     * @param newestFirst one trail's reports, newest first
     * @param now the time to check expiry against
     * @return the conditions, closures first, then the highest severity, then the newest
     */
    static List<ReportResponse> currentConditions(List<ReportResponse> newestFirst, Instant now) {
        List<ReportResponse> current = new ArrayList<>();
        for (ReportResponse report : newestFirst) {
            boolean isClear = report.conditionType() == ConditionType.CLEAR;
            // A problem reported after a CLEAR contradicts it, even once the problem has expired.
            boolean contradicted = isClear && report != newestFirst.getFirst();
            if (report.conditionType().isCurrent(report.reportedAt(), now) && !contradicted
                    && current.stream().noneMatch(newer -> replaces(newer, report))) {
                current.add(report);
            }
            if (isClear) {
                break;
            }
        }
        current.sort(WORST_FIRST);
        return List.copyOf(current);
    }

    private static boolean replaces(ReportResponse newer, ReportResponse older) {
        if (newer.conditionType() != older.conditionType()) {
            return false;
        }
        if (newer.location() == null || older.location() == null) {
            return newer.location() == older.location();
        }
        return newer.location().metresTo(older.location()) <= SAME_SPOT_METRES;
    }
}
