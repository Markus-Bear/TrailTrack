package com.github.markusbear.trailtrack.walk;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyLong;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import com.github.markusbear.trailtrack.user.User;
import com.github.markusbear.trailtrack.user.UserRepository;
import java.time.Duration;
import java.time.Instant;
import java.util.List;
import java.util.Optional;
import org.assertj.core.api.ThrowableAssert.ThrowingCallable;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.web.ErrorResponseException;

@DisplayName("WalkRsvpService")
class WalkRsvpServiceTest {

    private static final long WALK = 70;
    private static final long ORGANISER = 5;
    private static final long WALKER = 6;

    private WalkEventRepository walks;
    private WalkAttendeeRepository attendees;
    private WalkRsvpService service;
    private WalkEvent walk;

    @BeforeEach
    void setUp() {
        walks = mock(WalkEventRepository.class);
        attendees = mock(WalkAttendeeRepository.class);
        UserRepository users = mock(UserRepository.class);
        service = new WalkRsvpService(walks, attendees, users, mock(WalkService.class));

        walk = new WalkEvent();
        walk.setId(WALK);
        walk.setOrganiser(user(ORGANISER, "Mary"));
        walk.setScheduledAt(Instant.now().plus(Duration.ofDays(2)));
        walk.setMaxAttendees(2);
        walk.setStatus(WalkStatus.SCHEDULED);
        when(walks.findByIdForUpdate(WALK)).thenReturn(Optional.of(walk));
        when(walks.findById(WALK)).thenReturn(Optional.of(walk));
        when(users.findById(WALKER)).thenReturn(Optional.of(user(WALKER, "Tom")));
    }

    private static User user(long id, String name) {
        User user = new User();
        user.setId(id);
        user.setDisplayName(name);
        return user;
    }

    private static WalkAttendee rsvp(User user, RsvpStatus status, Instant joinedAt) {
        WalkAttendee rsvp = new WalkAttendee();
        rsvp.setUser(user);
        rsvp.setStatus(status);
        rsvp.setJoinedAt(joinedAt);
        return rsvp;
    }

    private static void assertStatus(int status, String detail, ThrowingCallable call) {
        assertThatThrownBy(call).isInstanceOfSatisfying(ErrorResponseException.class, e -> {
            assertThat(e.getStatusCode().value()).isEqualTo(status);
            assertThat(e.getBody().getDetail()).isEqualTo(detail);
        });
    }

    @Test
    @DisplayName("a full walk refuses another person going, but still accepts interest")
    void fullWalkRefusesGoing() {
        when(attendees.countByWalkIdAndStatus(WALK, RsvpStatus.GOING)).thenReturn(2L);

        assertStatus(409, "This walk is full", () -> service.respond(WALK, WALKER, RsvpStatus.GOING));
        verify(attendees, never()).save(any());

        service.respond(WALK, WALKER, RsvpStatus.INTERESTED);
        verify(attendees).save(any());
    }

    @Test
    @DisplayName("someone already going to a full walk can confirm again and keeps their place in the order")
    void alreadyGoingIsNotRefused() {
        Instant joined = Instant.parse("2026-12-01T10:00:00Z");
        WalkAttendee going = rsvp(user(WALKER, "Tom"), RsvpStatus.GOING, joined);
        when(attendees.countByWalkIdAndStatus(WALK, RsvpStatus.GOING)).thenReturn(2L);
        when(attendees.findByWalkIdAndUserId(WALK, WALKER)).thenReturn(Optional.of(going));

        service.respond(WALK, WALKER, RsvpStatus.GOING);

        assertThat(going.getStatus()).isEqualTo(RsvpStatus.GOING);
        assertThat(going.getJoinedAt()).isEqualTo(joined);
    }

    @Test
    @DisplayName("cancelled walks and walks that have started cannot be joined")
    void cancelledAndPastWalksCannotBeJoined() {
        walk.setStatus(WalkStatus.CANCELLED);
        assertStatus(409, "This walk has been cancelled", () -> service.respond(WALK, WALKER, RsvpStatus.GOING));

        walk.setStatus(WalkStatus.SCHEDULED);
        walk.setScheduledAt(Instant.now().minusSeconds(60));
        assertStatus(409, "This walk has already started",
                () -> service.respond(WALK, WALKER, RsvpStatus.INTERESTED));
        verify(attendees, never()).save(any());
    }

    @Test
    @DisplayName("the organiser cannot leave their own walk or become only interested")
    void organiserCannotLeave() {
        String reason = "Organisers cannot leave their own walk, only cancel it";

        assertStatus(409, reason, () -> service.leave(WALK, ORGANISER));
        assertStatus(409, reason, () -> service.respond(WALK, ORGANISER, RsvpStatus.INTERESTED));
    }

    @Test
    @DisplayName("the attendee list puts people going before people interested, each in the order they joined")
    void attendeeListOrder() {
        Instant start = Instant.parse("2026-12-01T10:00:00Z");
        when(attendees.findComing(WALK)).thenReturn(List.of(
                rsvp(user(7, "Ann"), RsvpStatus.INTERESTED, start.plusSeconds(1)),
                rsvp(user(WALKER, "Tom"), RsvpStatus.GOING, start.plusSeconds(2)),
                rsvp(walk.getOrganiser(), RsvpStatus.GOING, start)));

        assertThat(service.attendees(WALK, WALKER)).containsExactly(
                new AttendeeResponse("Mary", RsvpStatus.GOING, true),
                new AttendeeResponse("Tom", RsvpStatus.GOING, false),
                new AttendeeResponse("Ann", RsvpStatus.INTERESTED, false));
    }

    @Test
    @DisplayName("a walk that has started cannot be cancelled and cancelling twice changes nothing")
    void cancelRules() {
        walk.setStatus(WalkStatus.CANCELLED);
        service.cancel(WALK, ORGANISER);
        verify(walks, never()).save(any());

        walk.setStatus(WalkStatus.SCHEDULED);
        walk.setScheduledAt(Instant.now().minusSeconds(60));
        assertStatus(409, "This walk has already started", () -> service.cancel(WALK, ORGANISER));
    }

    @Test
    @DisplayName("an unknown walk is reported as not found")
    void unknownWalkIsNotFound() {
        when(walks.findByIdForUpdate(anyLong())).thenReturn(Optional.empty());

        assertThatThrownBy(() -> service.respond(404, WALKER, RsvpStatus.GOING))
                .isInstanceOf(WalkNotFoundException.class);
        assertThatThrownBy(() -> service.cancel(404, WALKER)).isInstanceOf(WalkNotFoundException.class);
        assertThatThrownBy(() -> service.attendees(404, WALKER)).isInstanceOf(WalkNotFoundException.class);
    }
}
