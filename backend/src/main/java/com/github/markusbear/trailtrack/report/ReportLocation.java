package com.github.markusbear.trailtrack.report;

import jakarta.validation.constraints.DecimalMax;
import jakarta.validation.constraints.DecimalMin;
import jakarta.validation.constraints.NotNull;

/**
 * A position in WGS84 degrees: where on a trail a reported problem is.
 *
 * @param latitude degrees north, -90 to 90
 * @param longitude degrees east, -180 to 180
 */
public record ReportLocation(
        @NotNull(message = "Latitude is required")
        @DecimalMin(value = "-90", message = "Latitude must be between -90 and 90")
        @DecimalMax(value = "90", message = "Latitude must be between -90 and 90")
        Double latitude,

        @NotNull(message = "Longitude is required")
        @DecimalMin(value = "-180", message = "Longitude must be between -180 and 180")
        @DecimalMax(value = "180", message = "Longitude must be between -180 and 180")
        Double longitude) {

    private static final double EARTH_RADIUS_METRES = 6_371_000;

    /**
     * @param other another position
     * @return the distance to it in a straight line
     */
    public double metresTo(ReportLocation other) {
        double lat1 = Math.toRadians(latitude);
        double lat2 = Math.toRadians(other.latitude);
        double halfNorth = Math.sin((lat2 - lat1) / 2);
        double halfEast = Math.sin(Math.toRadians(other.longitude - longitude) / 2);
        double a = halfNorth * halfNorth + Math.cos(lat1) * Math.cos(lat2) * halfEast * halfEast;
        return 2 * EARTH_RADIUS_METRES * Math.asin(Math.sqrt(a));
    }
}
