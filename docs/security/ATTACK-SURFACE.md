# Attack surface inventory

Status: written 2026-12-16 at app `main` `aec50ee2`. Nothing was run for this document; every pointer was opened in the source. Server code is read from the core repository (`kocakkmustafa/motion-core`, checked at `a844e43`). The app pins core at `d8d63cc94dcbd2a3d3d8098484c36c12f0222046` (`pubspec.yaml:45`); the difference between the pin and `a844e43` is six files, all under `docs/` or `test/` (docs/90, docs/91, `docs/yuk/k6-hesap-uyelik.js` and three Dart test files; `git diff --stat d8d63cc a844e43` in core, read 2026-12-16), so the server and package files cited below are the same at the pin.

How to read this file:
- `app:` is a path in this repository. `core:` is a path in the core repository. Both use `path:line`.
- A cell is either a pointer, the words "see core" (the control lives in core code that the pointer column names), or "not verified" (no evidence was found in this review). "Tracked internally" means a ticket exists; its detail is not published here.
- This is an inventory of what is exposed, not a statement that each row passed a review. The MASVS summary is in [OST-045-masvs-ve-bagimlilik-2026-12.md](OST-045-masvs-ve-bagimlilik-2026-12.md). Report problems through [SECURITY.md](../../SECURITY.md).
- The live Supabase project, store panels and a real device were not touched; settings that exist only there (Auth settings, policies in force, function environment) are "not verified".

## 1. Entry points on the device

| Entry | Where declared | Authentication | Authorisation | Input validation | Rate limit |
|---|---|---|---|---|---|
| Custom URL scheme `com.yulalab.ostinato` (iOS) | `app:ios/Runner/Info.plist:36-45` | PKCE code exchange, see core `packages/motion_account/lib/src/motion_account_runtime.dart:25`; only URIs matching the redirect are treated as a callback: core `motion_account_runtime.dart:26`, `packages/motion_account/lib/src/motion_auth_callback.dart:22` | The exchange yields a session only for the account that started the flow; not verified on a device | Failed or malformed callbacks are classified and shown as a notice: core `packages/motion_account/lib/src/auth_callback_failure.dart:32`, `app:lib/app/auth_callback_failure_notice.dart` | not verified (Auth server setting) |
| Intent filter `com.yulalab.ostinato://auth/callback` (Android, activity `exported="true"`, VIEW, BROWSABLE) | `app:android/app/src/main/AndroidManifest.xml:39,58-63` | Same PKCE exchange | Same as above | Filter fixes scheme, host and path (`AndroidManifest.xml:62`); callback URI check as above (core `motion_account_runtime.dart:26`); the code itself is validated by the Auth server: see core / not verified | not verified (Auth server setting) |
| Redirect used when the app asks for an e-mail link | `app:lib/app/motion_account_bootstrap.dart:41,90` | see core (Supabase Auth) | see core | see core | not verified |
| Other deep links, universal links, app links, share targets | none declared in `Info.plist` or the manifest | n/a | n/a | n/a | n/a |
| Android main launcher activity | `app:android/app/src/main/AndroidManifest.xml:39,54-57` | n/a | n/a | n/a | n/a |

Notes: the link type is a custom scheme, not a verified HTTPS link. The PKCE flow is what ties a callback to the device that started it. Other exported components are not declared in the source manifest; the merged release manifest is checked in CI against a full allow-list of permissions and features (`app:.github/workflows/checks.yml:320`, `app:tools/verify_merged_manifest_no_camera.py:24-38`). That check does not cover exported components or other attributes, so merged component entries from plugins are "not verified".

## 2. Server endpoints the app calls (Supabase Edge Functions)

The app does not call these directly. It calls them through core packages, so the caller pointer is in core. App-side wiring is `app:lib/app/motion_account_bootstrap.dart` (account runtime) and `app:lib/app/membership_purchase_hub.dart` (purchases).

