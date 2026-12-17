# ONECARE

ONECARE is an India-focused services, shopping and food delivery pilot with four independent Flutter apps and a private Next.js administration dashboard. All clients use one NestJS API and PostgreSQL database.

| App | Workflow |
| --- | --- |
| Customer | Switch between Services, Shop and Food. Book visits, choose sizes, filter dishes, review separate baskets, track orders and get support. |
| Service Partner | Share a dispatch location, manage assigned jobs, submit a business profile and a private review PDF |
| Employee | Share a dispatch location, view assignments, open directions, accept or start an assignment and record completion |
| Admin mobile | Approve signups, view operations, dispatch bookings, review profiles and resolve support tickets |
| Admin web | Manage bookings and providers, configure city coverage on an OpenStreetMap view, see operational reports and review the audit trail |

See the [architecture and checklist](docs/architecture.md), [API reference](docs/api.md), and [deployment and device setup](docs/deployment.md).

## Signup and admin review

- In Customer, tap **Sign in → Sign up**. Creating a customer account signs you in immediately.
- In Service Partner or Employee, tap **Sign up**, choose the city where you work, and enter your full name, Indian mobile number, email and a password of 12–128 characters. Use a different email for each role. The app keeps you signed out until the administrator approves the request.
- Use the existing Admin login. Open **Overview → Pending signups** or **Providers → Signups** on mobile, or **Signups** in the web console. Verify the applicant independently before you grant access. Contact information is self-reported. Declining a signup is final in this version.
- After approval, sign in with the original email and password. A Partner must also complete **Verification** before dispatch. The team checks business details separately. Sign in again to check a pending decision. There are no SMS or email alerts.
- Admin has no signup. Migration 009 enforces one active admin across both consoles. Keep the bootstrap credentials private. Existing accounts retain their status.

## Android pilot

**Discover** has three tabs. **Services** offers appointments for individuals and businesses. **Shop** offers sized products and accessories. **Food** offers a menu with a vegetarian filter. Tap an item, choose its option and add to the basket. A separate basket for each city and tab survives navigation until checkout, sign-out or app restart. Set a delivery pin for Shop and Food orders. In **Bookings** and staff queues, use **All**, **Services**, **Shop** and **Food** to filter by channel. For a delivery, the first route leads to a labelled pilot outlet. The assigned courier taps **Confirm pickup** to switch both maps to the delivery address and **Mark delivered** to end tracking. Route updates require a foreground location share. GPS sharing is optional. Service appointments still support an address without a pin.

The two demonstration outlets have no external merchants, kitchen, logistics or real payment connection. A pilot order creates a real record in the selected database and reserves test stock. Use fictional addresses. All catalogue photos are illustrative. See [the pilot test record](docs/pilot-checks.md).

The four mobile projects default to [the Singapore pilot API](https://onecare-pavanxml-api.onrender.com/v1/health). Use test data. Choose **Preview visit route** on the sign-in screen or under Account for a simulated Hyderabad drive. Switch between Customer and Employee, pause or scrub the route. No GPS or booking is needed for this preview.

For an actual visit the customer selects **Choose on map** before confirming. The worker shares a dispatch location before assignment. **Accept & share route** accepts a pinned job and starts foreground GPS sharing with Android permission. The route appears automatically on both booking screens with the first shared position. The expand icon opens a full screen map. The customer can book by address alone. Workers can accept without sharing and use **Share live location** later. Sharing ends on leaving the visit or backgrounding the app. Travel time is an estimate without traffic. See [pilot checks](docs/mobile-ui-checks.md).

## Run locally

Use Node 24, Flutter 3.44.4 and a PostgreSQL instance. The API applies schema migrations on startup. Redis is optional.

1. Copy `.env.example` to `.env`. Set `DATABASE_URL` and choose a unique password of at least 12 characters for `DEMO_PASSWORD` if using the demo. To exercise authenticator setup, supply a private `MFA_KEY` generated from 32 random bytes encoded as hex.
2. Run `npm ci` and `npm run seed -w @onecare/api -- --demo --sample-bookings`. The demo seed requires a loopback PostgreSQL URL. It creates `customer@onecare.test`, `partner@onecare.test`, `employee@onecare.test` and `admin@onecare.test` with your local demo password.
3. Run `npm run dev:api` and `npm run dev:web` in separate terminals. Readiness is at `http://127.0.0.1:4100/v1/health`. The dashboard opens at `http://localhost:3000`.
4. Run the Flutter app of your choice under `apps/customer`, `apps/partner`, `apps/employee` or `apps/admin-mobile`. For a loopback development run, use `adb reverse tcp:4100 tcp:4100` and `flutter run --dart-define=ONECARE_API_URL=http://127.0.0.1:4100`.

The pilot catalogue has 51 services across 31 categories, nine shopping products and nine dishes in Hyderabad, Bengaluru and Pune. Prices, taxes, stock and coverage are sample data.

## Verify

- `npm test` creates and drops an isolated schema on `TEST_DATABASE_URL` or `DATABASE_URL`. It uses genuine PostgreSQL transactions and HTTP.
- `npm run build` builds the API and exports the admin web application.
- Run `flutter analyze` and `flutter test` in the shared package and each Flutter project. With the local demo API running and `DEMO_PASSWORD` exported, the Customer test suite signs in through all four actual app entry-point roles and exercises two bookings over HTTP.
- After installing Chromium with `npx playwright install chromium`, run `npm run test:browser` with the same environment and the local dashboard running. It dispatches an API-created booking from the dashboard and confirms the result through the customer API.
