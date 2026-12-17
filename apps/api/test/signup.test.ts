import assert from 'node:assert/strict';
import { randomBytes } from 'node:crypto';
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
  await pool.query(`INSERT INTO users(email,name,phone,role,password_digest)
    VALUES('admin@onecare.test','Admin','+919100000001','admin',$1)`, [digest]);
  ({ instance } = await app(pool, { ...settings(), PAYMENT_MODE: 'local_sandbox', REDIS_URL: undefined }));
  await instance.listen(0, '127.0.0.1');
  const address = instance.getHttpServer().address();
  origin = 'http://127.0.0.1:' + address.port;
  const admin = await api('/auth/login', 200, { method: 'POST', body: { email: 'admin@onecare.test', expectedRole: 'admin', password: secret } });
  tokens.admin = admin.token;
});

after(async () => {
  await instance?.close();
  await pool?.end();
  await hostPool?.query('DROP SCHEMA IF EXISTS ' + testSchema + ' CASCADE');
  await hostPool?.end();
});


const customer = { email: 'buyer@onecare.test', name: 'Test Buyer', phone: '9123456789', password: secret };
const applicant = (role: string) => ({ ...customer, role, cityId: 'hyderabad', email: role + '@onecare.test' });
const submit = (body: unknown, status: number) => api('/auth/apply', status, { method: 'POST', body });
const login = (role: string, status: number, password = secret, expectedRole = role) =>
  api('/auth/login', status, { method: 'POST', body: { email: applicant(role).email, password, expectedRole } });
const decide = (id: string, decision: string, status: number, role = 'admin') =>
  api('/admin/signups/' + id, status, { role, method: 'PATCH', body: { decision } });

test('customers sign up immediately, public roles are fixed and there is just one active admin', async () => {
  const result = await api('/auth/register', 201, { method: 'POST', body: customer });
  tokens.customer = result.token;
  assert.equal((await api('/me', 200, {role: 'customer'})).role, 'customer');
  await api('/auth/register', 400, { method: 'POST', body: { ...customer, role: 'admin' } });
  await submit(applicant('admin'), 400);
  await submit({ ...applicant('employee'), active: true }, 400);
  await submit({ ...applicant('employee'), cityId: 'unavailable' }, 409);
  await submit({ ...applicant('employee'), phone: '123' }, 400);
  await api('/admin/staff', 400, {role:'admin', method:'POST', body: applicant('admin')});
  await assert.rejects(pool.query(`INSERT INTO users(email,name,phone,role,password_digest)
    SELECT 'another@onecare.test',name,phone,role,password_digest FROM users WHERE role='admin'`), { code: '23505' });
});

test('only an admin in scope can review, no pending login, duplicate or premature activation', async () => {
  for (const role of ['employee','partner']) {
    assert.deepEqual(await submit(applicant(role), 201), {status:'pending'});
    assert.match((await login(role, 403)).message, /approval/);
  }
  await submit({ ...applicant('employee'), email: 'EMPLOYEE@onecare.test' }, 409);
  await login('employee', 401, secret + 'x');
  await login('partner', 401, secret, 'employee');
  await api('/admin/signups', 401);
  await api('/admin/signups', 403, {role:'customer'});
  assert.deepEqual(await cityApi('/admin/signups', 200), []);
  const list = await api('/admin/signups?city=hyderabad', 200, {role:'admin'});
  assert.equal(list.length, 2);
  assert.equal((await api('/admin/summary',200,{role:'admin'})).pendingSignups,2);
  assert.deepEqual(Object.keys(list[0]).sort(), ['city_name','created_at','email','id','name','phone','role']);
  const first = list[0].id;
  await decide(first,'approved',403,'customer');
  await decide(first,'active',400);
  await cityApi('/admin/signups/' + first, 409, {method:'PATCH', body:{decision:'approved'}});
  await assert.rejects(pool.query("UPDATE users SET active=true WHERE signup_status='pending'"), {code:'23514'});
  assert.deepEqual(await api('/admin/assignees/hyderabad', 200, {role:'admin'}), []);
  assert.equal((await pool.query("SELECT 1 FROM sessions JOIN users ON user_id=id WHERE signup_status='pending'")).rowCount, 0);
});

test('one decision wins, approval enables login, partner verification remains separate, rejection blocks login', async () => {
  const list = await api('/admin/signups', 200, {role:'admin'});
  for (const {id,role} of list) {
    const reviews = await Promise.all([1,2].map(() => fetch(origin + '/v1/admin/signups/' + id, {
      method:'PATCH', headers:{ Authorization:'Bearer ' + tokens.admin, 'Content-Type':'application/json' },
      body:JSON.stringify({decision:'approved'}),
    })));
    assert.deepEqual(reviews.map(r => r.status).sort(), [200,409]);
    await decide(id,'rejected',409);
    const result = await login(role, 200);
    tokens[role] = result.token;
    assert.equal((await api('/me',200,{role})).role, role);
    await api('/admin/signups',403,{role});
  }
  assert.equal((await api('/partner/profile',200,{role:'partner'})).status, 'unsubmitted');
  assert.deepEqual((await api('/admin/assignees/hyderabad',200,{role:'admin'})).map((u: any)=>u.role), ['employee']);
  await submit({...applicant('rejected'), role:'employee'},201);
  const [last] = await api('/admin/signups',200,{role:'admin'});
  await decide(last.id,'rejected',200);
  await decide(last.id,'approved',409);
  assert.match((await login('rejected',403,secret,'employee')).message, /declined/);
  assert.deepEqual(await api('/admin/signups',200,{role:'admin'}), []);
  assert.equal((await api('/admin/summary',200,{role:'admin'})).pendingSignups,0);
  assert.equal((await pool.query("SELECT 1 FROM audit_logs WHERE action IN ('signup.approved','signup.rejected') AND actor_id IS NOT NULL")).rowCount,3);
});
