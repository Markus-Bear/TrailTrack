package com.github.markusbear.trailtrack.walk;

import jakarta.validation.Valid;
import java.util.List;
import org.springframework.http.HttpStatus;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;

/**
 * REST endpoints for community walks. Creating a walk needs a login; browsing
 * and reading walks do not.
 */
@RestController
@RequestMapping("/api/walks")
public class WalkController {

    private final WalkService walkService;
    private final WalkBrowseService browseService;

    public WalkController(WalkService walkService, WalkBrowseService browseService) {
        this.walkService = walkService;
        this.browseService = browseService;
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
     * Organises a walk; the organiser is going.
     *
     * @param token the logged-in user's token
     * @param request the walk
     * @return the new walk
     */
    @PostMapping
    @ResponseStatus(HttpStatus.CREATED)
    public WalkResponse create(@AuthenticationPrincipal Jwt token, @Valid @RequestBody CreateWalkRequest request) {
        return walkService.create(Long.parseLong(token.getSubject()), request);
    }

    /**
     * @param id the walk's id
     * @param token the caller's token, or null for a guest
     * @return the walk, with the caller's own RSVP if logged in
     */
    @GetMapping("/{id}")
    public WalkResponse get(@PathVariable long id, @AuthenticationPrincipal Jwt token) {
        return walkService.get(id, token == null ? null : Long.parseLong(token.getSubject()));
    }
}
