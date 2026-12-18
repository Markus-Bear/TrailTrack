package com.github.markusbear.trailtrack.walk;

import jakarta.validation.constraints.Future;
import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;
import java.time.Instant;
import java.util.UUID;

/**
 * Body of a request to organise a walk.
 *
 * @param trailId the trail the walk is on
 * @param title a short name for the walk, up to 100 characters
 * @param description optional, up to 1000 characters
 * @param scheduledAt when the walk starts; must be in the future and at most a year ahead
 * @param meetingPoint where walkers meet, up to 200 characters
 * @param maxAttendees optional limit including the organiser, at least 2
 * @param clientRef a UUID the app creates once per walk
 */
public record CreateWalkRequest(
        @NotNull(message = "Trail is required")
        Long trailId,

        @NotBlank(message = "Title is required")
        @Size(max = 100, message = "Title must be at most 100 characters")
        String title,

        @Size(max = 1000, message = "Description must be at most 1000 characters")
        String description,

        @NotNull(message = "Date and time are required")
        @Future(message = "The walk must be in the future")
        Instant scheduledAt,

        @NotBlank(message = "Meeting point is required")
        @Size(max = 200, message = "Meeting point must be at most 200 characters")
        String meetingPoint,

        @Min(value = 2, message = "A walk needs room for at least 2 people")
        Integer maxAttendees,

        @NotNull(message = "Client reference is required")
        UUID clientRef) {
}
