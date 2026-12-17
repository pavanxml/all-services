import { defineConfig } from '@playwright/test';

export default defineConfig({
  testDir: './test',
  timeout: 120_000,
  expect: { timeout: 15_000 },
  use: {
    baseURL: process.env.ONECARE_WEB_URL ?? 'http://127.0.0.1:3000',
    viewport: { width: 1366, height: 900 },
    channel: process.env.BROWSER_CHANNEL || undefined,
    launchOptions: { executablePath: process.env.CHROMIUM_PATH || undefined },
    screenshot: 'only-on-failure',
  },
});
