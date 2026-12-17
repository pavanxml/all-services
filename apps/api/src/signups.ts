import { ConflictException, ForbiddenException } from '@nestjs/common';
import type { Pool } from 'pg';
import { z } from 'zod';
import { transaction } from './database';
import { Actor, audit, city, email, hashPassword, name, password, phone, validate } from './security';

const staff = z.strictObject({ name, email, phone, password, cityId: city, role: z.enum(['partner', 'employee']) });

// Admin-created accounts are pre-authorized. Public requests can never supply
// an approver, status, or activation flag.
export async function createStaff(pool: Pool, actor: Actor | null, body: unknown) {
  const input = validate(staff, body);
  if (actor && (actor.role !== 'admin' || (actor.city_id && actor.city_id !== input.cityId))) {
    throw new ForbiddenException('You do not manage this city');
  }
  const digest = await hashPassword(input.password);
  return transaction(pool, async (db) => {
    const { rows: [created] } = await db.query<Actor>(
      `INSERT INTO users (name,email,phone,password_digest,role,city_id,active,signup_status)
       SELECT $1,$2,$3,$4,$5,id,$7::boolean,CASE WHEN $7 THEN NULL ELSE 'pending' END
       FROM cities WHERE id=$6 AND active
       ON CONFLICT (email) DO NOTHING RETURNING id,name,email,role,city_id`,
      [input.name,input.email,input.phone,digest,input.role,input.cityId,Boolean(actor)],
    );
    if (!created) throw new ConflictException('Email already registered or city unavailable');
    await audit(db, actor, actor ? 'staff.created' : 'signup.submitted', 'user', created.id, created.city_id, { role: input.role });
    return actor ? created : { status: 'pending' };
  });
}

export async function pendingSignups(pool: Pool, actor: Actor, cityId?: string) {
  if (actor.city_id && cityId && actor.city_id !== cityId) throw new ForbiddenException('You do not manage this city');
  return (await pool.query(
    `SELECT u.id,u.role,u.name,u.email,u.phone,u.created_at,c.name AS city_name
     FROM users u JOIN cities c ON c.id=u.city_id
     WHERE u.signup_status='pending' AND ($1::text IS NULL OR u.city_id=$1)
     ORDER BY u.created_at,u.id LIMIT 100`, [cityId ?? actor.city_id],
  )).rows;
}

export async function reviewSignup(pool: Pool, actor: Actor, userId: string, body: unknown) {
  const { decision } = validate(z.strictObject({ decision: z.enum(['approved','rejected']) }), body);
  return transaction(pool, async (db) => {
    // Compare and set under the user's row lock. Only one concurrent review wins.
    const { rows: [updated] } = await db.query(
      `UPDATE users u SET active=($1='approved'),signup_status=$1,signup_reviewed_at=now(),signup_reviewed_by=$2
       FROM cities c WHERE u.id=$3 AND u.signup_status='pending' AND NOT u.active AND u.role IN ('partner','employee')
         AND c.id=u.city_id AND (c.active OR $1='rejected') AND ($4::text IS NULL OR u.city_id=$4)
       RETURNING u.id,u.role,u.city_id,u.signup_status AS status`,
      [decision,actor.id,userId,actor.city_id],
    );
    if (!updated) throw new ConflictException('Signup unavailable for review. Refresh the queue and check the city.');
    await audit(db, actor, 'signup.' + decision, 'user', userId, updated.city_id, { role: updated.role });
    return { id: updated.id, status: updated.status };
  });
}
