import assert from 'node:assert/strict';
import { randomBytes, randomUUID } from 'node:crypto';
import { after, before, test } from 'node:test';
import type { NestExpressApplication } from '@nestjs/platform-express';
import type { Pool } from 'pg';
import { app } from '../src/app';
import { loadEnvironment, settings } from '../src/config';
import { database, migrate } from '../src/database';
import { hashPassword } from '../src/security';

loadEnvironment();
const url = process.env.TEST_DATABASE_URL ?? process.env.DATABASE_URL;
if (!url) throw new Error('Set TEST_DATABASE_URL to a PostgreSQL database before running integration tests');
const testSchema = 'test_' + randomBytes(10).toString('hex');
const secret = randomBytes(22).toString('base64url');
const tokens: Record<string, string> = {};
let pool: Pool;
let hostPool: Pool;
let instance: NestExpressApplication;
let origin: string;

async function api(path: string, status: number, options: { role?: string; method?: string; body?: unknown } = {}) {
  const response = await fetch(origin + '/v1' + path, {
    method: options.method ?? 'GET',
    headers: {
      ...(options.role ? { Authorization: 'Bearer ' + tokens[options.role] } : {}),
      ...(options.body ? { 'Content-Type': 'application/json' } : {}),
    },
    body: options.body ? JSON.stringify(options.body) : undefined,
  });
  const payload = await response.text();
  assert.equal(response.status, status, path + ' ' + payload);
  return payload ? JSON.parse(payload) : undefined;
}

before(async () => {
  process.env.DATABASE_URL ??= url;
  hostPool = database(url);
  await hostPool.query('CREATE SCHEMA ' + testSchema);
  const schemaUrl = new URL(url);
  schemaUrl.searchParams.set('options', '-c search_path=' + testSchema);
  pool = database(schemaUrl.toString());
  await migrate(pool);
  const digest = await hashPassword(secret);
  await pool.query(
    `INSERT INTO users (email,name,phone,role,password_digest,city_id) VALUES
    ('admin@onecare.test','Admin','+919100000001','admin',$1,NULL),
    ('city@onecare.test','City Admin','+919100000002','admin',$1,'pune'),
    ('partner@onecare.test','Partner','+919100000003','partner',$1,'hyderabad'),
    ('employee@onecare.test','Employee','+919100000004','employee',$1,'hyderabad'),
    ('pending@onecare.test','Pending Provider','+919100000005','partner',$1,'hyderabad')`, [digest],
  );
  await pool.query(`INSERT INTO partner_profiles (user_id,business_name,status)
    SELECT id,name,'approved' FROM users WHERE email='partner@onecare.test'`);
  ({ instance } = await app(pool, { ...settings(), PAYMENT_MODE: 'local_sandbox', REDIS_URL: undefined }));
  await instance.listen(0, '127.0.0.1');
  const address = instance.getHttpServer().address();
  origin = 'http://127.0.0.1:' + address.port;
  for (const [email, role] of [['admin','admin'],['city','admin'],['partner','partner'],['employee','employee'],['pending','partner']]) {
    const result = await api('/auth/login', 200, { method: 'POST', body: { email: email + '@onecare.test', expectedRole: role, password: secret } });
    tokens[email] = result.token;
  }
  for (const key of ['customer','other']) {
    const result = await api('/auth/register', 201, { method: 'POST', body: {
      email: key + '@onecare.test', name: 'Test ' + key, password: secret, phone: '9123456789',
    } });
    tokens[key] = result.token;
  }
});

after(async () => {
  await instance?.close();
  await pool?.end();
  await hostPool?.query('DROP SCHEMA IF EXISTS ' + testSchema + ' CASCADE');
  await hostPool?.end();
});

test('auth rejects wrong workspaces, gates admin data and revokes server sessions', async () => {
  await api('/admin/summary', 401);
  await api('/admin/summary', 403, { role: 'customer' });
  await api('/auth/login', 401, { method: 'POST', body: { email: 'admin@onecare.test', password: secret, expectedRole: 'customer' } });
  const login = await api('/auth/login', 200, { method: 'POST', body: { email: 'employee@onecare.test', password: secret, expectedRole: 'employee' } });
  tokens.temporary = login.token;
  await api('/auth/logout', 204, { role: 'temporary', method: 'POST' });
  await api('/me', 401, { role: 'temporary' });
  const session = await pool.query('SELECT token_hash FROM sessions WHERE token_hash=$1', [tokens.employee]);
  assert.equal(session.rowCount, 0);
});

