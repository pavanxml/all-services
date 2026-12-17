-- The pilot catalog has one demonstration outlet per channel and city.
-- Snapshot its pin at checkout so later outlet edits cannot redirect a trip.
ALTER TABLE city_services
  ADD COLUMN pickup_latitude double precision CHECK (pickup_latitude BETWEEN -90 AND 90),
  ADD COLUMN pickup_longitude double precision CHECK (pickup_longitude BETWEEN -180 AND 180),
  ADD COLUMN pickup_name text,
  ADD CONSTRAINT outlet_complete CHECK (num_nonnulls(pickup_name,pickup_latitude,pickup_longitude) IN (0,3));

UPDATE city_services AS cs SET pickup_latitude=p.lat, pickup_longitude=p.lng,
  pickup_name=CASE WHEN cs.service_id='food-delivery' THEN 'ONECARE Kitchen' ELSE 'ONECARE Studio' END || ' · Pilot'
FROM (VALUES
  ('hyderabad','food-delivery',17.456628,78.364797),
  ('hyderabad','shop-delivery',17.4585,78.3662),
  ('bengaluru','food-delivery',12.9775,77.6002),
  ('bengaluru','shop-delivery',12.9654,77.5865),
  ('pune','food-delivery',18.5612,73.8902),
  ('pune','shop-delivery',18.5451,73.8784)
) AS p(city,service,lat,lng)
WHERE cs.city_id=p.city AND cs.service_id=p.service;

ALTER TABLE bookings
  ADD COLUMN pickup_latitude double precision CHECK (pickup_latitude BETWEEN -90 AND 90),
  ADD COLUMN pickup_longitude double precision CHECK (pickup_longitude BETWEEN -180 AND 180),
  ADD COLUMN pickup_name text,
  ADD COLUMN picked_up_at timestamptz,
  ADD CONSTRAINT pickup_complete CHECK (num_nonnulls(pickup_name,pickup_latitude,pickup_longitude) IN (0,3)),
  ADD CONSTRAINT pickup_has_dropoff CHECK (pickup_name IS NULL OR latitude IS NOT NULL),
  ADD CONSTRAINT pickup_requires_outlet CHECK (picked_up_at IS NULL OR pickup_name IS NOT NULL);

UPDATE bookings b SET pickup_name=cs.pickup_name,pickup_latitude=cs.pickup_latitude,pickup_longitude=cs.pickup_longitude
FROM city_services cs WHERE cs.city_id=b.city_id AND cs.service_id=b.service_id AND cs.pickup_name IS NOT NULL
  AND b.latitude IS NOT NULL AND b.status IN ('requested','assigned','accepted');
