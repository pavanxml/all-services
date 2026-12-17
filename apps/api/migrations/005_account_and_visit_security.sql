CREATE TABLE authenticators (
  user_id uuid PRIMARY KEY REFERENCES users ON DELETE CASCADE,
  sealed_secret bytea NOT NULL, last_step bigint NOT NULL,
  recovery_hashes text[] NOT NULL
);
CREATE TABLE authenticator_setups (
  user_id uuid PRIMARY KEY REFERENCES users ON DELETE CASCADE,
  token_hash text NOT NULL REFERENCES sessions ON DELETE CASCADE,
  sealed_secret bytea NOT NULL, expires_at timestamptz NOT NULL
);
ALTER TABLE users ADD COLUMN factor_failures int NOT NULL DEFAULT 0,
  ADD COLUMN factor_lock_until timestamptz;
ALTER TABLE sessions ADD COLUMN recovered_at timestamptz;

-- Deliberately separate from the coarse dispatch eligibility feed.
CREATE TABLE visit_locations (
  booking_id uuid PRIMARY KEY REFERENCES bookings ON DELETE CASCADE,
  worker_id uuid NOT NULL REFERENCES users,
  token_hash text NOT NULL REFERENCES sessions ON DELETE CASCADE,
  latitude double precision NOT NULL CHECK(latitude BETWEEN -90 AND 90),
  longitude double precision NOT NULL CHECK(longitude BETWEEN -180 AND 180),
  updated_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX visit_location_expiry ON visit_locations(updated_at);