| Function | Caller | Needs a signed-in user | Authorisation | Input validation | Rate limit |
|---|---|---|---|---|---|
| `motion-check-membership` | core `packages/motion_account/lib/src/motion_account_client.dart:1057` | Yes: bearer token checked with `getUser`, core `supabase/functions/motion-check-membership/index.ts:28-30,54-57` | Answers about the caller's own account only (user id from the verified token), `index.ts:62` | App id against a closed list, size check, `index.ts:35-41` | 90 per 10 min per user, core `supabase/functions/_shared/motion_edge_rate_limit.ts:26-30` |
| `motion-verify-purchase` | core `packages/motion_entitlements/lib/src/supabase_server_adapter.dart:28` | Yes: `index.ts:47-49,74-78` | The purchase is bound to the verified user; conflicts answer 409, `index.ts:129,159,177` | Body shape and size check, `index.ts:60-68` | 30 per 10 min per user, `_shared/motion_edge_rate_limit.ts:31-35`, applied at `index.ts:85` |
| `motion-offer-eligibility` | core `packages/motion_entitlements/lib/src/motion_trial_gate.dart:61` | Yes: `_shared/motion_offer_eligibility.ts:46-49,67`, `getUser` at `motion-offer-eligibility/index.ts:32` | Own account's trial ledger only, `index.ts:35-41` | Body capped at 1 KiB, `_shared/motion_offer_eligibility.ts:53` | 30 per 10 min per user, `_shared/motion_edge_rate_limit.ts:44-48` |
| `motion-delete-account` | core `packages/motion_account/lib/src/motion_account_client.dart:606` | Yes: `motion-delete-account/index.ts:20-22,58-60` | Deletes the verified user only; a supplied user id that differs answers 409, `index.ts:63-66` | Body capped at 1 KiB, confirmation word required, `index.ts:12,26,44` | 5 per 10 min per user, `_shared/motion_edge_rate_limit.ts:49-53`, applied at `index.ts:72` |
| `motion-parental-consent`, action `request` | core `motion_account_client.dart:776` | Yes: `motion-parental-consent/index.ts:277,293` | Acts on the caller's own account row | E-mail pattern `index.ts:44`, body capped at 8 KiB `index.ts:38,912` | Per account (5 per day, 10 min between requests), global and per address day caps, `index.ts:41,138-139,343-346,354-385` |
| `motion-parental-consent`, actions `view`, `decide`, `status`, `withdraw`, `request_device` | `request_device`: core `motion_account_client.dart:870`; `status`: core `motion_account_client.dart:911` (both without a session). `view`, `decide`, `withdraw`: no caller found in the app or in core Dart packages (grep, read 2026-12-16); the parent's page is a web page, not in the app, and its code was not read: not verified | No: link or device tokens (`verify_jwt = false`, core `supabase/config.toml:382-383`; `index.ts:615-617`) | The link or device token is the authority | Token pattern `index.ts:42`, e-mail pattern `index.ts:44`, body cap `index.ts:912` | Per parent, per device, per address and global day caps, `index.ts:138-139,702-705` |
| `motion-store-notifications` | Not called by the app; called by Apple and Google | Store signatures (Apple JWS chain, Google OIDC), `verify_jwt = false`, core `supabase/config.toml:386-387`; Apple: `_shared/motion_store_notifications.ts:239-250`; Google: `:260-286` (`verifyGoogleOidc` at `:153`) | Updates only rows found by store and original transaction id, `motion-store-notifications/index.ts:30-37` | see core `_shared/motion_store_notifications.ts` | Ceiling windows, `_shared/motion_store_notifications.ts:126,218` |
| `motion-observe` | Not called by the production app today: `ostinatoCrashReportSenderConfigured` is false, so the no-network stub is used, `app:lib/app/crash_report/crash_report_release.dart`; the usage events (`app:lib/app/usage_events/`) are not in a release build | No (`verify_jwt = false`, `config.toml:392-393`): a device token, no account | Writes one anonymous row; nothing is returned | Closed vocabulary, body capped at 8 KiB, core `_shared/motion_observation.ts:16,177-195` | 50 per device per day, 20000 global, 1000 crash global, `_shared/motion_observation.ts:21-26` |

The offer-eligibility, delete-account, check-membership and verify-purchase functions share one rate-limit slot function (`motion_edge_rate_slot`, core `supabase/migrations/20261202150000_motion_edge_rate_limit.sql`). What happens when that function itself is unavailable is described in `_shared/motion_edge_rate_limit.ts:63-70,85-96`.

## 3. Direct table access from the client

The client uses the public Supabase API with the signed-in user's token. Access is decided by row-level security and column grants in core migrations, not by app code.

