package com.github.markusbear.trailtrack.walk;

import java.util.List;
import java.util.Optional;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

/**
 * Database access for WalkAttendee entities.
 */
public interface WalkAttendeeRepository extends JpaRepository<WalkAttendee, Long> {

    /**
     * @param walkId the walk
     * @param userId the user
     * @return the user's RSVP to the walk, if they have one
     */
    Optional<WalkAttendee> findByWalkIdAndUserId(long walkId, long userId);

    /**
     * @param walkId the walk
     * @param status the RSVP status to count
     * @return how many users have that status on the walk
     */
    long countByWalkIdAndStatus(long walkId, RsvpStatus status);

    /**
     * @param walkId the walk
     * @return the RSVPs that are GOING or INTERESTED, with their users loaded
     */
    @Query("SELECT a FROM WalkAttendee a JOIN FETCH a.user WHERE a.walk.id = :walkId AND a.status <> CANCELLED")
    List<WalkAttendee> findComing(@Param("walkId") long walkId);
}
