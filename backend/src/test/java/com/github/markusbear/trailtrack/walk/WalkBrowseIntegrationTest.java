package com.github.markusbear.trailtrack.walk;

import static org.assertj.core.api.Assertions.assertThat;

import com.github.markusbear.trailtrack.trail.Trail;
import com.github.markusbear.trailtrack.trail.TrailRepository;
import com.github.markusbear.trailtrack.user.User;
import com.github.markusbear.trailtrack.user.UserRepository;
import com.github.markusbear.trailtrack.user.UserRole;
import java.time.Duration;
import java.time.Instant;
import java.util.List;
import java.util.Set;
import java.util.UUID;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.locationtech.jts.geom.Coordinate;
import org.locationtech.jts.geom.GeometryFactory;
import org.locationtech.jts.geom.LineString;
import org.locationtech.jts.geom.MultiLineString;
import org.locationtech.jts.geom.PrecisionModel;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.transaction.annotation.Transactional;

/**
 * Runs against the real database with two made-up trails in County Kerry,
 * about 60 km apart, and walks on them; each test's changes are rolled back.
 * Results are narrowed to these walks, so walks already in the database do
 * not matter.
 */
@SpringBootTest
@Transactional
@DisplayName("WalkBrowseService, end to end")
class WalkBrowseIntegrationTest {

    private static final GeometryFactory WGS84 = new GeometryFactory(new PrecisionModel(), 4326);

    @Autowired
    private WalkBrowseService browseService;

    @Autowired
    private TrailRepository trailRepository;

    @Autowired
    private UserRepository userRepository;

    @Autowired
    private WalkEventRepository walkRepository;

    @Autowired
    private WalkAttendeeRepository attendeeRepository;

    private Trail near;
    private Trail far;
    private User organiser;
    private User friend;
    private Set<Long> ours;

    private Trail trail(int sourceId, String name, double lat, double lon) {
        Trail trail = new Trail();
        trail.setSourceTrailId(sourceId);
        trail.setName(name);
        trail.setTrailhead(WGS84.createPoint(new Coordinate(lon, lat)));
        trail.setGeom(new MultiLineString(new LineString[] {WGS84.createLineString(new Coordinate[] {
                new Coordinate(lon, lat), new Coordinate(lon + 0.01, lat)})}, WGS84));
        return trailRepository.save(trail);
    }

    private User user(String email, String name) {
        User user = new User();
        user.setEmail(email);
        user.setPasswordHash("not-a-real-hash");
        user.setDisplayName(name);
        user.setRole(UserRole.HIKER);
        user.setCreatedAt(Instant.now());
        return userRepository.save(user);
    }

    private long walk(Trail trail, String title, Duration fromNow, WalkStatus status, Integer max) {
        WalkEvent walk = new WalkEvent();
        walk.setTrail(trail);
        walk.setOrganiser(organiser);
        walk.setTitle(title);
        walk.setScheduledAt(Instant.now().plus(fromNow));
        walk.setMaxAttendees(max);
        walk.setStatus(status);
        walk.setCreatedAt(Instant.now());
        walk.setClientRef(UUID.randomUUID());
        walk = walkRepository.save(walk);
        rsvp(walk, organiser, RsvpStatus.GOING);
        return walk.getId();
    }

    private void rsvp(WalkEvent walk, User user, RsvpStatus status) {
        WalkAttendee rsvp = new WalkAttendee();
        rsvp.setWalk(walk);
        rsvp.setUser(user);
        rsvp.setStatus(status);
        rsvp.setJoinedAt(Instant.now());
        attendeeRepository.save(rsvp);
    }

    private List<String> titles(List<WalkSummary> walks) {
        return walks.stream().filter(w -> ours.contains(w.id())).map(WalkSummary::title).toList();
    }

    @BeforeEach
    void setUp() {
        near = trail(-41, "Browse Test Near", 52.0, -9.6);
        far = trail(-42, "Browse Test Far", 52.5, -9.0);
        organiser = user("browse-organiser@example.com", "Browse Organiser");
        friend = user("browse-friend@example.com", "Browse Friend");
        long nearSoon = walk(near, "Near in 2 days", Duration.ofDays(2), WalkStatus.SCHEDULED, 5);
        rsvp(walkRepository.findById(nearSoon).orElseThrow(), friend, RsvpStatus.GOING);
        ours = Set.of(
                nearSoon,
                walk(near, "Near in 10 days", Duration.ofDays(10), WalkStatus.SCHEDULED, null),
                walk(far, "Far tomorrow", Duration.ofDays(1), WalkStatus.SCHEDULED, null),
                walk(near, "Near cancelled", Duration.ofDays(3), WalkStatus.CANCELLED, null),
                walk(near, "Near yesterday", Duration.ofDays(-1), WalkStatus.SCHEDULED, null));
    }

