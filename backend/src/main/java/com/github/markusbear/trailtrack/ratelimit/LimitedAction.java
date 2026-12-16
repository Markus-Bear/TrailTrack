package com.github.markusbear.trailtrack.ratelimit;

/**
 * Something a client can only do so many times in a while.
 */
public enum LimitedAction {
    REGISTER,
    LOGIN,
    REPORT,
    CREATE_WALK,
    RSVP
}
