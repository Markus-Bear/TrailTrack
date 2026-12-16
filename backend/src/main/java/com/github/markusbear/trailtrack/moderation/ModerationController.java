package com.github.markusbear.trailtrack.moderation;

import org.springframework.http.HttpStatus;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;

/**
 * REST endpoints for taking down walks and condition reports. Only ADMIN
 * accounts can call them.
 */
@RestController
@RequestMapping("/api/admin")
public class ModerationController {

    private final ModerationService moderationService;

    public ModerationController(ModerationService moderationService) {
        this.moderationService = moderationService;
    }

    /**
     * Takes down a walk and hides its text.
     *
     * @param id the walk's id
     * @param token the administrator's token
     */
    @DeleteMapping("/walks/{id}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void removeWalk(@PathVariable long id, @AuthenticationPrincipal Jwt token) {
        moderationService.removeWalk(id, Long.parseLong(token.getSubject()));
    }

    /**
     * Takes down a condition report.
     *
     * @param id the report's id
     * @param token the administrator's token
     */
    @DeleteMapping("/reports/{id}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void removeReport(@PathVariable long id, @AuthenticationPrincipal Jwt token) {
        moderationService.removeReport(id, Long.parseLong(token.getSubject()));
    }
}
