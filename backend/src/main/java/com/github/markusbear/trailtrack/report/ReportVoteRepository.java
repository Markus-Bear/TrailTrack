package com.github.markusbear.trailtrack.report;

import java.time.Instant;
import java.util.Collection;
import java.util.List;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

/**
 * Database access for ReportVote entities.
 */
public interface ReportVoteRepository extends JpaRepository<ReportVote, Long> {

    /**
     * @param reportIds the reports, must not be empty
     * @return every user's answer about them, with the user loaded, in no
     *         particular order
     */
    @Query("SELECT v FROM ReportVote v JOIN FETCH v.user WHERE v.report.id IN :reportIds")
    List<ReportVote> findForReports(@Param("reportIds") Collection<Long> reportIds);

    /**
     * Stores a user's answer in place of any earlier one, also when two arrive
     * at the same moment.
     *
     * @param reportId the report
     * @param userId the user
     * @param stillThere whether they say the problem is still there
     * @param votedAt when they said it
     */
    @Modifying(flushAutomatically = true, clearAutomatically = true)
    @Query(value = """
            INSERT INTO report_votes (report_id, user_id, still_there, voted_at)
            VALUES (:reportId, :userId, :stillThere, :votedAt)
            ON CONFLICT (report_id, user_id)
            DO UPDATE SET still_there = excluded.still_there, voted_at = excluded.voted_at
            """, nativeQuery = true)
    void put(@Param("reportId") long reportId, @Param("userId") long userId,
             @Param("stillThere") boolean stillThere, @Param("votedAt") Instant votedAt);
}
