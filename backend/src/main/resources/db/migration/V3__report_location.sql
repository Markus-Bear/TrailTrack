-- Where on the trail a report's problem is, when the reporter adds it,
-- stored snapped onto the trail line. Null when no location was given.

ALTER TABLE condition_reports ADD COLUMN hazard_location geometry(Point, 4326);

CREATE INDEX idx_condition_reports_hazard_location ON condition_reports USING gist (hazard_location);
