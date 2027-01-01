ALTER TABLE condition_reports ADD COLUMN received_at timestamp(6) with time zone;
UPDATE condition_reports SET received_at = reported_at;
ALTER TABLE condition_reports ALTER COLUMN received_at SET NOT NULL;
ALTER TABLE condition_reports ALTER COLUMN received_at SET DEFAULT now();
