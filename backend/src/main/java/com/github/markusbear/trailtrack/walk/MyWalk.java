package com.github.markusbear.trailtrack.walk;

import java.time.Instant;

/**
 * One walk in the list of walks a user is coming to or organises.
 *
 * @param id the walk's id
 * @param trailId the trail it is on
 * @param trailName the trail's name
 * @param title the walk's name, or "Removed walk" if it was removed
 * @param scheduledAt when it starts
 * @param status SCHEDULED, CANCELLED, COMPLETED or REMOVED
 * @param organiserName the organiser's display name, or "Hidden" if the walk was removed
 * @param going how many people are going, including the organiser
 * @param placesLeft how many more can go, or null for no limit
 * @param myRsvp the user's answer, GOING or INTERESTED
 * @param organisedByMe whether the user organised the walk
 */
public record MyWalk(Long id, Long trailId, String trailName, String title, Instant scheduledAt,
                     WalkStatus status, String organiserName, long going, Integer placesLeft,
                     RsvpStatus myRsvp, boolean organisedByMe) {
}
