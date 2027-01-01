-- A report written without a signal arrives later than it was made. reported_at
-- is when the hiker made it and received_at is when it reached the server.
ALTER TABLE condition_reports ADD COLUMN received_at timestamp(6) with time zone;
UPDATE condition_reports SET received_at = reported_at;
ALTER TABLE condition_reports ALTER COLUMN received_at SET NOT NULL;
-- Lets the previous version of the backend still store reports after a rollback.
ALTER TABLE condition_reports ALTER COLUMN received_at SET DEFAULT now();
