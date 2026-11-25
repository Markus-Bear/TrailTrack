package com.github.markusbear.trailtrack.report;

import com.github.markusbear.trailtrack.trail.SnappedPoint;
import com.github.markusbear.trailtrack.trail.Trail;
import com.github.markusbear.trailtrack.trail.TrailNotFoundException;
import com.github.markusbear.trailtrack.trail.TrailRepository;
import com.github.markusbear.trailtrack.user.User;
import com.github.markusbear.trailtrack.user.UserRepository;
import java.time.Instant;
import java.util.Map;
import java.util.Optional;
import org.locationtech.jts.geom.Coordinate;
import org.locationtech.jts.geom.GeometryFactory;
import org.locationtech.jts.geom.Point;
import org.locationtech.jts.geom.PrecisionModel;
import org.springframework.http.HttpStatus;
import org.springframework.http.ProblemDetail;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.ErrorResponseException;

/**
 * Storing condition reports.
 */
@Service
public class ReportService {

    /** How far from the trail a report's location may be before it is refused. */
    static final double MAX_LOCATION_DISTANCE_METRES = 100;
    private static final GeometryFactory WGS84 = new GeometryFactory(new PrecisionModel(), 4326);

    private final ConditionReportRepository reportRepository;
    private final TrailRepository trailRepository;
    private final UserRepository userRepository;

    public ReportService(ConditionReportRepository reportRepository, TrailRepository trailRepository,
                         UserRepository userRepository) {
        this.reportRepository = reportRepository;
        this.trailRepository = trailRepository;
        this.userRepository = userRepository;
    }

    /**
     * Stores a report as OPEN. If the same user already sent a report with this
     * clientRef, that report is returned instead of storing a second copy.
     *
     * @param trailId the trail the report is about
     * @param userId the logged-in user, from their token
     * @param request the validated report
     * @return the report, and whether it was newly created
     * @throws TrailNotFoundException if there is no such trail
     * @throws ErrorResponseException 409 if another user's report already uses
     *         the clientRef, 401 if the user's account no longer exists, or 400
     *         if the location is more than 100 m from the trail
     */
    @Transactional
    public SubmitResult submit(long trailId, long userId, SubmitReportRequest request) {
        Optional<ConditionReport> existing = reportRepository.findByClientRef(request.clientRef());
        if (existing.isPresent()) {
            if (!existing.get().getUser().getId().equals(userId)) {
                throw new ErrorResponseException(HttpStatus.CONFLICT);
            }
            return new SubmitResult(ReportResponse.from(existing.get()), false);
        }

        Trail trail = trailRepository.findById(trailId).orElseThrow(() -> new TrailNotFoundException(trailId));
        User user = userRepository.findById(userId)
                .orElseThrow(() -> new ErrorResponseException(HttpStatus.UNAUTHORIZED));

        ConditionReport report = new ConditionReport();
        report.setTrail(trail);
        report.setUser(user);
        report.setConditionType(request.conditionType());
        report.setSeverity(request.conditionType() == ConditionType.CLEAR ? null : request.severity());
        report.setNote(request.note() == null || request.note().isBlank() ? null : request.note().trim());
        report.setStatus(ReportStatus.OPEN);
        report.setReportedAt(Instant.now());
        report.setClientRef(request.clientRef());
        if (request.location() != null) {
            report.setHazardLocation(snap(trailId, request.location()));
        }
        return new SubmitResult(ReportResponse.from(reportRepository.save(report)), true);
    }

    /**
     * @return the point on the trail nearest to the location
     * @throws ErrorResponseException 400 if the location is more than 100 m
     *         from the trail
     */
    private Point snap(long trailId, ReportLocation location) {
        SnappedPoint snapped = trailRepository.snapToTrail(trailId, location.longitude(), location.latitude())
                .filter(point -> point.getDistanceMetres() <= MAX_LOCATION_DISTANCE_METRES)
                .orElseThrow(() -> {
                    ProblemDetail problem = ProblemDetail.forStatusAndDetail(HttpStatus.BAD_REQUEST,
                            "Some fields are invalid");
                    problem.setProperty("errors", Map.of("location",
                            "The location must be within " + (int) MAX_LOCATION_DISTANCE_METRES
                                    + " m of the trail"));
                    return new ErrorResponseException(HttpStatus.BAD_REQUEST, problem, null);
                });
        return WGS84.createPoint(new Coordinate(snapped.getLongitude(), snapped.getLatitude()));
    }

    /**
     * @param report the stored report
     * @param created true if it was stored by this request, false if it was a retry
     */
    public record SubmitResult(ReportResponse report, boolean created) {
    }
}
