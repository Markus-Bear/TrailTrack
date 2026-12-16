package com.github.markusbear.trailtrack.walk;

import java.time.Instant;

/**
 * One walk in a list of upcoming walks.
 *
 * @param id the walk's id
 * @param trailId the trail it is on
 * @param trailName the trail's name
 * @param title the walk's name
 * @param scheduledAt when it starts
 * @param organiserName the organiser's display name
 * @param going how many people are going, including the organiser
 * @param placesLeft how many more can go, or null for no limit
 * @param distanceKm how far the trail's start is from the given position,
 *        or null when no position was given
 */
public record WalkSummary(Long id, Long trailId, String trailName, String title, Instant scheduledAt,
                          String organiserName, long going, Integer placesLeft, Double distanceKm) {
}
