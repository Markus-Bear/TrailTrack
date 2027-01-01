package com.github.markusbear.trailtrack.trail;

import com.github.markusbear.trailtrack.report.ConditionReport;
import com.github.markusbear.trailtrack.report.ConditionReportRepository;
import com.github.markusbear.trailtrack.report.ConditionType;
import com.github.markusbear.trailtrack.report.ReportLocation;
import com.github.markusbear.trailtrack.report.ReportResponse;
import com.github.markusbear.trailtrack.report.ReportStatus;
import com.github.markusbear.trailtrack.report.ReportVote;
import com.github.markusbear.trailtrack.report.ReportVoteRepository;
import com.github.markusbear.trailtrack.report.SharedReportRow;
import com.github.markusbear.trailtrack.user.User;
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
 * on, and every trail that shows it uses that result.
 *
 * A problem is confirmed once two different users have reported it at the same
 * spot or said it is still there, which also keeps it current for longer. A
 * CLEAR report is about every report made on its own trail before it. Saying a
 * problem is gone is about every report of it at that spot. One user ends a
 * problem that is not confirmed and it takes two to end one that is.
 *
 * Only accounts at least a day old at the time count. A newer one can end only
 * its own user's reports, while they are not confirmed.
 */
@Service
public class TrailConditionService {

    /** Reports of the same condition at most this far apart are about the same problem. */
    static final double SAME_SPOT_METRES = 100;

    /** How old an account must be for what it says to count towards confirming or ending a problem. */
    static final Duration TRUSTED_ACCOUNT_AGE = Duration.ofHours(24);

    private final ConditionReportRepository reportRepository;
    private final ReportVoteRepository voteRepository;

    public TrailConditionService(ConditionReportRepository reportRepository, ReportVoteRepository voteRepository) {
        this.reportRepository = reportRepository;
        this.voteRepository = voteRepository;
    }

    /**
     * @param user a user
     * @param at when they reported or answered something
     * @return whether their account was old enough then for it to count
     */
    public static boolean isTrusted(User user, Instant at) {
        return user.getCreatedAt() != null && !user.getCreatedAt().plus(TRUSTED_ACCOUNT_AGE).isAfter(at);
    }

    /**
     * A report with what the rules need to know about its reporter, which the
     * API never shows.
     *
     * @param report the report
     * @param userId the user who made it
     * @param trusted whether the account was old enough when it reported to
     *        count towards confirming or ending a problem
     */
    record Counted(ReportResponse report, long userId, boolean trusted) {

        static Counted of(ConditionReport report) {
            return new Counted(ReportResponse.from(report), report.getUser().getId(),
                    isTrusted(report.getUser(), report.getReportedAt()));
        }

        boolean is(ConditionType type) {
            return report.conditionType() == type;
        }
    }

    /**
     * A user's answer to whether a problem is still there.
     *
     * @param reportId the report they answered about
     * @param userId the user
     * @param trusted whether the account was old enough then to count
     * @param stillThere true for "still there", false for "it's gone"
     * @param votedAt when they answered
     */
    record Vote(long reportId, long userId, boolean trusted, boolean stillThere, Instant votedAt) {

        static Vote of(ReportVote vote) {
            return new Vote(vote.getReport().getId(), vote.getUser().getId(),
                    isTrusted(vote.getUser(), vote.getVotedAt()), vote.isStillThere(), vote.getVotedAt());
        }
    }

    /** A reported problem, with what has been said about it so far. */
    private static final class Problem {

        private final Counted counted;

        /** The trusted users who reported it or said it is still there. */
        private final Set<Long> seenBy = new HashSet<>();

        /** The trusted users who said it is gone since it was confirmed. */
        private final Set<Long> goneBy = new HashSet<>();
        private Instant lastConfirmedAt;
        private int reporters;

        private Problem(Counted counted) {
            this.counted = counted;
            if (counted.trusted()) {
                seenBy.add(counted.userId());
            }
        }

        private long id() {
            return counted.report().id();
        }

