package com.github.markusbear.trailtrack.walk;

import com.github.markusbear.trailtrack.ratelimit.LimitedAction;
import com.github.markusbear.trailtrack.ratelimit.RateLimited;
import jakarta.validation.Valid;
import java.util.List;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

/**
 * REST endpoints for community walks. Browsing and reading walks is open to
 * anyone; everything else needs a login.
 */
@RestController
@RequestMapping("/api/walks")
public class WalkController {

    private final WalkService walkService;
    private final WalkBrowseService browseService;
    private final WalkRsvpService rsvpService;

    public WalkController(WalkService walkService, WalkBrowseService browseService, WalkRsvpService rsvpService) {
        this.walkService = walkService;
        this.browseService = browseService;
        this.rsvpService = rsvpService;
    }

    /**
     * Upcoming scheduled walks, soonest first.
     *
     * @param thisWeek only walks in the next 7 days
     * @param trailId only walks on this trail
     * @param lat with lon: only walks on trails starting near this position
     * @param lon with lat: the position's longitude
     * @param radiusKm how near, in kilometres (25 if not given, at most 100)
     * @return the walks
     */
    @GetMapping
    public List<WalkSummary> upcoming(@RequestParam(defaultValue = "false") boolean thisWeek,
                                      @RequestParam(required = false) Long trailId,
                                      @RequestParam(required = false) Double lat,
                                      @RequestParam(required = false) Double lon,
                                      @RequestParam(required = false) Double radiusKm) {
        return browseService.upcoming(thisWeek, trailId, lat, lon, radiusKm);
    }

    /**
     * The walks the user is going to, interested in or organising, including
     * cancelled ones and those that started in the last 30 days.
     *
     * @param token the logged-in user's token
     * @return the walks, those still to come first
     */
    @GetMapping("/mine")
    public List<MyWalk> mine(@AuthenticationPrincipal Jwt token) {
        return browseService.mine(Long.parseLong(token.getSubject()));
    }

    /**
     * Organises a walk; the organiser is going.
     *
     * @param token the logged-in user's token
     * @param request the walk
     * @return 201 Created with the new walk, or 200 OK with the stored walk if
     *         this clientRef was already submitted
     */
    @PostMapping
    @RateLimited(LimitedAction.CREATE_WALK)
    public ResponseEntity<WalkResponse> create(@AuthenticationPrincipal Jwt token,
                                               @Valid @RequestBody CreateWalkRequest request) {
        WalkService.CreateResult result = walkService.create(Long.parseLong(token.getSubject()), request);
        return ResponseEntity.status(result.created() ? HttpStatus.CREATED : HttpStatus.OK).body(result.walk());
    }

    /**
     * @param id the walk's id
     * @param token the caller's token, or null for a guest
     * @return the walk, with the caller's own RSVP and the meeting point if logged in
     */
    @GetMapping("/{id}")
    public WalkResponse get(@PathVariable long id, @AuthenticationPrincipal Jwt token) {
        return walkService.get(id, token == null ? null : Long.parseLong(token.getSubject()));
    }

    /**
     * Says the user is going or interested, replacing any earlier answer.
     *
     * @param id the walk's id
     * @param token the logged-in user's token
     * @param request the answer
     * @return the updated walk
     */
    @PutMapping("/{id}/rsvp")
    @RateLimited(LimitedAction.RSVP)
    public WalkResponse respond(@PathVariable long id, @AuthenticationPrincipal Jwt token,
                                @Valid @RequestBody RsvpRequest request) {
        return rsvpService.respond(id, Long.parseLong(token.getSubject()), request.status());
    }

    /**
     * Cancels the user's answer.
     *
     * @param id the walk's id
     * @param token the logged-in user's token
     * @return the updated walk
     */
    @DeleteMapping("/{id}/rsvp")
    @RateLimited(LimitedAction.RSVP)
    public WalkResponse leave(@PathVariable long id, @AuthenticationPrincipal Jwt token) {
        return rsvpService.leave(id, Long.parseLong(token.getSubject()));
    }

    /**
     * Who is going or interested, only for the organiser and people who are going.
     *
     * @param id the walk's id
     * @param token the logged-in user's token
     * @return the attendees
     */
    @GetMapping("/{id}/attendees")
    public List<AttendeeResponse> attendees(@PathVariable long id, @AuthenticationPrincipal Jwt token) {
        return rsvpService.attendees(id, Long.parseLong(token.getSubject()));
    }

    /**
     * Cancels the walk, only for its organiser.
     *
     * @param id the walk's id
     * @param token the logged-in user's token
     * @return the cancelled walk
     */
    @PostMapping("/{id}/cancel")
    public WalkResponse cancel(@PathVariable long id, @AuthenticationPrincipal Jwt token) {
        return rsvpService.cancel(id, Long.parseLong(token.getSubject()));
    }
}
