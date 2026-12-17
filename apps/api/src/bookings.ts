import { BadRequestException, ConflictException, ForbiddenException, NotFoundException } from '@nestjs/common';
import type { Pool, PoolClient } from 'pg';
import { z } from 'zod';
import { coordinates, dispatchArgs, dispatchRule } from './coverage';
import { transaction } from './database';
import { Actor, audit, city, id, sha256, validate } from './security';

const statuses = ['requested', 'assigned', 'accepted', 'in_progress', 'completed', 'cancelled'] as const;
type Status = typeof statuses[number];
const active = ['assigned', 'accepted', 'in_progress'];
const scope = `(
  ($1='admin' AND ($3::text IS NULL OR b.city_id=$3)) OR
  ($1='customer' AND (b.customer_id=$2 OR EXISTS (
    SELECT 1 FROM organization_members member WHERE member.organization_id=b.organization_id AND member.user_id=$2
  ))) OR ($1 IN ('partner','employee') AND b.assigned_to=$2)
)`;
const publicBooking = `b.id,b.reference,b.status,b.version,b.scheduled_at,b.created_at,b.updated_at,
  b.pickup_name,b.pickup_latitude,b.pickup_longitude,b.picked_up_at,
  b.address,b.pin,b.notes,b.latitude,b.longitude,b.city_id,c.name AS city_name,b.organization_id,o.name AS organization_name,
  b.customer_id,u.name AS customer_name,b.assigned_to,a.name AS assigned_name,b.service_id,s.name AS service_name,
  s.category_id,b.net_paise,b.tax_paise,b.net_paise+b.tax_paise AS total_paise,b.currency,
  b.gst_bps, p.status AS payment_status, p.mode AS payment_mode,
  (SELECT json_agg(json_build_object('name',l.name,'product',l.product_id,'variant',l.variant,
    'quantity',l.quantity,'price',l.unit_paise) ORDER BY l.product_id,l.variant)
    FROM order_lines l WHERE l.booking_id=b.id) AS order_lines`;
const joins = `JOIN cities c ON c.id=b.city_id JOIN services s ON s.id=b.service_id
  JOIN users u ON u.id=b.customer_id LEFT JOIN users a ON a.id=b.assigned_to
  LEFT JOIN organizations o ON o.id=b.organization_id LEFT JOIN payments p ON p.booking_id=b.id`;
const date = z.iso.datetime({ offset: true });
const draft = z.strictObject({
  cityId: city, serviceId: city, pin: z.string().regex(/^[1-9]\d{5}$/),
  address: z.string().trim().min(8).max(240), scheduledAt: date,
  notes: z.string().trim().max(500).optional(), organizationId: id.optional(),
  idempotencyKey: id, location: coordinates.optional(),
});
const transition = z.strictObject({ status: z.enum(statuses), version: z.number().int().positive(), assigneeId: id.optional(), pickupConfirmed: z.literal(true).optional() });

const args = (actor: Actor) => [actor.role, actor.id, actor.city_id];

export async function visibleBooking(db: Pool | PoolClient, actor: Actor, bookingId: string, lock = false) {
  const { rows: [booking] } = await db.query(
    `SELECT ${publicBooking} FROM bookings b ${joins} WHERE ${scope} AND b.id=$4 ${lock ? 'FOR UPDATE OF b' : ''}`,
    [...args(actor), bookingId],
  );
  if (!booking) throw new NotFoundException('Booking not found');
  return booking;
}

export async function bookings(db: Pool, actor: Actor, query: unknown) {
  const filter = validate(z.strictObject({
    city: city.optional(), status: z.enum(statuses).optional(), channel: z.enum(['services','food','shop']).optional(),
    page: z.coerce.number().int().min(1).max(10000).default(1),
  }), query);
  const values = [...args(actor), filter.city ?? null, filter.status ?? null, (filter.page - 1) * 50, filter.channel ?? null];
  const { rows } = await db.query(
    `SELECT ${publicBooking} FROM bookings b ${joins} WHERE ${scope}
     AND ($4::text IS NULL OR b.city_id=$4) AND ($5::text IS NULL OR b.status=$5)
     AND ($7::text IS NULL OR (CASE WHEN s.category_id IN ('shop','food') THEN s.category_id ELSE 'services' END)=$7)
     ORDER BY b.created_at DESC,b.id OFFSET $6 LIMIT 51`, values,
  );
  return { items: rows.slice(0, 50), page: filter.page, hasMore: rows.length > 50 };
}

