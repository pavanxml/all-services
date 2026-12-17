import { Body, ConflictException, Controller, Delete, ForbiddenException, Get, HttpCode, Inject, NotFoundException, Param, Patch, Post, Query, RawBodyRequest, Req, Res } from '@nestjs/common';
import type { Request, Response } from 'express';
import type { Pool } from 'pg';
import { z } from 'zod';
import * as booking from './bookings';
import type { Config } from './config';
import { nearbyAssignees, publishLocation, updateCoverage } from './coverage';
import { transaction } from './database';
import * as factors from './factors';
import { createStaff, pendingSignups, reviewSignup } from './signups';
import * as operations from './operations';
import { market, order } from './market';
import { startPayment, testWebhook } from './payments';
import { Actor, audit, authenticate, bearer, city, email, hashPassword, id, name, openSession, password, phone, roles, validate, verifyPassword } from './security';
import { UnauthorizedException } from '@nestjs/common';

export const DATABASE = Symbol('database');
export const SETTINGS = Symbol('settings');

@Controller('v1')
export class ApiController {
  constructor(@Inject(DATABASE) private readonly db: Pool, @Inject(SETTINGS) private readonly config: Config) {}

  @Get('health')
  async health() {
    await this.db.query('SELECT 1');
    return { status: 'ok', api: 'onecare', version: 1 };
  }

  @Get('capabilities')
  capabilities() {
    return { paymentMode: this.config.PAYMENT_MODE, maps: this.config.GOOGLE_MAPS_API_KEY ? 'google' : 'openstreetmap',
      authenticator: Boolean(this.config.MFA_KEY), sms: false, tracking: true, notifications: 'in_app', storage: 'private_postgres', currency: 'INR', timezone: 'Asia/Kolkata' };
  }

  @Post('auth/login')
  @HttpCode(200)
  async login(@Body() body: unknown) {
    const input = validate(z.strictObject({ email, password, expectedRole: z.enum(roles), code: factors.code.optional() }), body);
    const { rows: [record] } = await this.db.query<Actor & { password_digest: string; active: boolean; signup_status: string | null }>(
      'SELECT id,name,email,role,city_id,password_digest,active,signup_status FROM users WHERE email=$1', [input.email],
    );
    if (!await verifyPassword(input.password, record?.password_digest) || record.role !== input.expectedRole) {
      throw new UnauthorizedException('Sign-in details do not match this workspace');
    }
    const { password_digest: _, active, signup_status, ...user } = record;
    if (!active) {
      if (signup_status === 'pending') throw new ForbiddenException('Awaiting admin approval. Sign in again after your application is approved.');
      if (signup_status === 'rejected') throw new ForbiddenException('Your application was declined. Contact the ONECARE administrator for help.');
      throw new UnauthorizedException('Sign-in details do not match this workspace');
    }
    return factors.login(this.db, user, input.code, this.config.MFA_KEY);
  }

  @Get('auth/factor')
  async factorStatus(@Req() req: Request) {
    const user = await authenticate(this.db, req);
    const {rows: [result]} = await this.db.query(
      `SELECT a.user_id IS NOT NULL AS enabled, coalesce(cardinality(recovery_hashes),0) AS remaining,
         coalesce(s.recovered_at>now()-interval '5 minutes',false) AS recovered
       FROM sessions s LEFT JOIN authenticators a ON a.user_id=s.user_id WHERE s.user_id=$1 AND s.token_hash=$2`,
      [user.id,bearer(req)]);
    return result;
  }

  @Post('auth/factor/setup')
  async setupFactor(@Req() req: Request, @Body() body: unknown) {
    return factors.setup(this.db, await authenticate(this.db, req), bearer(req), body, this.config.MFA_KEY);
  }

  @Post('auth/factor/confirm')
  async confirmFactor(@Req() req: Request, @Body() body: unknown) {
    return factors.confirm(this.db, await authenticate(this.db, req), bearer(req), body, this.config.MFA_KEY);
  }

