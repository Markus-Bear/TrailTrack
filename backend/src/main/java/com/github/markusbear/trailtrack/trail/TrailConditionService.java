package com.github.markusbear.trailtrack.trail;

import com.github.markusbear.trailtrack.report.ConditionReport;
import com.github.markusbear.trailtrack.report.ConditionReportRepository;
import com.github.markusbear.trailtrack.report.ConditionType;
import com.github.markusbear.trailtrack.report.ReportLocation;
import com.github.markusbear.trailtrack.report.ReportResponse;
import com.github.markusbear.trailtrack.report.ReportStatus;
import com.github.markusbear.trailtrack.report.SharedReportRow;
import java.time.Duration;
import java.time.Instant;
import java.util.ArrayList;
import java.util.Collection;
import java.util.Comparator;
import java.util.HashMap;
import java.util.HashSet;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.function.Function;
import java.util.stream.Collectors;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/**
 * Works out the conditions of trails from the reports that apply to them.
 *
 * A trail shows its own reports and the located reports of other trails on the
 * paths it shares. A CLEAR report ends the reports made on its own trail before
 * it, wherever they show. A trail counts as closed once two different users
 * have reported a closure at the same spot, and it then needs CLEAR reports
 * from two different users to open again. Only accounts at least a day old when
 * they report count towards closing or opening a trail.
 */
@Service
public class TrailConditionService {

    /** Reports of the same condition at most this far apart are about the same problem. */
    static final double SAME_SPOT_METRES = 100;

    /** How old an account must be for its reports to count towards closing or opening a trail. */
    static final Duration TRUSTED_ACCOUNT_AGE = Duration.ofHours(24);

    private final ConditionReportRepository reportRepository;

    public TrailConditionService(ConditionReportRepository reportRepository) {
        this.reportRepository = reportRepository;
    }

    /**
     * A report with what the rules need to know about its reporter, which the
     * API never shows.
     *
     * @param report the report
     * @param userId the user who made it
     * @param trusted whether the account was old enough when it reported to
     *        count towards closing or opening a trail
     */
    record Counted(ReportResponse report, long userId, boolean trusted) {

        static Counted of(ConditionReport report) {
            Instant createdAt = report.getUser().getCreatedAt();
            return new Counted(ReportResponse.from(report), report.getUser().getId(),
                    createdAt != null && !createdAt.plus(TRUSTED_ACCOUNT_AGE).isAfter(report.getReportedAt()));
        }

        boolean is(ConditionType type) {
            return report.conditionType() == type;
        }
    }

    /** A report that no CLEAR has ended yet, with the users who said its trail is open again. */
    private static final class Open {

        private final Counted counted;
        private final Set<Long> openedBy = new HashSet<>();

        private Open(Counted counted) {
            this.counted = counted;
        }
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
        Map<Long, List<Counted>> reports = new HashMap<>();
        trailIds.forEach(id -> reports.put(id, new ArrayList<>()));
        Map<Long, List<Counted>> clearsByTrail = new HashMap<>();

        for (ConditionReport own : reportRepository.findRecentForTrails(trailIds, since, ReportStatus.REMOVED)) {
            Counted counted = Counted.of(own);
            reports.get(own.getTrail().getId()).add(counted);
            if (counted.is(ConditionType.CLEAR)) {
                clearsByTrail.computeIfAbsent(own.getTrail().getId(), id -> new ArrayList<>()).add(counted);
            }
        }
        List<SharedReportRow> shared = reportRepository.findLocatedOnSharedPaths(trailIds, since,
                ReportStatus.REMOVED.name());
        Map<Long, Counted> sharedById = reportRepository
                .findAllById(shared.stream().map(SharedReportRow::getReportId).distinct().toList()).stream()
                .map(Counted::of)
                .collect(Collectors.toMap(counted -> counted.report().id(), Function.identity()));

        // The CLEAR reports of the trails the shared reports were made on end them here too.
        Set<Long> otherTrails = sharedById.values().stream()
                .map(counted -> counted.report().trailId())
                .filter(id -> !reports.containsKey(id))
                .collect(Collectors.toSet());
        if (!otherTrails.isEmpty()) {
            for (ConditionReport other : reportRepository.findRecentForTrails(otherTrails, since,
                    ReportStatus.REMOVED)) {
                if (other.getConditionType() == ConditionType.CLEAR
                        && otherTrails.contains(other.getTrail().getId())) {
                    clearsByTrail.computeIfAbsent(other.getTrail().getId(), id -> new ArrayList<>())
                            .add(Counted.of(other));
                }
            }
        }
        shared.forEach(row -> reports.get(row.getTrailId()).add(sharedById.get(row.getReportId())));

        Map<Long, TrailConditions> conditions = new HashMap<>();
        reports.forEach((trailId, own) -> {
            List<Counted> all = new ArrayList<>(own);
            own.stream()
                    .map(counted -> counted.report().trailId())
                    .filter(origin -> !origin.equals(trailId))
                    .distinct()
                    .forEach(origin -> all.addAll(clearsByTrail.getOrDefault(origin, List.of())));
            conditions.put(trailId, conditions(trailId, all, now));
        });
        return conditions;
    }

