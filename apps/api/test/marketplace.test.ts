import assert from 'node:assert/strict';
import { createHmac, randomBytes, randomUUID } from 'node:crypto';
import { after, before, test } from 'node:test';
import type { NestExpressApplication } from '@nestjs/platform-express';
import type { Pool } from 'pg';
import { TOTP } from 'otpauth';
import { acceptedStep } from '../src/factors';
import { app } from '../src/app';
import { loadEnvironment, settings } from '../src/config';
import { database, migrate } from '../src/database';
import { startPayment, testWebhook } from '../src/payments';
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
  assert.equal(response.status, status, path);
  return payload ? JSON.parse(payload) : undefined;
}

// Exercise the same sole administrator with a restricted city scope.
async function cityApi(path: string, status: number, options: { method?: string; body?: unknown } = {}) {
  await pool.query("UPDATE users SET city_id='pune' WHERE role='admin'");
  try {
    return await api(path, status, { ...options, role: 'admin' });
  } finally {
    await pool.query("UPDATE users SET city_id=NULL WHERE role='admin'");
  }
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
  for (const [email, role] of [['admin','admin'],['partner','partner'],['employee','employee'],['pending','partner']]) {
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
  await cityApi(path, 404);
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
  await cityApi('/admin/evidence/' + evidence.id + '/download', 404);
  const saved = await api('/admin/partners/' + partner.user_id + '/evidence', 200, { role: 'admin' });
  assert.equal(saved[0].id, evidence.id);
  await api('/admin/partners/' + partner.user_id, 200, { role: 'admin', method: 'PATCH', body: { decision: 'approved', note: 'Reviewed evidence' } });
  const ticket = await api('/support', 201, { role: 'customer', method: 'POST', body: { subject: 'Service query', message: 'Please check this test request' } });
  assert.equal((await api('/support', 200, { role: 'other' })).length, 0);
  await cityApi('/support/' + ticket.id + '/resolve', 404, { method: 'PATCH' });
  await api('/support/' + ticket.id + '/resolve', 200, { role: 'admin', method: 'PATCH' });
  await api('/subscription/home-care', 201, { role: 'customer', method: 'POST' });
  await api('/subscription', 204, { role: 'customer', method: 'PATCH' });
  await api('/subscription/home-care', 409, { role: 'customer', method: 'POST' });
  assert.ok((await api('/admin/audit', 200, { role: 'admin' })).some((entry: { action: string }) => entry.action === 'support.resolved'));
});