  @Post('auth/register')
  async register(@Body() body: unknown) {
    const input = validate(z.strictObject({ name, email, phone, password }), body);
    const digest = await hashPassword(input.password);
    const user = await transaction(this.db, async (db) => {
      const { rows: [created] } = await db.query<Actor>(
        `INSERT INTO users (name,email,phone,password_digest,role) VALUES ($1,$2,$3,$4,'customer')
         ON CONFLICT (email) DO NOTHING RETURNING id,name,email,role,city_id`, [input.name,input.email,input.phone,digest]);
      if (!created) throw new ConflictException('This email already has an account');
      await audit(db, created, 'auth.register', 'user', created.id);
      return created;
    });
    return openSession(this.db, user);
  }

  @Post('auth/logout')
  @HttpCode(204)
  async logout(@Req() req: Request) {
    const user = await authenticate(this.db, req);
    await this.db.query('DELETE FROM sessions WHERE token_hash=$1', [bearer(req)]);
    await audit(this.db, user, 'auth.logout', 'user', user.id);
  }

  @Get('me')
  me(@Req() req: Request) { return authenticate(this.db, req); }

  @Get('cities')
  async cities() {
    return (await this.db.query(
      `SELECT c.id,c.name,c.center_lat,c.center_lng,c.radius_km,c.dispatch_km,array(SELECT pin FROM city_pins WHERE city_id=c.id ORDER BY pin) AS pins
       FROM cities c WHERE active ORDER BY c.name`)).rows;
  }

  @Patch('admin/coverage/:city')
  async coverage(@Req() req: Request, @Param('city') cityId: string, @Body() body: unknown) {
    return updateCoverage(this.db, await authenticate(this.db, req, 'admin'), validate(city, cityId), body);
  }

  @Post('worker/location')
  async location(@Req() req: Request, @Body() body: unknown) {
    return publishLocation(this.db, await authenticate(this.db, req, 'partner', 'employee'), body);
  }

  @Delete('worker/location')
  @HttpCode(204)
  async clearLocation(@Req() req: Request) {
    const actor = await authenticate(this.db, req, 'partner', 'employee');
    await this.db.query('DELETE FROM worker_locations WHERE user_id=$1', [actor.id]);
  }

  @Get('catalog/:city')
  catalog(@Param('city') cityId: string) { return operations.catalog(this.db, validate(city, cityId)); }

  @Get('market/:city/:channel')
  marketplace(@Param('city') cityId: string, @Param('channel') channel: string) {
    return market(this.db, cityId, channel);
  }

  @Post('orders')
  async checkout(@Req() req: Request, @Body() body: unknown) {
    return order(this.db, await authenticate(this.db, req, 'customer'), body);
  }

  @Get('bookings')
  async bookings(@Req() req: Request, @Query() query: unknown) {
    return booking.bookings(this.db, await authenticate(this.db, req), query);
  }

  @Post('bookings')
  async createBooking(@Req() req: Request, @Body() body: unknown) {
    return booking.createBooking(this.db, await authenticate(this.db, req, 'customer'), body);
  }

  @Get('bookings/:id')
  async getBooking(@Req() req: Request, @Param('id') bookingId: string) {
    return booking.visibleBooking(this.db, await authenticate(this.db, req), validate(id, bookingId));
  }

  @Get('bookings/:id/tracking')
  async getTracking(@Req() req: Request, @Param('id') bookingId: string) {
    return booking.tracking(this.db, await authenticate(this.db, req, 'customer', 'partner', 'employee'), validate(id, bookingId));
  }

  @Post('bookings/:id/tracking')
  async updateTracking(@Req() req: Request, @Param('id') bookingId: string, @Body() body: unknown) {
    return booking.share(this.db, await authenticate(this.db, req, 'partner', 'employee'), validate(id, bookingId), bearer(req), body);
  }

  @Delete('bookings/:id/tracking')
  @HttpCode(204)
  async clearTracking(@Req() req: Request, @Param('id') bookingId: string) {
    const worker = await authenticate(this.db, req, 'partner', 'employee');
    await this.db.query('DELETE FROM visit_locations WHERE booking_id=$1 AND worker_id=$2', [validate(id, bookingId),worker.id]);
  }

