package com.github.markusbear.trailtrack.trail;

import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

/**
 * REST endpoints for importing trail data from the Sport Ireland National
 * Trails Register and rebuilding the shared path network. Only ADMIN
 * accounts can call them.
 */
@RestController
@RequestMapping("/api/admin/trails")
public class TrailImportController {

    private final TrailImportService trailImportService;
    private final TrailNetworkService trailNetworkService;

    public TrailImportController(TrailImportService trailImportService, TrailNetworkService trailNetworkService) {
        this.trailImportService = trailImportService;
        this.trailNetworkService = trailNetworkService;
    }

    /**
     * Imports County Laois trails, creating new trails and updating
     * existing ones.
     *
     * @return the number of trails created and updated
     */
    @PostMapping("/import")
    public TrailImportService.TrailImportResult importTrails() {
        return trailImportService.importLaoisTrails();
    }

    /**
     * Rebuilds the shared path network from the current trails. The import
     * already does this; this endpoint is for rebuilding on its own.
     *
     * @return the size of the new network
     */
    @PostMapping("/network")
    public TrailNetworkService.NetworkSummary rebuildNetwork() {
        return trailNetworkService.rebuild();
    }
}
