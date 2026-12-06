package com.github.markusbear.trailtrack.walk;

import org.springframework.data.jpa.repository.JpaRepository;

/**
 * Database access for WalkEvent entities.
 */
public interface WalkEventRepository extends JpaRepository<WalkEvent, Long> {
}
