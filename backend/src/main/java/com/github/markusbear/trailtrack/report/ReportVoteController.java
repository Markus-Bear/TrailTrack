package com.github.markusbear.trailtrack.report;

import com.github.markusbear.trailtrack.ratelimit.LimitedAction;
import com.github.markusbear.trailtrack.ratelimit.RateLimited;
import jakarta.validation.Valid;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RestController;

/**
 * REST endpoint for saying whether a reported problem is still there. Needs a
 * login token.
 */
@RestController
public class ReportVoteController {

    private final ReportVoteService voteService;

    public ReportVoteController(ReportVoteService voteService) {
        this.voteService = voteService;
    }

    /**
     * Stores the caller's answer in place of any earlier one.
     *
     * @param reportId the report
     * @param token the caller's validated login token
     * @param request the answer
     * @return whether the answer counts
     */
    @PutMapping("/api/reports/{reportId}/vote")
    @RateLimited(LimitedAction.VOTE)
    public VoteResponse vote(@PathVariable long reportId, @AuthenticationPrincipal Jwt token,
                             @Valid @RequestBody VoteRequest request) {
        return new VoteResponse(
                voteService.vote(reportId, Long.parseLong(token.getSubject()), request.stillThere()));
    }

    /**
     * @param counted false if the account is less than a day old, as its
     *        answer then does not count towards confirming or ending anything
     *        of another user's
     */
    public record VoteResponse(boolean counted) {
    }
}
