# API reference

Base path `/v1`. Authenticated routes require `Authorization: Bearer <token>`. Login requires `email`, `password` and `expectedRole`. Customer registration returns a session immediately. Employee and Service Partner signup requires approval. There is no Admin signup. The database allows a single active administrator, shared by the mobile and web consoles.

| Resource | Methods and paths |
| --- | --- |
| Status and providers | `GET /health`, `GET /capabilities` |
| Authentication | `POST /auth/register`, `POST /auth/login`, `POST /auth/logout`, `GET /me` |
| Staff applications | `POST /auth/apply`, `GET /admin/signups?city=hyderabad`, `PATCH /admin/signups/:id` |
| Authenticator | `GET /auth/factor`, `POST /auth/factor/setup`, `POST /auth/factor/confirm` |
| Active visit | `GET /bookings/:id/tracking`, `POST /bookings/:id/tracking`, `DELETE /bookings/:id/tracking` |
| Catalog and coverage | `GET /cities`, `GET /catalog/:city`, `PATCH /admin/coverage/:city` |
| Shopping and food | `GET /market/:city/:channel`, `POST /orders` |
| Bookings | `GET /bookings`, `POST /bookings`, `GET /bookings/:id`, `PATCH /bookings/:id/status`, `GET /events/bookings` |
| Dispatch | `GET /admin/bookings/:id/assignees`, `GET /admin/assignees/:city`, `POST /worker/location`, `DELETE /worker/location`, `GET /bookings/:id/map` |
| Organizations | `GET /organizations`, `POST /organizations` |
| Verification | `POST /admin/staff`, `GET /partner/profile`, `POST /partner/profile`, `POST /partner/evidence`, `GET /admin/partners`, `PATCH /admin/partners/:id`, `GET /admin/partners/:id/evidence`, `GET /admin/evidence/:id/download` |
| Payments | `POST /bookings/:id/payment`, `POST /webhooks/razorpay`, `GET /bookings/:id/invoice` |
| Inbox and support | `GET /notifications`, `PATCH /notifications/:id/read`, `GET /support`, `POST /support`, `PATCH /support/:id/resolve` |
| Membership | `GET /plans`, `GET /subscription`, `POST /subscription/:plan`, `PATCH /subscription` |
| Operations | `GET /admin/summary`, `GET /admin/audit` |

Booking creation requires `cityId`, `serviceId`, `pin`, `address`, `scheduledAt` as an ISO timestamp with an offset, and an `idempotencyKey` UUID. Optional keys are `notes`, `organizationId` and `location` with `latitude` and `longitude`. The server prices the booking and snapshots the quote in integer paise.

Booking state moves through `requested → assigned → accepted → in_progress → completed`. Admins dispatch the booking by specifying a valid `assigneeId`. The customer who booked and scoped admins can cancel from permitted states. The assigned worker records execution. All changes require the latest `version`. Pinned addresses must meet the active city radius and served PIN. Pinned dispatch checks the assignee's 30-minute location and the current dispatch radius. Address-only dispatch is available for service appointments. Deliveries require verified coverage for both stops.

The booking stream sends SSE records with a numeric event ID. Provide `Last-Event-ID` or `?after=<id>` to resume. Streams close periodically for reauthentication. Polling and read endpoints remain available after a disconnected stream.

Razorpay test webhook requires the original signed JSON body, `X-Razorpay-Signature`, and `X-Razorpay-Event-Id`. The configured event is `payment_link.paid`. ONECARE verifies gateway amount and currency and deduplicates event IDs before generating the sandbox invoice preview.

## Shopping and food

`GET /market/hyderabad/shop` or `GET /market/hyderabad/food` returns items for one city and outlet. Each option includes its variant, price in paise including pilot GST, and available count. Only customers can submit orders. A sample request to `POST /orders` is shown below. Generate a fresh UUID for each new order and reuse it unchanged for retries.

