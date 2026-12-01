package com.github.markusbear.trailtrack.trail;

/**
 * The point on a trail nearest to a given position.
 */
public interface SnappedPoint {

    /** @return the point's latitude */
    Double getLatitude();

    /** @return the point's longitude */
    Double getLongitude();

    /** @return how far the given position is from the trail, in metres */
    Double getDistanceMetres();
}
