// Run against the loopback demo only. Each check uses the actual Flutter view
// and the same PostgreSQL-backed API as the dashboard.
import { chromium, expect } from '@playwright/test';
import { mkdir } from 'node:fs/promises';
import { join } from 'node:path';
import { randomUUID } from 'node:crypto';

const password = process.env.DEMO_PASSWORD;
if (!password) throw new Error('Export DEMO_PASSWORD for the local ONECARE demo.');
const directory = process.env.ONECARE_SHOTS ?? '.local/screens';
const ports = {customer:4300,partner:4301,employee:4302,admin:4303};
const selected = process.argv.slice(2);
const host = 'http://127.0.0.1';
const api = host + ':4100/v1';
const timeout = 60000;
await mkdir(directory, {recursive:true});

async function call(path, token, body, method = body ? 'POST' : 'GET') {
  const response = await fetch(api + path, {
    method, headers:{'Content-Type':'application/json', ...(token ? {Authorization:'Bearer ' + token} : {})},
    body:body && JSON.stringify(body), signal:AbortSignal.timeout(timeout),
  });
  if (!response.ok) throw new Error(path + ' returned ' + response.status);
  return response.status === 204 ? null : response.json();
}
const login = role => call('/auth/login',null,{email:role+'@onecare.test',password,expectedRole:role});
const buyer = await login('customer');
const dispatcher = await login('admin');

const browser = await chromium.launch({
  executablePath:process.env.CHROMIUM_PATH || undefined,
  channel:process.env.BROWSER_CHANNEL || undefined,
  args:['--disable-gpu'],
});
const button = (page, name) => page.getByRole('button',{name,exact:true}).first();
async function shows(page, label) {
  await expect.poll(async () => page.locator('body').ariaSnapshot(), { timeout: 20000 }).toContain(label);
}
const click = async (page, name) => {
  const target = button(page,name);
  await target.waitFor({state:'attached'});
  await target.click({force:true});
  await page.waitForTimeout(550);
};
async function screenshot(page, name) {
  await page.waitForTimeout(900);
  await page.screenshot({path:join(directory,name+'.png')});
}
async function customerPages(page) {
  const tab = async name => {
    await page.getByRole('tab',{name}).click({force:true});
    await page.waitForTimeout(700);
  };
  await tab('Updates');
  await shows(page,'Unread');
  await screenshot(page,'updates');
  await tab('Account');
  await shows(page,'Membership');
  await screenshot(page,'account');
  await page.mouse.move(176,655);
  await page.mouse.wheel(0,490);
  await shows(page,'Sign out');
  await screenshot(page,'account-controls');
  await page.getByRole('button',{name:/Account security/}).first().click({force:true});
  await shows(page,'Set up authenticator');
  await screenshot(page,'security');
  await click(page,'Back');
  await tab('Discover');
  await click(page,'Book');
  await shows(page,'Service address');
  await screenshot(page,'appointment');
  const tiles = [];
  page.on('response',response=>{
    if(response.ok() && response.url().includes('tile.openstreetmap.org/') &&
      response.headers()['content-type']?.startsWith('image/')) tiles.push(response.url());
  });
  await click(page,'Choose on map');
  await shows(page,'Use this pin');
  await expect.poll(()=>tiles.length,{timeout:30000}).toBeGreaterThan(1);
  // The camera fits the service area in the central part of the 390 × 844 view.
  await page.mouse.click(53,183);
  await shows(page,'Outside the service area');
  await expect(button(page,'Use this pin')).toBeDisabled();
  await screenshot(page,'map-outside');
  await page.mouse.click(184,350);
  await shows(page,'Within the service area');
  await expect(button(page,'Use this pin')).toBeEnabled();
  await screenshot(page,'map-inside');
  await click(page,'Use this pin');
  await shows(page,'Map pin set');
  await screenshot(page,'pinned-appointment');
  console.log('Map tiles, radius, blocked outside pin and accepted inside pin passed');
}
async function fill(page, index, value) {
  const field = page.getByRole('textbox').nth(index);
  await field.click({force:true});
  await page.keyboard.insertText(value);
}
async function view(role,errors) {
  const page = await browser.newPage({viewport:{width:390,height:844},deviceScaleFactor:1.5});
  page.setDefaultTimeout(timeout);
  page.on('pageerror', e=>errors.push(e.message.slice(0,120)));
  page.on('console', m=>{
    if (/overflowed by|exception caught by|unhandled exception|assertion failed/i.test(m.text())) errors.push(m.text().slice(0,440));
  });
  await page.goto(host+':'+ports[role]);
  await page.locator('flt-semantics-placeholder').evaluate(node=>node.click());
  if (role==='customer') {
    await shows(page,'Hyderabad');
    await screenshot(page,'customer');
    await page.getByRole('tab',{name:'Bookings'}).click({force:true});
  }
  await page.getByRole('textbox').nth(1).waitFor({state:'attached'});
  await page.waitForTimeout(480);
  await screenshot(page,role+'-login');
  await fill(page,0,role+'@onecare.test');
  await fill(page,1,password);
  const signedIn = page.waitForResponse(r=>r.url().endsWith('/auth/login') && r.request().method()==='POST');
  await click(page,'Sign in');
  expect((await signedIn).status()).toBe(200);
  const title = {customer:'Your bookings',partner:'Your jobs',employee:'Field assignments',admin:'Operations queue'}[role];
  await shows(page,title);
  return page;
}
const destination = {latitude:17.4476, longitude:78.3762};
const workerPosition = {latitude:17.4506,longitude:78.3806};
async function create(pinned) {
  return call('/bookings',buyer.token,{
    ...(pinned?{location:destination}:{}),
    serviceId:'home-clean',cityId:'hyderabad',pin:'500032',address:'ONECARE preview, Gachibowli',
    scheduledAt:new Date(Date.now()+60*86400000).toISOString(),idempotencyKey:randomUUID(),
  });
}