| Table or RPC | Access by the app | Caller | Authentication | Authorisation | Validation | Rate limit |
|---|---|---|---|---|---|---|
| `motion_entitlements` | read `app_id,state,expires_at` | `app:lib/app/ostinato_membership_page.dart:341-343` | Signed-in user | Own rows only, select policy `core:supabase/migrations/20260924230933_motion_foundation.sql:43`; column grant is narrowed by a later migration, see core `20260924230959_motion_entitlement_reference_privacy.sql` | Timeout of 6 s on the call, same file `:344` | not verified |
| `motion_profiles` | read, upsert own profile | core `motion_account_client.dart:672,692` | Signed-in user | Own row policies, `20260924230933_motion_foundation.sql:32-38`, revised at `20261021190000_motion_age_consent_retention.sql:243-249` | see core | not verified |
| `motion_age_declarations` | read own | core `motion_account_client.dart:707` | Signed-in user | Own row policy, `20261021190000_motion_age_consent_retention.sql:94` | see core | not verified |
| `motion_parental_consents` | read own status | core `motion_account_client.dart:713` | Signed-in user | Own row policy, `20261021190000_motion_age_consent_retention.sql:97` | see core | not verified |
| RPC `motion_record_age_declaration` | write own declaration | core `motion_account_client.dart:742` | Signed-in user | Execute grant, `20261021190000_motion_age_consent_retention.sql:200-202` | see core | not verified |
| `motion_trial_ledger` | read own row | core `packages/motion_entitlements/lib/src/motion_trial_gate.dart:43` | Signed-in user | Own row policy and column grant, `20261025120000_motion_trial_ledger.sql:21-29` | see core | not verified |
| RPC `motion_was_account_deleted` (deletion receipt check) | Yes, called WITHOUT a session: a second client built with the publishable key only, `autoRefreshToken: false`; returns one boolean for a given user id | core `packages/motion_account/lib/src/motion_account_runtime.dart:721-724,733` (answer type checked at `:737`, 10 s budget at `:726`) | None on the call (anonymous client); the execute grant covers the anonymous and signed-in roles, core `supabase/migrations/20260924230952_motion_deleted_account_receipts.sql:46-48` | Function takes the user id and compares a digest, same migration `:31-44`; who may ask about which id: tracked internally | Only the boolean answer type is checked, `motion_account_runtime.dart:737` | not verified |
| Auth API (sign up, sign in, reset, resend, update password, sign out, refresh) | yes | core `motion_account_client.dart:478-560` | Supabase Auth | Supabase Auth | Age fields sent at sign-up, `:499-505` | Auth server settings: not verified |

The app's own code (`app:lib`, excluding the generated notices file) has one `.from(` call, listed above, and no `.rpc(` call; the other rows are made by core packages on the app's behalf. Whether the policies in force on the live project equal the repository migrations is not verified (needs a read of the live project). The repository test for policies is `core:supabase/tests/motion_rls.sql`, run in `core:.github/workflows/rls.yml:46-47`.

## 4. Store purchase flows

| Flow | Where | Authentication | Authorisation | Validation | Rate limit |
|---|---|---|---|---|---|
| Purchase and restore via the store plugin, then server verification | `app:lib/app/membership_purchase_hub.dart`, `app:lib/app/ostinato_membership_page.dart`; evidence sent by core `supabase_server_adapter.dart:28-45` | Store account on the device; Motion session for the server call | Entitlement is granted only after the server verifies with the store, never from the client; the reply is checked against user id, product and dates, `supabase_server_adapter.dart:66-90` | Server side, `core:supabase/functions/motion-verify-purchase/index.ts:60-68` | See section 2 |
| Membership status at app start and before paid lessons | `app:lib/app/ostinato_paid_access.dart`; cache `app:lib/app/membership_record_store.dart:103` | Motion session | Server answer decides; the cached answer is kept for a limited time (`app:lib/app/motion_account_bootstrap.dart:115-119`) | Response shape checked, core `motion_account_client.dart:1068-1075` | See section 2 |
| Store-to-server notifications | Server only | Store signatures | See section 2 | see core | See section 2 |

## 5. Local storage on the device

