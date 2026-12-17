# ONECARE pilot checks

## 17 December 2026

| Area | Evidence | Scope |
| --- | --- | --- |
| Flutter | 20 shared package tests passed | Role workflows, account forms, booking, size selection, separate baskets, guest checkout, stock limits, GPS permissions, backgrounding, failure and expiry, route geometry and heading |
| PostgreSQL and NestJS | Seven local HTTP test groups passed against an isolated schema | Multi-city catalogues, quantity, invalid variant and channel, stock rollback, idempotent simultaneous requests, replay, access control, dispatch, payment signatures, OTP and recovery |
| Android location | A physical device displayed a hosted test booking before and after acceptance | Simulated worker coordinates on an OpenStreetMap road. The route appeared without a customer tap. The scooter changed direction and the remaining distance fell. The marker and route disappeared when sharing stopped. |
| Hosted food order | Simulated delivery with a map pin | A changed amount was rejected. The test order was dispatched and accepted. Unauthorized access and invalid coordinates were rejected. A missing update expired after 60 seconds. Resuming restored tracking. Worker logout removed access. Cancellation blocked tracking and restored stock. |
| Hosted shopping order | Two items including a clothing size | Replay reserved stock once, an unrelated partner could not read the order, the administrator assigned it, the employee accepted and completed it, and the customer saw each status. Late cancellation failed. |
| Cleanup | Temporary test users deactivated and their sessions expired | Four private pilot accounts retained. No worker or visit locations remained at the check. Synthetic bookings and audit records are retained. |

## Before a broader trial

Use a second Android device to check customer and worker screens simultaneously. Verify delivery on a weak connection, privacy notices and retention, inventory management and reconciliation, signed release builds and accessibility with larger text. Use sample data only. Confirm each real merchant's prices, inventory, sizes, tax treatment, dietary labels, food safety, delivery coverage, returns and cancellation terms before onboarding. Merchant dashboards, restaurant acceptance and preparation, courier pickup stops, real payments and refunds are outside this pilot. The current route goes from the sharing worker to the selected customer pin.

Re-run the checks in the README after changing the migration set or the routing service. Never grant the application database role schema ownership. Keep service credentials and tester passwords outside this repository.