```json
{
  "cityId": "hyderabad",
  "channel": "shop",
  "location": {"latitude": 17.4476, "longitude": 78.3762},
  "address": "Example Lane, Hyderabad",
  "pin": "500032",
  "lines": [{"product": "kurta", "variant": "M", "quantity": 1}],
  "expectedTotal": 89900,
  "idempotencyKey": "9867d952-9ac7-457c-9221-08d02189ba07"
}
```

Order `location` is required. The server looks up `pickup_name`, `pickup_latitude` and `pickup_longitude` for the pilot outlet and copies them to the booking. Clients cannot supply or override the pickup pin. The API validates the city, PIN, radius, variants and stock. It prices up to 20 distinct product/variant pairs, each with 1–10 units. The expected total must match the server total. A conflict rolls back every stock change. The response is a booking with `order_lines`. Read it through `GET /bookings/:id`. The booking permissions, dispatch, tracking, notification and cancellation rules apply. Cancelling restores stock once. A successful order creates an unpaid pilot delivery. There is no merchant payout or external fulfilment.

The delivery pin, worker dispatch location and outlet must be inside the city service area and within 25 km of its centre. Pickup to delivery is capped at 25 km. Worker to pickup and worker to delivery must each be within the smaller of 25 km and the configured dispatch range. These distances are straight-line eligibility checks. Road distance and estimated time are for navigation. Both the assignee list and assignment check these rules. If a worker submits a location outside the service area, the API removes their previous dispatch location.

Use `GET /bookings?channel=services`, `channel=shop` or `channel=food` to filter before pagination. Omit the channel for all bookings. A worker sees only their assignments. After acceptance the active route targets the outlet. To confirm collection the assigned worker sends `{"version":3,"status":"in_progress","pickupConfirmed":true}` to `PATCH /bookings/:id/status` using the current version. The server records `picked_up_at` and the route switches to the delivery pin. This records a courier declaration. It does not independently verify the pickup through GPS or a merchant. Do not send the confirmation field for service appointments. Completion and cancellation close tracking immediately on the server. The app also expires a missing location after 60 seconds.

## Two-step sign-in

An enrolled account with the correct password and workspace receives `{"requiresOtp":true}` until the login request includes a fresh `code`. A challenge has no bearer token. A single-use recovery code can replace the authenticator code. Five failed attempts lock the account factor for ten minutes.

Setup requires a current session and password, plus the current factor when replacing an existing key. A login with a recovery code permits replacement with the password for five minutes. Enter the private setup key into a time-based authenticator within ten minutes. Confirm from the same session with a six-digit code. Other sessions expire on confirmation. Save the eight recovery codes immediately. The API stores hashes only. Never log response bodies for authentication calls.

## Signup lifecycle

`POST /auth/register` accepts only name, email, phone and password. It starts a customer session. For `POST /auth/apply`, also send `role` (partner or employee) and `cityId` from the active cities list. A successful application returns HTTP 201 with `{"status":"pending"}` and no token. Each email identifies one account across roles.

The administrator can list the oldest 100 waiting applications, optionally filtered by city, and submit `{"decision":"approved"}` or `{"decision":"rejected"}`. Each decision is final. Only pending accounts can transition, and approval requires an active city. The activation and audit record commit together. Duplicate decisions return 409. Existing admin-provisioned staff remain supported. Partner profile verification is still required for dispatch.

An applicant can check the outcome by signing in. Wrong passwords and wrong workspaces return 401. With matching credentials, a pending or declined signup returns 403 with the corresponding explanation. Approved users follow normal authentication, including any enabled second factor. No external email or SMS is sent.

## Visit map

A customer pins the service address while booking. Dispatch eligibility uses a separate location record. Only the accepted, assigned worker can post a visit position, and only the worker or the individual booking owner can read it. A valid POST body has numeric latitude and longitude. The customer polls every ten seconds while the active visit screen is open. The worker sends foreground updates at approximately fifteen-second intervals after opting in. No point is returned after sixty seconds without an update. The worker can stop sharing with DELETE. Finishing or cancelling the booking removes the point. ONECARE retains no trip history. The apps request shortest driving distance from Valhalla after sharing begins. If routing fails, distance is labelled as straight-line. External directions share the destination and, when allowed, origin with OpenStreetMap.
