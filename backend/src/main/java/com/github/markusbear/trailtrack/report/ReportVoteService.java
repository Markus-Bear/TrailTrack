package com.github.markusbear.trailtrack.report;

import com.github.markusbear.trailtrack.trail.TrailConditionService;
import com.github.markusbear.trailtrack.user.User;
import com.github.markusbear.trailtrack.user.UserRepository;
import java.time.Instant;
import org.springframework.http.HttpStatus;
import org.springframework.http.ProblemDetail;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.ErrorResponseException;

/**
 * Storing users' answers to whether a reported problem is still there.
 */
@Service
public class ReportVoteService {

    private final ReportVoteRepository voteRepository;
    private final ConditionReportRepository reportRepository;
    private final UserRepository userRepository;
    private final TrailConditionService conditionService;

    public ReportVoteService(ReportVoteRepository voteRepository, ConditionReportRepository reportRepository,
                             UserRepository userRepository, TrailConditionService conditionService) {
        this.voteRepository = voteRepository;
        this.reportRepository = reportRepository;
        this.userRepository = userRepository;
        this.conditionService = conditionService;
    }

    /**
     * Stores a user's answer in place of any earlier one of theirs.
     *
     * @param reportId the report
     * @param userId the logged-in user, from their token
     * @param stillThere whether they say the problem is still there
     * @return whether the account is old enough for the answer to count
     * @throws ReportNotFoundException if there is no such report or it was
     *         taken down
     * @throws ErrorResponseException 409 if the report has expired, was ended
     *         or is a CLEAR report, or 401 if the user's account no longer
     *         exists
     */
    @Transactional
    public boolean vote(long reportId, long userId, boolean stillThere) {
        ConditionReport report = reportRepository.findById(reportId)
                .filter(found -> found.getStatus() != ReportStatus.REMOVED)
                .orElseThrow(() -> new ReportNotFoundException(reportId));
        User user = userRepository.findById(userId)
                .orElseThrow(() -> new ErrorResponseException(HttpStatus.UNAUTHORIZED));
        if (!conditionService.isCurrentProblem(reportId, report.getTrail().getId())) {
            throw new ErrorResponseException(HttpStatus.CONFLICT, ProblemDetail.forStatusAndDetail(
                    HttpStatus.CONFLICT, "This report is no longer current"), null);
        }
        Instant now = Instant.now();
        boolean counts = TrailConditionService.isTrusted(user, now);
        voteRepository.put(reportId, userId, stillThere, now);
        return counts;
    }
}
