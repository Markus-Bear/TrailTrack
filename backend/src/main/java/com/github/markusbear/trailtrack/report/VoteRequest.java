package com.github.markusbear.trailtrack.report;

import jakarta.validation.constraints.NotNull;

/**
 * Body of an answer to whether a reported problem is still there.
 *
 * @param stillThere true if it is, false if it is gone
 */
public record VoteRequest(@NotNull(message = "Say whether it is still there") Boolean stillThere) {
}