async function verify(role) {
  if(!Object.hasOwn(ports,role))throw new Error('Unknown role '+role);
  const errors = [];
  const pinned = process.env.ONECARE_CHECK_MAP==='1' && role!=='admin';
  const item = await create(pinned);
  const tracking='/bookings/'+item.id+'/tracking';
  let worker;
  let page;
  try {
    worker = await login(role==='admin'||role==='customer'?'partner':role);
    if (pinned) await call('/worker/location',worker.token,workerPosition);
    const assign = () => call('/bookings/'+item.id+'/status',dispatcher.token,
      {version:item.version,status:'assigned',assigneeId:worker.user.id},'PATCH');
    if (role==='partner'||role==='employee') await assign();
    page = await view(role,errors);
    if (role==='customer') {
      await shows(page,item.reference);
      await screenshot(page,'bookings');
      await click(page,'View booking');
      await shows(page,'Booking progress');
      await assign();
      await shows(page,'Assigned to '+worker.user.name);
      await screenshot(page,'booking-detail');
      if (pinned) {
        await call('/bookings/'+item.id+'/status',worker.token,{status:'accepted',version:2},'PATCH');
        await call(tracking,worker.token,workerPosition);
        await page.mouse.move(192,683);
        await page.mouse.wheel(0,397);
        await shows(page,'Straight-line distance');
        await screenshot(page,'customer-tracking');
        await call(tracking,worker.token,undefined,'DELETE');
        await shows(page,'Your professional will appear');
        await screenshot(page,'booking-controls');
        await click(page,'Back');
        await customerPages(page);
      }
    } else if(role==='admin') {
      await screenshot(page,'admin');
      await page.getByRole('tab',{name:'Dispatch'}).click({force:true});
      await shows(page,item.reference);
      await screenshot(page,'dispatch');
      await click(page,'Review request');
      await click(page,'Assign booking');
      const assignee=page.getByRole('button',{name:new RegExp(worker.user.name)}).first();
      await assignee.click({force:true});
      await expect.poll(async()=> (await call('/bookings/'+item.id,buyer.token)).assigned_to,{timeout}).toEqual(worker.user.id);
    } else {
      await shows(page,item.reference);
      await screenshot(page,role);
      await click(page,'View job');
      for(const [label,status] of [['Accept job','accepted'],['Start service','in_progress'],['Complete service','completed']]){
        await click(page,label);
        await expect.poll(async()=> (await call('/bookings/'+item.id,buyer.token)).status,{timeout}).toEqual(status);
        if(pinned && status==='accepted'){
          await page.context().grantPermissions(['geolocation']);
          await page.context().setGeolocation(workerPosition);
          await page.mouse.move(188,645);
          await page.mouse.wheel(0,396);
          await shows(page,'Share live location');
          await click(page,'Share live location');
          await expect.poll(async()=> (await call(tracking,buyer.token)).location?.latitude,{timeout:20000}).toEqual(workerPosition.latitude);
          await shows(page,'Straight-line distance');
          await screenshot(page,role+'-tracking');
          await click(page,'Stop sharing');
          await expect.poll(async()=> (await call(tracking,buyer.token)).location,{timeout:10000}).toBeNull();
          await page.mouse.wheel(0,-800);
          await page.waitForTimeout(900);
        }
      }
    }
    expect(errors).toEqual([]);
    console.log(role+' UI passed');
  } catch (error) {
    if (page) await screenshot(page,role+'-failed');
    throw error;
  } finally {
    await page?.close();
    if (item) {
      const latest = await call('/bookings/'+item.id,buyer.token);
      if(['requested','assigned','accepted'].includes(latest.status)){
        await call('/bookings/'+item.id+'/status',buyer.token,{status:'cancelled',version:latest.version},'PATCH');
      }
    }
    if(worker&&pinned)await call('/worker/location',worker.token,undefined,'DELETE');
    if(worker)await call('/auth/logout',worker.token,undefined,'POST');
  }
}

try{
  for(const role of selected.length?selected:['customer','admin','partner','employee'])await verify(role);
}finally{
  await browser.close();
  for(const actor of [buyer,dispatcher])await call('/auth/logout',actor.token,undefined,'POST');
}
