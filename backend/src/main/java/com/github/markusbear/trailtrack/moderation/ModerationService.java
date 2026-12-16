package com.github.markusbear.trailtrack.moderation;

import com.github.markusbear.trailtrack.report.ConditionReport;
import com.github.markusbear.trailtrack.report.ConditionReportRepository;
import com.github.markusbear.trailtrack.report.ReportNotFoundException;
import com.github.markusbear.trailtrack.report.ReportStatus;
import com.github.markusbear.trailtrack.walk.WalkEvent;
import com.github.markusbear.trailtrack.walk.WalkEventRepository;
import com.github.markusbear.trailtrack.walk.WalkNotFoundException;
import com.github.markusbear.trailtrack.walk.WalkStatus;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/**
 * Taking down walks and condition reports. They stay in the database with
 * the status REMOVED, so what was posted can still be looked into.
 */
@Service
public class ModerationService {

    private static final Logger log = LoggerFactory.getLogger(ModerationService.class);

    private final WalkEventRepository walkRepository;
    private final ConditionReportRepository reportRepository;

    public ModerationService(WalkEventRepository walkRepository, ConditionReportRepository reportRepository) {
        this.walkRepository = walkRepository;
        this.reportRepository = reportRepository;
    }

    /**
     * Takes down a walk, whatever its status. It is no longer listed, nobody
     * can join it and its text is hidden. Does nothing if it is already
     * removed.
     *
     * @param walkId the walk
     * @param adminId the administrator, from their token
     * @throws WalkNotFoundException if there is no such walk
     */
    @Transactional
    public void removeWalk(long walkId, long adminId) {
        // Locked, so it cannot be joined or cancelled at the same moment.
        WalkEvent walk = walkRepository.findByIdForUpdate(walkId)
                .orElseThrow(() -> new WalkNotFoundException(walkId));
        walk.setStatus(WalkStatus.REMOVED);
        walkRepository.save(walk);
        log.info("Walk {} removed by administrator {}", walkId, adminId);
    }

    /**
     * Takes down a condition report, so it no longer counts towards any
     * trail's conditions. Does nothing if it is already removed.
     *
     * @param reportId the report
     * @param adminId the administrator, from their token
     * @throws ReportNotFoundException if there is no such report
     */
    @Transactional
    public void removeReport(long reportId, long adminId) {
        ConditionReport report = reportRepository.findById(reportId)
                .orElseThrow(() -> new ReportNotFoundException(reportId));
        report.setStatus(ReportStatus.REMOVED);
        reportRepository.save(report);
        log.info("Report {} removed by administrator {}", reportId, adminId);
    }
}
