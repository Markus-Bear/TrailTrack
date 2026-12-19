package com.github.markusbear.trailtrack.trail;

import com.github.markusbear.trailtrack.report.ReportResponse;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Set;
import java.util.stream.Collectors;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.server.ResponseStatusException;

/**
 * Searching trails by name, by difficulty and by distance from a position.
 */
@Service
public class TrailSearchService {

    /** The radius used when a position is given without one. */
    static final double DEFAULT_RADIUS_KM = 10;

    /** The largest radius allowed, so a search cannot cover the whole country. */
    static final double MAX_RADIUS_KM = 100;

    /** The difficulties used by the register, in lower case. */
    private static final Set<String> DIFFICULTIES = Set.of("easy", "moderate", "challenging");

    private final TrailRepository trailRepository;
    private final TrailConditionService conditionService;

    public TrailSearchService(TrailRepository trailRepository, TrailConditionService conditionService) {
        this.trailRepository = trailRepository;
        this.conditionService = conditionService;
    }

    /**
     * Finds trails whose names contain {@code q}, ignoring case, that have one
     * of the given difficulties and, if a position is given, that lie within
     * {@code radiusKm} of it. Results are nearest first with a position,
     * otherwise A to Z. The position is only used for this search and never
     * stored.
     *
     * @param q text the name must contain, or null or blank for any name
     * @param lat the searcher's latitude, given together with lon, or null
     * @param lon the searcher's longitude, given together with lat, or null
     * @param radiusKm search radius, 10 km if not given
     * @param difficulties Easy, Moderate or Challenging in any case, or null or empty for all trails
     * @return up to 50 trails with their worst condition
     * @throws ResponseStatusException 400 if only one of lat and lon is given,
     *         either is out of range, the radius is not between 0 and 100 km or
     *         there is no such difficulty
     */
    @Transactional(readOnly = true)
    public List<TrailSearchResult> search(String q, Double lat, Double lon, Double radiusKm,
                                          List<String> difficulties) {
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

        boolean anyDifficulty = difficulties == null || difficulties.isEmpty();
        // An empty list is not valid in SQL's IN, so it is never sent.
        Set<String> wanted = anyDifficulty ? DIFFICULTIES : difficulties.stream()
                .map(difficulty -> difficulty.trim().toLowerCase(Locale.ROOT))
                .collect(Collectors.toSet());
        if (!DIFFICULTIES.containsAll(wanted)) {
            throw badRequest("difficulty must be Easy, Moderate or Challenging");
        }

        String pattern = likePattern(q);
        List<TrailSearchRow> rows = lat == null
                ? trailRepository.searchByName(pattern, anyDifficulty, wanted)
                : trailRepository.searchNear(lon, lat, radius * 1000, pattern, anyDifficulty, wanted);
        Map<Long, TrailConditions> conditions = conditionService.conditionsOf(
                rows.stream().map(TrailSearchRow::getId).toList());

        return rows.stream()
                .map(row -> result(row, conditions.get(row.getId())))
                .toList();
    }

    private static TrailSearchResult result(TrailSearchRow row, TrailConditions conditions) {
        List<ReportResponse> worstFirst = conditions.current();
        return new TrailSearchResult(row.getId(), row.getName(), row.getDifficulty(), row.getLengthKm(),
                WaymarkColour.fromDescription(row.getWaymarking()).name().toLowerCase(Locale.ROOT),
                row.getDistanceMetres() == null ? null : row.getDistanceMetres() / 1000,
                worstFirst.isEmpty() ? null : worstFirst.getFirst(), Math.max(0, worstFirst.size() - 1),
                conditions.closed(), conditions.closureReporters());
    }

    /**
     * Turns search text into a LIKE pattern that matches it anywhere in a
     * name. Characters that LIKE treats specially are escaped, so they only
     * match themselves.
     *
     * @param q the search text, may be null
     * @return the pattern, or "%" to match every name
     */
    static String likePattern(String q) {
        if (q == null || q.isBlank()) {
            return "%";
        }
        String escaped = q.trim()
                .replace("\\", "\\\\")
                .replace("%", "\\%")
                .replace("_", "\\_");
        return "%" + escaped + "%";
    }

    private static ResponseStatusException badRequest(String reason) {
        return new ResponseStatusException(HttpStatus.BAD_REQUEST, reason);
    }
}
