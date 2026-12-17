-- Existing customer, staff and bootstrap accounts have no application.
ALTER TABLE users
  ADD COLUMN signup_status text,
  ADD COLUMN signup_reviewed_at timestamptz,
  ADD COLUMN signup_reviewed_by uuid REFERENCES users(id),
  ADD CONSTRAINT users_signup_state CHECK (
    CASE
      WHEN signup_status IS NULL THEN signup_reviewed_at IS NULL AND signup_reviewed_by IS NULL
      WHEN role NOT IN ('partner','employee') THEN false
      WHEN signup_status = 'pending' THEN NOT active AND signup_reviewed_at IS NULL AND signup_reviewed_by IS NULL
      WHEN signup_status IN ('approved','rejected') THEN (signup_status = 'approved' OR NOT active)
        AND signup_reviewed_at IS NOT NULL AND signup_reviewed_by IS NOT NULL AND signup_reviewed_by <> id
      ELSE false
    END
  );

CREATE INDEX users_pending_signup ON users (created_at, id) WHERE signup_status = 'pending';
-- Keep disabled historical accounts for the audit trail.
CREATE UNIQUE INDEX users_one_active_admin ON users (role) WHERE role = 'admin' AND active;
