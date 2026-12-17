import { BadRequestException, NotFoundException } from '@nestjs/common';
import type { Pool } from 'pg';
import { z } from 'zod';
import { transaction } from './database';
import { Actor, audit, validate } from './security';

export const coordinates = z.strictObject({ latitude: z.number().min(-90).max(90), longitude: z.number().min(-180).max(180) });
export const distanceProjection = 'distance_km($2,$3,l.latitude,l.longitude)';
export const recentLocation = "LEFT JOIN worker_locations l ON l.user_id=u.id AND l.updated_at >= now()-interval '30 minutes'";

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
  const { rows: [location] } = await db.query(
    `INSERT INTO worker_locations (user_id,latitude,longitude)
     SELECT $1,$2,$3 FROM cities WHERE id=$4 AND active AND distance_km(center_lat,center_lng,$2,$3)<=radius_km
     ON CONFLICT (user_id) DO UPDATE SET latitude=excluded.latitude,longitude=excluded.longitude,updated_at=now()
     RETURNING updated_at,updated_at+interval '30 minutes' AS expires_at`,
    [actor.id,input.latitude,input.longitude,actor.city_id],
  );
  if (!location) throw new BadRequestException('Your location is outside your assigned service area');
  return location;
}

export async function nearbyAssignees(db: Pool, item: { city_id: string; latitude: number | null; longitude: number | null }) {
  const { rows } = await db.query(
    `SELECT u.id,u.name,u.role,round((${distanceProjection})::numeric,1)::float AS distance_km
     FROM users u JOIN cities c ON c.id=u.city_id
     LEFT JOIN partner_profiles p ON p.user_id=u.id ${recentLocation}
     WHERE u.city_id=$1 AND u.active AND (u.role='employee' OR (u.role='partner' AND p.status='approved'))
       AND ($2::float IS NULL OR ${distanceProjection}<=c.dispatch_km)
     ORDER BY distance_km NULLS LAST,u.name LIMIT 100`, [item.city_id,item.latitude,item.longitude],
  );
  return rows;
}
