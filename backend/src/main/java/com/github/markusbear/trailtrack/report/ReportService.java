package com.github.markusbear.trailtrack.report;

import com.github.markusbear.trailtrack.trail.SnappedPoint;
import com.github.markusbear.trailtrack.trail.Trail;
import com.github.markusbear.trailtrack.trail.TrailNotFoundException;
import com.github.markusbear.trailtrack.trail.TrailRepository;
import com.github.markusbear.trailtrack.user.User;
import com.github.markusbear.trailtrack.user.UserRepository;
import com.github.markusbear.trailtrack.web.InvalidFieldException;
import java.time.Instant;
import java.util.Optional;
import java.util.UUID;
import org.locationtech.jts.geom.Coordinate;
import org.locationtech.jts.geom.GeometryFactory;
import org.locationtech.jts.geom.Point;
import org.locationtech.jts.geom.PrecisionModel;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.transaction.support.TransactionTemplate;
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
    private final TransactionTemplate transaction;

    public ReportService(ConditionReportRepository reportRepository, TrailRepository trailRepository,
                         UserRepository userRepository, TransactionTemplate transaction) {
        this.reportRepository = reportRepository;
        this.trailRepository = trailRepository;
        this.userRepository = userRepository;
        this.transaction = transaction;
    }

    /**
     * Stores a report as OPEN. If the same user already sent a report with this
     * clientRef, that report is returned instead of storing a second copy,
     * even if both arrive at the same moment.
     *
     * @param trailId the trail the report is about
     * @param userId the logged-in user, from their token
     * @param request the validated report
     * @return the report, and whether it was newly created
     * @throws TrailNotFoundException if there is no such trail
     * @throws ErrorResponseException 409 if another user's report already uses
     *         the clientRef, or 401 if the user's account no longer exists
     * @throws InvalidFieldException if an OTHER report has no note, the
     *         location is more than 100 m from the trail or the report was made
     *         too long ago to matter
     */
    public SubmitResult submit(long trailId, long userId, SubmitReportRequest request) {
        if (request.conditionType() == ConditionType.OTHER && (request.note() == null || request.note().isBlank())) {
            throw new InvalidFieldException("note", "Say what the problem is in the note");
        }
        try {
            return transaction.execute(status -> stored(userId, request.clientRef())
                    .orElseGet(() -> store(trailId, userId, request)));
        } catch (DataIntegrityViolationException e) {
            // The same report was stored by another request since this one looked for it. The
            // failed transaction cannot read it, so a new one does.
            return transaction.execute(status -> stored(userId, request.clientRef())).orElseThrow(() -> e);
        }
    }

    private Optional<SubmitResult> stored(long userId, UUID clientRef) {
        return reportRepository.findByClientRef(clientRef).map(report -> {
            if (!report.getUser().getId().equals(userId)) {
                throw new ErrorResponseException(HttpStatus.CONFLICT);
            }
            return new SubmitResult(ReportResponse.from(report), false);
        });
    }

    private SubmitResult store(long trailId, long userId, SubmitReportRequest request) {
        Trail trail = trailRepository.findById(trailId).orElseThrow(() -> new TrailNotFoundException(trailId));
        User user = userRepository.findById(userId)
                .orElseThrow(() -> new ErrorResponseException(HttpStatus.UNAUTHORIZED));

        ConditionReport report = new ConditionReport();
        report.setTrail(trail);
        report.setUser(user);
        report.setConditionType(request.conditionType());
        // A closure always stops walkers, so it is never asked how bad it is.
        report.setSeverity(switch (request.conditionType()) {
            case CLEAR -> null;
            case CLOSURE -> Severity.HIGH;
            default -> request.severity();
        });
        report.setNote(request.note() == null || request.note().isBlank() ? null : request.note().trim());
        report.setStatus(ReportStatus.OPEN);
        report.setReportedAt(madeAt(request.reportedAt()));
        report.setClientRef(request.clientRef());
        // A CLEAR report is about the whole trail, so a location would only make it look like a hazard.
        if (request.location() != null && request.conditionType() != ConditionType.CLEAR) {
            report.setHazardLocation(snap(trailId, request.location()));
        }
        return new SubmitResult(ReportResponse.from(reportRepository.save(report)), true);
    }

    /**
     * @param reportedAt when the phone says the report was made, or null for now
     * @return that time, or now if the phone's clock is ahead
     * @throws InvalidFieldException if no report that old can still be current
     */
    private static Instant madeAt(Instant reportedAt) {
        Instant now = Instant.now();
        if (reportedAt == null || reportedAt.isAfter(now)) {
            return now;
        }
        if (reportedAt.isBefore(now.minus(ConditionType.LONGEST_LIFETIME))) {
            throw new InvalidFieldException("reportedAt", "The report is more than "
                    + ConditionType.LONGEST_LIFETIME.toDays() + " days old");
        }
        return reportedAt;
    }

    /**
     * @return the point on the trail nearest to the location
     * @throws InvalidFieldException if the location is more than 100 m from the trail
     */
    private Point snap(long trailId, ReportLocation location) {
        SnappedPoint snapped = trailRepository.snapToTrail(trailId, location.longitude(), location.latitude())
                .filter(point -> point.getDistanceMetres() <= MAX_LOCATION_DISTANCE_METRES)
                .orElseThrow(() -> new InvalidFieldException("location",
                        "The location must be within " + (int) MAX_LOCATION_DISTANCE_METRES + " m of the trail"));
        return WGS84.createPoint(new Coordinate(snapped.getLongitude(), snapped.getLatitude()));
    }

    /**
     * @param report the stored report
     * @param created true if it was stored by this request, false if it was a retry
     */
    public record SubmitResult(ReportResponse report, boolean created) {
    }
}
