import { createHash, randomBytes, scrypt, timingSafeEqual } from 'node:crypto';
import { promisify } from 'node:util';
import { BadRequestException, ForbiddenException, UnauthorizedException } from '@nestjs/common';
import type { Request } from 'express';
import type { Pool, PoolClient } from 'pg';
import { z } from 'zod';

const derive = promisify(scrypt);
const expiryHours = 8;
export const roles = ['customer', 'partner', 'employee', 'admin'] as const;
export type Role = typeof roles[number];
export type Actor = { id: string; name: string; email: string; role: Role; city_id: string | null };
export const email = z.email().max(254).transform((value) => value.toLowerCase());
export const password = z.string().min(12).max(128);
export const name = z.string().trim().min(2).max(100);
export const phone = z.string().transform((value) => value.replace(/[\s-]/g, ''))
  .transform((value) => value.length === 10 ? '+91' + value : value)
  .pipe(z.string().regex(/^\+91[6-9]\d{9}$/, 'Enter a valid Indian mobile number'));
export const city = z.string().regex(/^[a-z][a-z0-9-]{1,39}$/);
export const id = z.uuid();

export function validate<S extends z.ZodType>(schema: S, data: unknown): z.output<S> {
  const parsed = schema.safeParse(data);
  if (!parsed.success) {
    throw new BadRequestException(parsed.error.issues.map((issue) => [issue.path.join('.'), issue.message].filter(Boolean).join(' — ')));
  }
  return parsed.data;
}

export function sha256(value: string) {
  return createHash('sha256').update(value).digest('hex');
}

export async function hashPassword(value: string) {
  const salt = randomBytes(16).toString('hex');
  const key = await derive(value, salt, 64) as Buffer;
  return salt + ':' + key.toString('hex');
}

export async function verifyPassword(value: string, digest: string | undefined) {
  const [salt, stored] = (digest ?? `${'0'.repeat(32)}:${'0'.repeat(128)}`).split(':');
  const key = await derive(value, salt, 64) as Buffer;
  return timingSafeEqual(key, Buffer.from(stored, 'hex')) && Boolean(digest);
}

export function bearer(request: Request) {
  const value = /^Bearer ([\w-]{43})$/i.exec(request.get('authorization') ?? '')?.[1];
  if (!value) throw new UnauthorizedException('Sign in to continue');
  return sha256(value);
}

export async function authenticate(db: Pool, request: Request, ...allowed: Role[]): Promise<Actor> {
  const { rows: [user] } = await db.query<Actor>(
    `SELECT u.id, u.name, u.email, u.role, u.city_id FROM sessions s JOIN users u ON u.id=s.user_id
      WHERE s.token_hash=$1 AND s.expires_at>now() AND u.active`, [bearer(request)],
  );
  if (!user) throw new UnauthorizedException('Your session has expired. Sign in again.');
  if (allowed.length && !allowed.includes(user.role)) throw new ForbiddenException('This role cannot perform that action');
  return user;
}

export async function openSession(db: Pool | PoolClient, user: Actor) {
  const token = randomBytes(32).toString('base64url');
  const expiresAt = new Date(Date.now() + expiryHours * 3_600_000);
  await db.query('INSERT INTO sessions (token_hash,user_id,expires_at) VALUES ($1,$2,$3)', [sha256(token), user.id, expiresAt]);
  return { token, expiresAt, user };
}

export async function audit(db: Pool | PoolClient, actor: Actor | null, action: string, resource: string, resourceId: string, cityId = actor?.city_id ?? null, metadata = {}) {
  await db.query(
    'INSERT INTO audit_logs (actor_id,action,resource_type,resource_id,city_id,metadata) VALUES ($1,$2,$3,$4,$5,$6)',
    [actor?.id ?? null, action, resource, resourceId, cityId, JSON.stringify(metadata)],
  );
}