        private long trailId() {
            return counted.report().trailId();
        }

        private boolean isClosure() {
            return counted.is(ConditionType.CLOSURE);
        }

        private boolean isConfirmed() {
            return reporters >= TrailConditions.REPORTERS_TO_CLOSE;
        }

        /** Whether it has not expired at a time, counting from when it was last seen. */
        private boolean isCurrent(Instant at) {
            Instant seenAt = lastConfirmedAt == null ? counted.report().reportedAt() : lastConfirmedAt;
            return counted.report().conditionType().isCurrent(seenAt, at);
        }

        private ReportResponse response() {
            return counted.report().with(reporters, lastConfirmedAt, goneBy.size());
        }
    }

    /**
     * What the reports and answers add up to.
     *
     * @param known every reported problem, by its report's id
     * @param open the ids of those nobody has ended, expired or not
     * @param current those that are open and have not expired
     */
    private record Problems(Map<Long, Problem> known, Set<Long> open, List<Problem> current) {
    }

    /**
     * The reports and answers that decide the conditions of some trails.
     *
     * @param applying for each trail, the reports that apply to it: its own,
     *        CLEAR reports included, and the located reports of other trails
     *        on the paths it shares. Every trail a report was made on is a key.
     * @param votes the answers about those reports
     */
    private record Evidence(Map<Long, List<Counted>> applying, List<Vote> votes) {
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
        Evidence evidence = load(trailIds, now);
        Map<Long, TrailConditions> conditions = conditions(evidence.applying(), evidence.votes(), now);
        conditions.keySet().retainAll(trailIds);
        return conditions;
    }

    /**
     * @param reportId a report
     * @param trailId the trail it was made on
     * @return whether it is a problem that has not expired or been ended
     */
    @Transactional(readOnly = true)
    public boolean isCurrentProblem(long reportId, long trailId) {
        Instant now = Instant.now();
        Evidence evidence = load(List.of(trailId), now);
        return problems(evidence.applying(), evidence.votes(), now).current().stream()
                .anyMatch(problem -> problem.id() == reportId);
    }

    /**
     * Loads the reports that apply to the trails and to every trail those
     * reports were made on, as what happens to a report is decided there.
     */
    private Evidence load(Collection<Long> trailIds, Instant now) {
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
        List<Vote> votes = byId.isEmpty() ? List.of()
                : voteRepository.findForReports(byId.keySet()).stream().map(Vote::of).toList();
        return new Evidence(reports, votes);
    }

    /**
     * Works out the conditions of trails.
     *
     * @param applying for each trail, the reports that apply to it: its own,
     *        CLEAR reports included, and the located reports of other trails
     *        on the paths it shares. Every trail a report was made on must be
     *        a key.
     * @param votes the answers about those reports
     * @param now the time to check expiry against
     * @return the conditions of each trail, by its id
     */
    static Map<Long, TrailConditions> conditions(Map<Long, ? extends Collection<Counted>> applying,
                                                 Collection<Vote> votes, Instant now) {
        Problems problems = problems(applying, votes, now);
        Map<Long, TrailConditions> conditions = new HashMap<>();
        applying.forEach((trailId, reports) -> conditions.put(trailId,
                conditionsOf(trailId, reports, problems, now)));
        return conditions;
    }

