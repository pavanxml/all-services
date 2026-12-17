import { app } from './app';
import { loadEnvironment, settings } from './config';
import { database, migrate } from './database';

async function main() {
  loadEnvironment();
  const config = settings();
  const pool = database(config.DATABASE_URL);
  pool.on('error', () => process.stderr.write('A database connection failed\n'));
  await migrate(pool, process.env.SCHEMA_MODE === 'verify');
  const cleanExpired = async () => {
    await pool.query('DELETE FROM sessions WHERE expires_at<now()');
    await pool.query("DELETE FROM authenticator_setups WHERE expires_at<=now()");
    await pool.query("DELETE FROM visit_locations WHERE updated_at<=now()-interval '60 seconds'");
    await pool.query("DELETE FROM worker_locations WHERE updated_at<now()-interval '30 minutes'");
  };
  await cleanExpired();
  const maintenance = setInterval(() => {
    cleanExpired().catch(() => process.stderr.write('Scheduled expiry cleanup failed\n'));
  }, 60_000);
  maintenance.unref();
  const { instance, closeRedis } = await app(pool, config);
  await instance.listen(config.PORT, config.HOST);
  process.stdout.write('ONECARE API listening on port ' + config.PORT + '\n');
  const shutdown = async () => {
    clearInterval(maintenance);
    await instance.close();
    closeRedis();
    await pool.end();
  };
  process.once('SIGTERM', shutdown);
  process.once('SIGINT', shutdown);
}

main().catch(() => {
  process.stderr.write('ONECARE startup failed. Check environment configuration, TLS and migrations.\n');
  process.exitCode = 1;
  setTimeout(() => process.exit(1), 100).unref();
});