    @Test
    @DisplayName("lists upcoming scheduled walks soonest first, leaving out cancelled and past walks")
    void listsUpcomingSoonestFirst() {
        List<WalkSummary> walks = browseService.upcoming(false, null, null, null, null);

        assertThat(titles(walks)).containsExactly("Far tomorrow", "Near in 2 days", "Near in 10 days");
        WalkSummary nearSoon = walks.stream().filter(w -> w.title().equals("Near in 2 days")).findFirst().orElseThrow();
        assertThat(nearSoon.going()).isEqualTo(2);
        assertThat(nearSoon.placesLeft()).isEqualTo(3);
        assertThat(nearSoon.organiserName()).isEqualTo("Browse Organiser");
        assertThat(nearSoon.distanceKm()).isNull();
    }

    @Test
    @DisplayName("this week's walks are those in the next 7 days")
    void thisWeekOnly() {
        assertThat(titles(browseService.upcoming(true, null, null, null, null)))
                .containsExactly("Far tomorrow", "Near in 2 days");
    }

    @Test
    @DisplayName("one trail's walks can be listed on their own")
    void oneTrailOnly() {
        assertThat(titles(browseService.upcoming(false, near.getId(), null, null, null)))
                .containsExactly("Near in 2 days", "Near in 10 days");
    }

    @Test
    @DisplayName("near a position, only walks on trails starting within the radius are listed, with their distance")
    void nearAPosition() {
        List<WalkSummary> walks = browseService.upcoming(false, null, 52.01, -9.6, 25.0);

        assertThat(titles(walks)).containsExactly("Near in 2 days", "Near in 10 days");
        assertThat(walks.stream().filter(w -> ours.contains(w.id())).findFirst().orElseThrow().distanceKm())
                .isEqualTo(1.1);
    }

    @Test
    @DisplayName("an organiser's own list has cancelled and recent walks too: those to come first, then the past")
    void ownWalksIncludeCancelledAndRecent() {
        walk(near, "Near 29 days ago", Duration.ofDays(-29), WalkStatus.SCHEDULED, null);
        walk(near, "Near 31 days ago", Duration.ofDays(-31), WalkStatus.SCHEDULED, null);

        List<MyWalk> walks = browseService.mine(organiser.getId());

        assertThat(walks).extracting(MyWalk::title).containsExactly("Far tomorrow", "Near in 2 days",
                "Near cancelled", "Near in 10 days", "Near yesterday", "Near 29 days ago");
        assertThat(walks).allMatch(MyWalk::organisedByMe);
        assertThat(walks.get(2).status()).isEqualTo(WalkStatus.CANCELLED);
    }

    @Test
    @DisplayName("someone else's own list has only the walks they joined, not those they left")
    void ownWalksAreThoseJoined() {
        long left = walk(near, "Left", Duration.ofDays(4), WalkStatus.SCHEDULED, null);
        rsvp(walkRepository.findById(left).orElseThrow(), friend, RsvpStatus.CANCELLED);
        long maybe = walk(near, "Maybe", Duration.ofDays(5), WalkStatus.SCHEDULED, null);
        rsvp(walkRepository.findById(maybe).orElseThrow(), friend, RsvpStatus.INTERESTED);

        List<MyWalk> walks = browseService.mine(friend.getId());

        assertThat(walks).extracting(MyWalk::title).containsExactly("Near in 2 days", "Maybe");
        assertThat(walks).extracting(MyWalk::myRsvp).containsExactly(RsvpStatus.GOING, RsvpStatus.INTERESTED);
        assertThat(walks.get(0).placesLeft()).isEqualTo(3);
        assertThat(walks.get(0).organiserName()).isEqualTo("Browse Organiser");
        assertThat(walks).noneMatch(MyWalk::organisedByMe);
    }
}
