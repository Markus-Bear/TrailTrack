package com.github.markusbear.trailtrack.walk;

import com.github.markusbear.trailtrack.user.User;
import com.github.markusbear.trailtrack.user.UserRepository;
import java.time.Instant;
import java.util.Comparator;
import java.util.List;
import org.springframework.http.HttpStatus;
import org.springframework.http.ProblemDetail;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.ErrorResponseException;

/**
 * Joining and leaving walks, seeing who is coming and cancelling a walk.
 */
@Service
public class WalkRsvpService {

    private final WalkEventRepository walkRepository;
    private final WalkAttendeeRepository attendeeRepository;
    private final UserRepository userRepository;
    private final WalkService walkService;

    public WalkRsvpService(WalkEventRepository walkRepository, WalkAttendeeRepository attendeeRepository,
                           UserRepository userRepository, WalkService walkService) {
        this.walkRepository = walkRepository;
        this.attendeeRepository = attendeeRepository;
        this.userRepository = userRepository;
        this.walkService = walkService;
    }

    /**
     * Sets a user's answer to a walk, replacing any earlier answer.
     *
     * @param walkId the walk
     * @param userId the logged-in user, from their token
     * @param status GOING or INTERESTED
     * @return the walk, as the user now sees it
     * @throws WalkNotFoundException if there is no such walk
     * @throws ErrorResponseException 409 if the walk is cancelled or
     *         removed, has started or is full, or if the organiser tries to stop going;
     *         401 if the user's account no longer exists
     */
    @Transactional
    public WalkResponse respond(long walkId, long userId, RsvpStatus status) {
        WalkEvent walk = lock(walkId);
        requireUpcoming(walk);
        if (isOrganiser(walk, userId) && status != RsvpStatus.GOING) {
            throw organiserCannotLeave();
        }
        WalkAttendee rsvp = attendeeRepository.findByWalkIdAndUserId(walkId, userId).orElse(null);
        boolean alreadyGoing = rsvp != null && rsvp.getStatus() == RsvpStatus.GOING;
        if (status == RsvpStatus.GOING && !alreadyGoing && isFull(walk)) {
            throw error(HttpStatus.CONFLICT, "This walk is full");
        }

        if (rsvp == null) {
            User user = userRepository.findById(userId)
                    .orElseThrow(() -> new ErrorResponseException(HttpStatus.UNAUTHORIZED));
            rsvp = new WalkAttendee();
            rsvp.setWalk(walk);
            rsvp.setUser(user);
        }
        if (rsvp.getStatus() == null || rsvp.getStatus() == RsvpStatus.CANCELLED) {
            rsvp.setJoinedAt(Instant.now());
        }
        rsvp.setStatus(status);
        attendeeRepository.save(rsvp);
        return walkService.get(walkId, userId);
    }

    /**
     * Cancels a user's answer to a walk. Does nothing if they have none.
     *
     * @param walkId the walk
     * @param userId the logged-in user, from their token
     * @return the walk, as the user now sees it
     * @throws WalkNotFoundException if there is no such walk
     * @throws ErrorResponseException 409 if the user is the organiser
     */
    @Transactional
    public WalkResponse leave(long walkId, long userId) {
        WalkEvent walk = lock(walkId);
        if (isOrganiser(walk, userId)) {
            throw organiserCannotLeave();
        }
        attendeeRepository.findByWalkIdAndUserId(walkId, userId).ifPresent(rsvp -> {
            rsvp.setStatus(RsvpStatus.CANCELLED);
            attendeeRepository.save(rsvp);
        });
        return walkService.get(walkId, userId);
    }

    /**
     * Who is going or interested. Only the organiser and people who are
     * going can see it. Nobody can once the walk is removed.
     *
     * @param walkId the walk
     * @param userId the logged-in user, from their token
     * @return the people going, then the people interested, each in the
     *         order they joined
     * @throws WalkNotFoundException if there is no such walk
     * @throws ErrorResponseException 403 if the user is not going, or 409 if
     *         the walk has been removed
     */
    @Transactional(readOnly = true)
    public List<AttendeeResponse> attendees(long walkId, long userId) {
        WalkEvent walk = walkRepository.findById(walkId).orElseThrow(() -> new WalkNotFoundException(walkId));
        if (walk.getStatus() == WalkStatus.REMOVED) {
            throw removed();
        }
        List<WalkAttendee> attendees = attendeeRepository.findComing(walkId);
        boolean going = attendees.stream()
                .anyMatch(rsvp -> rsvp.getStatus() == RsvpStatus.GOING && rsvp.getUser().getId() == userId);
        if (!going && !isOrganiser(walk, userId)) {
            throw error(HttpStatus.FORBIDDEN, "Only people going on this walk can see who else is");
        }
        return attendees.stream()
                .sorted(Comparator.comparing(WalkAttendee::getStatus).thenComparing(WalkAttendee::getJoinedAt))
                .map(rsvp -> new AttendeeResponse(rsvp.getUser().getDisplayName(), rsvp.getStatus(),
                        isOrganiser(walk, rsvp.getUser().getId())))
                .toList();
    }

    /**
     * Cancels a walk, keeping everyone's answers. Does nothing if it is
     * already cancelled.
     *
     * @param walkId the walk
     * @param userId the logged-in user, from their token
     * @return the cancelled walk
     * @throws WalkNotFoundException if there is no such walk
     * @throws ErrorResponseException 403 if the user is not the organiser, or
     *         409 if the walk has started or been removed
     */
    @Transactional
    public WalkResponse cancel(long walkId, long userId) {
        WalkEvent walk = lock(walkId);
        if (!isOrganiser(walk, userId)) {
            throw error(HttpStatus.FORBIDDEN, "Only the organiser can cancel this walk");
        }
        if (walk.getStatus() != WalkStatus.CANCELLED) {
            requireUpcoming(walk);
            walk.setStatus(WalkStatus.CANCELLED);
            walkRepository.save(walk);
        }
        return walkService.get(walkId, userId);
    }

    // Answers to one walk are handled one at a time, so two people cannot both take the last place.
    private WalkEvent lock(long walkId) {
        return walkRepository.findByIdForUpdate(walkId).orElseThrow(() -> new WalkNotFoundException(walkId));
    }

    private boolean isFull(WalkEvent walk) {
        return walk.getMaxAttendees() != null
                && attendeeRepository.countByWalkIdAndStatus(walk.getId(), RsvpStatus.GOING)
                        >= walk.getMaxAttendees();
    }

    private static void requireUpcoming(WalkEvent walk) {
        if (walk.getStatus() == WalkStatus.CANCELLED) {
            throw error(HttpStatus.CONFLICT, "This walk has been cancelled");
        }
        if (walk.getStatus() == WalkStatus.REMOVED) {
            throw removed();
        }
        if (walk.getStatus() == WalkStatus.COMPLETED || !walk.getScheduledAt().isAfter(Instant.now())) {
            throw error(HttpStatus.CONFLICT, "This walk has already started");
        }
    }

    private static boolean isOrganiser(WalkEvent walk, long userId) {
        return walk.getOrganiser().getId() == userId;
    }

    private static ErrorResponseException removed() {
        return error(HttpStatus.CONFLICT, "This walk has been removed");
    }

    private static ErrorResponseException organiserCannotLeave() {
        return error(HttpStatus.CONFLICT, "Organisers cannot leave their own walk, only cancel it");
    }

    private static ErrorResponseException error(HttpStatus status, String detail) {
        return new ErrorResponseException(status, ProblemDetail.forStatusAndDetail(status, detail), null);
    }
}