test('B2B appointment uses scoped data, transactional dispatch, live events and a sandbox invoice', async () => {
  const org = await api('/organizations', 201, { role: 'customer', method: 'POST', body: {
    name: 'Test Workplace', gstin: '36ABCDE1234F1Z5', billingAddress: 'Business Road, Hyderabad',
  } });
  const draft = { cityId: 'hyderabad', serviceId: 'ac-service', pin: '500032', address: 'Airtight test apartment',
    scheduledAt: new Date(Date.now() + 86_400_000).toISOString(), idempotencyKey: randomUUID(), organizationId: org.id };
  await api('/bookings', 403, { role: 'other', method: 'POST', body: draft });
  await api('/bookings', 400, { role: 'customer', method: 'POST', body: { ...draft, pin: '560066' } });
  const item = await api('/bookings', 201, { role: 'customer', method: 'POST', body: draft });
  const replay = await api('/bookings', 201, { role: 'customer', method: 'POST', body: draft });
  assert.equal(replay.id, item.id);
  await api('/bookings', 409, { role: 'customer', method: 'POST', body: { ...draft, address: 'Changed test booking address' } });
  const path = '/bookings/' + item.id;
  await api(path, 404, { role: 'other' });
  await api(path, 404, { role: 'partner' });
  await api(path, 404, { role: 'city' });
  await api(path + '/payment', 409, { role: 'customer', method: 'POST' });
  const workers = await api('/admin/assignees/hyderabad', 200, { role: 'admin' });
  const employee = workers.find((worker: { role: string }) => worker.role === 'employee');
  const pending = await api('/me', 200, { role: 'pending' });
  const update = (role: string, status: string, version: number, expected: number) =>
    api(path + '/status', expected, { role, method: 'PATCH', body: { status, version,
      ...(status === 'assigned' ? { assigneeId: employee.id } : {}) } });
  await api(path + '/status', 400, { role: 'admin', method: 'PATCH', body: { status: 'assigned', version: 1, assigneeId: pending.id } });
  await update('customer', 'assigned', 1, 409);
  await update('admin', 'assigned', 1, 200);
  await update('employee', 'accepted', 1, 409);
  await update('employee', 'accepted', 2, 200);
  await update('employee', 'in_progress', 3, 200);
  await update('employee', 'completed', 4, 200);
  const events = await fetch(origin + '/v1/events/bookings', { headers: { Authorization: 'Bearer ' + tokens.customer } });
  assert.match(events.headers.get('content-type') ?? '', /text\/event-stream/);
  const reader = events.body!.getReader();
  const decoder = new TextDecoder();
  let body = '';
  while (!body.includes('"status":"completed"')) {
    const next = await reader.read();
    assert.equal(next.done, false);
    body += decoder.decode(next.value, { stream: true });
  }
  await reader.cancel();
  assert.match(body, /"status":"assigned"/);
  const payment = await api(path + '/payment', 201, { role: 'customer', method: 'POST' });
  assert.equal(payment.mode, 'local_sandbox');
  const invoice = await api(path + '/invoice', 200, { role: 'customer' });
  const secondPayment = await api(path + '/payment', 201, { role: 'customer', method: 'POST' });
  assert.equal(secondPayment.status, 'paid');
  assert.equal((await api(path + '/invoice', 200, { role: 'customer' })).id, invoice.id);
  assert.equal(invoice.document.gstin, org.gstin);
  assert.equal(invoice.document.cgst_paise + invoice.document.sgst_paise, item.tax_paise);
  assert.equal(invoice.document.total_paise, item.total_paise);
  assert.equal(invoice.document.igst_paise, 0);
  assert.match((await api(path + '/map', 200, { role: 'customer' })).url, /^https:\/\/www\.openstreetmap\.org/);
  const notifications = await api('/notifications', 200, { role: 'customer' });
  assert.equal(notifications.filter((note: { booking_id: string }) => note.booking_id === item.id).length, 5);
  const summary = await api('/admin/summary?city=hyderabad', 200, { role: 'admin' });
  assert.ok(summary.activity.some((row: { status: string; business: number }) => row.status === 'completed' && row.business === 1));
});

