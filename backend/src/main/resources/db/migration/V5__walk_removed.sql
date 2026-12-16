-- A walk can also be REMOVED by an administrator, which hides its text.
ALTER TABLE walk_events DROP CONSTRAINT walk_events_status_check;
ALTER TABLE walk_events ADD CONSTRAINT walk_events_status_check
    CHECK (status IN ('SCHEDULED', 'CANCELLED', 'COMPLETED', 'REMOVED'));
