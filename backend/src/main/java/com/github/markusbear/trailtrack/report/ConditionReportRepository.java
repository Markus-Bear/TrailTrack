package com.github.markusbear.trailtrack.report;

import java.time.Instant;
import java.util.Collection;
import java.util.List;
import java.util.Optional;
import java.util.UUID;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

/**
 * Database access for ConditionReport entities.
 */
public interface ConditionReportRepository extends JpaRepository<ConditionReport, Long> {

    /**
     * @param clientRef the reference the app created for the report
     * @return the report already stored with that reference, if any
     */
    Optional<ConditionReport> findByClientRef(UUID clientRef);

    /**
     * @param trailIds the trails, must not be empty
     * @param since only reports received at or after this time
     * @param hidden a status whose reports are left out, e.g. REMOVED
     * @return the trails' reports, newest first
     */
    @Query("""
            SELECT r FROM ConditionReport r
            WHERE r.trail.id IN :trailIds AND r.reportedAt >= :since AND r.status <> :hidden
            ORDER BY r.reportedAt DESC
            """)
    List<ConditionReport> findRecentForTrails(@Param("trailIds") Collection<Long> trailIds,
                                              @Param("since") Instant since, @Param("hidden") ReportStatus hidden);

    /**
     * Finds the reports of other routes that apply to the given trails: those
     * with a location on path the trail shares with the route. CLEAR reports
     * are left out, as they describe the whole of the other route, and so are
     * reports from before the newest CLEAR on the route they were made on.
     *
     * @param trailIds the trails, must not be empty
     * @param since only reports received at or after this time
     * @param hidden the name of a status whose reports are left out, e.g. REMOVED
     * @return each trail with each report that applies to it, in no particular order
     */
    @Query(value = """
            SELECT DISTINCT mine.trail_id AS "trailId", r.id AS "reportId"
            FROM condition_reports r
            JOIN trail_segment_routes theirs ON theirs.trail_id = r.trail_id
            JOIN trail_segment_routes mine
              ON mine.segment_id = theirs.segment_id AND mine.trail_id <> r.trail_id
            JOIN trail_segments s ON s.id = mine.segment_id
            WHERE mine.trail_id IN (:trailIds) AND r.hazard_location IS NOT NULL
              AND r.reported_at >= :since AND r.status <> :hidden AND r.condition_type <> 'CLEAR'
              AND ST_DWithin(s.geom::geography, r.hazard_location::geography, 10)
              AND NOT EXISTS (SELECT 1 FROM condition_reports clear
                              WHERE clear.trail_id = r.trail_id AND clear.condition_type = 'CLEAR'
                                AND clear.status <> :hidden AND clear.reported_at > r.reported_at)
            """, nativeQuery = true)
    List<SharedReportRow> findLocatedOnSharedPaths(@Param("trailIds") Collection<Long> trailIds,
                                                   @Param("since") Instant since, @Param("hidden") String hidden);
}
