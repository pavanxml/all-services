import { ConflictException, ForbiddenException, NotFoundException } from '@nestjs/common';
import type { Pool } from 'pg';
import { z } from 'zod';
import { visibleBooking } from './bookings';
import { transaction } from './database';
import { Actor, audit, city, id, name, validate } from './security';

export async function catalog(db: Pool, cityId: string) {
  const { rows } = await db.query(
    `SELECT s.id,s.name,s.description,s.duration_minutes,c.id AS category_id,c.name AS category_name,c.icon,
       o.price_paise,o.gst_bps FROM city_services o JOIN cities city ON city.id=o.city_id
       JOIN services s ON s.id=o.service_id JOIN categories c ON c.id=s.category_id
       WHERE city.id=$1 AND city.active AND o.active ORDER BY c.name,s.name`, [cityId],
  );
  return rows;
}

export function createOrganization(pool: Pool, actor: Actor, body: unknown) {
  const input = validate(z.strictObject({
    name, gstin: z.string().trim().toUpperCase().regex(/^\d{2}[A-Z]{5}\d{4}[A-Z][1-9A-Z]Z[0-9A-Z]$/),
    billingAddress: z.string().trim().min(8).max(240),
  }), body);
  return transaction(pool, async (db) => {
    const { rows: [org] } = await db.query(
      'INSERT INTO organizations (name,gstin,state_code,billing_address) VALUES ($1,$2,$3,$4) RETURNING *',
      [input.name, input.gstin, input.gstin.slice(0, 2), input.billingAddress],
    );
    await db.query("INSERT INTO organization_members VALUES ($1,$2,'owner')", [org.id, actor.id]);
    await audit(db, actor, 'organization.created', 'organization', org.id);
    return org;
  });
}

export async function organizations(db: Pool, actor: Actor) {
  const { rows } = await db.query(
    'SELECT o.*, m.role FROM organizations o JOIN organization_members m ON m.organization_id=o.id WHERE m.user_id=$1 ORDER BY o.name', [actor.id],
  );
  return rows;
}

export async function assignees(db: Pool, actor: Actor, cityId: string) {
  if (actor.city_id && actor.city_id !== cityId) throw new ForbiddenException('You do not manage this city');
  const { rows } = await db.query(
    `SELECT u.id,u.name,u.role FROM users u LEFT JOIN partner_profiles p ON p.user_id=u.id
     WHERE u.city_id=$1 AND u.active AND (u.role='employee' OR (u.role='partner' AND p.status='approved'))
     ORDER BY u.name`, [cityId],
  );
  return rows;
}

export async function updatePartner(pool: Pool, actor: Actor, body: unknown) {
  const { businessName } = validate(z.strictObject({ businessName: name }), body);
  return transaction(pool, async (db) => {
    const { rows: [profile] } = await db.query(
      `INSERT INTO partner_profiles (user_id,business_name) VALUES ($1,$2)
       ON CONFLICT (user_id) DO UPDATE SET business_name=excluded.business_name,status='pending',
        note=NULL,reviewed_at=NULL,updated_at=now() WHERE partner_profiles.status<>'approved' RETURNING *`,
      [actor.id, businessName],
    );
    if (!profile) throw new ConflictException('Contact support to amend an approved profile');
    await audit(db, actor, 'partner.submitted', 'partner', actor.id);
    return profile;
  });
}

export function reviewPartner(pool: Pool, actor: Actor, userId: string, body: unknown) {
  const input = validate(z.strictObject({
    decision: z.enum(['approved', 'rejected']), note: z.string().trim().min(5).max(300),
  }), body);
  return transaction(pool, async (db) => {
    const { rows: [profile] } = await db.query(
      `UPDATE partner_profiles p SET status=$1,note=$2,reviewed_at=now(),updated_at=now() FROM users u
       WHERE p.user_id=$3 AND u.id=p.user_id AND ($4::text IS NULL OR u.city_id=$4) AND p.status='pending' RETURNING p.*,u.city_id`,
      [input.decision, input.note, userId, actor.city_id],
    );
    if (!profile) throw new ConflictException('No pending provider review is available for this account');
    await audit(db, actor, 'partner.' + input.decision, 'partner', userId, profile.city_id);
    await db.query("INSERT INTO notifications (user_id,title,message) VALUES ($1,'Provider review',$2)", [userId, input.decision + ' · ' + input.note]);
    return profile;
  });
}

