package com.github.markusbear.trailtrack.ratelimit;

/**
 * Something a client can only do so many times in a while.
 */
public enum LimitedAction {
    REGISTER(true),
    LOGIN(true),
    REPORT(false),
    VOTE(false),
    CREATE_WALK(false),
    RSVP(false);

    private final boolean byAddress;

    LimitedAction(boolean byAddress) {
        this.byAddress = byAddress;
    }

    /**
     * @return whether this is counted by network address even when the client
     *         is logged in, because every new account would otherwise bring a
     *         limit of its own
     */
    public boolean isByAddress() {
        return byAddress;
    }
}
