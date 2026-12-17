import { createHmac, timingSafeEqual } from 'node:crypto';
import { BadGatewayException, ConflictException, NotFoundException, ServiceUnavailableException, UnauthorizedException } from '@nestjs/common';
import type { Pool, PoolClient } from 'pg';
import { z } from 'zod';
import { visibleBooking } from './bookings';
import type { Config } from './config';
import { transaction } from './database';
import { Actor, audit, validate } from './security';

async function settle(db: PoolClient, payment: { id: string; booking_id: string; mode: string }, providerPayment: string | null, actor: Actor | null) {
  const { rows: [receipt] } = await db.query(
    `SELECT b.reference,b.city_id,b.net_paise,b.tax_paise,b.gst_bps,b.currency,b.customer_id,b.organization_id,
     s.name AS service_name,u.name AS buyer,o.name AS organization,o.gstin,o.billing_address,
     b.address,b.pin,coalesce(o.state_code,c.state_code) AS destination,c.state_code AS source
     FROM bookings b JOIN services s ON s.id=b.service_id JOIN cities c ON c.id=b.city_id
     JOIN users u ON u.id=b.customer_id LEFT JOIN organizations o ON o.id=b.organization_id WHERE b.id=$1`, [payment.booking_id],
  );
  const intrastate = receipt.source === receipt.destination;
  const cgst = intrastate ? Math.floor(receipt.tax_paise / 2) : 0;
  const document = {
    kind: 'SANDBOX GST PREVIEW', ...receipt, mode: payment.mode,
    cgst_paise: cgst, sgst_paise: intrastate ? receipt.tax_paise - cgst : 0,
    igst_paise: intrastate ? 0 : receipt.tax_paise, total_paise: receipt.net_paise + receipt.tax_paise,
  };
  await db.query("UPDATE payments SET status='paid',provider_payment=$2,updated_at=now() WHERE id=$1", [payment.id, providerPayment]);
  await db.query('INSERT INTO invoices (booking_id,reference,document) VALUES ($1,$2,$3) ON CONFLICT (booking_id) DO NOTHING',
    [payment.booking_id, 'TEST-' + receipt.reference, JSON.stringify(document)]);
  await audit(db, actor, 'payment.sandbox_paid', 'booking', payment.booking_id, receipt.city_id);
}

export function startPayment(pool: Pool, config: Config, actor: Actor, bookingId: string) {
  const mode = config.PAYMENT_MODE;
  if (mode === 'disabled') throw new ServiceUnavailableException('Payments are disabled');
  return transaction(pool, async (db) => {
    const booking = await visibleBooking(db, actor, bookingId, true);
    if (booking.customer_id !== actor.id) throw new NotFoundException('Booking not found');
    if (booking.status !== 'completed') throw new ConflictException('Payment opens after service completion');
    const { rows: [payment] } = await db.query(
      `INSERT INTO payments (booking_id,mode,amount_paise) VALUES ($1,$2,$3)
       ON CONFLICT (booking_id) DO UPDATE SET booking_id=excluded.booking_id RETURNING *`,
      [bookingId, mode, booking.total_paise],
    );
    if (payment.mode !== mode) throw new ConflictException('Payment mode changed. Contact support for this booking.');
    if (payment.status === 'paid') return { mode, status: 'paid' };
    if (mode === 'local_sandbox') {
      await settle(db, payment, null, actor);
      return { mode, status: 'paid' };
    }
    // Older pending links could offer other methods. Check the provider before reusing one.
    const existing = payment.provider_order;
    const credentials = Buffer.from(config.RAZORPAY_KEY_ID + ':' + config.RAZORPAY_KEY_SECRET).toString('base64');
    const endpoint = 'https://api.razorpay.com/v1/payment_links' + (existing ? '/' + encodeURIComponent(existing) : '');
    const response = await fetch(endpoint, {
      method: existing ? 'GET' : 'POST', signal: AbortSignal.timeout(8000), redirect: 'error',
      headers: { authorization: 'Basic ' + credentials, 'content-type': 'application/json' },
      body: existing ? undefined : JSON.stringify({ upi_link: true, amount: booking.total_paise, currency: 'INR', reference_id: payment.id,
        description: 'ONECARE sandbox ' + booking.reference, accept_partial: false,
        notify: { sms: false, email: false }, reminder_enable: false }),
    }).catch(() => { throw new BadGatewayException('Razorpay test checkout is unavailable'); });
    if (!response.ok) throw new BadGatewayException('Razorpay test checkout could not be created');
    const parsed = z.object({
      id: z.string().min(1), upi_link: z.union([z.literal(true), z.literal('true')]),
      amount: z.literal(booking.total_paise), currency: z.literal('INR'), reference_id: z.literal(payment.id),
      status: z.literal('created'), short_url: z.url().refine((value) => new URL(value).protocol === 'https:'),
    }).safeParse(await response.json().catch(() => null));
    if (!parsed.success || (existing && parsed.data.id !== existing)) {
      throw new BadGatewayException('A matching UPI-only test link could not be verified');
    }
    const link = parsed.data;
    await db.query('UPDATE payments SET provider_order=$2,checkout_url=$3 WHERE id=$1', [payment.id, link.id, link.short_url]);
    return { mode, status: 'pending', checkoutUrl: link.short_url };
  });
}

export async function testWebhook(pool: Pool, config: Config, raw: Buffer | undefined, signature: string | undefined, eventId: string | undefined, body: unknown) {
  if (config.PAYMENT_MODE !== 'razorpay_test' || !config.RAZORPAY_WEBHOOK_SECRET) throw new NotFoundException();
  if (!raw || !signature || !/^[0-9a-f]{64}$/i.test(signature)) throw new UnauthorizedException('Invalid webhook signature');
  const computed = createHmac('sha256', config.RAZORPAY_WEBHOOK_SECRET).update(raw).digest();
  if (!timingSafeEqual(Buffer.from(signature, 'hex'), computed)) throw new UnauthorizedException('Invalid webhook signature');
  const event = validate(z.object({ event: z.string(), payload: z.unknown() }), body);
  if (event.event !== 'payment_link.paid') return { ignored: true };
  const key = validate(z.string().min(1).max(200), eventId);
  const payload = validate(z.object({
    payment_link: z.object({ entity: z.object({ id: z.string().min(1), reference_id: z.uuid(), currency: z.literal('INR'),
      amount_paid: z.number().int().positive(), status: z.literal('paid') }) }),
    payment: z.object({ entity: z.object({ id: z.string().min(1), method: z.literal('upi'),
      currency: z.literal('INR'), amount: z.number().int().positive(), status: z.literal('captured') }) }),
  }), event.payload);
  const link = payload.payment_link.entity;
  return transaction(pool, async (db) => {
    const { rows: [payment] } = await db.query(
      "SELECT * FROM payments WHERE provider_order=$1 AND mode='razorpay_test' FOR UPDATE", [link.id],
    );
    if (!payment || payment.id !== link.reference_id || payment.amount_paise !== link.amount_paid ||
        payment.amount_paise !== payload.payment.entity.amount) {
      throw new NotFoundException('Payment reference or amount does not match');
    }
    const { rowCount } = await db.query('INSERT INTO payment_events VALUES ($1,$2,now()) ON CONFLICT DO NOTHING', [key, payment.id]);
    if (rowCount && payment.status !== 'paid') await settle(db, payment, payload.payment.entity.id, null);
    return { received: true };
  });
}