    /** Goes through the reports and answers in the order they were made. */
    private static Problems problems(Map<Long, ? extends Collection<Counted>> applying, Collection<Vote> votes,
                                     Instant now) {
        Map<Long, Set<Long>> idsOnTrail = new HashMap<>();
        Map<Long, Counted> reports = new HashMap<>();
        applying.forEach((trailId, onTrail) -> {
            onTrail.forEach(report -> reports.put(report.report().id(), report));
            idsOnTrail.put(trailId, onTrail.stream().map(r -> r.report().id()).collect(Collectors.toSet()));
        });
        Map<Long, Problem> known = new HashMap<>();
        Map<Long, Problem> open = new LinkedHashMap<>();

        record Event(Instant at, long id, Runnable apply) {
        }
        List<Event> events = new ArrayList<>();
        reports.values().forEach(report -> events.add(new Event(report.report().reportedAt(), report.report().id(),
                () -> {
                    long trailId = report.report().trailId();
                    if (!report.is(ConditionType.CLEAR)) {
                        Problem problem = new Problem(report);
                        known.put(problem.id(), problem);
                        open.put(problem.id(), problem);
                        return;
                    }
                    List<Problem> then = currentOn(idsOnTrail.get(trailId), open, report.report().reportedAt());
                    open.values().removeIf(problem -> problem.trailId() == trailId
                            && isEndedBy(report.userId(), report.trusted(), problem, then));
                })));
        votes.forEach(vote -> events.add(new Event(vote.votedAt(), Long.MAX_VALUE, () -> {
            Problem problem = known.get(vote.reportId());
            if (problem == null || !problem.isCurrent(vote.votedAt())) {
                return;
            }
            if (vote.stillThere()) {
                if (vote.trusted()) {
                    problem.seenBy.add(vote.userId());
                    problem.lastConfirmedAt = vote.votedAt();
                    // Seen after a CLEAR that was made earlier but only sent later.
                    if (open.putIfAbsent(problem.id(), problem) == null) {
                        problem.goneBy.clear();
                    }
                }
            } else if (open.containsKey(problem.id())) {
                long trailId = problem.trailId();
                List<Problem> then = currentOn(idsOnTrail.get(trailId), open, vote.votedAt());
                then.stream()
                        .filter(other -> isSameProblem(problem, other, trailId))
                        .filter(other -> isEndedBy(vote.userId(), vote.trusted(), other, then))
                        .forEach(other -> open.remove(other.id()));
            }
        })));
        events.stream().sorted(Comparator.comparing(Event::at).thenComparing(Event::id))
                .forEach(event -> event.apply().run());

        List<Problem> current = open.values().stream().filter(problem -> problem.isCurrent(now)).toList();
        // Each problem counts its reporters on the trail it was reported on.
        current.forEach(problem -> problem.reporters =
                reporters(problem, currentOn(idsOnTrail.get(problem.trailId()), open, now)));
        return new Problems(known, open.keySet(), current);
    }

    /** The open problems among some reports, unexpired at a time. */
    private static List<Problem> currentOn(Set<Long> reportIds, Map<Long, Problem> open, Instant at) {
        return open.values().stream()
                .filter(problem -> reportIds.contains(problem.id()) && problem.isCurrent(at))
                .toList();
    }

    /**
     * Whether a user saying a problem is gone ends it. If it is confirmed, a
     * trusted user is remembered and the second one ends it.
     *
     * @param then the open problems at the time on the trail it was reported on
     */
    private static boolean isEndedBy(long userId, boolean trusted, Problem problem, List<Problem> then) {
        boolean confirmed = reporters(problem, then) >= TrailConditions.REPORTERS_TO_CLOSE;
        if (!trusted) {
            return !confirmed && problem.counted.userId() == userId;
        }
        if (!confirmed) {
            return true;
        }
        problem.goneBy.add(userId);
        return problem.goneBy.size() >= TrailConditions.REPORTERS_TO_CLOSE;
    }

    /**
     * Counts the different trusted users who reported a problem at the same
     * spot as one or said it is still there.
     *
     * @param problem the problem
     * @param onTrail the open problems on the trail it was reported on
     * @return the number of different trusted users
     */
    private static int reporters(Problem problem, List<Problem> onTrail) {
        // A report only new accounts have seen must not link two groups of trusted reports.
        if (problem.seenBy.isEmpty()) {
            return 0;
        }
        return (int) onTrail.stream()
                .filter(other -> !other.seenBy.isEmpty() && isSameProblem(problem, other, problem.trailId()))
                .flatMap(other -> other.seenBy.stream())
                .distinct()
                .count();
    }