test('provider files and support cases are scoped and subscription trials cannot be reset', async () => {
  const partner = await api('/partner/profile', 201, { role: 'pending', method: 'POST', body: { businessName: 'Verified Services' } });
  const evidence = await api('/partner/evidence', 201, { role: 'pending', method: 'POST',
    body: { pdfBase64: Buffer.from('%PDF-1.4\nfixture').toString('base64') } });
  await api('/admin/evidence/' + evidence.id + '/download', 404, { role: 'city' });
  const saved = await api('/admin/partners/' + partner.user_id + '/evidence', 200, { role: 'admin' });
  assert.equal(saved[0].id, evidence.id);
  await api('/admin/partners/' + partner.user_id, 200, { role: 'admin', method: 'PATCH', body: { decision: 'approved', note: 'Reviewed evidence' } });
  const ticket = await api('/support', 201, { role: 'customer', method: 'POST', body: { subject: 'Service query', message: 'Please check this test request' } });
  assert.equal((await api('/support', 200, { role: 'other' })).length, 0);
  await api('/support/' + ticket.id + '/resolve', 404, { role: 'city', method: 'PATCH' });
  await api('/support/' + ticket.id + '/resolve', 200, { role: 'admin', method: 'PATCH' });
  await api('/subscription/home-care', 201, { role: 'customer', method: 'POST' });
  await api('/subscription', 204, { role: 'customer', method: 'PATCH' });
  await api('/subscription/home-care', 409, { role: 'customer', method: 'POST' });
  assert.ok((await api('/admin/audit', 200, { role: 'admin' })).some((entry: { action: string }) => entry.action === 'support.resolved'));
});

test('city coverage and fresh worker radius are enforced by both search and assignment', async () => {
  const center = { latitude: 17.4476, longitude: 78.3762 };
  await api('/admin/coverage/hyderabad', 404, { role: 'city', method: 'PATCH',
    body: { ...center, radiusKm: 25, dispatchKm: 3 } });
  await api('/admin/coverage/hyderabad', 200, { role: 'admin', method: 'PATCH',
    body: { ...center, radiusKm: 25, dispatchKm: 3 } });
  const draft = { cityId: 'hyderabad', serviceId: 'leak-repair', pin: '500032', address: 'Coverage test apartment',
    scheduledAt: new Date(Date.now() + 172_800_000).toISOString(), idempotencyKey: randomUUID() };
  await api('/bookings', 400, { role: 'customer', method: 'POST', body: {
    ...draft, location: { latitude: 20, longitude: 80 },
  } });
  const booking = await api('/bookings', 201, { role: 'customer', method: 'POST', body: { ...draft, location: center } });
  await api('/worker/location', 400, { role: 'employee', method: 'POST', body: { latitude: 20, longitude: 80 } });
  await api('/worker/location', 201, { role: 'employee', method: 'POST', body: { latitude: 17.56, longitude: 78.38 } });
  await api('/worker/location', 201, { role: 'partner', method: 'POST', body: { latitude: 17.45, longitude: 78.38 } });
  const roster = '/admin/bookings/' + booking.id + '/assignees';
  const results = await api(roster, 200, { role: 'admin' });
  assert.equal(results.length, 1);
  assert.equal(results[0].role, 'partner');
  assert.ok(results[0].distance_km < 3);
  const employee = await api('/me', 200, { role: 'employee' });
  const transition = '/bookings/' + booking.id + '/status';
  await api(transition, 400, { role: 'admin', method: 'PATCH', body: { version: 1, status: 'assigned', assigneeId: employee.id } });
  await pool.query("UPDATE worker_locations SET updated_at=now()-interval '31 minutes' WHERE user_id=$1", [results[0].id]);
  assert.deepEqual(await api(roster, 200, { role: 'admin' }), []);
  await api('/worker/location', 201, { role: 'partner', method: 'POST', body: center });
  await api(transition, 200, { role: 'admin', method: 'PATCH', body: { version: 1, status: 'assigned', assigneeId: results[0].id } });
  const map = await api('/bookings/' + booking.id + '/map', 200, { role: 'customer' });
  assert.match(map.url, /mlat=17\.4476&mlon=78\.3762/);
  await api('/worker/location', 204, { role: 'partner', method: 'DELETE' });
});
