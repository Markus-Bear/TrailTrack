package com.github.markusbear.trailtrack.trail;

import java.util.List;
import java.util.Locale;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/**
 * A single trail with its recent condition reports and the routes it shares
 * path with.
 */
@Service
public class TrailDetailService {

    /** The most recent reports returned with a trail. */
    static final int MAX_RECENT_REPORTS = 20;

    private final TrailRepository trailRepository;
    private final TrailConditionService conditionService;
    private final TrailNetworkService networkService;

    public TrailDetailService(TrailRepository trailRepository, TrailConditionService conditionService,
                              TrailNetworkService networkService) {
        this.trailRepository = trailRepository;
        this.conditionService = conditionService;
        this.networkService = networkService;
    }

    /**
     * @param trailId the trail's id
     * @return the trail's details, current conditions, the reports that have
     *         not expired and the routes it shares path with
     * @throws TrailNotFoundException if there is no such trail
     */
    @Transactional(readOnly = true)
    public TrailDetailResponse getTrailDetail(long trailId) {
        Trail trail = trailRepository.findById(trailId).orElseThrow(() -> new TrailNotFoundException(trailId));
        TrailConditions conditions = conditionService.conditionsOf(List.of(trailId)).get(trailId);
        return new TrailDetailResponse(trail.getId(), trail.getName(), trail.getDifficulty(), trail.getGrade(),
                trail.getTrailType(), trail.getLengthKm(), trail.getTimeToComplete(), trail.getDescription(),
                trail.getWebsite(),
                WaymarkColour.fromDescription(trail.getWaymarking()).name().toLowerCase(Locale.ROOT),
                conditions.current(), conditions.recent().stream().limit(MAX_RECENT_REPORTS).toList(),
                networkService.sharedPaths(trailId), conditions.closed(), conditions.closureReporters(),
                conditions.openReporters());
    }
}