    /**
     * Whether two reports on a trail are about the same thing. A closure
     * without a location closes the whole trail, so it is at the same spot as
     * every other. Other problems need both locations or neither.
     */
    private static boolean isSameProblem(Problem a, Problem b, long trailId) {
        if (a.isClosure() && b.isClosure()) {
            return sameSpot(a.counted, b.counted, trailId);
        }
        return replaces(a.counted.report(), b.counted.report());
    }

    /** One trail's conditions. Another trail's report is listed only while open, as its CLEAR is not. */
    private static TrailConditions conditionsOf(long trailId, Collection<Counted> reports, Problems problems,
                                                Instant now) {
        Set<Long> ids = reports.stream().map(r -> r.report().id()).collect(Collectors.toSet());
        // Choose the best supported report before a newer one nearby can hide it.
        List<Problem> current = problems.current().stream()
                .filter(problem -> ids.contains(problem.id()))
                .sorted(Comparator.comparing(Problem::isConfirmed)
                        .thenComparing(problem -> problem.isClosure() ? problem.reporters : 0)
                        .thenComparing(problem -> problem.isClosure() ? problem.counted.report().severity() : null,
                                Comparator.nullsFirst(Comparator.naturalOrder()))
                        .thenComparing(problem -> problem.counted.report().reportedAt())
                        .thenComparing(Problem::id).reversed())
                .toList();
        Problem closure = current.stream().filter(Problem::isClosure).findFirst().orElse(null);
        int closureReporters = closure == null ? 0 : closure.reporters;
        // A CLEAR may belong to another route at the displayed spot. Each route
        // still needs its own two CLEAR reports, so never add their counts together.
        int openReporters = closure == null || !closure.isConfirmed() ? 0 : current.stream()
                .filter(problem -> problem.isClosure() && problem.isConfirmed())
                .filter(problem -> sameSpot(closure.counted, problem.counted, trailId))
                .mapToInt(problem -> problem.goneBy.size())
                .max().orElse(0);

        List<ReportResponse> recentNewestFirst = reports.stream()
                .filter(r -> r.report().trailId() == trailId || problems.open().contains(r.report().id()))
                .filter(r -> r.is(ConditionType.CLEAR)
                        ? r.report().conditionType().isCurrent(r.report().reportedAt(), now)
                        : problems.known().get(r.report().id()).isCurrent(now))
                .map(r -> r.is(ConditionType.CLEAR) ? r.report() : problems.known().get(r.report().id()).response())
                .sorted(Comparator.comparing(ReportResponse::reportedAt).reversed())
                .toList();
        List<ReportResponse> worstFirst = new ArrayList<>();
        current.stream()
                .map(Problem::response)
                .forEach(report -> {
                    if (worstFirst.stream().noneMatch(shown -> replaces(shown, report))) {
                        worstFirst.add(report);
                    }
                });
        if (worstFirst.isEmpty()) {
            // A CLEAR report is the condition only while nothing newer has been reported.
            reports.stream()
                    .filter(r -> r.report().trailId() == trailId || problems.open().contains(r.report().id()))
                    .map(Counted::report)
                    .max(Comparator.comparing(ReportResponse::reportedAt))
                    .filter(newest -> newest.conditionType() == ConditionType.CLEAR
                            && newest.conditionType().isCurrent(newest.reportedAt(), now))
                    .ifPresent(worstFirst::add);
        }
        // Keep closures in support order. Sort other conditions by severity, then the newest.
        worstFirst.sort(Comparator
                .comparing((ReportResponse report) -> report.conditionType() == ConditionType.CLOSURE)
                .thenComparing(report -> report.conditionType() == ConditionType.CLOSURE ? null : report.severity(),
                        Comparator.nullsFirst(Comparator.naturalOrder()))
                .thenComparing(report -> report.conditionType() == ConditionType.CLOSURE ? null : report.reportedAt(),
                        Comparator.nullsFirst(Comparator.naturalOrder()))
                .reversed());

        return new TrailConditions(List.copyOf(worstFirst), recentNewestFirst, closureReporters, openReporters);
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
                .toList()), List.of(), now).get(trailId).current();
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
