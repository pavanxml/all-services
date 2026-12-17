# ONECARE mobile interface checks

The four Flutter apps each have a separate entry point, app name and native application ID. They share the visual components in `packages/onecare_mobile/lib/src`. The customer app opens on discovery. The staff apps require an account with the matching role. The React dashboard is for internal administrators.

## Design assets

The original supplied ONECARE logo is in `packages/onecare_mobile/assets/onecare.png`. The smaller WebP and platform PNGs use the same square artwork. The service illustrations and neighbourhood scene were created for this interface. Manrope is bundled locally with its SIL Open Font License in the assets and dashboard public directories.

## Automated checks

1. Run `flutter test` in `packages/onecare_mobile`. The widget tests use in-memory responses. They cover 320 and 360 logical pixels, invalid credentials and registration inputs, guest tab selection, booking a service, live refresh on an open booking, dispatch filters and role-specific navigation.
2. Start the local PostgreSQL demo API as described in the README. Set the demo password in the test process environment. Run `flutter test` in `apps/customer` to include the four-role HTTP integration check.
3. To exercise the actual Flutter views in Chromium, build each preview in its own app directory. Use the matching port from the table in the API URL. Run the preview server for each from the repository root.

| Directory | Port | Preview command |
| --- | --- | --- |
| apps/customer | 4300 | `node scripts/preview-mobile.mjs customer 4300` |
| apps/partner | 4301 | `node scripts/preview-mobile.mjs partner 4301` |
| apps/employee | 4302 | `node scripts/preview-mobile.mjs employee 4302` |
| apps/admin-mobile | 4303 | `node scripts/preview-mobile.mjs admin-mobile 4303` |

Example customer build

```sh
flutter build web --debug --no-web-resources-cdn --no-wasm-dry-run --dart-define=ONECARE_API_URL=http://127.0.0.1:4300
```

Run `node scripts/test-mobile-previews.mjs` from the repository root, or append a role such as `partner` to limit a run. Use the local demo database only. This test creates demo bookings and records genuine status transitions and notifications. It uses localhost and the demo accounts. Browser screenshots go to the ignored `.local/screens` directory by default. Set `BROWSER_CHANNEL=chrome` to use an installed Chrome browser. Run `npm run test:browser` separately against the dashboard.

## Device checks before release

For the street map check, set `ONECARE_CHECK_MAP=1` and run `node scripts/test-mobile-previews.mjs customer`. This requires access to the public OpenStreetMap tile service. The check exercises the rendered map and verifies that the app blocks an outside pin and returns a valid inside pin to the booking form. It also checks the account and notifications pages.

Verify each app independently on real devices, including startup, the keyboard and back gesture, text scaling, location permission denial and retry, map tile loading, provider PDF selection, external directions and resume after network loss. Confirm the device connects to the intended API before using the app. Browser and widget tests do not prove these platform-specific behaviors. Use sandbox accounts and synthetic customer details.
