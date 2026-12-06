package com.github.markusbear.trailtrack.walk;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyLong;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import com.github.markusbear.trailtrack.trail.Trail;
import com.github.markusbear.trailtrack.trail.TrailNotFoundException;
import com.github.markusbear.trailtrack.trail.TrailRepository;
import com.github.markusbear.trailtrack.user.User;
import com.github.markusbear.trailtrack.user.UserRepository;
import java.time.Duration;
import java.time.Instant;
import java.util.Optional;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;

@DisplayName("WalkService")
class WalkServiceTest {

    private static final Instant SATURDAY = Instant.now().plus(Duration.ofDays(3));

    private WalkEventRepository walks;
    private WalkAttendeeRepository attendees;
    private TrailRepository trails;
    private WalkService service;
    private Trail trail;
    private User organiser;

    @BeforeEach
    void setUp() {
        walks = mock(WalkEventRepository.class);
        attendees = mock(WalkAttendeeRepository.class);
        trails = mock(TrailRepository.class);
        UserRepository users = mock(UserRepository.class);
        service = new WalkService(walks, attendees, trails, users);

        trail = new Trail();
        trail.setId(9L);
        trail.setName("Glenbarrow - Waterfall Loop ");
        organiser = new User();
        organiser.setId(5L);
        organiser.setDisplayName("Mary");
        when(trails.findById(9L)).thenReturn(Optional.of(trail));
        when(users.findById(5L)).thenReturn(Optional.of(organiser));
        when(walks.save(any())).thenAnswer(call -> {
            WalkEvent saved = call.getArgument(0);
            saved.setId(70L);
            return saved;
        });
    }

    private WalkEvent stored(Integer maxAttendees) {
        WalkEvent walk = new WalkEvent();
        walk.setId(70L);
        walk.setTrail(trail);
        walk.setOrganiser(organiser);
        walk.setTitle("Saturday waterfall walk");
        walk.setScheduledAt(SATURDAY);
        walk.setMaxAttendees(maxAttendees);
        walk.setStatus(WalkStatus.SCHEDULED);
        walk.setCreatedAt(Instant.now());
        return walk;
    }

    @Test
    @DisplayName("creates a scheduled walk with the organiser going, and trims the text")
    void createsScheduledWalkWithOrganiserGoing() {
        when(attendees.countByWalkIdAndStatus(70L, RsvpStatus.GOING)).thenReturn(1L);
        when(attendees.findByWalkIdAndUserId(70L, 5L)).thenAnswer(call -> {
            WalkAttendee rsvp = new WalkAttendee();
            rsvp.setStatus(RsvpStatus.GOING);
            return Optional.of(rsvp);
        });

        WalkResponse walk = service.create(5L, new CreateWalkRequest(9L, " Saturday waterfall walk ", "  ",
                SATURDAY, " Glenbarrow car park ", 12));

        ArgumentCaptor<WalkEvent> savedWalk = ArgumentCaptor.forClass(WalkEvent.class);
        verify(walks).save(savedWalk.capture());
        assertThat(savedWalk.getValue().getStatus()).isEqualTo(WalkStatus.SCHEDULED);
        assertThat(savedWalk.getValue().getTitle()).isEqualTo("Saturday waterfall walk");
        assertThat(savedWalk.getValue().getDescription()).isNull();
        assertThat(savedWalk.getValue().getMeetingPoint()).isEqualTo("Glenbarrow car park");

        ArgumentCaptor<WalkAttendee> savedRsvp = ArgumentCaptor.forClass(WalkAttendee.class);
        verify(attendees).save(savedRsvp.capture());
        assertThat(savedRsvp.getValue().getUser()).isSameAs(organiser);
        assertThat(savedRsvp.getValue().getStatus()).isEqualTo(RsvpStatus.GOING);

        assertThat(walk.trailName()).isEqualTo("Glenbarrow - Waterfall Loop");
        assertThat(walk.organiserName()).isEqualTo("Mary");
        assertThat(walk.going()).isEqualTo(1);
        assertThat(walk.placesLeft()).isEqualTo(11);
        assertThat(walk.myRsvp()).isEqualTo(RsvpStatus.GOING);
        assertThat(walk.organisedByMe()).isTrue();
    }

    @Test
    @DisplayName("a walk on an unknown trail is rejected and nothing is stored")
    void unknownTrailIsRejected() {
        assertThatThrownBy(() -> service.create(5L,
                new CreateWalkRequest(404L, "Walk", null, SATURDAY, null, null)))
                .isInstanceOf(TrailNotFoundException.class);
        verify(walks, never()).save(any());
    }

    @Test
    @DisplayName("a guest sees the counts but no RSVP, and a walk with no limit has no places left figure")
    void guestSeesCountsOnly() {
        when(walks.findById(70L)).thenReturn(Optional.of(stored(null)));
        when(attendees.countByWalkIdAndStatus(70L, RsvpStatus.GOING)).thenReturn(4L);
        when(attendees.countByWalkIdAndStatus(70L, RsvpStatus.INTERESTED)).thenReturn(2L);

        WalkResponse walk = service.get(70L, null);

        assertThat(walk.going()).isEqualTo(4);
        assertThat(walk.interested()).isEqualTo(2);
        assertThat(walk.placesLeft()).isNull();
        assertThat(walk.myRsvp()).isNull();
        assertThat(walk.organisedByMe()).isFalse();
        verify(attendees, never()).findByWalkIdAndUserId(anyLong(), anyLong());
    }

    @Test
    @DisplayName("places left never goes below zero")
    void placesLeftNeverNegative() {
        when(walks.findById(70L)).thenReturn(Optional.of(stored(3)));
        when(attendees.countByWalkIdAndStatus(70L, RsvpStatus.GOING)).thenReturn(4L);
        when(attendees.findByWalkIdAndUserId(eq(70L), anyLong())).thenReturn(Optional.empty());

        assertThat(service.get(70L, 8L).placesLeft()).isZero();
    }

    @Test
    @DisplayName("an unknown walk is reported as not found")
    void unknownWalkIsNotFound() {
        when(walks.findById(anyLong())).thenReturn(Optional.empty());

        assertThatThrownBy(() -> service.get(404L, null)).isInstanceOf(WalkNotFoundException.class);
    }
}