    /**
     * Works out one trail's conditions by going through its reports in the
     * order they were made.
     *
     * @param trailId the trail
     * @param reports its own reports, the located reports of other trails on
     *        the paths it shares and the CLEAR reports of those trails
     * @param now the time to check expiry against
     * @return the trail's conditions
     */
    static TrailConditions conditions(long trailId, List<Counted> reports, Instant now) {
        List<Counted> oldestFirst = reports.stream()
                .sorted(Comparator.comparing((Counted counted) -> counted.report().reportedAt())
                        .thenComparing(counted -> counted.report().id()))
                .toList();
        Map<Long, Open> open = new LinkedHashMap<>();
        for (Counted report : oldestFirst) {
            if (!report.is(ConditionType.CLEAR)) {
                open.put(report.report().id(), new Open(report));
                continue;
            }
            Instant then = report.report().reportedAt();
            List<Counted> closuresThen = open.values().stream()
                    .map(o -> o.counted)
                    .filter(o -> o.is(ConditionType.CLOSURE) && o.report().conditionType().isCurrent(
                            o.report().reportedAt(), then))
                    .toList();
            open.values().removeIf(o -> o.counted.report().trailId().equals(report.report().trailId())
                    && endedBy(o, report, closuresThen, trailId));
        }

        List<Open> current = open.values().stream()
                .filter(o -> o.counted.report().conditionType().isCurrent(o.counted.report().reportedAt(), now))
                .toList();
        List<Counted> closures = current.stream()
                .map(o -> o.counted)
                .filter(counted -> counted.is(ConditionType.CLOSURE))
                .toList();
        Map<Long, Integer> spotReporters = closures.stream().collect(Collectors.toMap(
                closure -> closure.report().id(), closure -> spotReporters(closure, closures, trailId)));
        int closureReporters = spotReporters.values().stream().mapToInt(Integer::intValue).max().orElse(0);
        int openReporters = closureReporters < TrailConditions.REPORTERS_TO_CLOSE ? 0 : current.stream()
                .filter(o -> spotReporters.getOrDefault(o.counted.report().id(), 0)
                        >= TrailConditions.REPORTERS_TO_CLOSE)
                .mapToInt(o -> o.openedBy.size())
                .max().orElse(0);

        // Other trails' CLEAR reports are about those trails, so they are never shown here.
        List<ReportResponse> shownNewestFirst = reports.stream()
                .filter(counted -> !counted.is(ConditionType.CLEAR) || counted.report().trailId() == trailId)
                .map(Counted::report)
                .sorted(Comparator.comparing(ReportResponse::reportedAt).reversed())
                .toList();
        List<ReportResponse> worstFirst = new ArrayList<>();
        current.stream()
                .map(o -> o.counted.report())
                .sorted(Comparator.comparing(ReportResponse::reportedAt).reversed())
                .forEach(report -> {
                    if (worstFirst.stream().noneMatch(newer -> replaces(newer, report))) {
                        worstFirst.add(report);
                    }
                });
        if (worstFirst.isEmpty() && !shownNewestFirst.isEmpty()) {
            // A CLEAR report is the condition only while nothing newer has been reported.
            ReportResponse newest = shownNewestFirst.getFirst();
            if (newest.conditionType() == ConditionType.CLEAR
                    && newest.conditionType().isCurrent(newest.reportedAt(), now)) {
                worstFirst.add(newest);
            }
        }
        worstFirst.sort(Comparator
                .comparing((ReportResponse report) -> report.conditionType() == ConditionType.CLOSURE)
                .thenComparing(report -> spotReporters.getOrDefault(report.id(), 0))
                .thenComparing(ReportResponse::severity, Comparator.nullsFirst(Comparator.naturalOrder()))
                .thenComparing(ReportResponse::reportedAt)
                .reversed());

        return new TrailConditions(List.copyOf(worstFirst), shownNewestFirst.stream()
                .filter(report -> report.conditionType().isCurrent(report.reportedAt(), now))
                .toList(), closureReporters, openReporters);
    }

    /**
     * Whether a CLEAR report on the trail a report was made on ends it. It ends
     * every report but a confirmed closure, which needs CLEAR reports from two
     * different trusted users.
     */
    private static boolean endedBy(Open report, Counted clear, List<Counted> closuresThen, long trailId) {
        if (!report.counted.is(ConditionType.CLOSURE)
                || spotReporters(report.counted, closuresThen, trailId) < TrailConditions.REPORTERS_TO_CLOSE) {
            return true;
        }
        if (clear.trusted()) {
            report.openedBy.add(clear.userId());
        }
        return report.openedBy.size() >= TrailConditions.REPORTERS_TO_CLOSE;
    }

    /**
     * Counts the different trusted users who reported a closure at the same
     * spot. A closure without a location closes its whole trail, so it counts
     * with every closure on that trail.
     *
     * @param closure the closure
     * @param closures the closures that apply to the trail
     * @param trailId the trail
     * @return the number of different trusted users
     */
    static int spotReporters(Counted closure, List<Counted> closures, long trailId) {
        ReportLocation spot = closure.report().location();
        return (int) closures.stream()
                .filter(Counted::trusted)
                .filter(other -> other.report().location() == null
                        ? other.report().trailId() == trailId
                        : spot != null && spot.metresTo(other.report().location()) <= SAME_SPOT_METRES)
                .map(Counted::userId)
                .distinct()
                .count();
    }

    /**
     * The conditions of one trail when every report was made on it by a
     * different trusted user.
     *
     * @param newestFirst one trail's reports, newest first
     * @param now the time to check expiry against
     * @return the conditions, closures first, then the highest severity, then the newest
     */
    static List<ReportResponse> currentConditions(List<ReportResponse> newestFirst, Instant now) {
        if (newestFirst.isEmpty()) {
            return List.of();
        }
        return conditions(newestFirst.getFirst().trailId(), newestFirst.stream()
                .map(report -> new Counted(report, report.id(), true))
                .toList(), now).current();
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
