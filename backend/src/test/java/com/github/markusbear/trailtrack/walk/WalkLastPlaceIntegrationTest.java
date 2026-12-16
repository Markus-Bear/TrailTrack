package com.github.markusbear.trailtrack.walk;

import static org.assertj.core.api.Assertions.assertThat;

import java.util.ArrayList;
import java.util.List;
import java.util.concurrent.Callable;
import java.util.concurrent.CyclicBarrier;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.Future;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.web.ErrorResponseException;

/**
 * Runs against the real database. The rows have to be committed for several
 * transactions to see them, so they are deleted before and after the test
 * instead of rolled back.
 */
@SpringBootTest
@DisplayName("Taking the last place on a walk at the same time")
class WalkLastPlaceIntegrationTest {

    private static final int TRAIL_SOURCE_ID = -61;
    private static final String EMAILS = "last-place-%@example.com";
    private static final int WALKERS = 6;

    @Autowired
    private JdbcTemplate jdbc;

    @Autowired
    private WalkRsvpService rsvpService;

    private final List<Long> walkers = new ArrayList<>();
    private long walkId;

    private long user(String name) {
        return jdbc.queryForObject("""
                INSERT INTO users (created_at, display_name, email, password_hash, role)
                VALUES (now(), ?, ?, 'not-a-real-hash', 'HIKER') RETURNING id
                """, Long.class, name, "last-place-" + name + "@example.com");
    }

    @BeforeEach
    void setUp() {
        deleteRows();
        long trailId = jdbc.queryForObject("""
                INSERT INTO trails (name, source_trail_id) VALUES ('Last Place Loop', ?) RETURNING id
                """, Long.class, TRAIL_SOURCE_ID);
        long organiser = user("organiser");
        walkId = jdbc.queryForObject("""
                INSERT INTO walk_events (trail_id, organiser_id, title, scheduled_at, max_attendees, status, created_at,
                                         client_ref)
                VALUES (?, ?, 'One place left', now() + interval '3 days', 2, 'SCHEDULED', now(), gen_random_uuid())
                RETURNING id
                """, Long.class, trailId, organiser);
        jdbc.update("""
                INSERT INTO walk_attendees (walk_event_id, user_id, status, joined_at) VALUES (?, ?, 'GOING', now())
                """, walkId, organiser);
        for (int i = 0; i < WALKERS; i++) {
            walkers.add(user("walker" + i));
        }
    }

    @AfterEach
    void deleteRows() {
        jdbc.update("""
                DELETE FROM walk_events WHERE trail_id IN (SELECT id FROM trails WHERE source_trail_id = ?)
                """, TRAIL_SOURCE_ID);
        jdbc.update("DELETE FROM trails WHERE source_trail_id = ?", TRAIL_SOURCE_ID);
        jdbc.update("DELETE FROM users WHERE email LIKE ?", EMAILS);
    }

    @Test
    @DisplayName("exactly one of several people gets it and the rest are told the walk is full")
    void onlyOneGetsTheLastPlace() throws Exception {
        CyclicBarrier together = new CyclicBarrier(WALKERS);
        List<Callable<Integer>> attempts = new ArrayList<>();
        for (long walker : walkers) {
            attempts.add(() -> {
                together.await();
                try {
                    rsvpService.respond(walkId, walker, RsvpStatus.GOING);
                    return 200;
                } catch (ErrorResponseException e) {
                    return e.getStatusCode().value();
                }
            });
        }

        List<Integer> results = new ArrayList<>();
        try (ExecutorService threads = Executors.newFixedThreadPool(WALKERS)) {
            for (Future<Integer> attempt : threads.invokeAll(attempts)) {
                results.add(attempt.get());
            }
        }

        assertThat(results).containsOnly(200, 409).containsOnlyOnce(200);
        assertThat(jdbc.queryForObject("""
                SELECT count(*) FROM walk_attendees WHERE walk_event_id = ? AND status = 'GOING'
                """, Integer.class, walkId)).isEqualTo(2);
    }
}
