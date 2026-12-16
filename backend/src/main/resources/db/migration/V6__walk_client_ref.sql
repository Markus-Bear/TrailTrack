-- The app makes a reference for each walk, so a walk sent again after a
-- dropped connection is not stored twice. Walks from before this get one too.
ALTER TABLE walk_events ADD COLUMN client_ref uuid NOT NULL DEFAULT gen_random_uuid();
ALTER TABLE walk_events ALTER COLUMN client_ref DROP DEFAULT;
ALTER TABLE walk_events ADD CONSTRAINT uk_walk_events_client_ref UNIQUE (client_ref);

-- A user's own walks are found through their answers.
CREATE INDEX idx_walk_attendees_user ON walk_attendees (user_id);
