package com.github.markusbear.trailtrack.walk;

import com.github.markusbear.trailtrack.trail.Trail;
import com.github.markusbear.trailtrack.trail.TrailNotFoundException;
import com.github.markusbear.trailtrack.trail.TrailRepository;
import com.github.markusbear.trailtrack.user.User;
import com.github.markusbear.trailtrack.user.UserRepository;
import com.github.markusbear.trailtrack.web.InvalidFieldException;
import java.time.Instant;
import java.time.ZoneOffset;
import java.util.Optional;
import java.util.UUID;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.transaction.support.TransactionTemplate;
import org.springframework.web.ErrorResponseException;

/**
 * Organising community walks and reading them.
 */
@Service
public class WalkService {

    /** Shown instead of the title of a walk an administrator has removed. */
    static final String REMOVED_TITLE = "Removed walk";
    /** Shown instead of the name of the organiser of a removed walk. */
    static final String REMOVED_ORGANISER = "Hidden";

    private final WalkEventRepository walkRepository;
    private final WalkAttendeeRepository attendeeRepository;
    private final TrailRepository trailRepository;
    private final UserRepository userRepository;
    private final TransactionTemplate transaction;

    public WalkService(WalkEventRepository walkRepository, WalkAttendeeRepository attendeeRepository,
                       TrailRepository trailRepository, UserRepository userRepository,
                       TransactionTemplate transaction) {
        this.walkRepository = walkRepository;
        this.attendeeRepository = attendeeRepository;
        this.trailRepository = trailRepository;
        this.userRepository = userRepository;
        this.transaction = transaction;
    }

    /**
     * Creates a SCHEDULED walk with the organiser as its first person going.
     * If the same user already sent a walk with this clientRef, that walk is
     * returned instead of creating a second one, even if both arrive at the
     * same moment.
     *
     * @param organiserId the logged-in user, from their token
     * @param request the validated walk
     * @return the walk as the organiser sees it, and whether it was newly created
     * @throws TrailNotFoundException if there is no such trail
     * @throws InvalidFieldException if the walk is more than a year ahead
     * @throws ErrorResponseException 409 if another user's walk already uses
     *         the clientRef, or 401 if the user's account no longer exists
     */
    public CreateResult create(long organiserId, CreateWalkRequest request) {
        try {
            return transaction.execute(status -> stored(organiserId, request.clientRef())
                    .orElseGet(() -> store(organiserId, request)));
        } catch (DataIntegrityViolationException e) {
            // The same walk was stored by another request since this one looked for it. The
            // failed transaction cannot read it, so a new one does.
            return transaction.execute(status -> stored(organiserId, request.clientRef())).orElseThrow(() -> e);
        }
    }

    private Optional<CreateResult> stored(long organiserId, UUID clientRef) {
        return walkRepository.findByClientRef(clientRef).map(walk -> {
            if (!walk.getOrganiser().getId().equals(organiserId)) {
                throw new ErrorResponseException(HttpStatus.CONFLICT);
            }
            return new CreateResult(toResponse(walk, organiserId), false);
        });
    }

    private CreateResult store(long organiserId, CreateWalkRequest request) {
        Instant now = Instant.now();
        if (request.scheduledAt().isAfter(now.atOffset(ZoneOffset.UTC).plusYears(1).toInstant())) {
            throw new InvalidFieldException("scheduledAt", "The walk must be within the next year");
        }
        Trail trail = trailRepository.findById(request.trailId())
                .orElseThrow(() -> new TrailNotFoundException(request.trailId()));
        User organiser = userRepository.findById(organiserId)
                .orElseThrow(() -> new ErrorResponseException(HttpStatus.UNAUTHORIZED));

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
        walk.setClientRef(request.clientRef());
        walk = walkRepository.save(walk);

        WalkAttendee going = new WalkAttendee();
        going.setWalk(walk);
        going.setUser(organiser);
        going.setStatus(RsvpStatus.GOING);
        going.setJoinedAt(now);
        attendeeRepository.save(going);

        return new CreateResult(toResponse(walk, organiserId), true);
    }

    /**
     * @param walkId the walk
     * @param callerId the logged-in user, or null for a guest
     * @return the walk, with the caller's own RSVP if they have one; guests
     *         are not told the meeting point. A walk that was removed is returned
     *         without its text or its organiser's name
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
                removed ? REMOVED_ORGANISER : walk.getOrganiser().getDisplayName(), going, interested, placesLeft,
                myRsvp,
                walk.getOrganiser().getId().equals(callerId));
    }

    private static String blankToNull(String text) {
        return text == null || text.isBlank() ? null : text.trim();
    }

    /**
     * @param walk the walk
     * @param created true if it was created by this request, false if it was a retry
     */
    public record CreateResult(WalkResponse walk, boolean created) {
    }
}
