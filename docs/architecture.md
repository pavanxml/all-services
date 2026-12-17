# ONECARE architecture and implementation plan

## Repository assessment

The supplied workspace contained no files or Git metadata. GitHub confirmed `pavanxml/all-services` had no commits or branches. The signed-in account reported read access. Node and Git were available, and an existing Flutter SDK and Android SDK were found outside PATH.

## System design

```mermaid
flowchart LR
  C[Customer Flutter] --> API[NestJS REST and event stream]
  P[Partner Flutter] --> API
  E[Employee Flutter] --> API
  A[Admin Flutter] --> API
  W[Next.js dashboard] --> API
  API --> PG[(PostgreSQL)]
  API -. rate limiting .-> R[(Redis)]
  API -. optional .-> X[Payments, maps, file storage and push]
```

| Area | Decision |
| --- | --- |
| Mobile | Four separate Flutter projects, Android application IDs and builds. Shared Dart package for the client, design tokens and reusable screens. |
| Web | Responsive Next.js static export. All privileged data and mutations go through the authenticated API. |
| API | Versioned NestJS modular monolith. JSON validation, opaque revocable sessions, role and record-level authorization, structured logs and probe endpoints. |
| Data | SQL migrations, transactional mutations, constraints, database-backed booking events and audit trail. Redis is optional for distributed rate limiting. |
| Realtime | Authorized server-sent events backed by committed events. Clients refresh their scoped projections when reconnecting. |
| Money and time | Integer paise, INR, immutable quote and tax snapshots, UTC timestamps and Asia/Kolkata display. |
| No-cost deployment | Docker Compose locally. Render Free web service for the API and Render Static Site for a commercial pilot dashboard within quotas. Vercel Hobby for eligible personal or non-commercial previews. Neon PostgreSQL and optional Upstash Redis. Portable container for later AWS deployment. |

## Repository layout

```text
apps/api/                  NestJS modules, migrations and HTTP integration tests
apps/admin-web/            Next.js admin dashboard and browser tests
apps/customer/             Flutter customer application
apps/partner/              Flutter service partner application
apps/employee/             Flutter field employee application
apps/admin-mobile/         Flutter administrator application
packages/onecare_mobile/   Shared Flutter UI, HTTP and realtime client
docs/                      Architecture, deployment, API and release checklist
.github/workflows/         Build and test automation
```

## Database schema

| Entity | Keys and responsibilities |
| --- | --- |
| cities, city_pins | Unique city code, active city, served six-digit PIN codes, service center, service radius and dispatch radius. |
| users, sessions | Unique identity, role and city scope; password digest; hashed revocable session tokens and expiry. |
| organizations, organization_members | Business identity, billing details and isolated membership. |
| categories, services, city_services | Extensible service catalog; city-specific prices, tax configuration and availability. |
| partner_profiles, partner_evidence | Provider approval and review history; private evidence references. |
| bookings | Customer and optional organization, originating city/service, assignee, appointment, address, coordinate pin (required for deliveries), pickup snapshot and collection time for orders, quote snapshot, version and lifecycle state. |
| market_items, market_stock | One demonstration outlet per channel and city. Item identity, illustration index, department, vegetarian flag, stock and pricing by variant. |
| order_lines | Immutable item, variant, quantity and price snapshots for shopping and food bookings. Delivery service IDs are inactive in the appointment catalogue. |
| authenticators, authenticator_setups | AES-GCM protected secrets bound to a user, expiring setup bound to a session, replay counters and hashed recovery codes. |
| visit_locations | Latest consented worker position for one active booking. Session-linked with a 60-second freshness limit. |
| worker_locations | Current foreground location with timed expiry. A worker can remove their location at any time. Historical travel paths are outside the pilot. |
| booking_events | Monotonic durable sequence and actor, committed alongside lifecycle mutations; event payload is scoped by booking visibility. |
| payments, payment_events | Booking, mode, provider references, amounts and status; unique webhook event identity. |
| invoices | Single immutable invoice per booking, with tax and contact snapshots. |
| support_tickets, notifications | Scoped cases and in-app messages. |
| subscription_plans, subscriptions | Plan catalog and account enrolment; billing mode and lifecycle. |
| audit_logs | Actor, action, resource and timestamp with minimal event metadata. |

## Milestones and acceptance criteria

1. **Foundation.** Install dependencies, apply migrations to PostgreSQL, authenticate each role and prove that sessions, authorization and city scoping are enforced.
2. **Marketplace.** Browse city catalog, create B2C and B2B bookings, dispatch verified workers, progress booking states, open tickets and publish authorized realtime events. Verify ownership, isolation, duplicate requests and conflicting updates over HTTP.
3. **Operations and adapters.** Add provider review, reporting, invoicing, subscriptions and in-app notifications. Exercise local sandbox payment and optionally the configured Razorpay test adapter. Verify that missing optional credentials have clear disabled behavior.
4. **Clients.** Build customer catalog and bookings, partner assignments and verification, field employee work, admin mobile operations and responsive web admin. Exercise the same API through all five clients.
5. **Release.** Run builds and tests, document coverage and gaps, provide Docker and static web deployment configuration, and publish only when accounts are connected and the no-cost terms fit.

## Requirements checklist

