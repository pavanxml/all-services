# API reference

Base path `/v1`. Authenticated routes require `Authorization: Bearer <token>`. Login requires `email`, `password` and `expectedRole`. Registration creates a customer role. Staff provisioning is separately scoped to an administrator's city.

| Resource | Methods and paths |
| --- | --- |
| Status and providers | `GET /health`, `GET /capabilities` |
| Authentication | `POST /auth/register`, `POST /auth/login`, `POST /auth/logout`, `GET /me` |
| Catalog and coverage | `GET /cities`, `GET /catalog/:city`, `PATCH /admin/coverage/:city` |
| Bookings | `GET /bookings`, `POST /bookings`, `GET /bookings/:id`, `PATCH /bookings/:id/status`, `GET /events/bookings` |
| Dispatch | `GET /admin/bookings/:id/assignees`, `GET /admin/assignees/:city`, `POST /worker/location`, `DELETE /worker/location`, `GET /bookings/:id/map` |
| Organizations | `GET /organizations`, `POST /organizations` |
| Verification | `POST /admin/staff`, `GET /partner/profile`, `POST /partner/profile`, `POST /partner/evidence`, `GET /admin/partners`, `PATCH /admin/partners/:id`, `GET /admin/partners/:id/evidence`, `GET /admin/evidence/:id/download` |
| Payments | `POST /bookings/:id/payment`, `POST /webhooks/razorpay`, `GET /bookings/:id/invoice` |
| Inbox and support | `GET /notifications`, `PATCH /notifications/:id/read`, `GET /support`, `POST /support`, `PATCH /support/:id/resolve` |
| Membership | `GET /plans`, `GET /subscription`, `POST /subscription/:plan`, `PATCH /subscription` |
| Operations | `GET /admin/summary`, `GET /admin/audit` |

Booking creation requires `cityId`, `serviceId`, `pin`, `address`, `scheduledAt` as an ISO timestamp with an offset, and an `idempotencyKey` UUID. Optional keys are `notes`, `organizationId` and `location` with `latitude` and `longitude`. The server prices the booking and snapshots the quote in integer paise.

Booking state moves through `requested → assigned → accepted → in_progress → completed`. Admins dispatch the booking by specifying a valid `assigneeId`. The customer who booked and scoped admins can cancel from permitted states. The assigned worker records execution. All changes require the latest `version`. Pinned addresses must meet the active city radius and served PIN. Pinned dispatch checks the assignee's 30-minute location and the current dispatch radius. Address-only dispatch uses city scope.

The booking stream sends SSE records with a numeric event ID. Provide `Last-Event-ID` or `?after=<id>` to resume. Streams close periodically for reauthentication. Polling and read endpoints remain available after a disconnected stream.

Razorpay test webhook requires the original signed JSON body, `X-Razorpay-Signature`, and `X-Razorpay-Event-Id`. The configured event is `payment_link.paid`. ONECARE verifies gateway amount and currency and deduplicates event IDs before generating the sandbox invoice preview.
