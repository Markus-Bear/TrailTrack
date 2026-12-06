package com.github.markusbear.trailtrack.walk;

import jakarta.validation.Valid;
import org.springframework.http.HttpStatus;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;

/**
 * REST endpoints for community walks. Creating a walk needs a login; reading
 * one does not.
 */
@RestController
@RequestMapping("/api/walks")
public class WalkController {

    private final WalkService walkService;

    public WalkController(WalkService walkService) {
        this.walkService = walkService;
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