export async function logStatus(db: PoolClient, actor: Actor, booking: { id: string; status: Status; version: number; city_id: string; reference: string; customer_id: string; assigned_to: string | null }) {
  // Serialize event sequence allocation so a committed cursor never skips a slower transaction.
  await db.query('SELECT pg_advisory_xact_lock(48162913)');
  await db.query('INSERT INTO booking_events (booking_id,actor_id,status,version) VALUES ($1,$2,$3,$4)',
    [booking.id, actor.id, booking.status, booking.version]);
  await audit(db, actor, 'booking.' + booking.status, 'booking', booking.id, booking.city_id, { version: booking.version });
  const recipients = [...new Set([booking.customer_id, booking.assigned_to].filter((value): value is string => Boolean(value)))];
  await db.query(
    `INSERT INTO notifications (user_id,booking_id,title,message)
     SELECT unnest($1::uuid[]),$2,'Booking update',$3`,
    [recipients, booking.id, booking.reference + ' · ' + booking.status.replaceAll('_', ' ')],
  );
}

export function createBooking(pool: Pool, actor: Actor, body: unknown) {
  const input = validate(draft, body);
  const digest = sha256(JSON.stringify(input));
  return transaction(pool, async (db) => {
    await db.query('SELECT id FROM users WHERE id=$1 FOR UPDATE', [actor.id]);
    const { rows: [existing] } = await db.query(
      'SELECT id,request_hash FROM bookings WHERE customer_id=$1 AND idempotency_key=$2',
      [actor.id, input.idempotencyKey],
    );
    if (existing) {
      if (existing.request_hash !== digest) throw new ConflictException('This request key is already in use');
      return visibleBooking(db, actor, existing.id);
    }
    if (Date.parse(input.scheduledAt) <= Date.now() || Date.parse(input.scheduledAt) > Date.now() + 90 * 864e5) {
      throw new BadRequestException('Choose an appointment within the next 90 days');
    }
    if (input.organizationId) {
      const member = await db.query('SELECT 1 FROM organization_members WHERE user_id=$1 AND organization_id=$2', [actor.id, input.organizationId]);
      if (!member.rowCount) throw new ForbiddenException('You are not a member of this organization');
    }
    const { rows: [price] } = await db.query(
      `SELECT cs.price_paise,cs.gst_bps FROM city_services cs JOIN cities c ON c.id=cs.city_id
       JOIN city_pins p ON p.city_id=c.id WHERE cs.city_id=$1 AND cs.service_id=$2 AND p.pin=$3 AND cs.active AND c.active
       AND ($4::float IS NULL OR distance_km(c.center_lat,c.center_lng,$4,$5)<=c.radius_km)`,
      [input.cityId, input.serviceId, input.pin, input.location?.latitude ?? null, input.location?.longitude ?? null],
    );
    if (!price) throw new BadRequestException('That service is unavailable at this PIN code or map pin');
    const { rows: [booking] } = await db.query(
      `INSERT INTO bookings (customer_id,organization_id,city_id,service_id,scheduled_at,address,pin,notes,
        net_paise,tax_paise,gst_bps,idempotency_key,request_hash,latitude,longitude)
       VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11,$12,$13,$14,$15) RETURNING *`,
      [actor.id, input.organizationId, input.cityId, input.serviceId, input.scheduledAt, input.address, input.pin,
        input.notes, price.price_paise, Math.round(price.price_paise * price.gst_bps / 10000),
        price.gst_bps, input.idempotencyKey, digest, input.location?.latitude, input.location?.longitude],
    );
    await logStatus(db, actor, booking);
    return visibleBooking(db, actor, booking.id);
  });
}

