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
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.stream.Collectors;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/**
 * Works out the conditions of trails from the reports that apply to them.
 *
 * A trail shows its own reports and the located reports of other trails on the
 * paths it shares. What happens to a report is decided on the trail it was made
 * on, and every trail that shows it uses that result. A CLEAR report ends the
 * reports made on its own trail before it. A closure is confirmed once two
 * different users have reported a closure at the same spot, and it then needs
 * CLEAR reports from two different users to end. Only accounts at least a day
 * old when they report count towards confirming or ending a closure, and a
 * CLEAR report from a newer account ends only its own user's reports.
 */
@Service
public class TrailConditionService {

    /** Reports of the same condition at most this far apart are about the same problem. */
    static final double SAME_SPOT_METRES = 100;

    /** How old an account must be for its reports to count towards confirming or ending a closure. */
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
     *        count towards confirming or ending a closure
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
        private int reporters;
        private final Set<Long> openedBy = new HashSet<>();

        private Open(Counted counted) {
            this.counted = counted;
        }
    }

    /**
     * Loads the reports that apply to the trails and to every trail those
     * reports were made on, as what happens to a report is decided there.
     *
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
        Map<Long, Counted> byId = new HashMap<>();
        Map<Long, Set<Long>> applying = new HashMap<>();
        List<Long> pending = List.copyOf(trailIds);
        while (!pending.isEmpty()) {
            pending.forEach(id -> applying.put(id, new LinkedHashSet<>()));
            for (ConditionReport own : reportRepository.findRecentForTrails(pending, since, ReportStatus.REMOVED)) {
                byId.put(own.getId(), Counted.of(own));
                applying.computeIfAbsent(own.getTrail().getId(), id -> new LinkedHashSet<>()).add(own.getId());
            }
            List<SharedReportRow> shared = reportRepository.findLocatedOnSharedPaths(pending, since,
                    ReportStatus.REMOVED.name());
            reportRepository.findAllById(shared.stream().map(SharedReportRow::getReportId)
                            .filter(id -> !byId.containsKey(id)).distinct().toList())
                    .forEach(report -> byId.put(report.getId(), Counted.of(report)));
            shared.forEach(row -> applying.get(row.getTrailId()).add(row.getReportId()));
            pending = byId.values().stream().map(c -> c.report().trailId())
                    .filter(id -> !applying.containsKey(id)).distinct().sorted().toList();
        }

        Map<Long, List<Counted>> reports = new HashMap<>();
        applying.forEach((trailId, ids) -> reports.put(trailId, ids.stream().map(byId::get).toList()));
        Map<Long, TrailConditions> conditions = conditions(reports, now);
        conditions.keySet().retainAll(trailIds);
        return conditions;
    }

    /**
     * Works out the conditions of trails by going through all their reports
     * in the order they were made.
     *
     * @param applying for each trail, the reports that apply to it: its own,
     *        CLEAR reports included, and the located reports of other trails
     *        on the paths it shares. Every trail a report was made on must be
     *        a key.
     * @param now the time to check expiry against
     * @return the conditions of each trail, by its id
     */
    static Map<Long, TrailConditions> conditions(Map<Long, ? extends Collection<Counted>> applying, Instant now) {
        Map<Long, Counted> all = new HashMap<>();
        applying.values().forEach(reports -> reports.forEach(r -> all.put(r.report().id(), r)));
        List<Counted> oldestFirst = all.values().stream()
                .sorted(Comparator.comparing((Counted counted) -> counted.report().reportedAt())
                        .thenComparing(counted -> counted.report().id()))
                .toList();

        Map<Long, Open> open = new LinkedHashMap<>();
        for (Counted report : oldestFirst) {
            if (!report.is(ConditionType.CLEAR)) {
                open.put(report.report().id(), new Open(report));
                continue;
            }
            long trailId = report.report().trailId();
            List<Counted> closuresThen = closures(open.values(), applying.get(trailId),
                    report.report().reportedAt());
            open.values().removeIf(o -> o.counted.report().trailId() == trailId
                    && endedBy(o, report, closuresThen));
        }

        List<Open> current = open.values().stream()
                .filter(o -> o.counted.report().conditionType().isCurrent(o.counted.report().reportedAt(), now))
                .toList();
        // Each closure counts its reporters on the trail it was made on.
        Map<Long, List<Counted>> closuresByTrail = new HashMap<>();
        for (Open item : current) {
            if (item.counted.is(ConditionType.CLOSURE)) {
                long origin = item.counted.report().trailId();
                List<Counted> nearby = closuresByTrail.computeIfAbsent(origin,
                        id -> closures(current, applying.get(id), now));
                item.reporters = spotReporters(item.counted, nearby, origin);
            }
        }

        Map<Long, TrailConditions> conditions = new HashMap<>();
        applying.forEach((trailId, reports) -> conditions.put(trailId,
                conditionsOf(trailId, reports, open.keySet(), current, now)));
        return conditions;
    }

    /** One trail's conditions. Another trail's report is listed only while open, as its CLEAR is not. */
    private static TrailConditions conditionsOf(long trailId, Collection<Counted> reports, Set<Long> openIds,
                                                List<Open> open, Instant now) {
        Set<Long> ids = reports.stream().map(r -> r.report().id()).collect(Collectors.toSet());
        // Choose the best supported spot before a newer report nearby can hide it.
        List<Open> current = open.stream()
                .filter(item -> ids.contains(item.counted.report().id()))
                .sorted(Comparator.comparingInt((Open item) -> item.reporters)
                        .thenComparing(item -> item.counted.is(ConditionType.CLOSURE)
                                ? item.counted.report().severity() : null, Comparator.nullsFirst(Comparator.naturalOrder()))
                        .thenComparing(item -> item.counted.report().reportedAt())
                        .thenComparing(item -> item.counted.report().id()).reversed())
                .toList();
        Open closure = current.stream().filter(item -> item.counted.is(ConditionType.CLOSURE))
                .findFirst().orElse(null);
        int closureReporters = closure == null ? 0 : closure.reporters;
        // A CLEAR may belong to another route at the displayed spot. Each route
        // still needs its own two CLEAR reports, so never add their counts together.
        int openReporters = closureReporters < TrailConditions.REPORTERS_TO_CLOSE ? 0 : current.stream()
                .filter(item -> item.reporters >= TrailConditions.REPORTERS_TO_CLOSE)
                .filter(item -> sameSpot(closure.counted, item.counted, trailId))
                .mapToInt(item -> item.openedBy.size())
                .max().orElse(0);

        List<ReportResponse> shownNewestFirst = reports.stream()
                .filter(r -> r.report().trailId() == trailId || openIds.contains(r.report().id()))
                .map(Counted::report)
                .sorted(Comparator.comparing(ReportResponse::reportedAt).reversed())
                .toList();
        List<ReportResponse> worstFirst = new ArrayList<>();
        current.stream()
                .map(o -> o.counted.report())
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
        // Keep closures in support order and sort other conditions by severity.
        worstFirst.sort(Comparator
                .comparing((ReportResponse report) -> report.conditionType() == ConditionType.CLOSURE)
                .thenComparing(report -> report.conditionType() == ConditionType.CLOSURE ? null : report.severity(),
                        Comparator.nullsFirst(Comparator.naturalOrder()))
                .reversed());

        return new TrailConditions(List.copyOf(worstFirst), shownNewestFirst.stream()
                .filter(report -> report.conditionType().isCurrent(report.reportedAt(), now))
                .toList(), closureReporters, openReporters);
    }

    /** The open closures among the reports that apply to a trail, unexpired at a time. */
    private static List<Counted> closures(Collection<Open> open, Collection<Counted> applying, Instant at) {
        Set<Long> ids = applying.stream().map(r -> r.report().id()).collect(Collectors.toSet());
        return open.stream()
                .map(o -> o.counted)
                .filter(o -> o.is(ConditionType.CLOSURE) && ids.contains(o.report().id())
                        && o.report().conditionType().isCurrent(o.report().reportedAt(), at))
                .toList();
    }

    /**
     * Whether a CLEAR report on the trail a report was made on ends it. A CLEAR
     * from an account under a day old ends only its own user's reports. Any
     * other ends every report but a confirmed closure, which needs CLEAR
     * reports from two different trusted users.
     */
    private static boolean endedBy(Open report, Counted clear, List<Counted> closuresThen) {
        if (!clear.trusted()) {
            return report.counted.userId() == clear.userId();
        }
        if (!report.counted.is(ConditionType.CLOSURE) || spotReporters(report.counted, closuresThen,
                report.counted.report().trailId()) < TrailConditions.REPORTERS_TO_CLOSE) {
            return true;
        }
        report.openedBy.add(clear.userId());
        return report.openedBy.size() >= TrailConditions.REPORTERS_TO_CLOSE;
    }

    /**
     * Counts the different trusted users who reported a closure at the same
     * spot as one. Two closures are at the same spot when both have a location
     * at most {@link #SAME_SPOT_METRES} apart, or when either has no location
     * and was made on the trail, as it then closes the whole trail.
     *
     * @param closure the closure
     * @param closures the closures that apply to the trail
     * @param trailId the trail the closure was made on
     * @return the number of different trusted users
     */
    static int spotReporters(Counted closure, List<Counted> closures, long trailId) {
        // A new account must not supply the centre of a group of trusted reports.
        if (!closure.trusted()) {
            return 0;
        }
        return (int) closures.stream()
                .filter(Counted::trusted)
                .filter(other -> sameSpot(closure, other, trailId))
                .map(Counted::userId)
                .distinct()
                .count();
    }

    private static boolean sameSpot(Counted a, Counted b, long trailId) {
        ReportLocation here = a.report().location();
        ReportLocation there = b.report().location();
        if ((here == null && a.report().trailId() == trailId) || (there == null && b.report().trailId() == trailId)) {
            return true;
        }
        return here != null && there != null && here.metresTo(there) <= SAME_SPOT_METRES;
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
        long trailId = newestFirst.getFirst().trailId();
        return conditions(Map.of(trailId, newestFirst.stream()
                .map(report -> new Counted(report, report.id(), true))
                .toList()), now).get(trailId).current();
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
