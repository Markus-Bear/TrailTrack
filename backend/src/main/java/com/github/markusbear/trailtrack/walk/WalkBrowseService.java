package com.github.markusbear.trailtrack.walk;

import java.sql.ResultSet;
import java.sql.SQLException;
import java.sql.Timestamp;
import java.time.Duration;
import java.time.Instant;
import java.util.List;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.namedparam.MapSqlParameterSource;
import org.springframework.jdbc.core.namedparam.NamedParameterJdbcTemplate;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.server.ResponseStatusException;

/**
 * Lists community walks: the upcoming ones, optionally only this week's, only
 * those starting near a position, or only one trail's; and a user's own.
 */
@Service
public class WalkBrowseService {

    /** How far from a position walks are looked for when no radius is given. */
    static final double DEFAULT_RADIUS_KM = 25;
    /** The largest radius that can be asked for. */
    static final double MAX_RADIUS_KM = 100;
    /** How long a walk stays in a user's own list after it starts. */
    static final Duration KEPT_AFTER_START = Duration.ofDays(30);
    /** The most walks returned. */
    static final int MAX_RESULTS = 100;

    // A trail's start is its official trailhead, or the first point of its route.
    private static final String TRAIL_START =
            "COALESCE(t.trailhead, ST_StartPoint(ST_GeometryN(t.geom, 1)))::geography";
    private static final String POSITION = "ST_SetSRID(ST_MakePoint(:lon, :lat), 4326)::geography";

    private final NamedParameterJdbcTemplate jdbc;

    public WalkBrowseService(NamedParameterJdbcTemplate jdbc) {
        this.jdbc = jdbc;
    }

    /**
     * Scheduled walks that have not started yet, soonest first. Cancelled
     * walks and walks whose time has passed are left out.
     *
     * @param thisWeek only walks in the next 7 days
     * @param trailId only walks on this trail, or null for every trail
     * @param lat a position's latitude, given together with lon, or null
     * @param lon a position's longitude, given together with lat, or null
     * @param radiusKm how far from the position the trail may start, 25 km if
     *        null; only used with a position
     * @return at most 100 walks
     * @throws ResponseStatusException 400 if only one of lat and lon is given,
     *         either is out of range, or the radius is not more than 0 and at
     *         most 100 km
     */
    @Transactional(readOnly = true)
    public List<WalkSummary> upcoming(boolean thisWeek, Long trailId, Double lat, Double lon, Double radiusKm) {
        if ((lat == null) != (lon == null)) {
            throw badRequest("lat and lon must be given together");
        }
        if (lat != null && (!Double.isFinite(lat) || !Double.isFinite(lon)
                || lat < -90 || lat > 90 || lon < -180 || lon > 180)) {
            throw badRequest("lat must be between -90 and 90, and lon between -180 and 180");
        }
        double radius = radiusKm == null ? DEFAULT_RADIUS_KM : radiusKm;
        if (!Double.isFinite(radius) || radius <= 0 || radius > MAX_RADIUS_KM) {
            throw badRequest("radiusKm must be more than 0 and at most " + (int) MAX_RADIUS_KM);
        }

        Instant now = Instant.now();
        MapSqlParameterSource params = new MapSqlParameterSource()
                .addValue("now", Timestamp.from(now))
                .addValue("limit", MAX_RESULTS);
        StringBuilder sql = new StringBuilder("""
                SELECT w.id, w.trail_id, t.name AS trail_name, w.title, w.scheduled_at, u.display_name,
                       w.max_attendees,
                       (SELECT count(*) FROM walk_attendees a
                        WHERE a.walk_event_id = w.id AND a.status = 'GOING') AS going,
                """);
        sql.append(lat == null ? "NULL" : "ST_Distance(" + TRAIL_START + ", " + POSITION + ")")
                .append(" AS distance_m\n")
                .append("""
                        FROM walk_events w
                        JOIN trails t ON t.id = w.trail_id
                        JOIN users u ON u.id = w.organiser_id
                        WHERE w.status = 'SCHEDULED' AND w.scheduled_at > :now
                        """);
        if (thisWeek) {
            sql.append("  AND w.scheduled_at <= :weekEnd\n");
            params.addValue("weekEnd", Timestamp.from(now.plus(Duration.ofDays(7))));
        }
        if (trailId != null) {
            sql.append("  AND w.trail_id = :trailId\n");
            params.addValue("trailId", trailId);
        }
        if (lat != null) {
            sql.append("  AND ST_DWithin(").append(TRAIL_START).append(", ").append(POSITION).append(", :radius)\n");
            params.addValue("lat", lat).addValue("lon", lon).addValue("radius", radius * 1000);
        }
        sql.append("ORDER BY w.scheduled_at, w.id LIMIT :limit");

        return jdbc.query(sql.toString(), params, (rs, row) -> {
            long going = rs.getLong("going");
            double distance = rs.getDouble("distance_m");
            Double distanceKm = rs.wasNull() ? null : Math.round(distance / 100) / 10.0;
            return new WalkSummary(rs.getLong("id"), rs.getLong("trail_id"), rs.getString("trail_name").trim(),
                    rs.getString("title"), rs.getTimestamp("scheduled_at").toInstant(),
                    rs.getString("display_name"), going, placesLeft(rs, going), distanceKm);
        });
    }