- [x] Shared NestJS API, PostgreSQL schema and optional Redis rate limits. Container, free hosting and CI configurations are included.
- [x] Independent Customer, Partner, Employee and Admin Flutter project targets, plus responsive Next.js admin dashboard.
- [x] Customer registration, revocable authentication, strict input validation, scoped role checks and audit trail.
- [x] Extensible service catalog, multi-city PIN areas, B2C and organization-scoped B2B pilot bookings.
- [x] Booking quotes, scheduling, replay-safe creation, dispatch, versioned transitions and authenticated realtime updates.
- [x] OpenStreetMap selection and directions, city service radius, location-expiry rules and proximity dispatch on the server.
- [x] Internal provider review, scoped PDF evidence, support, reporting and an in-app notification inbox.
- [x] INR, Indian phone and PIN validation, India Standard Time display and GST-aware sandbox invoice previews.
- [x] Explicit disabled and sandbox payment modes, Razorpay test Payment Links configuration and test webhook handling.
- [x] Subscription plan and cancellable single-use trial.
- [ ] Connect merchant test credentials and exercise live sandbox webhook delivery. Add production refund and reconciliation handling before activating real money.
- [ ] Connect push and cloud object storage. Add password reset, mandatory staff MFA and organization membership management for production.
- [ ] Verify store signing and complete service-specific and India compliance sign-off before launch.

- [x] Hosted NestJS API on Render Free, limited Neon role and role-specific test flows.
- [x] Opt-in authenticator codes, session-bound setup, rate limits and single-use recovery codes.
- [x] Foreground visit tracking, physical GPS consent and stop-sharing check.

## Product references

Customer discovery uses a location entry point, a category grid, searchable service listings, price and duration cues, and a dedicated booking history. ONECARE has original artwork, teal branding, and separate dispatch and field workflows. [Swiggy](https://play.google.com/store/apps/details?gl=IN&id=in.swiggy.android) [Urban Company](https://play.google.com/store/apps/details?hl=en-IN&id=com.urbanclap.urbanclap) [NoBroker](https://www.nobroker.in/apps/painting-and-cleaning/)

## Pilot verification

| Check | Local result |
| --- | --- |
| PostgreSQL HTTP integration | Six test groups passed. They cover session revocation, city and ownership scoping, idempotent B2B creation, versioned booking changes, booking event delivery, sandbox payments and GST snapshots, partner evidence, support and radius-based coverage. |
| Four Flutter application roles | All four entry-point roles passed the shared live API test. It created two customer bookings, dispatched them from mobile Admin, completed them through the Partner and Employee clients, and verified the final customer state. All four app projects passed analysis and their test suites. |
| Customer interface | The built Flutter app rendered the live Hyderabad catalog and passed guest sign-in, booking form and OpenStreetMap pin selection in a mobile-sized browser. |
| Admin interface | The responsive Next.js dashboard passed login, booking dispatch, narrow viewport, and saving a city coverage area in Playwright against the same API. |
| Production package checks | NestJS compilation and Next.js static export passed. The npm production dependency audit returned zero known advisories at the time of testing. |
| Customer Android package | The debug APK built successfully. Its embedded app identifier, teal launcher icon and customer artwork were checked. The four ARM64 pilot apps were tested on a physical Android device using wireless debugging. |
| Launch checks | Signed store releases, external payment provider testing and full production compliance remain pending. |

## External credentials and decisions

| Needed for | Inputs |
| --- | --- |
| Hosted pilot | Git remote, Render service access, Neon pooled PostgreSQL URL, exact allowed dashboard origins, bootstrap admin credentials entered as secrets. |
| Optional shared rate limiting | Upstash TLS Redis URL, with account locked to the free plan. |
| Test UPI and checkout | Razorpay test key ID, key secret and a separate test webhook signing secret. Go-live requires approved merchant identity and an explicit fee decision. |
| Optional Google Maps | Restricted API key and a user-approved billing account. No-key path uses an external OpenStreetMap link and manual PIN/address entry. |
| Optional push and provider files | Firebase project credentials and registered app targets for push; private S3-compatible bucket and scoped access keys for external object storage. |
| Launch | Public URLs, seller and support details, supplier and tax decisions, privacy and retention requirements, mobile signing and release accounts. |

## Risks and operating boundaries

- Render free instances sleep after inactivity. DB and Redis free tiers have limits. A free pilot has cold starts and no uptime commitment. [Render free](https://render.com/docs/free) [Neon plans](https://github.com/neondatabase/website/blob/main/content/docs/introduction/plans.md) [Upstash pricing](https://upstash.com/pricing/redis)
- Vercel Hobby is restricted to personal and non-commercial usage. [Vercel Hobby](https://vercel.com/docs/plans/hobby)
- Gateway test mode uses no money. Live processing has transaction fees. Google Maps usage can incur charges after free caps and requires billing setup. [Razorpay test mode](https://razorpay.com/blog/instant-payment-gateway-activation-india/) [Razorpay pricing](https://razorpay.com/pricing/) [Maps billing](https://developers.google.com/maps/billing-and-pricing/overview)
- Legal, tax and regulated service requirements depend on the operator, suppliers and enabled categories. Before commercial use, confirm invoice and place-of-supply rules, GST registration and marketplace obligations, privacy notices, retention and deletion, grievance handling, and provider licensing. [DPDP Rules](https://www.meity.gov.in/documents/act-and-policies/digital-personal-data-protection-rules-2025-gDOxUjMtQWa?pageTitle=Digit)
