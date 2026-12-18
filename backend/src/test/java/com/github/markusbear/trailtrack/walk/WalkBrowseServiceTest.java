package com.github.markusbear.trailtrack.walk;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.verifyNoInteractions;

import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.jdbc.core.namedparam.NamedParameterJdbcTemplate;
import org.springframework.web.server.ResponseStatusException;

@DisplayName("WalkBrowseService")
class WalkBrowseServiceTest {

    private NamedParameterJdbcTemplate jdbc;
    private WalkBrowseService service;

    @BeforeEach
    void setUp() {
        jdbc = mock(NamedParameterJdbcTemplate.class);
        service = new WalkBrowseService(jdbc);
    }

    @Test
    @DisplayName("half a position, a position out of range or not a number, or a bad radius is rejected with 400 before querying")
    void rejectsBadParameters() {
        assertThatThrownBy(() -> service.upcoming(false, null, 53.0, null, null))
                .isInstanceOfSatisfying(ResponseStatusException.class,
                        e -> assertThat(e.getStatusCode().value()).isEqualTo(400))
                .hasMessageContaining("together");
        assertThatThrownBy(() -> service.upcoming(false, null, 95.0, -7.0, null))
                .isInstanceOf(ResponseStatusException.class).hasMessageContaining("between");
        assertThatThrownBy(() -> service.upcoming(false, null, 53.0, -7.0, 0.0))
                .isInstanceOf(ResponseStatusException.class).hasMessageContaining("radiusKm");
        assertThatThrownBy(() -> service.upcoming(false, null, 53.0, -7.0, 101.0))
                .isInstanceOf(ResponseStatusException.class).hasMessageContaining("radiusKm");
        assertThatThrownBy(() -> service.upcoming(false, null, Double.NaN, -7.0, null))
                .isInstanceOf(ResponseStatusException.class);
        assertThatThrownBy(() -> service.upcoming(false, null, 53.0, Double.NaN, null))
                .isInstanceOf(ResponseStatusException.class);
        assertThatThrownBy(() -> service.upcoming(false, null, 53.0, -7.0, Double.NaN))
                .isInstanceOf(ResponseStatusException.class);
        verifyNoInteractions(jdbc);
    }
}
