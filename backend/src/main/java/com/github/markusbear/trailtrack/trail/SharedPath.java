package com.github.markusbear.trailtrack.trail;

/**
 * Another route that uses part of the same path as a trail.
 *
 * @param trailId the other route's id
 * @param name the other route's name
 * @param lengthKm how much path the two routes share, in kilometres, to one
 *        decimal place
 */
public record SharedPath(long trailId, String name, double lengthKm) {
}
