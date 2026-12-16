package com.github.markusbear.trailtrack.walk;

/**
 * One person on a walk's attendee list.
 *
 * @param displayName the person's display name
 * @param status GOING or INTERESTED
 * @param organiser whether they organised the walk
 */
public record AttendeeResponse(String displayName, RsvpStatus status, boolean organiser) {
}
