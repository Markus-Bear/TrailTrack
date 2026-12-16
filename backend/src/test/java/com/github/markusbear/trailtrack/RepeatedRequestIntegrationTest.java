package com.github.markusbear.trailtrack;

import static org.assertj.core.api.Assertions.assertThat;

import com.github.markusbear.trailtrack.report.ConditionType;
import com.github.markusbear.trailtrack.report.ReportService;
import com.github.markusbear.trailtrack.report.Severity;
import com.github.markusbear.trailtrack.report.SubmitReportRequest;
import com.github.markusbear.trailtrack.walk.CreateWalkRequest;
import com.github.markusbear.trailtrack.walk.WalkService;
import java.time.Duration;
import java.time.Instant;
import java.util.ArrayList;
import java.util.Collections;
import java.util.List;
import java.util.UUID;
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

/**
 * Runs against the real database. The rows have to be committed for several
 * transactions to see them, so they are deleted before and after each test
 * instead of rolled back.
 */
@SpringBootTest
@DisplayName("Sending the same thing several times at the same moment")
class RepeatedRequestIntegrationTest {

    private static final int TRAIL_SOURCE_ID = -71;
    private static final String EMAIL = "repeated-request@example.com";
    private static final int TIMES = 6;

    @Autowired
    private JdbcTemplate jdbc;

    @Autowired
    private ReportService reportService;

    @Autowired
    private WalkService walkService;

    private long trailId;
    private long userId;

    @BeforeEach
    void setUp() {
        deleteRows();
        trailId = jdbc.queryForObject("""
                INSERT INTO trails (name, source_trail_id) VALUES ('Repeated Request Loop', ?) RETURNING id
                """, Long.class, TRAIL_SOURCE_ID);
        userId = jdbc.queryForObject("""
                INSERT INTO users (created_at, display_name, email, password_hash, role)
                VALUES (now(), 'Repeater', ?, 'not-a-real-hash', 'HIKER') RETURNING id
                """, Long.class, EMAIL);
    }

    @AfterEach
    void deleteRows() {
        String onTrail = "WHERE trail_id IN (SELECT id FROM trails WHERE source_trail_id = ?)";
        jdbc.update("DELETE FROM condition_reports " + onTrail, TRAIL_SOURCE_ID);
        jdbc.update("DELETE FROM walk_events " + onTrail, TRAIL_SOURCE_ID);
        jdbc.update("DELETE FROM trails WHERE source_trail_id = ?", TRAIL_SOURCE_ID);
        jdbc.update("DELETE FROM users WHERE email = ?", EMAIL);
    }

    private static <T> List<T> atOnce(Callable<T> request) throws Exception {
        CyclicBarrier together = new CyclicBarrier(TIMES);
        Callable<T> attempt = () -> {
            together.await();
            return request.call();
        };
        List<T> results = new ArrayList<>();
        try (ExecutorService threads = Executors.newFixedThreadPool(TIMES)) {
            for (Future<T> answer : threads.invokeAll(Collections.nCopies(TIMES, attempt))) {
                results.add(answer.get());
            }
        }
        return results;
    }

    @Test
    @DisplayName("a report is stored once and every request gets it back")
    void reportIsStoredOnce() throws Exception {
        SubmitReportRequest report = new SubmitReportRequest(ConditionType.MUD, Severity.LOW, null,
                UUID.randomUUID(), null);

        List<ReportService.SubmitResult> results = atOnce(() -> reportService.submit(trailId, userId, report));

        assertThat(results).filteredOn(ReportService.SubmitResult::created).hasSize(1);
        assertThat(results).extracting(result -> result.report().id()).containsOnly(results.getFirst().report().id());
    }

    @Test
    @DisplayName("a walk is created once, with its organiser going once, and every request gets it back")
    void walkIsCreatedOnce() throws Exception {
        CreateWalkRequest walk = new CreateWalkRequest(trailId, "Sunday loop", null,
                Instant.now().plus(Duration.ofDays(3)), null, null, UUID.randomUUID());

        List<WalkService.CreateResult> results = atOnce(() -> walkService.create(userId, walk));

        assertThat(results).filteredOn(WalkService.CreateResult::created).hasSize(1);
        assertThat(results).extracting(result -> result.walk().id()).containsOnly(results.getFirst().walk().id());
        assertThat(results).allSatisfy(result -> assertThat(result.walk().going()).isEqualTo(1));
    }
}
