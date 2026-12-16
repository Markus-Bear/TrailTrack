package com.github.markusbear.trailtrack.walk;

import java.time.Instant;

/**
 * A walk as returned by the API. It says how many people are coming, but
 * never who.
 *
 * @param id the walk's id
 * @param trailId the trail it is on
 * @param trailName the trail's name
 * @param title the walk's name, or "Removed walk" if it was removed
 * @param description more about the walk, or null
 * @param scheduledAt when it starts
 * @param meetingPoint where to meet, or null if not given or the caller is not logged in
 * @param maxAttendees the most people who can go, or null for no limit
 * @param status SCHEDULED, CANCELLED, COMPLETED or REMOVED
 * @param organiserName the organiser's display name, or "Hidden" if the walk was removed
 * @param going how many people are going, including the organiser
 * @param interested how many people are interested
 * @param placesLeft how many more can go, or null for no limit
 * @param myRsvp the caller's own RSVP, or null if they have none or are not logged in
 * @param organisedByMe whether the caller organised the walk
 */
public record WalkResponse(Long id, Long trailId, String trailName, String title, String description,
                           Instant scheduledAt, String meetingPoint, Integer maxAttendees, WalkStatus status,
                           String organiserName, long going, long interested, Integer placesLeft,
                           RsvpStatus myRsvp, boolean organisedByMe) {
}
