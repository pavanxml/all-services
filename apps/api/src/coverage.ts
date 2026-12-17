import { BadRequestException, NotFoundException } from '@nestjs/common';
import type { Pool } from 'pg';
import { z } from 'zod';
import { transaction } from './database';
import { Actor, audit, validate } from './security';

export const coordinates = z.strictObject({ latitude: z.number().min(-90).max(90), longitude: z.number().min(-180).max(180) });
const distanceProjection = 'distance_km($2,$3,l.latitude,l.longitude)';
const recentLocation = "LEFT JOIN worker_locations l ON l.user_id=u.id AND l.updated_at >= now()-interval '30 minutes'";

type DispatchJob = {
  city_id: string; latitude: number | null; longitude: number | null;
  pickup_latitude: number | null; pickup_longitude: number | null; service_id: string;
};
export function dispatchArgs(job: DispatchJob) {
  return [job.city_id,job.latitude,job.longitude,job.pickup_latitude,job.pickup_longitude,
    ['shop-delivery','food-delivery'].includes(job.service_id)];
}
// Both the roster and the locked assignment must use the same unrounded distances.
// Keep a city's smaller dispatch limit. A wider service radius cannot expand deliveries.
export const dispatchRule = `c.active AND u.city_id=$1 AND (
  (NOT $6::boolean AND ($2::float IS NULL OR ${distanceProjection}<=c.dispatch_km))
  OR ($6 AND $2 IS NOT NULL AND $4::float IS NOT NULL
    AND distance_km(c.center_lat,c.center_lng,l.latitude,l.longitude)<=least(c.radius_km,25)
    AND distance_km(c.center_lat,c.center_lng,$2,$3)<=least(c.radius_km,25)
    AND distance_km(c.center_lat,c.center_lng,$4,$5)<=least(c.radius_km,25)
    AND distance_km($2,$3,$4,$5)<=25
    AND ${distanceProjection}<=least(c.dispatch_km,25)
    AND distance_km($4,$5,l.latitude,l.longitude)<=least(c.dispatch_km,25))
)`;

export function updateCoverage(pool: Pool, actor: Actor, cityId: string, body: unknown) {
  if (actor.city_id && actor.city_id !== cityId) throw new NotFoundException('City not found');
  const input = validate(coordinates.extend({
    radiusKm: z.number().min(1).max(100), dispatchKm: z.number().min(1).max(100),
  }), body);
  return transaction(pool, async (db) => {
    const { rows: [city] } = await db.query(
      `UPDATE cities SET center_lat=$2,center_lng=$3,radius_km=$4,dispatch_km=$5 WHERE id=$1 AND active
       RETURNING id,name,center_lat,center_lng,radius_km,dispatch_km`,
      [cityId,input.latitude,input.longitude,input.radiusKm,input.dispatchKm],
    );
    if (!city) throw new NotFoundException('City not found');
    await audit(db, actor, 'city.coverage_updated', 'city', cityId, cityId, { radiusKm: input.radiusKm, dispatchKm: input.dispatchKm });
    return city;
  });
}

export async function publishLocation(db: Pool, actor: Actor, body: unknown) {
  const input = validate(coordinates, body);
  const location = await transaction(db, async client => {
    await client.query('SELECT id FROM users WHERE id=$1 FOR UPDATE',[actor.id]);
    const { rows: [saved] } = await client.query(
    `INSERT INTO worker_locations (user_id,latitude,longitude)
     SELECT $1,$2,$3 FROM cities WHERE id=$4 AND active AND distance_km(center_lat,center_lng,$2,$3)<=radius_km
     ON CONFLICT (user_id) DO UPDATE SET latitude=excluded.latitude,longitude=excluded.longitude,updated_at=now()
     RETURNING updated_at,updated_at+interval '30 minutes' AS expires_at`,
    [actor.id,input.latitude,input.longitude,actor.city_id],
    );
    // A rejected move must not leave the worker available at the previous pin.
    if (!saved) await client.query('DELETE FROM worker_locations WHERE user_id=$1',[actor.id]);
    return saved;
  });
  if (!location) throw new BadRequestException('Your location is outside your assigned service area');
  return location;
}

export async function nearbyAssignees(db: Pool, item: DispatchJob) {
  const { rows } = await db.query(
    `SELECT u.id,u.name,u.role,round((${distanceProjection})::numeric,1)::float AS distance_km
     FROM users u JOIN cities c ON c.id=u.city_id
     LEFT JOIN partner_profiles p ON p.user_id=u.id ${recentLocation}
     WHERE ${dispatchRule} AND u.active AND (u.role='employee' OR (u.role='partner' AND p.status='approved'))
     ORDER BY distance_km NULLS LAST,u.name LIMIT 100`, dispatchArgs(item),
  );
  return rows;
}
