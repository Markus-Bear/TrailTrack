package com.github.markusbear.trailtrack.trail;

import static org.assertj.core.api.Assertions.assertThat;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;

@DisplayName("TrailImportService")
class TrailImportServiceTest {

    @Test
    @DisplayName("quotes the register stores as the wrong characters become plain quotes")
    void repairsMisreadQuotes() {
        assertThat(TrailImportService.clean("join its two €˜sisters', the Nore and the Suir"))
                .isEqualTo("join its two 'sisters', the Nore and the Suir");
        assertThat(TrailImportService.clean("the â€˜Bloomsâ€™ and â€œthe Ridgeâ€\u009d"))
                .isEqualTo("the 'Blooms' and \"the Ridge\"");
    }

    @Test
    @DisplayName("dashes the register stores as the wrong characters become hyphens")
    void repairsMisreadDashes() {
        assertThat(TrailImportService.clean("Cut â€“ Rosenallis")).isEqualTo("Cut - Rosenallis");
    }

    @Test
    @DisplayName("text without such characters is left as it is, accents and curly quotes included")
    void leavesOtherTextAlone() {
        String text = "Slí na Sláinte, the river’s edge, 3.5 km";

        assertThat(TrailImportService.clean(text)).isEqualTo(text);
    }
}
