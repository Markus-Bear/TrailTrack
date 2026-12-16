package com.github.markusbear.trailtrack.walk;

import com.github.markusbear.trailtrack.user.User;
import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.EnumType;
import jakarta.persistence.Enumerated;
import jakarta.persistence.FetchType;
import jakarta.persistence.GeneratedValue;
import jakarta.persistence.GenerationType;
import jakarta.persistence.Id;
import jakarta.persistence.JoinColumn;
import jakarta.persistence.ManyToOne;
import jakarta.persistence.Table;
import jakarta.persistence.UniqueConstraint;
import java.time.Instant;
import lombok.Getter;
import lombok.NoArgsConstructor;
import lombok.Setter;

/**
 * One user's RSVP to a walk. Each user has at most one per walk. Mapped to
 * the walk_attendees table.
 */
@Entity
@Table(name = "walk_attendees",
        uniqueConstraints = @UniqueConstraint(name = "uk_walk_attendees_walk_user",
                columnNames = {"walk_event_id", "user_id"}))
@Getter
@Setter
@NoArgsConstructor
public class WalkAttendee {

    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    @ManyToOne(fetch = FetchType.LAZY, optional = false)
    @JoinColumn(name = "walk_event_id")
    private WalkEvent walk;

    @ManyToOne(fetch = FetchType.LAZY, optional = false)
    @JoinColumn(name = "user_id")
    private User user;

    @Enumerated(EnumType.STRING)
    @Column(nullable = false, length = 20)
    private RsvpStatus status;

    @Column(nullable = false)
    private Instant joinedAt;
}