| Data | Location | Protection | Pointer |
|---|---|---|---|
| Auth session | Keychain (iOS, accessible after first unlock, this device only) and Android Keystore-backed secure storage; an in-memory store is used when the install guard is in doubt | Platform secure storage | `app:lib/app/session/flutter_secure_value_store.dart:21-25`, `app:lib/app/session/ostinato_session_storage.dart:14-24` |
| Android backup | Secure-storage preference files, `FlutterSharedPreferences.xml`, the camera summaries (`camera_summaries/`) and the setup results, the last confirmed account and copies of damaged files (`device_only/`) are excluded from cloud backup and device transfer | Backup rules | `app:android/app/src/main/res/xml/backup_rules.xml`, `app:android/app/src/main/res/xml/data_extraction_rules.xml` |
| Age gate | File in the app support directory | Platform app sandbox; no extra encryption | `app:lib/app/age_gate_store.dart:18` |
| Membership answer cache (answer only; no token or receipt) | File in the app support directory | App sandbox | `app:lib/app/membership_record_store.dart:103` |
| Last confirmed account (account id and time only; opens nothing without that person's stored session, for seven days) | File in `device_only/` | App sandbox; excluded from device backup | `app:lib/app/membership_record_store.dart:129` |
| Practice sessions, onboarding state | Files in the app support directory | App sandbox | `app:lib/app/session_store.dart:136`, `app:lib/app/onboarding_store.dart:29-30` |
| Parental consent device token | File in the app support directory; the feature is closed (`ostinatoParentalConsentEnabled` in `app:lib/app/ostinato_release_policy.dart`) | App sandbox; hardening tracked internally | `app:lib/app/parental_consent/consent_token_store.dart:33` |
| Own recording (listen to your own take) | Temporary directory; deleted on leaving and swept at next launch | Temporary storage | `app:lib/app/practice/own_recording/own_recording.dart:27`, `app:lib/main.dart:49` |
| Crash record | Not sent: with the flag closed consent answers no and the sender sends nothing | n/a (behind the flag: publishable key, never the session) | `app:lib/app/crash_report/crash_report_release.dart` |

Raw audio and video are not uploaded; this is stated in the usage text (`app:ios/Runner/Info.plist:49-52`). A network capture to prove it was not done: `app:docs/device-day/SEC-OST-01-YAKALAMA.md:3` ("yakalama yapılmadı"). Treat the claim as "not verified" until that capture exists.

## 6. Permissions the app asks for

| Permission | Declared | When it is asked | Notes |
|---|---|---|---|
| Internet (Android) | `app:android/app/src/main/AndroidManifest.xml:3` | n/a | No cleartext-traffic attribute is set in the source manifest; the iOS file has no App Transport Security exception (`app:ios/Runner/Info.plist`, no `NSAppTransportSecurity` key). Merged manifest and device behaviour: not verified. |
| Microphone | iOS `app:ios/Runner/Info.plist:49-50`; Android `AndroidManifest.xml:4` | When the learner starts a listening exercise, through the gate in `app:lib/app/audio/mic_permission_gate.dart:25` (requests at `:54,68`); the capture controller asks at `app:lib/app/audio/audio_input_controller.dart:500`; the first-minutes screen asks at `app:lib/app/first_minutes/first_minutes_controller.dart:176`, on the first launch only and only after "Use your voice" and "Allow"; it asks for the permission and opens no capture. Further call sites: not verified | Audio is processed on the device |
| Camera (iOS) | `app:ios/Runner/Info.plist` (`NSCameraUsageDescription`) | Only when the learner starts the camera in one of seven guitar lessons (O2-078). Request calls: `app:lib/app/camera_session.dart` (sitting lesson) and `app:lib/app/practice/camera/mirror_camera.dart` (mirror) | Frames are processed on the device; a network capture on a phone was not made |
| Camera (Android) | Declared in `AndroidManifest.xml`; both camera features optional; the two storage permissions are removed; CI checks the merged manifest | The same as iOS | The summary of the sitting lesson is a local file (`camera_summaries/`), kept out of the device backup |
| Notifications, location, contacts, photos, storage | none declared | n/a | |

## 7. Outbound links and platform capabilities

| Item | Where | Notes |
|---|---|---|
| Opens external URLs in the system browser or store app | `app:lib/app/ostinato_membership_page.dart:73` (`_launchExternal`) and `:583` (`_open`), both `LaunchMode.externalApplication` | Where each URL comes from: not verified |
| iOS capability `declared-age-range` | `app:ios/Runner/Runner.entitlements:5` | Declares use of the platform age-range API; use in code: not verified |

## 8. Not covered here

- The live project: Auth settings (rate limits, captcha, password rules), policies in force, function environment, scheduled jobs. Not verified.
- The parent's web consent page (it is a web page, not part of the app).
- Third-party SDK network behaviour on a device.
- Supply chain: see the scan setup in the MASVS summary.
