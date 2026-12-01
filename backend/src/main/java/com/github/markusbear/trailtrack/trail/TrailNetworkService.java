package com.github.markusbear.trailtrack.trail;

import java.util.List;
import javax.sql.DataSource;
import org.springframework.core.io.ClassPathResource;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.jdbc.datasource.init.ResourceDatabasePopulator;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/**
 * The shared path network: the routes split into segments, where a stretch
 * of path used by several routes is one segment linked to all of them.
 *
 * The network is built from the trails table by network/build_network.sql,
 * which matches routes drawn up to 10 m apart and ignores overlaps under
 * 30 m, such as crossings.
 */
@Service
public class TrailNetworkService {

    private static final ClassPathResource BUILD_SCRIPT = new ClassPathResource("network/build_network.sql");

    private final DataSource dataSource;
    private final JdbcTemplate jdbcTemplate;

    public TrailNetworkService(DataSource dataSource, JdbcTemplate jdbcTemplate) {
        this.dataSource = dataSource;
        this.jdbcTemplate = jdbcTemplate;
    }

    /**
     * Replaces the network with one built from the current trails.
     *
     * @return the size of the new network
     */
    @Transactional
    public NetworkSummary rebuild() {
        new ResourceDatabasePopulator(BUILD_SCRIPT).execute(dataSource);
        return summary();
    }

    /**
     * @return true if no segments have been built yet
     */
    @Transactional(readOnly = true)
    public boolean isEmpty() {
        Integer segments = jdbcTemplate.queryForObject("SELECT count(*) FROM trail_segments", Integer.class);
        return segments == null || segments == 0;
    }

    /**
     * The other routes that share path with a trail, ignoring shared
     * stretches under 50 m in total.
     *
     * @param trailId the trail
     * @return the routes it shares path with, the longest shared length first
     */
    @Transactional(readOnly = true)
    public List<SharedPath> sharedPaths(long trailId) {
        return jdbcTemplate.query("""
                SELECT t.id, t.name, sum(s.length_m) AS metres
                FROM trail_segment_routes mine
                JOIN trail_segment_routes other
                  ON other.segment_id = mine.segment_id AND other.trail_id <> mine.trail_id
                JOIN trail_segments s ON s.id = mine.segment_id
                JOIN trails t ON t.id = other.trail_id
                WHERE mine.trail_id = ?
                GROUP BY t.id, t.name
                HAVING sum(s.length_m) >= 50
                ORDER BY metres DESC, t.name
                """,
                (rs, row) -> new SharedPath(rs.getLong("id"), rs.getString("name").trim(),
                        Math.round(rs.getDouble("metres") / 100) / 10.0),
                trailId);
    }

    /**
     * @return the size of the current network
     */
    @Transactional(readOnly = true)
    public NetworkSummary summary() {
        return jdbcTemplate.queryForObject("""
                SELECT count(*) AS segments,
                       count(*) FILTER (WHERE r.routes > 1) AS shared_segments,
                       COALESCE(sum(s.length_m) FILTER (WHERE r.routes > 1), 0) / 1000 AS shared_km
                FROM trail_segments s
                JOIN (SELECT segment_id, count(*) AS routes FROM trail_segment_routes GROUP BY segment_id) r
                  ON r.segment_id = s.id
                """,
                (rs, row) -> new NetworkSummary(rs.getInt("segments"), rs.getInt("shared_segments"),
                        Math.round(rs.getDouble("shared_km") * 10) / 10.0));
    }

    /**
     * The size of the network.
     *
     * @param segments the number of segments
     * @param sharedSegments the segments used by more than one route
     * @param sharedKm the length of path used by more than one route,
     *        counted once, to one decimal place
     */
    public record NetworkSummary(int segments, int sharedSegments, double sharedKm) {
    }
}
