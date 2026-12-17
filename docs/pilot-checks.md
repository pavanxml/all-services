# ONECARE pilot checks

## 17 December 2026

| Area | Evidence | Scope |
| --- | --- | --- |
| Flutter | 21 shared package tests passed | Role workflows, account forms, booking, size selection, separate baskets, guest checkout, stock limits, GPS permissions, backgrounding, failure and expiry, route geometry and heading |
| PostgreSQL and NestJS | Nine local HTTP test groups passed against an isolated schema | Multi-city catalogues, quantity, invalid variant and channel, stock rollback, two buyers competing for the final item, idempotent simultaneous requests, replay, access control, dispatch, payment signatures, OTP and recovery |
| Android location | A physical device displayed a hosted test booking before and after acceptance | Simulated worker coordinates on an OpenStreetMap road. The route appeared without a customer tap. The scooter changed direction and the remaining distance fell. The marker and route disappeared when sharing stopped. |
| Hosted food order | Simulated delivery with a map pin | A changed amount was rejected. The test order was dispatched and accepted. Unauthorized access and invalid coordinates were rejected. A missing update expired after 60 seconds. Resuming restored tracking. Worker logout removed access. Cancellation blocked tracking and restored stock. |
| Hosted shopping order | Two items including a clothing size | Replay reserved stock once, an unrelated partner could not read the order, the administrator assigned it, the employee accepted and completed it, and the customer saw each status. Late cancellation failed. |
| Cleanup | Temporary test users deactivated and their sessions expired | Four private pilot accounts retained. No worker or visit locations remained at the check. Synthetic bookings and audit records are retained. |

## Two-stop delivery checks

- On the hosted pilot, duplicate submissions for each channel returned one booking. Changed totals, invalid PINs, missing coordinates and out-of-radius pins failed. An unavailable courier could not see an order or be assigned. Cancellation restored stock once, removed tracking and prevented further location writes.
- In a local test database, worker positions at 24.999 km and 25.001 km were tested with deliberately wider city settings. The hard cap held. A worker inside the city but beyond pickup range was excluded.
- On Android, the customer screen showed a simulated courier approaching the pilot kitchen. After collection, the expanded map retargeted the customer and the ETA changed. A regression test covers disposal of the expanded route when a completion event arrives.
- To repeat, set a pilot delivery pin, assign an in-range worker, and accept the job. Check pickup, confirm collection and check the destination changes on both sides. Verify that stopping sharing removes the rider and that completing a delivery closes the expanded map. Only use test locations and test accounts.

## Android 1.1.2 build 8 retention check

On 18 December, Android confirmed build 8 for Customer, Employee, Partner and Admin on a single Realme RMX5070. Firebase App Distribution accepted the four pilot APKs. Customer and Employee were exercised with hosted accounts. Partner and Admin were launch checks on this build.

A shopping order retained the selected size. Employee accepted it, saw the store pin and confirmed pickup. The destination switched to the customer. In a food test the expanded customer map progressed from the kitchen to the delivery address and closed when the hosted status changed to completed. The server rejected further reads and writes for that trip. Courier movement was simulated through the authenticated API. Tests did not involve a real merchant, payment, courier journey or two simultaneous devices.

The temporary accounts were disabled. No valid test sessions, worker dispatch positions or shared visit positions remained for them. Synthetic completed orders still count in the pilot history and consume sample stock.

## Before a broader trial

Use a second Android device to check customer and worker screens simultaneously. Verify delivery on a weak connection, privacy notices and retention, inventory management and reconciliation, signed release builds and accessibility with larger text. Use sample data only. Confirm each real merchant's prices, inventory, sizes, tax treatment, dietary labels, food safety, delivery coverage, returns and cancellation terms before onboarding. The pilot includes simulated pickup and delivery routes. Merchant dashboards, restaurant acceptance and preparation, physical handover verification, real payments and refunds remain outside this pilot.

Re-run the checks in the README after changing the migration set or the routing service. Never grant the application database role schema ownership. Keep service credentials and tester passwords outside this repository.
