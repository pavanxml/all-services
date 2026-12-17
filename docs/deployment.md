# Deployment and device setup

## No-cost hosted pilot

1. Push the source from an account with write access to the selected repository. Connect the Git repository to Neon, Render and the chosen static host through their dashboards.
2. Create a Neon free project and copy its connection URL. Use TLS and a database role intended for ONECARE. The API needs schema migration permissions on first launch. An account operator may use a separate migration principal and provision a runtime role before launch.
3. Create a Render Blueprint from `render.yaml`. Use the free API instance. Set `DATABASE_URL` as a secret and set `CORS_ORIGINS` to the exact HTTPS dashboard origin. Set `NEXT_PUBLIC_API_URL` to the HTTPS API origin and redeploy the dashboard if it changes.
4. Provision the first administrator from a trusted local terminal with the hosted DSN and `BOOTSTRAP_ADMIN_EMAIL`, `BOOTSTRAP_ADMIN_PASSWORD` and `BOOTSTRAP_ADMIN_PHONE` in its environment. Run `npm run seed -w @onecare/api`. Provision employee and partner users through the authenticated staff endpoint.
5. Use Vercel Hobby for an eligible personal or non-commercial preview. The root Vercel configuration publishes the static Next.js export. Use Render Static Site for the commercial pilot within Render's allowance. Verify `/v1/health`, sign-in, CORS, booking, dispatch and notification delivery once both URLs resolve.

Free Render compute can sleep after idle periods. New API requests and event streams may take about a minute to reconnect. Monitor Neon, Render and optional Upstash usage from their respective consoles. Shipping the Docker image to AWS is possible with ECS or another container runtime, RDS and optional Redis, subject to a separate budget approval.

## Android device over USB

1. On the phone, enable Developer options and USB debugging. Connect a USB data cable and accept the computer authorization prompt on the phone.
2. From the laptop run `adb devices -l`. The phone must show as `device`. Run `adb reverse tcp:4100 tcp:4100` so the phone can reach the laptop API over USB.
3. From one of the four Flutter project directories run `flutter run -d DEVICE_ID --dart-define=ONECARE_API_URL=http://127.0.0.1:4100`. Repeat for the other app projects as needed. Debug Android manifests allow loopback HTTP. Use HTTPS when building for a hosted API.
4. Test the full chain using a served PIN such as Hyderabad `500032`. For a proximity test, share a Service Partner or Employee location in the selected coverage area before assigning a booking with a coordinate pin. The device prompts for foreground location on first use.

iOS Simulator and signed iOS builds require macOS, Xcode and the appropriate signing account. App-store distribution is separate from direct Android debug installation.

## Integration modes

| Capability | Implemented mode | Launch dependency |
| --- | --- | --- |
| Payments | Disabled by default. Local sandbox settlement. Razorpay test Payment Links and signed payment webhook when test keys are supplied. | Merchant approval, live fees decision, refund and reconciliation design, production webhook tests. |
| Maps | OpenStreetMap map picker in the Customer app, an on-demand web coverage editor and booking links. Mobile and web tile sources are configurable. Public Google Maps links can be selected. | A tile service approved for expected scale and legal review of location retention. Google geocoding and routing remain optional future SDK adapters. |
| Proximity | Server-side city radius and straight-line dispatch radius, plus a 30-minute eligibility window after explicit foreground location sharing. | Device permission and field tests across pilot cities. Continuous navigation, estimated driving times, background tracking and automatic dispatch remain separate. |
| Notifications | Durable in-app inbox and authorized booking event stream. | FCM, SMS, email delivery and retry infrastructure require provider setup and implementation. |
| Verification storage | Scoped PDFs in PostgreSQL with download audit. Use synthetic verification evidence during the pilot. | Managed object storage, evidence retention and deletion, malware scanning, credential verification and a review policy. |
| Billing | GST-aware sandbox invoice, personal and B2B booking references, one cancellable trial per user. | Seller legal and tax details, charge and invoice compliance, organization invitation and approval flows, billing recurring mandates and reconciliation. |
| Monitoring | Readiness and structured request status and duration logs. | Error tracking, alerting, backups, restoration drills, on-call process and SLO review. |

Use a PostgreSQL connection pool endpoint appropriate for your provider. Keep application, database and provider credentials in secret stores. Browser sessions stay in memory. Mobile sessions stay in memory for the process lifetime. Sessions have an eight-hour expiration and can be revoked at logout.

Production launch also needs password recovery and staff MFA, documented account and data deletion procedures, a privacy notice, provider screening criteria, production authentication and abuse testing, and legal and tax review. Only the selected pilot services should be offered before those checks.
