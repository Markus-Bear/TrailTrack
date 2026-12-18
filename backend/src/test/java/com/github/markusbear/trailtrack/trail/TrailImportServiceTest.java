package com.github.markusbear.trailtrack.trail;

import static org.assertj.core.api.Assertions.assertThat;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;

@DisplayName("TrailImportService")
class TrailImportServiceTest {

    @Test
    @DisplayName("quotes and dashes the register stores as the wrong characters become plain ones; other text is left as it is")
    void repairsMisreadCharacters() {
        assertThat(TrailImportService.clean("join its two €˜sisters', the Nore and the Suir"))
                .isEqualTo("join its two 'sisters', the Nore and the Suir");
        assertThat(TrailImportService.clean("the â€˜Bloomsâ€™ and â€œthe Ridgeâ€\u009d"))
                .isEqualTo("the 'Blooms' and \"the Ridge\"");
        assertThat(TrailImportService.clean("Cut â€“ Rosenallis")).isEqualTo("Cut - Rosenallis");

        String accentsAndCurlyQuotes = "Slí na Sláinte, the river’s edge, 3.5 km";
        assertThat(TrailImportService.clean(accentsAndCurlyQuotes)).isEqualTo(accentsAndCurlyQuotes);
    }
}
