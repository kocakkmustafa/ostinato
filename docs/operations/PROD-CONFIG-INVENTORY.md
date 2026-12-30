# Production configuration inventory (key names only)

Date: 2026-12-16, read at app `main` `aec50ee2` and core (`motion-core`) `main` `a844e43`. On 2026-12-26 the Supabase names, the count of functions and the second table of section 2 were read again at core `main` `a4b36c56`; the other line numbers are those of the first reading. Written by AI sessions from files only; nothing live was read.

This repository is public. This page lists configuration by KEY NAME. It never holds a value, a key or a token. Pointers into the core repo are written `core:<path>:<line>`.

Column "where the value lives" uses only: founder's secret store, Supabase dashboard, GitHub settings, in the repo (public, not a secret), or not verified.

## 1. Build-time defines read by the app

| Name | Default | Pointer | What it changes | Where the value lives |
|---|---|---|---|---|
| `MOTION_SUPABASE_URL` | empty string | `lib/app/motion_account_bootstrap.dart:37` | Address of the Supabase project the app talks to (sign-in, membership, purchase check, consent). Empty means the account cannot start: core throws `Invalid Motion account configuration` (`core:packages/motion_account/lib/src/motion_account_runtime.dart:702-707`) and the app shows `AccountStartupFailure` (`lib/main.dart:87-95`, `lib/app/motion_account_bootstrap.dart:441`). | Supabase dashboard (the project's API settings); which file or command hands it to the release build is not verified |
| `MOTION_SUPABASE_PUBLISHABLE_KEY` | empty string | `lib/app/motion_account_bootstrap.dart:38-40` | Publishable (client) key for the same project. Same empty-value effect. | Supabase dashboard; how the release build receives it is not verified |
| `OSTINATO_FAKE_MIC` | empty | `lib/app/practice/practice_audio_input.dart:13` | Simulated microphone for the simulator. Only active when `kDebugMode` is true (`:19-20`), so dead code in profile and release builds. | in the repo (public, not a secret) |

Other compile-time switches are plain `const` values in `lib/app/ostinato_release_policy.dart` (for example `ostinatoParentalConsentEnabled` `:114`, `ostinatoProgressSyncAvailable` `:73`). They are changed by a code change, not by configuration. The full flag list is in the policy file itself.

No `Platform.environment` read exists under `lib/` (searched 2026-12-16).

## 2. Supabase edge-function environment (core)

All reads are `Deno.env.get` or a function that wraps it. Names only.

| Name | Function (via) | Pointer | Purpose | Where the value lives |
|---|---|---|---|---|
| `SUPABASE_URL` | all nine functions | `core:supabase/functions/motion-verify-purchase/index.ts:101` (and the same call for the others) | The project address the function calls back into | Supabase dashboard |
| `SUPABASE_PUBLISHABLE_KEYS` (entry `default`); if there is none `SUPABASE_ANON_KEY` | check-membership, delete-account, offer-eligibility, ostinato-progress, parental-consent, verify-purchase | `core:supabase/functions/_shared/motion_api_keys.ts` | Client-level key, used to resolve the caller from the bearer token | handed to the functions by Supabase; which of the names production has is not verified |
| `SUPABASE_SECRET_KEYS` (entry `default`); if there is none `SUPABASE_SERVICE_ROLE_KEY` | all nine functions | `core:supabase/functions/_shared/motion_api_keys.ts` | Full-access server key for table writes. A secret. A source older than that file knows only the old names. | the same |
| `MOTION_APPLE_IAP_PRIVATE_KEY` | verify-purchase (provider), offer-eligibility | `core:supabase/functions/_shared/motion_store_provider.ts:60`, `core:supabase/functions/_shared/motion_offer_eligibility.ts:102` | App Store Server API signing key (purchase check, offer check) | Supabase dashboard (function secret); the original is in the founder's secret store; set state in production not verified |
| `MOTION_APPLE_IAP_KEY_ID` | same | `core:supabase/functions/_shared/motion_store_provider.ts:61`, `core:supabase/functions/_shared/motion_offer_eligibility.ts:103` | Identifier of that key | Supabase dashboard; not verified |
| `MOTION_APPLE_IAP_ISSUER_ID` | same | `core:supabase/functions/_shared/motion_store_provider.ts:62`, `core:supabase/functions/_shared/motion_offer_eligibility.ts:104` | Issuer identifier for the App Store Server API | Supabase dashboard; not verified |
| `MOTION_APPLE_ROOT_CAS_BASE64` | verify-purchase (provider) | `core:supabase/functions/_shared/motion_store_provider.ts:47` | JSON list of Apple root certificates used to check signed data (1 to 8 entries) | Supabase dashboard; not verified |
| `MOTION_GOOGLE_PLAY_SERVICE_ACCOUNT` | verify-purchase (provider) | `core:supabase/functions/_shared/motion_store_provider.ts:298` | Google Play service account used to check Play purchases | Supabase dashboard (function secret); original in the founder's secret store; not verified |
| `MOTION_RTDN_AUDIENCE` | store-notifications | `core:supabase/functions/_shared/motion_store_notifications.ts:260` | Audience that Play real-time notifications must carry | Supabase dashboard; not verified |
| `MOTION_RTDN_PUSH_SERVICE_ACCOUNT` | store-notifications | `core:supabase/functions/_shared/motion_store_notifications.ts:261` | Service account whose signature on notifications is accepted. Missing either RTDN name gives `503 store_not_configured` (`:262-264`). | Supabase dashboard; not verified |
| `MOTION_RECOMMENDED_MIN_VERSIONS` | check-membership | `core:supabase/functions/_shared/motion_recommended_version.ts:27`, `core:supabase/functions/motion-check-membership/index.ts:69` | JSON, per app and platform, of the version the app advises updating to. Advisory only. No default in code (`:10-12`). Public information. | Supabase dashboard; whether production sets it is not verified (internal record: undefined) |
| `MOTION_SMTP_HOST`, `MOTION_SMTP_USER`, `MOTION_SMTP_PASSWORD`, `MOTION_MAIL_FROM` | parental-consent (SMTP helper) | `core:supabase/functions/_shared/motion_smtp.ts:107-110` | Outgoing mail account for the parent e-mail. Any missing one fails closed (`:113-116`). | Supabase dashboard (function secrets); original in the founder's secret store; not verified |
| `MOTION_SMTP_PORT` (default 465), `MOTION_SMTP_TLS` (default `implicit`) | parental-consent | `core:supabase/functions/_shared/motion_smtp.ts:111-112` | Mail port and TLS mode. `none` is accepted only for a loopback host (`:123-128`). | Supabase dashboard; not verified |
| `MOTION_CONSENT_PAGE_URL` | parental-consent | `core:supabase/functions/motion-parental-consent/index.ts:91` | Page the parent opens from the mail. The default is written in the code (`:92`). | in the repo (public, not a secret): default; production override not verified |
| `MOTION_CONSENT_ADDRESS_CAP` | parental-consent | `core:supabase/functions/motion-parental-consent/index.ts:218` | Daily request cap per address key; digits only, else code default | not verified |
| `MOTION_CONSENT_ALLOWED_ORIGINS` | parental-consent | `core:supabase/functions/motion-parental-consent/index.ts:894` | Browser origins allowed to call the consent function | not verified |

Names added since the first version. A switch that is not set is off; values live in the Supabase dashboard, production state not verified.

| Name | Function (via) | Pointer | Purpose |
|---|---|---|---|
| `MOTION_OSTINATO_PROGRESS_MODE` | ostinato-progress | its `index.ts` | switch |
| `MOTION_OBSERVE_MODE` | observe; health-alarm reads it too | its `index.ts` | switch |
| `MOTION_OBSERVE_RECIPIENT_DSN` | observe; health-alarm reads it too | its `index.ts` | address of the error service |
| `MOTION_HEALTH_ALARM_MODE` | health-alarm, and the counting in the other functions | `core:supabase/functions/_shared/motion_health_note.ts` | switch |
| `MOTION_HEALTH_ALARM_KEY` | health-alarm | its `index.ts` | key of the outside watch. A secret. |
| `MOTION_HEALTH_ALARM_TO` | health-alarm | its `index.ts` | where the alarm mail goes |
| `MOTION_PURCHASE_AGE_RULE` | verify-purchase, check-membership | `core:supabase/functions/_shared/motion_purchase_age.ts` | switch |
| `MOTION_CONSENT_REFUSAL`, `MOTION_CONSENT_NOTICE`, `MOTION_CONSENT_WITHDRAW` | parental-consent | its `index.ts` | three switches |
| `MOTION_CONSENT_DIGEST_KEY`, `MOTION_CONSENT_DIGEST_KEY_PREVIOUS` | parental-consent | `core:supabase/functions/_shared/motion_parent_address.ts` | keys of the digest of a parent's address. Secrets. |
| `MOTION_PLUS_TRIAL_OFFER` | check-membership, offer-eligibility | `core:supabase/functions/_shared/motion_trial_ledger.ts` | switch |
| `MOTION_TEST_PURCHASES` | verify-purchase, check-membership, store-notifications | `core:supabase/functions/_shared/motion_test_purchase.ts` | for the trial project only, never set in production |

Reached by more functions than the first table says: the `MOTION_SMTP_*` names and `MOTION_MAIL_FROM` also by health-alarm (the alarm mail); the Apple and Google names of verify-purchase also by check-membership and store-notifications.

Test-only reads (`core:supabase/functions/tests/local/support.ts:36`) are not production configuration.

## 3. GitHub Actions secrets and variables (app repo)

| Name | Kind | Pointer | What it does | Where the value lives |
|---|---|---|---|---|
| `MOTION_CORE_RO_TOKEN` | secret | `.github/workflows/checks.yml:43`, `:212`, `:358`, `:431` | Optional read-only token for fetching `motion-core`. Without it the step is skipped, because core is public (`:79-84`). | GitHub settings |
| `GITHUB_TOKEN` | built in | `.github/workflows/checks.yml:11-12` (`permissions: contents: read`) | Default token, read-only | GitHub settings (provided by GitHub) |

No `vars.*` name appears in any workflow (searched `.github/workflows/*.yml`, 2026-12-16). Release-guard environment names read by `tools/check_release_version.py`: `OSTINATO_RELEASE_CANDIDATE` (`:255`), `STORE_BUILDS_JSON` (`:187`), `GITHUB_REF_NAME` and `GITHUB_BASE_REF` (`:265`). They are inputs to a script, not stored secrets.

## 4. Store and application identifiers (public)

| Item | Name | Pointer | Where the value lives |
|---|---|---|---|
| Android `applicationId` and `namespace` | `com.yulalab.ostinato` | `android/app/build.gradle.kts:68`, `:80` | in the repo (public, not a secret) |
| iOS bundle id | `com.yulalab.ostinato` | `ios/Runner.xcodeproj/project.pbxproj:559`, `:755`, `:779` | in the repo (public, not a secret) |
| Auth callback address | `com.yulalab.ostinato://auth/callback` | `lib/app/motion_account_bootstrap.dart:41`; `android/app/src/main/AndroidManifest.xml:62`; `ios/Runner/Info.plist:41-43` | in the repo (public, not a secret); the same address must be allowed in the Supabase auth settings: not verified |
| App Store product ids | `com.yulalab.ostinato.individual.monthly`, `com.yulalab.ostinato.individual.yearly` | `lib/app/ostinato_membership_page.dart:26-28` | in the repo (public, not a secret) |
| Play subscription id (base plans `monthly`, `yearly`) | `ostinato_individual` | `lib/app/ostinato_membership_page.dart:25` | in the repo (public, not a secret) |
| Apple application id (numeric) | read from `appleApps.ostinato` | `core:supabase/functions/_shared/motion_store_provider.ts:22` | in the repo (public, not a secret) |
| Android release signing keys (names only) | `storePassword`, `keyPassword`, `keyAlias`, `storeFile` in untracked `android/key.properties` | `android/app/build.gradle.kts:38`, `:94-97`; template `android/key.properties.example` | founder's secret store |
| Store build record | `docs/release/store-builds.v1.json` (build numbers and a read date only) | `docs/release/YAYIN-DUZENI.md:32-34` | in the repo (public, not a secret) |

## 5. What this inventory found missing

1. No file in the repo says which command or file gives `MOTION_SUPABASE_URL` and `MOTION_SUPABASE_PUBLISHABLE_KEY` to a release build. `docs/release/YAYIN-DUZENI.md:3` says release scripts are not in the repo. A session cannot reproduce the production build configuration from the repo alone. Not verified: how the founder's release build passes them.
2. No list of which Supabase function secrets are set in production exists in either repo. Each "not verified" above stays so until the founder or the Supabase panel confirms it.
3. The app pins core at `39916d12` (`pubspec.yaml`, read 2026-12-30), which is core `main` of that day. The function code read here is core `main` at `a4b36c56`; core #145 has changed functions since then (`git diff --stat a4b36c56 39916d12 -- supabase/functions` in the core clone), and those changes were not read for this document. What was read is not necessarily what is deployed.