  @Patch('bookings/:id/status')
  async updateBooking(@Req() req: Request, @Param('id') bookingId: string, @Body() body: unknown) {
    return booking.changeBooking(this.db, await authenticate(this.db, req), validate(id, bookingId), body);
  }

  @Get('events/bookings')
  async bookingEvents(@Req() req: Request, @Res() res: Response, @Query('after') after: unknown) {
    await authenticate(this.db, req);
    let last = validate(z.string().regex(/^\d{1,18}$/), req.get('last-event-id') ?? after ?? '0');
    res.set({ 'Content-Type': 'text/event-stream', 'Cache-Control': 'no-store, no-transform', 'X-Accel-Buffering': 'no' });
    res.flushHeaders();
    let closed = false;
    res.on('close', () => { closed = true; });
    const until = Date.now() + 25_000;
    try {
      while (!closed && Date.now() < until) {
        const actor = await authenticate(this.db, req);
        const events = await booking.bookingEvents(this.db, actor, last);
        for (const event of events) {
          if (closed) break;
          last = event.id;
          if (!res.write('id: ' + last + '\ndata: ' + JSON.stringify(event) + '\n\n')) return;
        }
        if (!closed && events.length === 0) {
          if (!res.write(': heartbeat\n\n')) return;
          await new Promise((resolve) => setTimeout(resolve, 4000));
        }
      }
    } finally {
      if (!closed) res.end();
    }
  }

  @Get('organizations')
  async organizations(@Req() req: Request) { return operations.organizations(this.db, await authenticate(this.db, req, 'customer')); }

  @Post('organizations')
  async createOrg(@Req() req: Request, @Body() body: unknown) {
    return operations.createOrganization(this.db, await authenticate(this.db, req, 'customer'), body);
  }

  @Get('admin/assignees/:city')
  async assignees(@Req() req: Request, @Param('city') cityId: string) {
    return operations.assignees(this.db, await authenticate(this.db, req, 'admin'), validate(city, cityId));
  }

  @Get('admin/bookings/:id/assignees')
  async eligible(@Req() req: Request, @Param('id') bookingId: string) {
    const actor = await authenticate(this.db, req, 'admin');
    return nearbyAssignees(this.db, await booking.visibleBooking(this.db, actor, validate(id, bookingId)));
  }

  @Get('admin/summary')
  async summary(@Req() req: Request, @Query() query: unknown) {
    const input = validate(z.strictObject({ city: city.optional(), days: z.coerce.number().int().min(1).max(90).default(7) }), query);
    return operations.reporting(this.db, await authenticate(this.db, req, 'admin'), input.city, input.days);
  }

  @Get('admin/partners')
  async partners(@Req() req: Request, @Query('city') cityId: unknown) {
    return operations.partners(this.db, await authenticate(this.db, req, 'admin'), validate(city.optional(), cityId));
  }

  @Get('admin/audit')
  async auditLogs(@Req() req: Request) {
    const user = await authenticate(this.db, req, 'admin');
    return (await this.db.query(
      `SELECT a.id,a.action,a.resource_type,a.resource_id,a.city_id,a.created_at,u.name AS actor_name
       FROM audit_logs a LEFT JOIN users u ON u.id=a.actor_id
       WHERE ($1::text IS NULL OR a.city_id=$1) ORDER BY a.id DESC LIMIT 100`, [user.city_id])).rows;
  }

  @Post('auth/apply')
  apply(@Body() body: unknown) {
    return createStaff(this.db, null, body);
  }

  @Post('admin/staff')
  async createStaff(@Req() req: Request, @Body() body: unknown) {
    return createStaff(this.db, await authenticate(this.db, req, 'admin'), body);
  }

  @Get('admin/signups')
  async signups(@Req() req: Request, @Query('city') cityId: unknown) {
    return pendingSignups(this.db, await authenticate(this.db, req, 'admin'), validate(city.optional(), cityId));
  }

  @Patch('admin/signups/:id')
  async decideSignup(@Req() req: Request, @Param('id') userId: string, @Body() body: unknown) {
    return reviewSignup(this.db, await authenticate(this.db, req, 'admin'), validate(id, userId), body);
  }

