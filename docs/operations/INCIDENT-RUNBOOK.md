# Incident runbook (Ostinato 2.0)

Status: first version, 2026-12-16. Written by one AI session from files at app `main` `aec50ee2` and core `main` `a844e43`. No live system was read. Pointers `core:` are in the `motion-core` repo.

The team is one founder plus AI sessions. Nobody is on call and nothing pages anyone. This runbook says what a session can do when the founder asks it to look, and what only the founder can do. It does not describe an operations team.

## 1. Who can act

| Actor | Can do | Cannot do |
|---|---|---|
| Founder | Store panels (App Store Connect, Play Console), Supabase dashboard (function logs, secrets, deploys, migrations on live), GitHub settings, secret rotation, sending mail to users, spending | n/a |
| AI session | Read code and docs, run local gates and the local Supabase stack (`core:docs/80-YEREL-SUPABASE.md`), open pull requests, read-only `gh` calls, store reads only under the rule in `docs/operations/STAGED-ROLLOUT-PLAN.md` section 7 | See below |

A session never does alone: delete live data, read or write a secret, press anything in a store panel (release, halt, submit, price), apply a migration or deploy a function to live (`core:docs/88-MIGRATION-ILERI-DUZELTME.md`, "Canlıya uygulama": only the founder's side applies it), or spend money. The release build and the submission are prepared in the central session (the project's top session on the founder's machine), from a clean tree, with a receipt, and only after the founder's build word; a lane session never builds, writes to a store or submits. Every store panel action, the phased-release controls and the public release are the founder's. Going back in git is a forward commit.

## 2. Severity

| Level | Meaning | Examples in this app | Target reaction |
|---|---|---|---|
| S1 | Money, accounts, children's data or every user is affected | Every new purchase fails verification; a secret is public; a child can pass the consent gate; sign-in fails for everyone | Tell the founder at once; contain first |
| S2 | A feature or a group of users is broken, there is a workaround | Parental-consent mail does not send (flag off today, see 3.5); one store only; password recovery link fails | Founder told the same day |
| S3 | Wrong content or text, no data or money risk | A wrong note in one lesson; a dead support link | Fix in the next normal release |

No response time is promised: nobody watches. "Target reaction" is what to do when someone notices.

## 3. Incident types

Common read-only first checks for every type:
- `gh run list -R kocakkmustafa/ostinato -L 10` and `gh run list -R kocakkmustafa/motion-core -L 10`: is `main` green.
- `git log --oneline -10 origin/main` in the app and in core: what changed lately.
- Edge-function logs and metrics are in the Supabase dashboard (founder). A session cannot read them from this repo: not verified.

### 3.1 Purchase verification failing
- Shows up: users report "paid but no access" or the membership page shows a failure; store reviews mention it. The app's single purchase listener marks the update `failed`, leaves the store event unacknowledged and retries (`lib/app/membership_purchase_hub.dart:8-9`, `:92-94`).
- Server answers (`core:supabase/functions/motion-verify-purchase/index.ts`): 503 `server_unavailable` when a Supabase name is missing (`:54-56`); 503 `store_not_configured` or `store_unavailable` from the store check (`:97-104`); 403 `purchase_not_verified` when no claim matches the product (`:105-108`); 409 `purchase_account_conflict`; 503 `verification_write_failed`; a per-user limit of 30 calls per 600 s (`core:supabase/functions/_shared/motion_edge_rate_limit.ts:31-35`).
- First checks: CI state and recent merges (above); the set of Apple and Google names the function needs (`docs/operations/PROD-CONFIG-INVENTORY.md` section 2) against the Supabase secrets panel (founder); whether Apple or Google status pages show an outage (founder, browser).
- Containment: if a new app build caused it, the founder halts the phased release (3.3). If a server change caused it, the fix is the previous function version (`core:docs/90-GERI-ALMA-PROVASI.md` section 2). There is no remote switch that turns purchases off without an app release: does not exist yet (the paid flag `ostinatoPaidFeaturesAvailable` is a build constant, `lib/app/ostinato_release_policy.dart:6`).
- Fix path: a session finds the last good commit with `git log -- supabase/functions/motion-verify-purchase` in core, writes a revert-as-forward commit, runs `tools/local_supabase/run_local_suite.sh all --log-dir <new empty dir>`, opens a PR; the founder deploys. A deploy command is not documented in either repo: does not exist yet.
- Tell users: purchases are not lost while the store event is unacknowledged (hub header above). Store rules about how long an unacknowledged purchase stays valid are not in this repo: not verified, read them in the panel before promising anything.
- Record: date, build and function versions, the error code seen, who deployed what (3.9).

### 3.2 Sign-in or auth callback failing
- Shows up: users cannot sign in, the confirmation or recovery link does not return to the app, or the app starts on `AccountStartupFailure` (`lib/main.dart:87-95`, `lib/app/motion_account_bootstrap.dart:441`).
- First checks: the callback address in the app is `com.yulalab.ostinato://auth/callback` (`lib/app/motion_account_bootstrap.dart:41`) and is registered in `android/app/src/main/AndroidManifest.xml:62` and `ios/Runner/Info.plist:41-43`; compare with the Supabase auth redirect list (founder, dashboard; not verified). An empty `MOTION_SUPABASE_URL` or key in a build makes the runtime throw `Invalid Motion account configuration` (`core:packages/motion_account/lib/src/motion_account_runtime.dart:702-707`), which gives the startup failure (`docs/operations/PROD-CONFIG-INVENTORY.md` section 1).
- Containment: if only one build is affected, halt its rollout (3.3). If the Supabase auth settings changed, the founder restores them in the dashboard.
- Fix path: a build-config mistake needs a new build number through the release path (`docs/release/YAYIN-DUZENI.md`). A server setting is a dashboard change (founder).
- Tell users: a short note on the support page; there is no in-app channel for this (section 4).
- Record: build number, platform, the exact symptom, the setting changed back.

### 3.3 Bad app release in the stores
- Truth first: neither store lets anyone roll a published binary back to an earlier one. The remedy is to stop it spreading and ship a newer build with a higher build number.
- Shows up: crash numbers in the store panels, reviews, user mail. In-app crash sending is off (section 4).
- First checks (founder, in the panels): the phased-release state and the crash and ANR numbers in the panels; the build list against `docs/release/store-builds.v1.json`.
- Containment (founder, panel): iOS, pause the phased release if one is running; Play, halt the staged rollout. Both are store behaviours to confirm in the panel at the time, not verified here. Users who already have the build keep it.
- Fix path: a fix branch from the frozen release branch (`docs/release/YAYIN-DUZENI.md:11-13`), a higher build number (`:19`), the version guard (`tools/check_release_version.py`, `:21-33`), a clean-tree build with a receipt, then the founder submits. Asking the store for an expedited review is the founder's choice in the panel.
- Tell users: store release notes and the support page. The advisory "update available" notice works only for signed-in accounts and only if `MOTION_RECOMMENDED_MIN_VERSIONS` is set (`core:supabase/functions/_shared/motion_recommended_version.ts:1-12`, `:27`); whether it is set in production is not verified.
- Record: build, store state at each step, time of halt, replacement build number.

### 3.4 Bad database migration
- Shows up: a function returns 503 or wrong data right after a migration; local `migrations-check` differs from live; RLS errors.
- Rule: migrations are forward only; there is no down file (`core:docs/88-MIGRATION-ILERI-DUZELTME.md`, "Politika" 1-2). The fix is a new, larger-stamped migration. Live apply order: local run, CI green, merge, then the founder applies the migration, then deploys the function that needs it.
- First checks: the note for the migration in `core:docs/migration-geri-donus-notlari.v1.json` (field `veri_kaybi_riski`: 10 of 20 files say `var`); `git log -- supabase/migrations` in core.
- Containment: close the dependent function first, without touching the migration (`core:docs/88` "Bozuk migration canlıdayken"; `core:docs/90` section 2, step 2). Dropping a table, column or data needs a separate founder decision.
- Fix path: write the forward-fix migration; it must pass the backward-compatibility gate or follow its decision path (`core:docs/85-GERIYE-UYUM-KAPISI.md`); prove it on the local stack (`core:docs/90` section 3). Restore from backup only for data loss: `core:docs/89-YEDEK-POLITIKASI.md` (logical dump of `public` plus `auth.users`, rehearsed locally on 2026-12-13; a live restore has never been rehearsed; a free-tier panel backup is "doğrulanmadı").
- Tell users: only if data was lost or sign-in was down; the founder writes it.
- Record: migration name, what broke, fix migration name, whether data was lost.

### 3.5 Parental-consent mail not sending
- Today: `ostinatoParentalConsentEnabled` is `false` (`lib/app/ostinato_release_policy.dart`), so the app makes no consent request and an under-13 sign-up stays blocked. This incident can only occur after the founder opens that flag.
- Shows up (when open): the parent says no mail came; the function answers 503 `mail_unavailable` (`core:supabase/functions/motion-parental-consent/index.ts:463`) and logs `motion_consent_mail_failed` with the missing variable name, never a value (`:99-106`, `:116-126`).
- First checks: the function logs (founder, dashboard) for that event; the issue text names the missing key, for example `missing:MOTION_SMTP_HOST` (`core:supabase/functions/_shared/motion_smtp.ts:113-116`). Fixed limits that may answer "too soon" or "daily limit" instead (`index.ts:343-346`).
- Containment: the founder sets the flag back by a new build only; there is no remote switch. The gate fails closed, so a child is not let in when mail fails.
- Fix path: the founder corrects the SMTP secrets in the dashboard; no code change is needed for a missing secret.
- Tell users: a note on the support page.
- Record: which key was missing or wrong, when the mail provider account was last changed (founder).

### 3.6 Leaked secret
- Shows up: the secret scan fails (gitleaks job in `.github/workflows/security.yml`), a provider warning, or someone reports a value in the public repo or in a log.
- Containment (founder): rotate the secret at its provider first, then update the holder: Supabase function secret, GitHub secret, or the local signing file. Which names exist: `docs/operations/PROD-CONFIG-INVENTORY.md`. A session never rotates and never reads the value.
- A session may: find where the value appears (`git log -S` on a pattern the founder supplies, without printing it), write only `file:line` in the note, and prepare the pull request that removes the use. Removing a value from public history is not done by a lane; the secret is treated as burned after rotation.
- Fix path: for the Android signing key, replacing an upload key is a store-side procedure (founder, Play Console; not verified here).
- Tell users: only if user data was reachable; the founder decides.
- Record: file:line only, rotation date, what was rotated. Never the value.

### 3.7 Content error in a lesson
- Shows up: a user mail or review; a gate result. Lesson files are bundled in the app (`pubspec.yaml:150`, `:277`, `:280`), not fetched at run time.
- Containment: none server-side. A wrong lesson stays until users update.
- Fix path: correct `content/v1/<course>/<id>.json`, run `python3 tool/count_lessons.py` and the curriculum gate (`tool/curriculum_lint.py`), PR, then it ships with the next build (`docs/operations/OPERATIONS-HANDBOOK.md`, "How a content correction ships"). Treat as S3 unless it gives unsafe advice (for example a posture or volume risk), then S2 and an early build.
- Tell users: release notes. Record: lesson id, what was wrong, build that fixed it.

### 3.8 Store rejection or takedown notice
- Shows up: mail from the store to the founder; panel status.
- First checks (session, read-only): which declaration or text the notice names against `docs/store/listing.json` and the declarations draft `docs/store/account-data-safety-draft.md`; the URLs in the listing still answer (`docs/operations/OPERATIONS-HANDBOOK.md`, store URL check).
- Containment: nothing to press. A takedown cannot be undone by us. The founder answers in the store's review channel.
- Fix path: correct the text or the build; the founder submits. For privacy or data-safety mismatches, the code is the source of truth (`SECURITY.md`, `docs/security/OST-045-masvs-ve-bagimlilik-2026-12.md`).
- Tell users: only through the store page. Record: notice date, clause, reply date, outcome.

### 3.9 What to record, every time
A short note in the internal record (not in this public repo if it names a person or a secret): date, severity, type, symptom, how it was noticed, what was done and by whom, build or function versions, what was missing. A template for this record does not exist yet; the drill record below shows the shape.

## 4. What does not exist today and limits the response

| Missing | Effect | Pointer |
|---|---|---|
| Crash sending is off | Store panels are the only crash numbers; a startup failure is reported nowhere | `lib/app/crash_report/crash_report_release.dart` (flag closed: denied consent, no-network sender, hidden setting) |
| No uptime check or alert | An outage is found when a user tells someone; nothing runs against live | no workflow checks live; schedules are only CI (`docs/operations/OPERATIONS-HANDBOOK.md`) |
| No test environment | Live is the only hosted Supabase project named; testing is the local stack only | `core:docs/80-YEREL-SUPABASE.md` (local, "prod'a hiçbir istek gitmez") |
| No on-call | Nobody reacts outside a session the founder starts | team shape (one founder plus AI sessions) |
| No remote kill switch for paid features or consent | Containment of a bad build is a store action plus a new build | `ostinatoParentalConsentEnabled` and the paid features in `lib/app/ostinato_release_policy.dart` (build constants) |
| No function-failure log in verify-purchase | The store-check `catch` returns an error code and writes no log line, so the dashboard shows only response codes | `core:supabase/functions/motion-verify-purchase/index.ts:97-104` (no `console` call in this file or in `_shared/motion_store_provider.ts`) |
| No documented deploy command for functions | A fix cannot be shipped by following the repo alone | not found in either repo |
| No user notice channel | No status page and no in-app banner; only store text, support page, and an advisory update notice for signed-in accounts | section 3.3 |
| Live restore never rehearsed | The 4-hour recovery goal is unmeasured on live | `core:docs/89-YEDEK-POLITIKASI.md`, `core:docs/90-GERI-ALMA-PROVASI.md` section 4 ("ölçülmedi") |

## Tabletop drill record (paper walk-through, 2026-12-16)

Title: a paper walk-through by one AI session. No live system was touched and no person was timed. Nothing here is a measured recovery time.

- Date: 2026-12-16. Scenario: after a release, purchase verification returns errors for every new purchase. Runbook used: sections 1 to 3.1 and 3.3 above.
- Method: each step was checked against the real code and documents named. "Available" means the information exists at the pointer; "missing" means it was not found.

| # | Step | Needed | Result | Pointer or gap |
|---|---|---|---|---|
| 1 | Notice the problem | an alert or a report | missing | no alert exists; only reviews, mail, the support page (`docs/store/listing.json:56`) |
| 2 | Set severity | a rule | available | section 2: S1 |
| 3 | Decide app or server | the error code seen by users | partly | the app hub records only `failed: true` (`lib/app/membership_purchase_hub.dart:94`); the code is not shown or sent; server codes are readable only in the dashboard (founder) |
| 4 | Read the failure reason | server log line | missing | the store-check `catch` logs nothing (`core:supabase/functions/motion-verify-purchase/index.ts:97-104`) |
| 5 | Check recent changes | CI and merges | available | `gh run list`, `git log` (section 3 intro) |
| 6 | Check the secrets the function needs | list of names | available | `docs/operations/PROD-CONFIG-INVENTORY.md` section 2; whether production holds them: missing (not verified) |
| 7 | Rule out a store outage | store status | missing for a session | founder reads the provider status pages; no link kept in the repo |
| 8 | Contain a bad build | store action | available to the founder | halt rollout (3.3); the exact panel steps are store behaviour, not verified here |
| 9 | Contain a bad server change | previous version | partly | `core:docs/90` section 2 gives the steps; no deploy command is documented |
| 10 | Stop new purchases without a build | remote switch | missing | the flag is a build constant (`lib/app/ostinato_release_policy.dart:6`) |
| 11 | Prove the fix locally | local stack | available | `tools/local_supabase/run_local_suite.sh all` (`core:docs/80-YEREL-SUPABASE.md`); the Apple and Google provider calls are not reachable offline, so a store-side fault cannot be reproduced locally |
| 12 | Ship the fix | build or deploy | partly | build path in `docs/release/YAYIN-DUZENI.md`; function deploy missing (step 9) |
| 13 | Tell users | a channel | missing | section 4; purchases stay retryable (`membership_purchase_hub.dart:8-9`) but how long the store keeps them is not verified |
| 14 | Record | a template | missing | none exists (3.9) |

Gaps found (7): no alert (1); no reason in the app or the log (3, 4); no store-status pointer (7); no remote switch (10); no documented function deploy (9, 12); no user channel (13); no record template (14). Also open: which secrets production holds (6).

Not done in this drill: no timing, no check of the Supabase dashboard, no store panel, no deploy. A drill with the founder on live is still to be run.
