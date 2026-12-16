package com.github.markusbear.trailtrack.walk;

import com.github.markusbear.trailtrack.trail.Trail;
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
import java.time.Instant;
import java.util.UUID;
import lombok.Getter;
import lombok.NoArgsConstructor;
import lombok.Setter;

/**
 * A group walk on a trail at a set time, organised by a user. Mapped to the
 * walk_events table.
 */
@Entity
@Table(name = "walk_events")
@Getter
@Setter
@NoArgsConstructor
public class WalkEvent {

    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    @ManyToOne(fetch = FetchType.LAZY, optional = false)
    @JoinColumn(name = "trail_id")
    private Trail trail;

    @ManyToOne(fetch = FetchType.LAZY, optional = false)
    @JoinColumn(name = "organiser_id")
    private User organiser;

    @Column(nullable = false, length = 100)
    private String title;

    @Column(length = 1000)
    private String description;

    @Column(nullable = false)
    private Instant scheduledAt;

    /** Where walkers meet, e.g. "Glenbarrow car park"; null if not given. */
    @Column(length = 200)
    private String meetingPoint;

    /** The most people who can go, including the organiser; null for no limit. */
    private Integer maxAttendees;

    @Enumerated(EnumType.STRING)
    @Column(nullable = false, length = 20)
    private WalkStatus status;

    @Column(nullable = false)
    private Instant createdAt;

    /**
     * Created by the app for each walk, so one sent again after a dropped
     * connection is recognised and not stored twice.
     */
    @Column(nullable = false, unique = true)
    private UUID clientRef;
}