export async function partners(db: Pool, actor: Actor, cityId: string | undefined) {
  if (cityId && actor.city_id && actor.city_id !== cityId) throw new ForbiddenException('You do not manage this city');
  const { rows } = await db.query(
    `SELECT p.*,u.name,u.city_id,c.name AS city_name FROM partner_profiles p JOIN users u ON u.id=p.user_id
     JOIN cities c ON c.id=u.city_id WHERE ($1::text IS NULL OR u.city_id=$1) ORDER BY p.updated_at DESC LIMIT 100`,
    [cityId ?? actor.city_id],
  );
  return rows;
}

export function openTicket(pool: Pool, actor: Actor, body: unknown) {
  const input = validate(z.strictObject({
    bookingId: id.optional(), subject: z.string().trim().min(4).max(120), message: z.string().trim().min(10).max(2000),
  }), body);
  return transaction(pool, async (db) => {
    const booking = input.bookingId ? await visibleBooking(db, actor, input.bookingId) : null;
    const { rows: [ticket] } = await db.query(
      'INSERT INTO support_tickets (user_id,booking_id,subject,message) VALUES ($1,$2,$3,$4) RETURNING *',
      [actor.id, input.bookingId, input.subject, input.message],
    );
    await audit(db, actor, 'support.opened', 'ticket', ticket.id, booking?.city_id ?? actor.city_id);
    return ticket;
  });
}

export async function tickets(db: Pool, actor: Actor, cityId: string | undefined) {
  if (cityId && actor.city_id && actor.city_id !== cityId) throw new ForbiddenException('You do not manage this city');
  const { rows } = await db.query(
    `SELECT t.*,b.reference,u.name AS opened_by FROM support_tickets t
     LEFT JOIN bookings b ON b.id=t.booking_id JOIN users u ON u.id=t.user_id
     WHERE ($1='admin' AND ($3::text IS NULL OR COALESCE(b.city_id,u.city_id)=$3)) OR t.user_id=$2
     ORDER BY t.created_at DESC LIMIT 100`, [actor.role, actor.id, cityId ?? actor.city_id],
  );
  return rows;
}

export function resolveTicket(pool: Pool, actor: Actor, ticketId: string) {
  return transaction(pool, async (db) => {
    const { rows: [ticket] } = await db.query(
      `UPDATE support_tickets t SET status='resolved',resolved_at=now()
       WHERE t.id=$1 AND t.status='open' AND ($2::text IS NULL OR $2=COALESCE(
         (SELECT city_id FROM bookings WHERE id=t.booking_id),(SELECT city_id FROM users WHERE id=t.user_id)))
       RETURNING *`, [ticketId, actor.city_id],
    );
    if (!ticket) throw new NotFoundException('Open ticket not found');
    await audit(db, actor, 'support.resolved', 'ticket', ticketId);
    await db.query("INSERT INTO notifications (user_id,booking_id,title,message) VALUES ($1,$2,'Support ticket resolved',$3)",
      [ticket.user_id, ticket.booking_id, ticket.subject]);
    return ticket;
  });
}

export async function reporting(db: Pool, actor: Actor, cityId: string | undefined, days: number) {
  if (cityId && actor.city_id && actor.city_id !== cityId) throw new ForbiddenException('You do not manage this city');
  const cityScope = cityId ?? actor.city_id;
  const [bookings, support, partner, signups] = await Promise.all([
    db.query(
      `WITH daily AS (
         SELECT (created_at AT TIME ZONE 'Asia/Kolkata')::date AS day,status,
          net_paise+tax_paise AS value,organization_id
         FROM bookings WHERE ($1::text IS NULL OR city_id=$1)
           AND created_at >= (((now() AT TIME ZONE 'Asia/Kolkata')::date - ($2::integer-1))::timestamp AT TIME ZONE 'Asia/Kolkata')
       )
       SELECT status,day::text,count(*)::integer AS count,SUM(value)::text AS value,
              count(organization_id)::integer AS business
       FROM daily GROUP BY status,day ORDER BY day`, [cityScope, days],
    ),
    db.query(`SELECT count(*)::int AS count FROM support_tickets t LEFT JOIN bookings b ON b.id=t.booking_id
      JOIN users u ON u.id=t.user_id WHERE t.status='open' AND ($1::text IS NULL OR COALESCE(b.city_id,u.city_id)=$1)`, [cityScope]),
    db.query(`SELECT count(*)::int AS count FROM partner_profiles p JOIN users u ON u.id=p.user_id
      WHERE p.status='approved' AND u.active AND ($1::text IS NULL OR u.city_id=$1)`, [cityScope]),
    db.query(`SELECT count(*)::int AS count FROM users
      WHERE signup_status='pending' AND ($1::text IS NULL OR city_id=$1)`, [cityScope]),
  ]);
  return { days, activity: bookings.rows, pendingSignups: signups.rows[0].count, openTickets: support.rows[0].count, approvedPartners: partner.rows[0].count };
}