  @Get('partner/profile')
  async profile(@Req() req: Request) {
    const actor = await authenticate(this.db, req, 'partner');
    return (await this.db.query('SELECT * FROM partner_profiles WHERE user_id=$1', [actor.id])).rows[0] ?? { status: 'unsubmitted' };
  }

  @Post('partner/profile')
  async submitProfile(@Req() req: Request, @Body() body: unknown) {
    return operations.updatePartner(this.db, await authenticate(this.db, req, 'partner'), body);
  }

  @Patch('admin/partners/:id')
  async review(@Req() req: Request, @Param('id') userId: string, @Body() body: unknown) {
    return operations.reviewPartner(this.db, await authenticate(this.db, req, 'admin'), validate(id, userId), body);
  }

  @Get('support')
  async tickets(@Req() req: Request, @Query('city') cityId: unknown) {
    return operations.tickets(this.db, await authenticate(this.db, req), validate(city.optional(), cityId));
  }

  @Post('support')
  async ticket(@Req() req: Request, @Body() body: unknown) {
    return operations.openTicket(this.db, await authenticate(this.db, req), body);
  }

  @Patch('support/:id/resolve')
  async resolve(@Req() req: Request, @Param('id') ticketId: string) {
    return operations.resolveTicket(this.db, await authenticate(this.db, req, 'admin'), validate(id, ticketId));
  }

  @Get('notifications')
  async notifications(@Req() req: Request) {
    const actor = await authenticate(this.db, req);
    return (await this.db.query('SELECT * FROM notifications WHERE user_id=$1 ORDER BY created_at DESC LIMIT 50', [actor.id])).rows;
  }

  @Patch('notifications/:id/read')
  @HttpCode(204)
  async readNotification(@Req() req: Request, @Param('id') notificationId: string) {
    const actor = await authenticate(this.db, req);
    const result = await this.db.query('UPDATE notifications SET read_at=coalesce(read_at,now()) WHERE id=$1 AND user_id=$2',
      [validate(id, notificationId), actor.id]);
    if (!result.rowCount) throw new NotFoundException('Notification not found');
  }

  @Get('plans')
  async plans(@Req() req: Request) {
    await authenticate(this.db, req, 'customer');
    return (await this.db.query('SELECT * FROM subscription_plans WHERE active ORDER BY price_paise')).rows;
  }

  @Get('subscription')
  async subscription(@Req() req: Request) {
    const actor = await authenticate(this.db, req, 'customer');
    return (await this.db.query(`SELECT s.*,p.name FROM subscriptions s JOIN subscription_plans p ON p.id=s.plan_id
      WHERE s.user_id=$1`, [actor.id])).rows[0] ?? { status: 'none' };
  }

  @Post('subscription/:plan')
  async subscribe(@Req() req: Request, @Param('plan') plan: string) {
    const actor = await authenticate(this.db, req, 'customer');
    const { rows: [subscription] } = await this.db.query(
      `INSERT INTO subscriptions (user_id,plan_id,status,ends_at)
       SELECT $1,id,'trial',now()+interval '30 days' FROM subscription_plans WHERE id=$2 AND active
       ON CONFLICT DO NOTHING RETURNING *`, [actor.id, validate(city, plan)],
    );
    if (!subscription) throw new ConflictException('Trial already used or plan unavailable');
    return subscription;
  }

  @Patch('subscription')
  @HttpCode(204)
  async cancelSub(@Req() req: Request) {
    const actor = await authenticate(this.db, req, 'customer');
    await this.db.query("UPDATE subscriptions SET status='cancelled' WHERE user_id=$1", [actor.id]);
  }

  @Post('bookings/:id/payment')
  async payment(@Req() req: Request, @Param('id') bookingId: string) {
    return startPayment(this.db, this.config, await authenticate(this.db, req, 'customer'), validate(id, bookingId));
  }

  @Get('bookings/:id/invoice')
  async invoice(@Req() req: Request, @Param('id') bookingId: string) {
    const actor = await authenticate(this.db, req, 'customer', 'admin');
    await booking.visibleBooking(this.db, actor, validate(id, bookingId));
    const { rows: [invoice] } = await this.db.query('SELECT * FROM invoices WHERE booking_id=$1', [bookingId]);
    if (!invoice) throw new NotFoundException('Invoice preview is available after payment');
    return invoice;
  }

