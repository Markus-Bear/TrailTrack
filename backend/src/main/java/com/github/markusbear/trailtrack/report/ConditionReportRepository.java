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
     * @param trailId the trail
     * @param since only reports received at or after this time
     * @param hidden a status whose reports are left out, e.g. REMOVED
     * @return the trail's reports, newest first
     */
    @Query("""
            SELECT r FROM ConditionReport r
            WHERE r.trail.id = :trailId AND r.reportedAt >= :since AND r.status <> :hidden
            ORDER BY r.reportedAt DESC
            """)
    List<ConditionReport> findRecentForTrail(@Param("trailId") long trailId, @Param("since") Instant since,
                                             @Param("hidden") ReportStatus hidden);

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
     * Reports with a location on other routes, where the location is on a
     * stretch of path this trail shares with that route. CLEAR reports are
     * left out, as they describe the whole of the other route.
     *
     * @param trailId the trail
     * @param since only reports received at or after this time
     * @param hidden the name of a status whose reports are left out, e.g. REMOVED
     * @return the reports, newest first
     */
    @Query(value = """
            SELECT r.* FROM condition_reports r
            WHERE r.trail_id <> :trailId AND r.hazard_location IS NOT NULL
              AND r.reported_at >= :since AND r.status <> :hidden AND r.condition_type <> 'CLEAR'
              AND EXISTS (SELECT 1
                          FROM trail_segment_routes mine
                          JOIN trail_segment_routes theirs
                            ON theirs.segment_id = mine.segment_id AND theirs.trail_id = r.trail_id
                          JOIN trail_segments s ON s.id = mine.segment_id
                          WHERE mine.trail_id = :trailId
                            AND ST_DWithin(s.geom::geography, r.hazard_location::geography, 10))
            ORDER BY r.reported_at DESC
            """, nativeQuery = true)
    List<ConditionReport> findLocatedOnSharedPath(@Param("trailId") long trailId, @Param("since") Instant since,
                                                  @Param("hidden") String hidden);
}
