import { expect, test } from '@playwright/test';

const password = process.env.DEMO_PASSWORD;
const prefix = process.env.ONECARE_TEST_PREFIX ?? '';
const api = (process.env.NEXT_PUBLIC_API_URL ?? 'http://127.0.0.1:4100') + '/v1';

test('the web administrator sees and dispatches a booking created through the same API', async ({ page, request }) => {
  if (!api.startsWith('http://127.0.0.1:') && (!prefix || !api.startsWith('https://'))) throw new Error('Use dedicated pilot credentials over HTTPS');
  test.skip(!password, 'Start the local demo API and set DEMO_PASSWORD');
  const login = await request.post(api + '/auth/login', { data: {
    email: prefix+'customer@onecare.test', password, expectedRole: 'customer',
  } });
  expect(login.ok()).toBeTruthy();
  const { token } = await login.json();
  const admin = await request.post(api + '/auth/login', { data: {
    email: prefix+'admin@onecare.test', password, expectedRole: 'admin',
  } });
  expect(admin.ok()).toBeTruthy();
  const fixture = prefix + crypto.randomUUID();
  const worker = await request.post(api + '/admin/staff', {
    headers: { Authorization: 'Bearer ' + (await admin.json()).token },
    data: { name: 'Dashboard Test Employee', email: fixture + '@onecare.test', password, phone: '9199991010', cityId: 'hyderabad', role: 'employee' },
  });
  expect(worker.status()).toBe(201);
  const assignee = await worker.json();
  const scheduledAt = new Date(Date.now() + 8 * 24 * 3_600_000).toISOString();
  const created = await request.post(api + '/bookings', { headers: { Authorization: 'Bearer ' + token }, data: {
    cityId: 'hyderabad', serviceId: 'leak-repair', pin: '500032', address: 'Dashboard integration fixture',
    scheduledAt, idempotencyKey: crypto.randomUUID(),
  } });
  expect(created.status()).toBe(201);
  const booking = await created.json();

  await page.goto('/');
  await expect(page.getByAltText('ONECARE')).toBeVisible();
  await page.getByRole('button', { name: 'Show password' }).click();
  await expect(page.getByLabel('Password', { exact: true })).toHaveAttribute('type', 'text');
  await page.getByRole('button', { name: 'Hide password' }).click();
  await expect(page.getByLabel('Password', { exact: true })).toHaveAttribute('type', 'password');
  await page.getByLabel('Email address').fill(prefix+'admin@onecare.test');
  await page.getByLabel('Password', { exact: true }).fill(password!);
  await page.getByRole('button', { name: 'Sign in' }).click();
  await expect(page.getByRole('heading', { name: 'Operations overview' })).toBeVisible();
  if (api.startsWith('http://127.0.0.1:')) {
    const email = crypto.randomUUID() + '@onecare.test';
    const applicant = { email, password, expectedRole: 'employee' };
    const application = await request.post(api + '/auth/apply', { data: {
      name: 'Signup Test Employee', email, password, phone: '9199991011', cityId: 'hyderabad', role: 'employee',
    } });
    expect(application.status()).toBe(201);
    expect((await request.post(api + '/auth/login', { data: applicant })).status()).toBe(403);
    await page.getByRole('navigation').getByRole('button', { name: 'Signups', exact: true }).click();
    await page.getByRole('article').filter({hasText:'Signup Test Employee'}).getByRole('button', { name: 'Review signup' }).click();
    const signup = page.getByRole('dialog', {name:'Review signup'});
    await expect(signup.getByText(email)).toBeVisible();
    await signup.getByRole('button', {name:'Approve account'}).click();
    await expect(signup).toBeHidden();
    const approved = await request.post(api + '/auth/login', { data: applicant });
    expect(approved.status()).toBe(200);
    await request.post(api + '/auth/logout', {headers: { Authorization: 'Bearer ' + (await approved.json()).token }});
  }
  await page.getByRole('button', {name:'Account security'}).click();
  await expect(page.getByRole('button',{name:'Set up authenticator'})).toBeVisible();
  await page.getByRole('button',{name:'Close',exact:true}).click();
  await page.getByRole('navigation').getByRole('button', { name: 'Bookings', exact: true }).click();
  await page.getByRole('button', { name: booking.reference, exact: true }).click();
  const dialog = page.getByRole('dialog', { name: 'Booking details' });
  await dialog.getByLabel('Assign provider or employee').selectOption(assignee.id);
  await dialog.getByRole('button', { name: 'Assign booking' }).click();
  await expect(dialog).toBeHidden();
  const actual = await request.get(api + '/bookings/' + booking.id, { headers: { Authorization: 'Bearer ' + token } });
  expect(await actual.json()).toMatchObject({ status: 'assigned', assigned_name: assignee.name });
  await page.setViewportSize({ width: 390, height: 844 });
  await page.getByRole('button', { name: 'Toggle navigation' }).click();
  await page.getByRole('navigation').getByRole('button', { name: 'Overview' }).click();
  await expect(page.getByRole('heading', { name: 'Operations overview' })).toBeVisible();
  await expect(page.getByRole('heading', { name: 'Recent bookings' })).toBeVisible();
  await expect.poll(() => page.locator('html').evaluate((root) => root.scrollWidth)).toBeLessThanOrEqual(390);
  await expect.poll(() => page.locator('.booking-card .table-scroll').evaluate(root => root.scrollWidth <= root.clientWidth)).toBeTruthy();
  await page.setViewportSize({ width: 1366, height: 900 });
  if (process.env.ONECARE_SCREENSHOT_PATH) {
    await page.screenshot({ path: process.env.ONECARE_SCREENSHOT_PATH, fullPage: true });
  }
  await request.patch(api + '/bookings/' + booking.id + '/status', { headers: { Authorization: 'Bearer ' + token },
    data: { status: 'cancelled', version: 2 } });
  await page.getByRole('navigation').getByRole('button', { name: 'Coverage' }).click();
  await page.getByLabel('City', { exact: true }).selectOption('hyderabad');
  await expect(page.getByRole('heading', { name: 'Hyderabad service area' })).toBeVisible();
  await page.getByRole('button', { name: 'Load street map' }).click();
  await expect(page.locator('.coverage-map.leaflet-container')).toBeVisible();
  await expect(page.getByRole('link', { name: 'OpenStreetMap contributors' })).toBeVisible();
  if (prefix) return; // Never edit a hosted city's settings as part of a smoke test.
  await page.getByRole('button', { name: 'Save coverage' }).click();
  await expect(page.getByText('Coverage saved for Hyderabad')).toBeVisible();
});
