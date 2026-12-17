ALTER TABLE cities ADD COLUMN center_lat double precision CHECK (center_lat BETWEEN -90 AND 90);
ALTER TABLE cities ADD COLUMN center_lng double precision CHECK (center_lng BETWEEN -180 AND 180);
ALTER TABLE cities ADD COLUMN radius_km double precision NOT NULL DEFAULT 25 CHECK (radius_km BETWEEN 1 AND 100);
ALTER TABLE cities ADD COLUMN dispatch_km double precision NOT NULL DEFAULT 12 CHECK (dispatch_km BETWEEN 1 AND 100);
ALTER TABLE cities ADD CONSTRAINT city_center_pair CHECK ((center_lat IS NULL) = (center_lng IS NULL));

UPDATE cities SET center_lat=17.4476,center_lng=78.3762 WHERE id='hyderabad';
UPDATE cities SET center_lat=12.9716,center_lng=77.5946 WHERE id='bengaluru';
UPDATE cities SET center_lat=18.5534,center_lng=73.8815 WHERE id='pune';

ALTER TABLE bookings ADD COLUMN latitude double precision CHECK (latitude BETWEEN -90 AND 90);
ALTER TABLE bookings ADD COLUMN longitude double precision CHECK (longitude BETWEEN -180 AND 180);
ALTER TABLE bookings ADD CONSTRAINT booking_coordinates_pair CHECK ((latitude IS NULL) = (longitude IS NULL));

CREATE TABLE worker_locations (
  user_id uuid PRIMARY KEY REFERENCES users ON DELETE CASCADE,
  latitude double precision NOT NULL CHECK (latitude BETWEEN -90 AND 90),
  longitude double precision NOT NULL CHECK (longitude BETWEEN -180 AND 180),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE FUNCTION distance_km(lat1 double precision, lng1 double precision, lat2 double precision, lng2 double precision)
RETURNS double precision LANGUAGE sql IMMUTABLE STRICT PARALLEL SAFE AS $$
  SELECT 12742 * asin(sqrt(least(1.0,
    power(sin(radians(lat2-lat1)/2),2)
    + cos(radians(lat1))*cos(radians(lat2))*power(sin(radians(lng2-lng1)/2),2)
  )));
$$;
