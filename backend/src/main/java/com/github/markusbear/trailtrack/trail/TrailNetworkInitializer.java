package com.github.markusbear.trailtrack.trail;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.boot.ApplicationArguments;
import org.springframework.boot.ApplicationRunner;
import org.springframework.stereotype.Component;

/**
 * Builds the shared path network at startup when trails have been imported
 * but no network exists yet, such as on a database migrated from v0.1.
 */
@Component
public class TrailNetworkInitializer implements ApplicationRunner {

    private static final Logger log = LoggerFactory.getLogger(TrailNetworkInitializer.class);

    private final TrailRepository trailRepository;
    private final TrailNetworkService networkService;

    public TrailNetworkInitializer(TrailRepository trailRepository, TrailNetworkService networkService) {
        this.trailRepository = trailRepository;
        this.networkService = networkService;
    }

    @Override
    public void run(ApplicationArguments args) {
        if (trailRepository.count() > 0 && networkService.isEmpty()) {
            TrailNetworkService.NetworkSummary summary = networkService.rebuild();
            log.info("Built the shared path network: {} segments, {} shared, {} km shared",
                    summary.segments(), summary.sharedSegments(), summary.sharedKm());
        }
    }
}
