CREATE TABLE cities (
  id text PRIMARY KEY, name text NOT NULL, state_code text NOT NULL CHECK (state_code ~ '^[0-9]{2}$'),
  active boolean NOT NULL DEFAULT true
);
CREATE TABLE city_pins (
  city_id text NOT NULL REFERENCES cities, pin text NOT NULL CHECK (pin ~ '^[1-9][0-9]{5}$'),
  PRIMARY KEY (city_id, pin)
);
CREATE TABLE users (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(), name text NOT NULL, email text NOT NULL UNIQUE,
  phone text NOT NULL CHECK (phone ~ '^\+91[6-9][0-9]{9}$'), password_digest text NOT NULL,
  role text NOT NULL CHECK (role IN ('customer','partner','employee','admin')),
  city_id text REFERENCES cities, active boolean NOT NULL DEFAULT true, created_at timestamptz NOT NULL DEFAULT now(),
  CHECK (role NOT IN ('partner','employee') OR city_id IS NOT NULL)
);
CREATE TABLE sessions (
  token_hash text PRIMARY KEY, user_id uuid NOT NULL REFERENCES users, expires_at timestamptz NOT NULL
);
CREATE INDEX sessions_expiry ON sessions (expires_at);
CREATE TABLE organizations (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(), name text NOT NULL, gstin text NOT NULL,
  state_code text NOT NULL CHECK (state_code ~ '^[0-9]{2}$'), billing_address text NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE TABLE organization_members (
  organization_id uuid NOT NULL REFERENCES organizations, user_id uuid NOT NULL REFERENCES users,
  role text NOT NULL CHECK (role IN ('owner','requester')), PRIMARY KEY (organization_id, user_id)
);
CREATE TABLE categories (id text PRIMARY KEY, name text NOT NULL, icon text NOT NULL);
CREATE TABLE services (
  id text PRIMARY KEY, category_id text NOT NULL REFERENCES categories,
  name text NOT NULL, description text NOT NULL, duration_minutes integer NOT NULL CHECK (duration_minutes > 0)
);
CREATE TABLE city_services (
  city_id text NOT NULL REFERENCES cities, service_id text NOT NULL REFERENCES services,
  price_paise integer NOT NULL CHECK (price_paise BETWEEN 1 AND 1000000000),
  gst_bps integer NOT NULL CHECK (gst_bps BETWEEN 0 AND 2800),
  active boolean NOT NULL DEFAULT true, PRIMARY KEY (city_id, service_id)
);
CREATE TABLE partner_profiles (
  user_id uuid PRIMARY KEY REFERENCES users, business_name text NOT NULL,
  status text NOT NULL DEFAULT 'pending' CHECK (status IN ('pending','approved','rejected')),
  note text, reviewed_at timestamptz, updated_at timestamptz NOT NULL DEFAULT now()
);
CREATE TABLE partner_evidence (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(), user_id uuid NOT NULL REFERENCES partner_profiles,
  object_key text NOT NULL UNIQUE, content_type text NOT NULL, created_at timestamptz NOT NULL DEFAULT now()
);
CREATE SEQUENCE booking_number START 1041;
CREATE TABLE bookings (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(), reference text NOT NULL UNIQUE DEFAULT ('OC-' || nextval('booking_number')),
  customer_id uuid NOT NULL REFERENCES users, organization_id uuid REFERENCES organizations,
  city_id text NOT NULL, service_id text NOT NULL, assigned_to uuid REFERENCES users,
  scheduled_at timestamptz NOT NULL, address text NOT NULL, pin text NOT NULL, notes text,
  status text NOT NULL DEFAULT 'requested' CHECK (status IN ('requested','assigned','accepted','in_progress','completed','cancelled')),
  version integer NOT NULL DEFAULT 1, net_paise integer NOT NULL, tax_paise integer NOT NULL,
  gst_bps integer NOT NULL, currency text NOT NULL DEFAULT 'INR' CHECK (currency = 'INR'),
  idempotency_key uuid NOT NULL, request_hash text NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now(), updated_at timestamptz NOT NULL DEFAULT now(),
  FOREIGN KEY (city_id, service_id) REFERENCES city_services,
  FOREIGN KEY (city_id, pin) REFERENCES city_pins,
  UNIQUE (customer_id, idempotency_key)
);
CREATE INDEX bookings_city_date ON bookings (city_id, created_at DESC);
CREATE INDEX bookings_customer ON bookings (customer_id, created_at DESC);
CREATE INDEX bookings_assignee ON bookings (assigned_to, scheduled_at);
CREATE TABLE booking_events (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY, booking_id uuid NOT NULL REFERENCES bookings,
  actor_id uuid NOT NULL REFERENCES users, status text NOT NULL, version integer NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now(), UNIQUE (booking_id, version)
);
CREATE TABLE payments (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(), booking_id uuid NOT NULL UNIQUE REFERENCES bookings,
  mode text NOT NULL CHECK (mode IN ('local_sandbox','razorpay_test')),
  status text NOT NULL DEFAULT 'pending' CHECK (status IN ('pending','paid')),
  amount_paise integer NOT NULL CHECK (amount_paise > 0), provider_order text UNIQUE,
  provider_payment text UNIQUE, updated_at timestamptz NOT NULL DEFAULT now()
);
CREATE TABLE payment_events (
  provider_event text PRIMARY KEY, payment_id uuid NOT NULL REFERENCES payments, created_at timestamptz NOT NULL DEFAULT now()
);
CREATE TABLE invoices (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(), booking_id uuid NOT NULL UNIQUE REFERENCES bookings,
  reference text NOT NULL UNIQUE, document jsonb NOT NULL, issued_at timestamptz NOT NULL DEFAULT now()
);
CREATE TABLE support_tickets (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(), user_id uuid NOT NULL REFERENCES users,
  booking_id uuid REFERENCES bookings, subject text NOT NULL, message text NOT NULL,
  status text NOT NULL DEFAULT 'open' CHECK (status IN ('open','resolved')),
  created_at timestamptz NOT NULL DEFAULT now(), resolved_at timestamptz
);
CREATE TABLE notifications (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(), user_id uuid NOT NULL REFERENCES users,
  booking_id uuid REFERENCES bookings, title text NOT NULL, message text NOT NULL,
  read_at timestamptz, created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX notifications_user ON notifications (user_id, created_at DESC);
CREATE TABLE subscription_plans (
  id text PRIMARY KEY, name text NOT NULL, description text NOT NULL,
  price_paise integer NOT NULL CHECK (price_paise > 0), active boolean NOT NULL DEFAULT true
);
CREATE TABLE subscriptions (
  user_id uuid PRIMARY KEY REFERENCES users, plan_id text NOT NULL REFERENCES subscription_plans,
  status text NOT NULL CHECK (status IN ('trial','cancelled')), ends_at timestamptz NOT NULL, created_at timestamptz NOT NULL DEFAULT now()
);
CREATE TABLE audit_logs (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY, actor_id uuid REFERENCES users,
  action text NOT NULL, resource_type text NOT NULL, resource_id text NOT NULL,
  city_id text REFERENCES cities, metadata jsonb NOT NULL DEFAULT '{}', created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX audit_city_date ON audit_logs (city_id, created_at DESC);