    /**
     * The walks a user is going to, interested in or organising, including
     * cancelled and removed ones, so they can see that a walk they joined is
     * off. Removed walks are listed without their title and organiser. Walks
     * that started over 30 days ago are left out.
     *
     * @param userId the logged-in user, from their token
     * @return at most 100 walks: those still to come, soonest first, then
     *         those that have started, newest first
     */
    @Transactional(readOnly = true)
    public List<MyWalk> mine(long userId) {
        Instant now = Instant.now();
        MapSqlParameterSource params = new MapSqlParameterSource()
                .addValue("userId", userId)
                .addValue("now", Timestamp.from(now))
                .addValue("since", Timestamp.from(now.minus(KEPT_AFTER_START)))
                .addValue("limit", MAX_RESULTS);
        return jdbc.query("""
                SELECT w.id, w.trail_id, t.name AS trail_name, w.title, w.scheduled_at, w.status,
                       u.display_name, w.organiser_id, w.max_attendees, mine.status AS my_rsvp,
                       (SELECT count(*) FROM walk_attendees a
                        WHERE a.walk_event_id = w.id AND a.status = 'GOING') AS going
                FROM walk_attendees mine
                JOIN walk_events w ON w.id = mine.walk_event_id
                JOIN trails t ON t.id = w.trail_id
                JOIN users u ON u.id = w.organiser_id
                WHERE mine.user_id = :userId AND mine.status <> 'CANCELLED' AND w.scheduled_at > :since
                ORDER BY w.scheduled_at <= :now,
                         CASE WHEN w.scheduled_at > :now THEN w.scheduled_at END,
                         w.scheduled_at DESC, w.id
                LIMIT :limit
                """, params, (rs, row) -> {
            long going = rs.getLong("going");
            WalkStatus status = WalkStatus.valueOf(rs.getString("status"));
            boolean removed = status == WalkStatus.REMOVED;
            return new MyWalk(rs.getLong("id"), rs.getLong("trail_id"), rs.getString("trail_name").trim(),
                    removed ? WalkService.REMOVED_TITLE : rs.getString("title"),
                    rs.getTimestamp("scheduled_at").toInstant(), status,
                    removed ? WalkService.REMOVED_ORGANISER : rs.getString("display_name"), going,
                    placesLeft(rs, going), RsvpStatus.valueOf(rs.getString("my_rsvp")),
                    rs.getLong("organiser_id") == userId);
        });
    }

    private static Integer placesLeft(ResultSet row, long going) throws SQLException {
        int max = row.getInt("max_attendees");
        return row.wasNull() ? null : (int) Math.max(0, max - going);
    }

    private static ResponseStatusException badRequest(String reason) {
        return new ResponseStatusException(HttpStatus.BAD_REQUEST, reason);
    }
}
