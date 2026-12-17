import { existsSync } from 'node:fs';
import { resolve } from 'node:path';
import { z } from 'zod';

export function loadEnvironment() {
  const path = resolve(__dirname, '../../../.env');
  if (existsSync(path)) process.loadEnvFile(path);
}

export function settings() {
  return z.object({
    DATABASE_URL: z.url(),
    MFA_KEY: z.string().min(32).optional(),
    REDIS_URL: z.url().optional(),
    PORT: z.coerce.number().min(1).max(65535).default(4100),
    HOST: z.string().default('127.0.0.1'),
    CORS_ORIGINS: z.string().default('http://localhost:3000,http://127.0.0.1:3000'),
    TRUST_PROXY: z.enum(['0','1']).default('0'),
    PAYMENT_MODE: z.enum(['disabled','local_sandbox','razorpay_test']).default('disabled'),
    RAZORPAY_KEY_ID: z.string().startsWith('rzp_test_').optional(),
    RAZORPAY_KEY_SECRET: z.string().min(12).optional(),
    RAZORPAY_WEBHOOK_SECRET: z.string().min(16).optional(),
    GOOGLE_MAPS_API_KEY: z.string().min(16).optional(),
  }).refine((value) => process.env.NODE_ENV !== 'production' ||
    (Boolean(value.MFA_KEY) && value.PAYMENT_MODE !== 'local_sandbox'),
    'Hosted deployments require MFA_KEY and forbid simulated payments',
  ).refine(
    (value) => value.PAYMENT_MODE !== 'razorpay_test' ||
      Boolean(value.RAZORPAY_KEY_ID && value.RAZORPAY_KEY_SECRET && value.RAZORPAY_WEBHOOK_SECRET),
    'Razorpay test mode requires test credentials and a webhook secret',
  ).parse(process.env);
}
export type Config = ReturnType<typeof settings>;
