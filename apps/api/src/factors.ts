import { createCipheriv, createDecipheriv, createHash, randomBytes } from 'node:crypto';
import { HttpException, ServiceUnavailableException, UnauthorizedException } from '@nestjs/common';
import { Secret, TOTP } from 'otpauth';
import type { Pool, PoolClient } from 'pg';
import { z } from 'zod';
import { transaction } from './database';
import { Actor, audit, openSession, password, sha256, validate, verifyPassword } from './security';

export const code = z.string().trim().min(1).max(64);
function key(value?: string) {
  if (!value) throw new ServiceUnavailableException('Authenticator configuration unavailable');
  return createHash('sha256').update('onecare:totp:v1:').update(value).digest();
}

function seal(secret: string, context: string, config?: string) {
  const nonce = randomBytes(12);
  const cipher = createCipheriv('aes-256-gcm', key(config), nonce);
  cipher.setAAD(Buffer.from(context));
  const payload = Buffer.concat([cipher.update(secret), cipher.final()]);
  return Buffer.concat([nonce, cipher.getAuthTag(), payload]);
}

function unseal(record: Buffer, context: string, config?: string) {
  const cipher = createDecipheriv('aes-256-gcm', key(config), record.subarray(0,12));
  cipher.setAAD(Buffer.from(context));
  cipher.setAuthTag(record.subarray(12,28));
  return Buffer.concat([cipher.update(record.subarray(28)), cipher.final()]).toString();
}

export function acceptedStep(secret: string, token: string, last = -1, timestamp = Date.now()) {
  if (!/^\d{6}$/.test(token)) return null;
  const delta = TOTP.validate({ secret, token, timestamp, period: 30, digits: 6, algorithm: 'SHA1', window: 1 });
  const step = Math.floor(timestamp / 30000) + (delta ?? 0);
  return delta !== null && step > last ? step : null;
}

type Factor = { sealed_secret: Buffer; last_step: string; recovery_hashes: string[] };
async function consume(db: PoolClient, actor: Actor, factor: Factor, token: string, config?: string) {
  const hash = sha256(token.toLowerCase().replace(/[- ]/g, ''));
  if (factor.recovery_hashes.includes(hash)) {
    await db.query('UPDATE authenticators SET recovery_hashes=array_remove(recovery_hashes,$2) WHERE user_id=$1', [actor.id,hash]);
    await audit(db, actor, 'auth.recovery_used', 'user', actor.id);
    return 'recovery';
  }
  const step = acceptedStep(unseal(factor.sealed_secret, actor.id, config), token, Number(factor.last_step));
  if (step === null) return false;
  await db.query('UPDATE authenticators SET last_step=$2 WHERE user_id=$1', [actor.id,step]);
  return 'otp';
}

// Serialize setup, recovery and login for an account. Commit failed attempts before rejecting.
async function guarded<T>(pool: Pool, actor: Actor, session: string | null,
  work: (db: PoolClient, factor?: Factor) => Promise<T | false>) {
  const result = await transaction(pool, async db => {
    const {rows: [user]} = await db.query(
      `SELECT factor_lock_until > now() AS locked FROM users WHERE id=$1 AND active FOR UPDATE`, [actor.id]);
    if (!user) throw new UnauthorizedException();
    if (user.locked) throw new HttpException('Too many attempts. Try again in 10 minutes.', 429);
    if (session && !(await db.query('SELECT 1 FROM sessions WHERE token_hash=$1 AND user_id=$2 AND expires_at>now() FOR UPDATE',
        [session, actor.id])).rowCount) throw new UnauthorizedException();
    const {rows: [factor]} = await db.query<Factor>('SELECT * FROM authenticators WHERE user_id=$1', [actor.id]);
    const response = await work(db, factor);
    if (response === false) {
      await db.query(`UPDATE users SET factor_failures=(factor_failures+1)%5,
        factor_lock_until=CASE WHEN factor_failures>=4 THEN now()+interval '10 minutes' END WHERE id=$1`, [actor.id]);
      await audit(db, actor, 'auth.factor_rejected', 'user', actor.id);
    }
    return response;
  });
  if (result === false) throw new UnauthorizedException('Invalid, expired or already used code. Check your password and try a fresh code.');
  return result;
}