test('city coverage and fresh worker radius are enforced by both search and assignment', async () => {
  const center = { latitude: 17.4476, longitude: 78.3762 };
  await cityApi('/admin/coverage/hyderabad', 404, { method: 'PATCH',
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
  const tracking = '/bookings/' + booking.id + '/tracking';
  const publish = { role: 'partner', method: 'POST', body: center };
  await api(tracking, 409, publish);
  await api(transition, 200, { role: 'partner', method: 'PATCH', body: { version: 2, status: 'accepted' } });
  assert.equal((await api(tracking, 200, { role: 'customer' })).location, null);
  await api(tracking, 403, { ...publish, role: 'customer' });
  await api(tracking, 404, { ...publish, role: 'employee' });
  await api(tracking, 403, { role: 'admin' });
  await api(tracking, 404, { role: 'other' });
  await api(tracking, 400, { ...publish, body: { ...center, latitude: 94 } });
  await api(tracking, 201, publish);
  assert.equal((await api(tracking, 200, { role: 'customer' })).location.latitude, center.latitude);
  await api(tracking, 204, { role: 'partner', method: 'DELETE' });
  assert.equal((await api(tracking, 200, { role: 'customer' })).location, null);
  await api(tracking, 201, publish);
  await pool.query("UPDATE visit_locations SET updated_at=now()-interval '61 seconds'");
  assert.equal((await api(tracking, 200, { role: 'customer' })).location, null);
  await api(tracking, 201, publish);
  await api(transition, 200, { role: 'customer', method: 'PATCH', body: { version: 3, status: 'cancelled' } });
  await api(tracking, 404, { role: 'customer' });
  await api(tracking, 409, publish);
  assert.equal((await pool.query('SELECT 1 FROM visit_locations')).rowCount, 0);
});

test('multi-city services, fashion sizes and food orders use scoped transactional inventory', async () => {
  for (const city of ['hyderabad','pune','bengaluru']) {
    assert.equal((await api('/catalog/'+city,200)).length,51);
    for (const kind of ['shop','food']) assert.equal((await api('/market/'+city+'/'+kind,200)).length,9);
  }
  const line = { product:'kurta',variant:'M',quantity:2 };
  const draft = { channel:'shop',cityId:'hyderabad',pin:'500032',address:'Pilot street, Hyderabad',
    location:{latitude:17.4476,longitude:78.3762},expectedTotal:179800,lines:[line],idempotencyKey:randomUUID() };
  const checkout = (body:unknown, code:number, role='customer') => api('/orders',code,{role,method:'POST',body});
  const stock = async () => (await pool.query("SELECT available FROM market_stock WHERE city_id='hyderabad' AND product_id='kurta' AND variant='M'")).rows[0].available;
  await checkout(draft,403,'partner');
  await checkout({...draft,expectedTotal:1},409);
  await checkout({...draft,lines:[line,line]},400);
  await checkout({...draft,lines:[{...line,quantity:-1}]},400);
  await checkout({...draft,lines:[{...line,variant:'XXXL'}]},409);
  await checkout({...draft,lines:[line,{product:'pizza',variant:'8 inch',quantity:1}]},409);
  await checkout({...draft,location:{latitude:30,longitude:70}},400);
  await checkout({...draft,pin:'411001'},400);
  assert.equal(await stock(),20);
  const [a,b] = await Promise.all([checkout(draft,201),checkout(draft,201)]);
  assert.equal(a.id,b.id);
  assert.equal(a.total_paise,draft.expectedTotal);
  assert.equal(a.order_lines[0].quantity,2);
  assert.equal(await stock(),18);
  await api('/bookings/'+a.id,404,{role:'other'});
  await checkout({...draft,address:'Changed address'},409);
  await api('/bookings/'+a.id+'/status',200,{role:'customer',method:'PATCH',body:{status:'cancelled',version:1}});
  await api('/bookings/'+a.id+'/status',409,{role:'customer',method:'PATCH',body:{status:'cancelled',version:1}});
  assert.equal(await stock(),20);
  await pool.query("UPDATE market_stock SET available=1 WHERE city_id='hyderabad' AND product_id='kurta' AND variant='M'");
  await checkout({...draft,idempotencyKey:randomUUID()},409);
  assert.equal(await stock(),1);
  const meal = await checkout({...draft,idempotencyKey:randomUUID(),channel:'food',expectedTotal:11900,
    lines:[{product:'dosa',variant:'1 piece',quantity:1}]},201);
  assert.equal(meal.category_id,'food');
  assert.equal(meal.tax_paise+meal.net_paise,11900);
  assert.equal(meal.order_lines[0].name,'Masala dosa');
});

test('delivery requires a pin, applies the 25 km cap before dispatch and records pickup once', async () => {
  const location={latitude:17.4476,longitude:78.3762};
  const draft={cityId:'hyderabad',channel:'food',address:'Test road, Hyderabad',pin:'500032',
    idempotencyKey:randomUUID(),expectedTotal:11900,lines:[{product:'dosa',variant:'1 piece',quantity:1}]};
  const post=(body:unknown,code:number)=>api('/orders',code,{role:'customer',method:'POST',body});
  const move=(latitude:number,code=201)=>api('/worker/location',code,{role:'employee',method:'POST',body:{...location,latitude}});
  await post(draft,400);
  await post({...draft,location,pickup_latitude:0},400);
  await move(location.latitude);
  await move(location.latitude+0.26,400);
  const coverage=(radiusKm:number,dispatchKm:number)=>api('/admin/coverage/hyderabad',200,
    {role:'admin',method:'PATCH',body:{...location,radiusKm,dispatchKm}});
  await coverage(60,60);
  const north=(km:number)=>location.latitude+km/6371*180/Math.PI;
  await post({...draft,location:{...location,latitude:north(25.001)}},400);
  const job=await post({...draft,location},201);
  assert.match(job.pickup_name,/Kitchen/);
  assert.notEqual(job.pickup_latitude,location.latitude);
  const path='/bookings/'+job.id;
  const roster=async()=> (await api('/admin'+path+'/assignees',200,{role:'admin'})).find((r:any)=>r.role==='employee');
  assert.equal(await roster(),undefined);
  await move(north(24.999));
  const assigneeId=(await roster()).id;
  await move(north(25.001));
  assert.equal(await roster(),undefined);
  const assign=(code:number)=>api(path+'/status',code,{role:'admin',method:'PATCH',body:{assigneeId,status:'assigned',version:1}});
  await assign(400);
  await api(path,404,{role:'employee'});
  const feed=(channel:string)=>api('/bookings?channel='+channel,200,{role:'employee'});
  assert.equal((await feed('food')).items.length,0);
  await move(north(-24.9)); // In the city, over 25 km from the kitchen.
  await assign(400);
  await coverage(25,12);
  await move(north(14));
  await assign(400);
  await move(north(1));
  await assign(200);
  assert.equal((await feed('food')).items[0].id,job.id);
  for(const channel of ['shop','services']) assert.ok(!(await feed(channel)).items.some((x:any)=>x.id===job.id));
  const step=(status:string,version:number,code:number,pickupConfirmed?:true)=>
    api(path+'/status',code,{role:'employee',method:'PATCH',body:{status,version,pickupConfirmed}});
  await step('accepted',2,200);
  await step('completed',3,409);
  await step('in_progress',3,400);
  await step('in_progress',3,200,true);
  assert.ok((await api(path,200,{role:'customer'})).picked_up_at);
  await step('in_progress',3,409,true);
  await step('completed',4,200);
  await api(path+'/tracking',404,{role:'customer'});
});

test('two buyers competing for the last item can only reserve it once', async () => {
  const stockKey = "city_id='hyderabad' AND product_id='kurta' AND variant='L'";
  await pool.query('UPDATE market_stock SET available=1 WHERE '+stockKey);
  const stock = async () => (await pool.query('SELECT available FROM market_stock WHERE '+stockKey)).rows[0].available;
  const attempts = await Promise.all(['customer','other'].map(async role => {
    const draft = {cityId:'hyderabad',channel:'shop',address:'Pilot lane, Hyderabad',pin:'500032',
      location:{latitude:17.4476,longitude:78.3762},lines:[{product:'kurta',variant:'L',quantity:1}],
      expectedTotal:89900,idempotencyKey:randomUUID()};
    const response = await fetch(origin+'/v1/orders',{method:'POST',body:JSON.stringify(draft),
      headers:{Authorization:'Bearer '+tokens[role],'Content-Type':'application/json'}});
    return {role,code:response.status,order:await response.json()};
  }));
  assert.deepEqual(attempts.map(a=>a.code).sort(),[201,409]);
  assert.equal(await stock(),0);
  const winner = attempts.find(a=>a.code===201)!;
  const loser = attempts.find(a=>a.code===409)!;
  const path = '/bookings/'+winner.order.id;
  await api(path,404,{role:loser.role});
  const cancel = {role:winner.role, method:'PATCH',body:{status:'cancelled',version:1}};
  await api(path+'/status',200,cancel);
  await api(path+'/status',409,cancel);
  assert.equal(await stock(),1);
});

test('checkout requires UPI and only a matching signed capture can settle once', async (t) => {
  const customer = await api('/me', 200, { role: 'customer' });
  const other = await api('/me', 200, { role: 'other' });
  const booking = await api('/bookings', 201, { role: 'customer', method: 'POST', body: {
    cityId: 'hyderabad', serviceId: 'ac-service', pin: '500032', address: 'Payment test apartment',
    scheduledAt: new Date(Date.now() + 86_400_000).toISOString(), idempotencyKey: randomUUID(),
  } });
  await pool.query("UPDATE bookings SET status='completed' WHERE id=$1", [booking.id]);
  const config = { ...settings(), PAYMENT_MODE: 'razorpay_test' as const,
    RAZORPAY_KEY_ID: 'rzp_test_' + randomUUID(), RAZORPAY_KEY_SECRET: randomUUID(),
    RAZORPAY_WEBHOOK_SECRET: randomUUID() };
  const link = { id: 'plink_test', reference_id: '', short_url: 'https://example.invalid/checkout',
    status: 'created', currency: 'INR', amount: booking.total_paise, upi_link: false };
  const provider = t.mock.method(globalThis, 'fetch', async (url: string, init: RequestInit) => {
    if (init.method === 'POST') {
      assert.equal(url, 'https://api.razorpay.com/v1/payment_links');
      const data = JSON.parse(String(init.body));
      assert.equal(data.upi_link, true);
      assert.equal(data.amount, booking.total_paise);
      assert.equal(data.currency, 'INR');
      link.reference_id = data.reference_id;
    } else {
      assert.equal(init.method, 'GET');
      assert.equal(url, 'https://api.razorpay.com/v1/payment_links/' + link.id);
    }
    return Response.json(link);
  });
  const pay = () => startPayment(pool, config, customer, booking.id);
  await assert.rejects(startPayment(pool, config, other, booking.id), { status: 404 });
  await assert.rejects(pay(), { status: 502 });
  link.upi_link = true;
  assert.equal((await pay()).checkoutUrl, link.short_url);
  link.upi_link = false;
  await assert.rejects(pay(), { status: 502 });
  provider.mock.restore();

  const eventId = randomUUID();
  const capture = (method = 'upi', amount = booking.total_paise, key = config.RAZORPAY_WEBHOOK_SECRET) => {
    const body = { event: 'payment_link.paid', payload: {
      payment_link: { entity: { id: link.id, reference_id: link.reference_id, status: 'paid',
        currency: 'INR', amount_paid: booking.total_paise } },
      payment: { entity: { id: 'pay_test', status: 'captured', method, currency: 'INR', amount } },
    } };
    const raw = Buffer.from(JSON.stringify(body));
    const signature = createHmac('sha256', key).update(raw).digest('hex');
    return testWebhook(pool, config, raw, signature, eventId, body);
  };
  await assert.rejects(capture('upi', booking.total_paise, randomUUID()), { status: 401 });
  await assert.rejects(capture('card'), { status: 400 });
  await assert.rejects(capture('upi', booking.total_paise + 1), { status: 404 });
  await api('/bookings/' + booking.id + '/invoice', 404, { role: 'customer' });
  await Promise.all([capture(), capture()]);
  assert.equal((await pool.query('SELECT id FROM invoices WHERE booking_id=$1', [booking.id])).rowCount, 1);
  assert.equal((await pool.query('SELECT 1 FROM payment_events WHERE provider_event=$1', [eventId])).rowCount, 1);
});

test('only confirmed, fresh authenticator codes or single-use recovery codes can create sessions', async t => {
  const server = await app(pool, { ...settings(), REDIS_URL: undefined, MFA_KEY: randomBytes(32).toString('hex') });
  await server.instance.listen(0, '127.0.0.1');
  const previous = origin;
  origin = 'http://127.0.0.1:' + server.instance.getHttpServer().address().port;
  t.after(async () => { origin = previous; await server.instance.close(); });
  const credentials = { email: 'other@onecare.test', password: secret, expectedRole: 'customer' };
  const post = (path: string, status: number, body: unknown, role?: string) =>
    api('/auth/'+path, status, { method: 'POST', body, role });
  const setup = (role: string) => post('factor/setup', 201, { password: secret }, role);
  tokens.old = (await post('login', 200, credentials)).token;
  await post('factor/setup', 401, {password: secret+'wrong'}, 'other');
  const expired = await setup('other');
  await pool.query("UPDATE authenticator_setups SET expires_at=now()-interval '1 second'");
  await post('factor/confirm', 401, {code:TOTP.generate({secret:expired.secret})}, 'other');
  const enrollment = await setup('other');
  const code = TOTP.generate({ secret: enrollment.secret });
  assert.equal(acceptedStep(enrollment.secret, code, -1, Date.now()+120000), null);
  await post('factor/confirm', 401, {code}, 'old');
  const {recoveryCodes} = await post('factor/confirm', 201, {code}, 'other');
  await api('/me', 401, {role:'old'});
  assert.deepEqual(await post('login', 200, credentials), {requiresOtp:true});
  await post('login', 401, {...credentials,code});
  const db = (await pool.query('SELECT * FROM authenticators')).rows[0];
  assert.ok(!db.sealed_secret.includes(enrollment.secret));
  assert.ok(!JSON.stringify(db).includes(recoveryCodes[0].replaceAll('-', '')));
  const race = async (token: string) => {
    const replies = await Promise.all([1,2].map(() => fetch(origin+'/v1/auth/login', {method:'POST',
      headers:{'Content-Type':'application/json'},body:JSON.stringify({...credentials,code:token})})));
    assert.deepEqual(replies.map(r=>r.status).sort(), [200,401]);
    return (await replies.find(r=>r.ok)!.json()).token;
  };
  await race(TOTP.generate({secret:enrollment.secret,timestamp:(Number(db.last_step)+1)*30000}));
  tokens.recovered = await race(recoveryCodes[0]);
  assert.equal((await api('/auth/factor',200,{role:'recovered'})).remaining,7);
  const replacement = await setup('recovered');
  await post('factor/confirm',201,{code:TOTP.generate({secret:replacement.secret})},'recovered');
  await api('/me',401,{role:'other'});
  await post('login',401,{...credentials,code:recoveryCodes[1]});
  await pool.query('UPDATE users SET factor_failures=4 WHERE email=$1',[credentials.email]);
  await post('login',401,{...credentials,code:'invalid'});
  await post('login',429,credentials);
});
