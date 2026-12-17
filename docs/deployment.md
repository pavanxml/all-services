# Deployment and device setup

## No-cost hosted pilot

1. Reuse the existing repository, Neon database and Render Free Docker web service. The pilot uses Singapore. Do not create another project or apply the full blueprint on top of an existing service.
2. Apply ordered SQL migrations as the owner. The Render service uses the limited `onecare_api` role, verified TLS and `SCHEMA_MODE=verify`. Readiness checks require all eight migrations. Apply 008_delivery_pickups.sql before deploying the pickup-aware server and clients. It adds six pilot outlet locations and booking snapshots. Verify the API role has table-level access to the new columns. Upgrade the courier apps before assigning new orders. For migration 007, grant the API role SELECT on market_items, market_stock and order_lines, UPDATE on market_stock.available, and INSERT on order_lines. Keep the owner connection out of the web service.
3. Keep `DATABASE_URL` and a random `MFA_KEY` in the service environment. Back up the key securely before recreating a service. Replacing it without re-encryption breaks existing authenticators. Keep `PAYMENT_MODE=disabled` until all Razorpay test secrets are supplied. Hosted configuration rejects local simulated settlement.
4. The current dashboard is served locally. Build with `NEXT_PUBLIC_API_URL=https://onecare-pavanxml-api.onrender.com` and serve the export on port 3000 using `node scripts/preview-mobile.mjs admin-web 3000`. Allow only the actual dashboard origins via `CORS_ORIGINS`. Native clients use HTTPS directly.
5. On code changes check CI, deploy deliberately from the existing Render service, then verify health, capabilities and a scoped booking. Automatic backend deployment is off.
6. In PowerShell use `scripts/pilot-android.ps1 -BuildNumber N -Version X.Y.Z -Upload` with an incremented version. It expects Flutter dependencies installed, the Android SDK and the Firebase CLI authenticated to the existing pilot. The script verifies HTTPS capabilities, app ID, architecture, embedded URL, version and signature before uploading to the four registered Firebase apps. Use `-Applications customer` to target one app and `-Device SERIAL` for an authorized device. The pilot is debug-signed, ARM64 only. Keep several GB free and use one build at a time. No tester notifications are sent.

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
| Payments | Disabled by default. Local sandbox settlement. UPI-only Razorpay test Payment Links and a verified signed capture webhook when test keys are supplied. | Merchant approval, live fees decision, refund and reconciliation design, production webhook tests. |
| Maps | OpenStreetMap picker, coverage editor and automatic shortest-drive routes on pinned visits with foreground sharing. Mobile and web tile sources are configurable. Public Google Maps links can be selected. | Routing and tile services approved for expected scale and legal review of location retention. Google geocoding and routing remain optional future SDK adapters. |
| Proximity | Server-side city radius and straight-line dispatch radius, plus a 30-minute eligibility window after explicit foreground location sharing. | Field tests across pilot cities. Traffic-aware arrival times, turn-by-turn navigation, background tracking and automatic dispatch remain separate. |
| Notifications | Durable in-app inbox and authorized booking event stream. | FCM, SMS, email delivery and retry infrastructure require provider setup and implementation. |
| Verification storage | Scoped PDFs in PostgreSQL with download audit. Use synthetic verification evidence during the pilot. | Managed object storage, evidence retention and deletion, malware scanning, credential verification and a review policy. |
| Billing | GST-aware sandbox invoice, personal and B2B booking references, one cancellable trial per user. | Seller legal and tax details, charge and invoice compliance, organization invitation and approval flows, billing recurring mandates and reconciliation. |
| Monitoring | Readiness and structured request status and duration logs. | Error tracking, alerting, backups, restoration drills, on-call process and SLO review. |

Use a PostgreSQL connection pool endpoint appropriate for your provider. Keep application, database and provider credentials in secret stores. Browser sessions stay in memory. Mobile sessions stay in memory for the process lifetime. Sessions have an eight-hour expiration and can be revoked at logout.

Production launch also needs password reset and enforced staff MFA, documented account and data deletion procedures, a privacy notice, provider screening criteria, production authentication and abuse testing, and legal and tax review. Only the selected pilot services should be offered before those checks.
