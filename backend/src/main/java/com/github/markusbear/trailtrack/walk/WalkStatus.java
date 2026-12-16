package com.github.markusbear.trailtrack.walk;

/**
 * Where a community walk stands. A CANCELLED walk was called off by its
 * organiser and can still be read; a REMOVED one was taken down by an
 * administrator and its text is hidden.
 */
public enum WalkStatus {
    SCHEDULED,
    CANCELLED,
    COMPLETED,
    REMOVED
}
