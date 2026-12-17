import { loadEnvironment, settings } from './config';
import { database, migrate, transaction } from './database';
import { hashPassword, validate, password } from './security';
import { z } from 'zod';

async function seed() {
  loadEnvironment();
  const config = settings();
  const demo = process.argv.includes('--demo');
  const adminEmail = demo ? 'admin@onecare.test' : validate(z.email(), process.env.BOOTSTRAP_ADMIN_EMAIL);
  if (demo && !['127.0.0.1','localhost'].includes(new URL(config.DATABASE_URL).hostname)) {
    throw new Error('Demo fixtures require a loopback PostgreSQL host');
  }
  const digest = await hashPassword(validate(password, demo ? process.env.DEMO_PASSWORD : process.env.BOOTSTRAP_ADMIN_PASSWORD));
  const adminPhone = demo ? '+919000000001' : validate(z.string().regex(/^\+91[6-9]\d{9}$/), process.env.BOOTSTRAP_ADMIN_PHONE);
  const pool = database(config.DATABASE_URL);
  try {
    await migrate(pool);
    await transaction(pool, async (db) => {
      await db.query(
        `INSERT INTO users (name,email,phone,password_digest,role) VALUES ('ONECARE Admin',$1,$2,$3,'admin')
         ON CONFLICT (email) DO NOTHING`, [adminEmail.toLowerCase(), adminPhone, digest],
      );
      if (!demo) return;
      await db.query(
        `INSERT INTO users (name,email,phone,password_digest,role,city_id) VALUES
         ('Ananya Rao','customer@onecare.test','+919000000002',$1,'customer',NULL),
         ('Rahul Verma','partner@onecare.test','+919000000003',$1,'partner','hyderabad'),
         ('Priya Reddy','employee@onecare.test','+919000000004',$1,'employee','hyderabad'),
         ('Kabir Shah','review@onecare.test','+919000000005',$1,'partner','bengaluru')
         ON CONFLICT (email) DO NOTHING`, [digest],
      );
      await db.query(`INSERT INTO partner_profiles (user_id,business_name,status) SELECT id,name || ' Services',
         CASE WHEN email='review@onecare.test' THEN 'pending' ELSE 'approved' END FROM users
         WHERE email IN ('partner@onecare.test','review@onecare.test') ON CONFLICT DO NOTHING`);
      if (!process.argv.includes('--sample-bookings')) return;
      await db.query(
        `INSERT INTO bookings (customer_id,city_id,service_id,assigned_to,scheduled_at,address,pin,status,
           net_paise,tax_paise,gst_bps,idempotency_key,request_hash,created_at)
         SELECT u.id,cs.city_id,cs.service_id,CASE WHEN n%4=2 THEN staff.id ELSE NULL END,now() + make_interval(hours=>n),
           'Sample address, Hyderabad','500032',
           (ARRAY['completed','requested','in_progress','completed','requested','cancelled','completed'])[1+n%7],
           cs.price_paise,round(cs.price_paise * cs.gst_bps / 10000.0),cs.gst_bps,
           md5('onecare-sample-' || n)::uuid,'demo',now()-make_interval(days=>n%7,hours=>n%4)
         FROM generate_series(1,23) n JOIN users u ON u.email='customer@onecare.test'
         JOIN users staff ON staff.email='employee@onecare.test'
         JOIN city_services cs ON cs.city_id='hyderabad' AND cs.service_id=
           (ARRAY['ac-service','home-clean','leak-repair','fan-install','wifi-setup'])[1+n%5]
         ON CONFLICT (customer_id,idempotency_key) DO NOTHING`,
      );
    });
  } finally {
    await pool.end();
  }
}

seed().catch((error: Error) => { process.stderr.write(error.message + '\n'); process.exitCode = 1; });