async function reset(db: PoolClient, actor: Actor) {
  await db.query('UPDATE users SET factor_failures=0,factor_lock_until=NULL WHERE id=$1', [actor.id]);
}

export function login(pool: Pool, actor: Actor, token?: string, config?: string) {
  return guarded(pool, actor, null, async (db, factor) => {
    if (factor && !token) return { requiresOtp: true };
    const method = factor ? await consume(db, actor, factor, token!, config) : 'password';
    if (!method) return false;
    if (factor) await reset(db, actor);
    await audit(db, actor, 'auth.login', 'user', actor.id, actor.city_id, { method });
    const session = await openSession(db, actor);
    if (method === 'recovery') {
      await db.query('UPDATE sessions SET recovered_at=now() WHERE token_hash=$1', [sha256(session.token)]);
    }
    return session;
  });
}

export function setup(pool: Pool, actor: Actor, session: string, body: unknown, config?: string) {
  const input = validate(z.strictObject({ password, code: code.optional() }), body);
  return guarded(pool, actor, session, async (db, factor) => {
    const {rows: [user]} = await db.query(`SELECT password_digest, recovered_at>now()-interval '5 minutes' AS recent
      FROM users JOIN sessions ON users.id=user_id WHERE token_hash=$1`, [session]);
    if (!await verifyPassword(input.password, user.password_digest)) return false;
    if (factor && !user.recent && (!input.code || !await consume(db, actor, factor, input.code, config))) return false;
    const secret = new Secret({ size: 20 }).base32;
    const {rows: [pending]} = await db.query(`INSERT INTO authenticator_setups(user_id,token_hash,sealed_secret,expires_at)
      VALUES($1,$2,$3,now()+interval '10 minutes') ON CONFLICT (user_id) DO UPDATE
      SET token_hash=$2,sealed_secret=$3,expires_at=excluded.expires_at RETURNING expires_at`,
      [actor.id, session, seal(secret, 'setup:'+actor.id+session, config)]);
    await audit(db, actor, 'auth.setup_started', 'user', actor.id);
    return { secret, expiresAt: pending.expires_at };
  });
}

export function confirm(pool: Pool, actor: Actor, session: string, body: unknown, config?: string) {
  const input = validate(z.strictObject({ code }), body);
  return guarded(pool, actor, session, async db => {
    const {rows: [pending]} = await db.query(`SELECT sealed_secret FROM authenticator_setups
      WHERE user_id=$1 AND token_hash=$2 AND expires_at>now()`, [actor.id, session]);
    if (!pending) return false;
    const secret = unseal(pending.sealed_secret, 'setup:'+actor.id+session, config);
    const step = acceptedStep(secret, input.code);
    if (step === null) return false;
    const codes = Array.from({length: 8}, () => randomBytes(16).toString('hex'));
    await db.query(`INSERT INTO authenticators(user_id,sealed_secret,last_step,recovery_hashes) VALUES($1,$2,$3,$4)
      ON CONFLICT(user_id) DO UPDATE SET sealed_secret=$2,last_step=$3,recovery_hashes=$4`,
      [actor.id, seal(secret, actor.id, config), step, codes.map(sha256)]);
    await db.query('DELETE FROM authenticator_setups WHERE user_id=$1', [actor.id]);
    await db.query('DELETE FROM sessions WHERE user_id=$1 AND token_hash<>$2', [actor.id,session]);
    await db.query('UPDATE sessions SET recovered_at=NULL WHERE token_hash=$1', [session]);
    await reset(db, actor);
    await audit(db, actor, 'auth.enrolled', 'user', actor.id);
    return { recoveryCodes: codes.map(value => value.match(/.{8}/g)!.join('-')) };
  });
}
