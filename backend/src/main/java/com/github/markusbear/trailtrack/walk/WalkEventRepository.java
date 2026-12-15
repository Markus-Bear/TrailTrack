package com.github.markusbear.trailtrack.walk;

import jakarta.persistence.LockModeType;
import java.util.Optional;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Lock;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

/**
 * Database access for WalkEvent entities.
 */
public interface WalkEventRepository extends JpaRepository<WalkEvent, Long> {

    /**
     * Reads a walk and locks its row until the transaction ends, so other
     * transactions that lock it have to wait.
     *
     * @param id the walk's id
     * @return the walk, if it exists
     */
    @Lock(LockModeType.PESSIMISTIC_WRITE)
    @Query("SELECT w FROM WalkEvent w WHERE w.id = :id")
    Optional<WalkEvent> findByIdForUpdate(@Param("id") long id);
}
