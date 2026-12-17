import 'reflect-metadata';
import { Module } from '@nestjs/common';
import { NestFactory } from '@nestjs/core';
import type { NestExpressApplication } from '@nestjs/platform-express';
import type { NextFunction, Request, Response } from 'express';
import helmet from 'helmet';
import Redis from 'ioredis';
import type { Pool } from 'pg';
import type { Config } from './config';
import { ApiController, DATABASE, SETTINGS } from './controller';

export async function app(pool: Pool, config: Config) {
  @Module({
    controllers: [ApiController],
    providers: [{ provide: DATABASE, useValue: pool }, { provide: SETTINGS, useValue: config }],
  })
  class ApiModule {}

  const instance = await NestFactory.create<NestExpressApplication>(ApiModule, {
    rawBody: true, logger: ['error', 'warn'],
  });
  if (config.TRUST_PROXY === '1') instance.set('trust proxy', 1);
  instance.use(helmet());
  instance.useBodyParser('json', { limit: '1100kb' });
  instance.enableCors({
    origin: config.CORS_ORIGINS.split(',').map((origin) => origin.trim()).filter(Boolean),
    methods: ['GET','POST','PATCH','DELETE','OPTIONS'], allowedHeaders: ['Content-Type','Authorization','Last-Event-ID'],
  });
  const redis = config.REDIS_URL ? new Redis(config.REDIS_URL, { lazyConnect: true, maxRetriesPerRequest: 0, enableOfflineQueue: false }) : null;
  redis?.on('error', () => {});
  if (redis) await redis.connect().catch(() => process.stderr.write('Redis unavailable, using process rate limits\n'));
  const local = new Map<string, number>();
  let minute = -1;
  instance.use(async (req: Request, res: Response, next: NextFunction) => {
    if (req.method === 'OPTIONS' || req.path === '/v1/health') return next();
    const started = Date.now();
    res.once('finish', () => process.stdout.write(JSON.stringify({
      method: req.method, status: res.statusCode, durationMs: Date.now() - started,
    }) + '\n'));
    res.set('Cache-Control', 'no-store');
    const auth = req.path.startsWith('/v1/auth/');
    const window = Math.floor(started / 60_000);
    if (minute !== window) { local.clear(); minute = window; }
    const key = 'onecare:' + window + ':' + (auth ? 'auth:' : 'api:') + (req.ip ?? 'unknown');
    const count = redis?.status === 'ready'
      ? await redis.eval("local n=redis.call('INCR',KEYS[1]); if n==1 then redis.call('EXPIRE',KEYS[1],65) end; return n", 1, key).catch(() => null)
      : null;
    const requests = typeof count === 'number' ? count : (local.get(key) ?? 0) + 1;
    if (count === null) local.set(key, requests);
    if (requests > (auth ? 20 : 180)) {
      res.set('Retry-After', '60').status(429).json({ message: 'Too many requests. Try again in a minute.' });
      return;
    }
    next();
  });
  return { instance, closeRedis: () => redis?.disconnect() };
}
