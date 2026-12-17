# ONECARE

ONECARE is an India-focused essential services pilot with four independent Flutter apps and a private Next.js administration dashboard. All clients use one NestJS API and PostgreSQL database.

| App | Workflow |
| --- | --- |
| Customer | Browse services by city, search, choose a PIN and appointment, book for home or business, follow progress, get support and view sandbox payment and GST records |
| Service Partner | Share a dispatch location, manage assigned jobs, submit a business profile and a private review PDF |
| Employee | Share a dispatch location, view assignments, open directions, accept or start an assignment and record completion |
| Admin mobile | View operations, dispatch bookings, review profiles and resolve support tickets |
| Admin web | Manage bookings and providers, configure city coverage on an OpenStreetMap view, see operational reports and review the audit trail |

See the [architecture and checklist](docs/architecture.md), [API reference](docs/api.md), and [deployment and device setup](docs/deployment.md).

## Run locally

Use Node 24, Flutter 3.44.4 and a PostgreSQL instance. The API applies schema migrations on startup. Redis is optional.

1. Copy `.env.example` to `.env`; set `DATABASE_URL` and choose a unique password of at least 12 characters for `DEMO_PASSWORD` if using the demo.
2. Run `npm ci` and `npm run seed -w @onecare/api -- --demo --sample-bookings`. The demo seed requires a loopback PostgreSQL URL. It creates `customer@onecare.test`, `partner@onecare.test`, `employee@onecare.test` and `admin@onecare.test` with your local demo password.
3. Run `npm run dev:api` and `npm run dev:web` in separate terminals. Readiness is at `http://127.0.0.1:4100/v1/health`. The dashboard opens at `http://localhost:3000`.
4. Run the Flutter app of your choice under `apps/customer`, `apps/partner`, `apps/employee` or `apps/admin-mobile`. Supply a device-reachable URL with `--dart-define=ONECARE_API_URL=…`.

The catalog starts with 19 configurable pilot offerings across 15 categories and three Indian cities. These prices, tax rates and opening coverage areas are pilot data.

## Verify

- `npm test` creates and drops an isolated schema on `TEST_DATABASE_URL` or `DATABASE_URL`. It uses genuine PostgreSQL transactions and HTTP.
- `npm run build` builds the API and exports the admin web application.
- Run `flutter analyze` and `flutter test` in the shared package and each Flutter project. With the local demo API running and `DEMO_PASSWORD` exported, the Customer test suite signs in through all four actual app entry-point roles and exercises two bookings over HTTP.
- After installing Chromium with `npx playwright install chromium`, run `npm run test:browser` with the same environment and the local dashboard running. It dispatches an API-created booking from the dashboard and confirms the result through the customer API.