  @Post('webhooks/razorpay')
  @HttpCode(200)
  webhook(@Req() req: RawBodyRequest<Request>, @Body() body: unknown) {
    return testWebhook(this.db, this.config, req.rawBody, req.get('x-razorpay-signature'), req.get('x-razorpay-event-id'), body);
  }

  @Get('bookings/:id/map')
  async maps(@Req() req: Request, @Param('id') bookingId: string) {
    const item = await booking.visibleBooking(this.db, await authenticate(this.db, req), validate(id, bookingId));
    const pinned = item.latitude !== null;
    const query = pinned ? item.latitude + ',' + item.longitude : [item.address, item.city_name, item.pin, 'India'].join(', ');
    const osmUrl = pinned
      ? `https://www.openstreetmap.org/?mlat=${item.latitude}&mlon=${item.longitude}#map=17/${item.latitude}/${item.longitude}`
      : 'https://www.openstreetmap.org/search?query=' + encodeURIComponent(query);
    return this.config.GOOGLE_MAPS_API_KEY
      ? { url: 'https://www.google.com/maps/search/?api=1&query=' + encodeURIComponent(query), provider: 'google' }
      : { url: osmUrl, provider: 'openstreetmap' };
  }

  @Post('partner/evidence')
  async addEvidence(@Req() req: Request, @Body() body: unknown) {
    const actor = await authenticate(this.db, req, 'partner');
    const input = validate(z.strictObject({ pdfBase64: z.base64().max(1_000_000) }), body);
    const data = Buffer.from(input.pdfBase64, 'base64');
    if (!data.subarray(0, 5).equals(Buffer.from('%PDF-'))) throw new ConflictException('Upload a PDF document');
    return transaction(this.db, async (db) => {
      const profile = await db.query("SELECT 1 FROM partner_profiles WHERE user_id=$1 AND status='pending' FOR UPDATE", [actor.id]);
      if (!profile.rowCount) throw new ConflictException('Submit a provider profile before uploading evidence');
      const { rows: [fileCount] } = await db.query('SELECT count(*)::int AS total FROM partner_evidence WHERE user_id=$1', [actor.id]);
      if (fileCount.total >= 5) throw new ConflictException('You can submit up to five review documents');
      const { rows: [record] } = await db.query(
        `INSERT INTO partner_evidence (user_id,object_key,content_type,content)
         VALUES ($1,gen_random_uuid()::text,'application/pdf',$2) RETURNING id`, [actor.id, data],
      );
      await audit(db, actor, 'evidence.uploaded', 'evidence', record.id);
      return record;
    });
  }

  @Get('admin/partners/:id/evidence')
  async evidence(@Req() req: Request, @Param('id') partnerId: string) {
    const actor = await authenticate(this.db, req, 'admin');
    return (await this.db.query(`SELECT e.id,e.created_at FROM partner_evidence e JOIN users u ON u.id=e.user_id
      WHERE u.id=$1 AND ($2::text IS NULL OR u.city_id=$2) ORDER BY e.created_at DESC LIMIT 20`, [validate(id, partnerId), actor.city_id])).rows;
  }

  @Get('admin/evidence/:id/download')
  async download(@Req() req: Request, @Res() res: Response, @Param('id') evidenceId: string) {
    const actor = await authenticate(this.db, req, 'admin');
    const { rows: [file] } = await this.db.query(`SELECT e.content,u.city_id FROM partner_evidence e JOIN users u ON u.id=e.user_id
      WHERE e.id=$1 AND ($2::text IS NULL OR u.city_id=$2)`, [validate(id, evidenceId), actor.city_id]);
    if (!file) throw new NotFoundException('Evidence not found');
    await audit(this.db, actor, 'evidence.downloaded', 'evidence', evidenceId, file.city_id);
    res.attachment('onecare-evidence.pdf').type('application/octet-stream').send(file.content);
  }
}
