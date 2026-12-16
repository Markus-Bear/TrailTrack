package com.github.markusbear.trailtrack.walk;

import com.github.markusbear.trailtrack.trail.Trail;
import com.github.markusbear.trailtrack.trail.TrailNotFoundException;
import com.github.markusbear.trailtrack.trail.TrailRepository;
import com.github.markusbear.trailtrack.user.User;
import com.github.markusbear.trailtrack.user.UserRepository;
import java.time.Instant;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.ErrorResponseException;

/**
 * Organising community walks and reading them.
 */
@Service
public class WalkService {

    /** Shown instead of the title of a walk an administrator has removed. */
    static final String REMOVED_TITLE = "Removed walk";

    private final WalkEventRepository walkRepository;
    private final WalkAttendeeRepository attendeeRepository;
    private final TrailRepository trailRepository;
    private final UserRepository userRepository;

    public WalkService(WalkEventRepository walkRepository, WalkAttendeeRepository attendeeRepository,
                       TrailRepository trailRepository, UserRepository userRepository) {
        this.walkRepository = walkRepository;
        this.attendeeRepository = attendeeRepository;
        this.trailRepository = trailRepository;
        this.userRepository = userRepository;
    }

    /**
     * Creates a SCHEDULED walk with the organiser as its first person going.
     *
     * @param organiserId the logged-in user, from their token
     * @param request the validated walk
     * @return the new walk, as the organiser sees it
     * @throws TrailNotFoundException if there is no such trail
     * @throws ErrorResponseException 401 if the user's account no longer exists
     */
    @Transactional
    public WalkResponse create(long organiserId, CreateWalkRequest request) {
        Trail trail = trailRepository.findById(request.trailId())
                .orElseThrow(() -> new TrailNotFoundException(request.trailId()));
        User organiser = userRepository.findById(organiserId)
                .orElseThrow(() -> new ErrorResponseException(HttpStatus.UNAUTHORIZED));
        Instant now = Instant.now();

        WalkEvent walk = new WalkEvent();
        walk.setTrail(trail);
        walk.setOrganiser(organiser);
        walk.setTitle(request.title().trim());
        walk.setDescription(blankToNull(request.description()));
        walk.setScheduledAt(request.scheduledAt());
        walk.setMeetingPoint(blankToNull(request.meetingPoint()));
        walk.setMaxAttendees(request.maxAttendees());
        walk.setStatus(WalkStatus.SCHEDULED);
        walk.setCreatedAt(now);
        walk = walkRepository.save(walk);

        WalkAttendee going = new WalkAttendee();
        going.setWalk(walk);
        going.setUser(organiser);
        going.setStatus(RsvpStatus.GOING);
        going.setJoinedAt(now);
        attendeeRepository.save(going);

        return toResponse(walk, organiserId);
    }

    /**
     * @param walkId the walk
     * @param callerId the logged-in user, or null for a guest
     * @return the walk, with the caller's own RSVP if they have one; guests
     *         are not told the meeting point. A walk that was removed is returned
     *         without its text
     * @throws WalkNotFoundException if there is no such walk
     */
    @Transactional(readOnly = true)
    public WalkResponse get(long walkId, Long callerId) {
        WalkEvent walk = walkRepository.findById(walkId).orElseThrow(() -> new WalkNotFoundException(walkId));
        return toResponse(walk, callerId);
    }

    private WalkResponse toResponse(WalkEvent walk, Long callerId) {
        long going = attendeeRepository.countByWalkIdAndStatus(walk.getId(), RsvpStatus.GOING);
        long interested = attendeeRepository.countByWalkIdAndStatus(walk.getId(), RsvpStatus.INTERESTED);
        Integer placesLeft = walk.getMaxAttendees() == null ? null
                : (int) Math.max(0, walk.getMaxAttendees() - going);
        RsvpStatus myRsvp = callerId == null ? null
                : attendeeRepository.findByWalkIdAndUserId(walk.getId(), callerId)
                        .map(WalkAttendee::getStatus).orElse(null);
        boolean removed = walk.getStatus() == WalkStatus.REMOVED;
        return new WalkResponse(walk.getId(), walk.getTrail().getId(), walk.getTrail().getName().trim(),
                removed ? REMOVED_TITLE : walk.getTitle(), removed ? null : walk.getDescription(),
                walk.getScheduledAt(), removed || callerId == null ? null : walk.getMeetingPoint(),
                walk.getMaxAttendees(), walk.getStatus(),
                walk.getOrganiser().getDisplayName(), going, interested, placesLeft, myRsvp,
                walk.getOrganiser().getId().equals(callerId));
    }

    private static String blankToNull(String text) {
        return text == null || text.isBlank() ? null : text.trim();
    }
}