export function changeBooking(pool: Pool, actor: Actor, bookingId: string, body: unknown) {
  const input = validate(transition, body);
  return transaction(pool, async (db) => {
    const booking = await visibleBooking(db, actor, bookingId, true);
    if (input.version !== booking.version) throw new ConflictException('The booking changed. Refresh and try again.');
    const current = booking.status as Status;
    const allowed = {
      customer: booking.customer_id === actor.id && ['requested', 'assigned', 'accepted'].includes(current) ? ['cancelled'] : [],
      admin: current === 'requested' ? ['assigned', 'cancelled'] : ['assigned', 'accepted'].includes(current) ? ['cancelled'] : [],
      employee: { assigned: ['accepted'], accepted: ['in_progress'], in_progress: ['completed'] }[current as string] ?? [],
      partner: { assigned: ['accepted'], accepted: ['in_progress'], in_progress: ['completed'] }[current as string] ?? [],
    };
    if (!allowed[actor.role].includes(input.status)) throw new ConflictException('This booking transition is unavailable');
    const pickup = input.status === 'in_progress' && !!booking.pickup_name;
    if (pickup !== !!input.pickupConfirmed) throw new BadRequestException('Confirm collection at the pickup point first');
    if ((input.status === 'assigned') !== Boolean(input.assigneeId)) {
      throw new BadRequestException('An assignee is required only when dispatching a booking');
    }
    if (input.assigneeId) {
      const { rowCount } = await db.query(
        `SELECT u.id FROM users u LEFT JOIN partner_profiles p ON p.user_id=u.id
         WHERE u.id=$1 AND u.city_id=$2 AND u.active AND (u.role='employee' OR (u.role='partner' AND p.status='approved'))
         FOR UPDATE OF u`, [input.assigneeId, booking.city_id],
      );
      if (!rowCount) throw new BadRequestException('Choose an active employee or approved partner in this city');
      if (booking.latitude !== null || booking.order_lines) {
        const nearby = await db.query(
          `SELECT 1 FROM users u JOIN cities c ON c.id=u.city_id
           JOIN worker_locations l ON l.user_id=u.id AND l.updated_at>=now()-interval '30 minutes'
           WHERE u.id=$7 AND ${dispatchRule} FOR SHARE OF l,c`,
          [...dispatchArgs(booking), input.assigneeId],
        );
        if (!nearby.rowCount) throw new BadRequestException('The assignee needs a recent location within dispatch range');
      }
      const overlapping = await db.query(
        `SELECT 1 FROM bookings b JOIN services s ON s.id=b.service_id
         JOIN services candidate ON candidate.id=$3
         WHERE b.assigned_to=$1 AND b.status=ANY($4::text[])
         AND tstzrange(b.scheduled_at,b.scheduled_at+make_interval(mins => s.duration_minutes)) &&
             tstzrange($2::timestamptz,$2::timestamptz+make_interval(mins => candidate.duration_minutes))`,
        [input.assigneeId, booking.scheduled_at, booking.service_id, active],
      );
      if (overlapping.rowCount) throw new ConflictException('The assignee has a conflicting appointment');
    }
    if (input.status === 'cancelled' && booking.payment_status === 'paid') {
      throw new ConflictException('Contact support to resolve a paid booking');
    }
    const { rows: [updated] } = await db.query(
      `UPDATE bookings SET status=$1,assigned_to=coalesce($2,assigned_to),updated_at=now(),version=version+1,
         picked_up_at=CASE WHEN $4 THEN now() ELSE picked_up_at END
       WHERE id=$3 RETURNING *`, [input.status, input.assigneeId ?? null, booking.id, pickup],
    );
    if (['cancelled','completed'].includes(updated.status)) {
      await db.query('DELETE FROM visit_locations WHERE booking_id=$1', [booking.id]);
    }
    if (updated.status === 'cancelled' && booking.order_lines) {
      for (const line of booking.order_lines) {
        await db.query(`UPDATE market_stock SET available=available+$4
          WHERE city_id=$1 AND product_id=$2 AND variant=$3`,
          [booking.city_id,line.product,line.variant,line.quantity]);
      }
    }
    await logStatus(db, actor, updated);
    return visibleBooking(db, actor, booking.id);
  });
}

export async function bookingEvents(db: Pool, actor: Actor, current: string) {
  const { rows } = await db.query(
    `SELECT e.id,e.booking_id,e.status,e.version,e.created_at FROM booking_events e
     JOIN bookings b ON b.id=e.booking_id WHERE ${scope} AND e.id>$4 ORDER BY e.id LIMIT 100`,
    [...args(actor), current],
  );
  return rows;
}

export async function tracking(db: Pool, actor: Actor, bookingId: string) {
  const { rows: [item] } = await db.query(
    `SELECT l.latitude, l.longitude, l.updated_at,
      floor(extract(epoch FROM now()-l.updated_at))::int AS age_seconds
     FROM bookings b LEFT JOIN visit_locations l ON l.booking_id=b.id AND l.worker_id=b.assigned_to
       AND l.updated_at>now()-interval '60 seconds' AND EXISTS (
         SELECT 1 FROM sessions s JOIN users u ON u.id=s.user_id
         WHERE s.token_hash=l.token_hash AND s.expires_at>now() AND u.active AND u.id=l.worker_id)
     WHERE b.id=$1 AND (b.customer_id=$2 OR b.assigned_to=$2)
       AND b.latitude IS NOT NULL AND b.status IN ('accepted','in_progress')`, [bookingId,actor.id]);
  if (!item) throw new NotFoundException('Visit unavailable');
  return { location: item.updated_at ? item : null };
}

export async function share(db: Pool, actor: Actor, bookingId: string, session: string, body: unknown) {
  const point = validate(coordinates, body);
  return transaction(db, async client => {
    const item = await visibleBooking(client, actor, bookingId, true);
    if (item.assigned_to !== actor.id || item.latitude === null || !['accepted','in_progress'].includes(item.status)) {
      throw new ConflictException('Only the assigned worker can share on an active pinned visit');
    }
    const {rows: [location]} = await client.query(
      `INSERT INTO visit_locations (booking_id,worker_id,token_hash,latitude,longitude)
       VALUES ($1,$2,$3,$4,$5) ON CONFLICT(booking_id) DO UPDATE SET
       worker_id=$2,token_hash=$3,latitude=$4,longitude=$5,updated_at=now()
       RETURNING latitude,longitude,updated_at,0 AS age_seconds`,
      [item.id,actor.id,session,point.latitude,point.longitude]);
    return { location };
  });
}
