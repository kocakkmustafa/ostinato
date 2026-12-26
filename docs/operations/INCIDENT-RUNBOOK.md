# Incident runbook (Ostinato 2.0)

Status: read again and repaired 2026-12-26 from files at app `main` `253f0531` and core `main` `a4b36c56` (first version 2026-12-16; its drill record at the end stands as it was). No live system was read. Pointers `core:` are in the `motion-core` repo.

The team is one founder plus AI sessions. Nobody is on call and nothing pages anyone. This runbook says what a session can do when the founder asks it to look, and what only the founder can do. It does not describe an operations team.

## 1. Who can act

| Actor | Can do | Cannot do |
|---|---|---|
| Founder | Store panels (App Store Connect, Play Console), Supabase dashboard (function logs, secrets, settings, access keys), **the dated word for every change on the live server, and the word `UPDATE` typed by himself**, GitHub settings, secret rotation, sending mail to users, spending | n/a |
| AI session | Read code and docs, run local gates and the local Supabase stack (`core:docs/80-YEREL-SUPABASE.md`), open pull requests, read-only `gh` calls, **prepare a change on the live server and read it back (section 3.10)**, store reads only under the rule in `docs/operations/STAGED-ROLLOUT-PLAN.md` section 7 | See below |

**Rule for the live server** (migrations and functions): the session prepares, makes the dry run, starts the command and reads back; the founder gives a dated word for this one step and types `UPDATE` himself in an open Terminal window. The tool takes that word from a real keyboard only. Without the word nothing is sent, in an incident too.

A session never does alone: delete live data, read or write a secret, press anything in a store panel (release, halt, submit, price), change the live server, or spend money. The release build and the submission are prepared in the central session (the project's top session on the founder's machine), from a clean tree, with a receipt, and only after the founder's build word; a lane session never builds, writes to a store or submits. Every store panel action and the public release are the founder's. Going back in git is a forward commit.

## 2. Severity

| Level | Meaning | Examples in this app | Target reaction |
|---|---|---|---|
| S1 | Money, accounts, children's data or every user is affected | Every new purchase fails verification; a secret is public; a child can pass the consent gate; sign-in fails for everyone | Tell the founder at once; contain first |
| S2 | A feature or a group of users is broken, there is a workaround | Parental-consent mail does not send (3.5); one store only; password recovery link fails | Founder told the same day |
| S3 | Wrong content or text, no data or money risk | A wrong note in one lesson; a dead support link | Fix in the next normal release |

No response time is promised: nobody watches. "Target reaction" is what to do when someone notices.

## 3. Incident types

Common read-only first checks for every type:
- `gh run list -R kocakkmustafa/ostinato -L 10` and `gh run list -R kocakkmustafa/motion-core -L 10`: is `main` green.
- `git log --oneline -10 origin/main` in the app and in core: what changed lately.
- Edge-function logs and metrics are in the Supabase dashboard (founder). A session cannot read them from this repo: not verified.

### 3.1 Purchase verification failing
- Shows up: users report "paid but no access" or the membership page shows a failure; store reviews mention it. The app's single purchase listener marks the update `failed`, leaves the store event unacknowledged and retries (`lib/app/membership_purchase_hub.dart`: header comment, and the outcome with `failed: true`).
- Server answers (`core:supabase/functions/motion-verify-purchase/index.ts`): 503 `server_unavailable` when the project address or one of the two Supabase keys is missing (`:101-106`, see 3.11); 503 `store_not_configured` or `store_unavailable` from the store check (`:153-160`); 403 `purchase_not_verified` when no claim matches the product (`:164-166`), and for a store test purchase on an ordinary account; 409 `purchase_account_conflict` (the purchase belongs to another account); 409 `purchase_restore_required` (the account that bought it was deleted: the person taps "Restore purchases"); 409 `purchase_age_required` (only while the age switch is on: the account has no age answer yet); 503 `verification_write_failed`; 429 `rate_limited`, a per-user limit of 30 calls per 600 s (`core:supabase/functions/_shared/motion_edge_rate_limit.ts`).
- Which function: `motion-verify-purchase` checks and writes the purchase; `motion-check-membership` says whether the account has access. "Paid, no access" can come from either.
- First checks: CI state and recent merges (above); the set of Apple and Google names the function needs (`docs/operations/PROD-CONFIG-INVENTORY.md` section 2) against the Supabase secrets panel (founder); whether Apple or Google status pages show an outage (founder, browser).
- Containment: if a new app build caused it, the founder stops the spreading as far as the store allows (3.3). If a server change caused it, put the earlier function up again: section 3.10. There is no remote switch that turns purchases off without an app release: does not exist yet (the paid flag `ostinatoPaidFeaturesAvailable` is a build constant, `lib/app/ostinato_release_policy.dart:7`).
- Fix path after the way back: a session finds the last good commit with `git log -- supabase/functions/motion-verify-purchase` in core, writes a revert-as-forward commit, runs `tools/local_supabase/run_local_suite.sh all --log-dir <new empty dir>`, opens a PR; after the merge the function goes up by section 3.10 from a clean checkout of core `main`.
- Tell users: purchases are not lost while the store event is unacknowledged (hub header above). Store rules about how long an unacknowledged purchase stays valid are not in this repo: not verified, read them in the panel before promising anything.
- Record: date, build and function versions, the error code seen, who deployed what (3.9).

### 3.2 Sign-in or auth callback failing
- Shows up: users cannot sign in, the confirmation or recovery link does not return to the app, or the app starts on `AccountStartupFailure` (class in `lib/app/motion_account_bootstrap.dart`, shown by `lib/main.dart`).
- First checks: the callback address in the app is `com.yulalab.ostinato://auth/callback` (`_redirect` in `lib/app/motion_account_bootstrap.dart`) and is registered in `android/app/src/main/AndroidManifest.xml` and `ios/Runner/Info.plist`; compare with the Supabase auth redirect list (founder, dashboard; not verified). An empty `MOTION_SUPABASE_URL` or key in a build makes the runtime throw `Invalid Motion account configuration` (`core:packages/motion_account/lib/src/motion_account_runtime.dart`), which gives the startup failure (`docs/operations/PROD-CONFIG-INVENTORY.md` section 1).
- Containment: if only one build is affected, stop its spreading as far as the store allows (3.3). If the Supabase auth settings changed, the founder restores them in the dashboard.
- Fix path: a build-config mistake needs a new build number through the release path (`docs/release/YAYIN-DUZENI.md`). A server setting is a dashboard change (founder).
- Tell users: a short note on the support page; there is no in-app channel for this (section 4).
- Record: build number, platform, the exact symptom, the setting changed back.

### 3.3 Bad app release in the stores
- Truth first: neither store lets anyone roll a published binary back to an earlier one. The remedy is to stop it spreading and ship a newer build with a higher build number.
- Shows up: crash numbers in the store panels, reviews, user mail. In-app crash sending is off (section 4).
- First checks (founder, in the panels): the crash and ANR numbers; the build list. **The one list of store builds in the repo is `docs/release/store-builds.v1.json`:** the build numbers the stores hold and the day they were read (`read_date`). It is renewed when a candidate is made and may then be at most 7 days old. In an incident with an older date: read the panels, do not trust the file.
- Containment (founder, panel). 2.0 goes to everybody at once (2026-12-26), so there is no phased release to pause. **App Store:** Apple's pages name no way to stop only the live version; they name a new version, or taking the app out of the store (Pricing and Availability, "Remove App From Sale", within 24 hours). **Google Play:** a first production release cannot be halted; the way is to unpublish the app, with managed publishing switched off first. Once a second production release exists, "Halt rollout" works also at 100 % and gives the version before, unless that one breaks a policy, to everybody who does not have the halted one yet. Sources and table: `docs/operations/STAGED-ROLLOUT-PLAN.md` section 6. Button names were read in the help pages, not in the panels.
- Users who already have the build keep it, whatever is pressed. For them only a server repair (3.10) or a newer build helps. On Google Play the recovery tool can then ask them to update.
- Fix path: a fix branch from the frozen release branch (`docs/release/YAYIN-DUZENI.md` section 2), a build number above every one in that file (section 3), the version guard (`tools/check_release_version.py`, section 4), a clean-tree build with a receipt, then the founder submits. Asking the store for an expedited review is the founder's choice in the panel.
- Tell users: store release notes and the support page. The advisory "update available" notice works only for signed-in accounts and only if `MOTION_RECOMMENDED_MIN_VERSIONS` is set (`core:supabase/functions/_shared/motion_recommended_version.ts`); whether it is set in production is not verified.
- Record: build, store state at each step, time of halt, replacement build number.

### 3.4 Bad database migration
- Shows up: a function returns 503 or wrong data right after a migration; local `migrations-check` differs from live; RLS errors.
- Rule: migrations are forward only; there is no down file (`core:docs/88-MIGRATION-ILERI-DUZELTME.md`, "Politika" 1-2). The fix is a new, larger-stamped migration. Live apply order: local run, CI green, merge, then the migration, then the function that needs it, both by section 3.10.
- First checks: the note for the migration in `core:docs/migration-geri-donus-notlari.v1.json` (field `veri_kaybi_riski`: 14 of 26 files say `var`); `git log -- supabase/migrations` in core.
- Containment: take the dependent function out of the way first, without touching the migration (`core:docs/88` "Bozuk migration canlıdayken"). The three functions with a switch (3.11) go off when the founder removes their setting (for the alarm he first deletes the GitHub variable `HEALTH_ALARM_WATCH` in the core repo, otherwise the outside watch reports the switched-off alarm as a fault); any other one goes back to its earlier source (3.10). No tool of ours deletes or pauses a function. Dropping a table, column or data needs a separate founder decision.
- Fix path: write the forward-fix migration; it must pass the backward-compatibility gate or follow its decision path (`core:docs/85-GERIYE-UYUM-KAPISI.md`); prove it on the local stack (`core:docs/90` section 3). Restore from backup only for data loss: `core:docs/89-YEDEK-POLITIKASI.md` (logical dump of `public` plus `auth.users`, rehearsed locally on 2026-12-13; a live restore has never been rehearsed). The provider's daily backups were seen in the panel on 2026-12-22: eight, all complete (internal record). **Never pause the live project as a stop:** by the provider's announcement a restored project comes back without the old keys, and functions that know only those (3.11) would stop working.
- Tell users: only if data was lost or sign-in was down; the founder writes it.
- Record: migration name, what broke, fix migration name, whether data was lost.

### 3.5 Parental-consent mail not sending
- Today: `ostinatoParentalConsentEnabled` is `false` (`lib/app/ostinato_release_policy.dart`), so an under-13 sign-up stays blocked and sends no request. The flag concerns only children under 13: an account from 13 up to the age of its country already asks a parent by mail, so this incident can occur today.
- Shows up: the parent says no mail came; the function answers 503 `mail_unavailable` (`core:supabase/functions/motion-parental-consent/index.ts`) and logs `motion_consent_mail_failed` with the missing variable name, never a value.
- First checks: the function logs (founder, dashboard) for that event; the issue text names the missing key, for example `missing:MOTION_SMTP_HOST` (`core:supabase/functions/_shared/motion_smtp.ts:113-116`). Limits may answer 429 `too_soon` or `daily_limit` instead.
- Containment: for accounts from 13 up there is no switch, and none is needed: the account stays restricted until a parent approves. Only for children under 13, once the flag is open: the founder closes it by a new build. The gate fails closed in both cases. If a deployment caused the fault: way back by 3.10.
- Fix path: the founder corrects the SMTP secrets in the dashboard; no code change is needed for a missing secret.
- Tell users: a note on the support page.
- Record: which key was missing or wrong, when the mail provider account was last changed (founder).

### 3.6 Leaked secret
- Shows up: the secret scan fails (gitleaks job in `.github/workflows/security.yml`), a provider warning, or someone reports a value in the public repo or in a log.
- Containment (founder): rotate the secret at its provider first, then update the holder: Supabase function secret, GitHub secret, or the local signing file. Which names exist: `docs/operations/PROD-CONFIG-INVENTORY.md`. A session never rotates and never reads the value.
- Supabase's own keys: the functions take the entry named `default` of the new lists first, then the old name, and any other entry only when neither exists (3.11). A new key made under another name is therefore not used while `default` or the old key is there. So for the secret key: make the new one, STOP. The founder reads out only the **names** (is there an entry `default`, are the old keys on), never a value; from that a session prepares the order; the leaked one is deleted last, and the functions are read back signed in, before and after. **The publishable or `anon` key that a published build carries is never deleted or switched off:** it stands in the package, every installed app would lose sign-in and membership until it is updated. It is public by design, so its being seen is not a leak.
- A session may: find where the value appears (`git log -S` on a pattern the founder supplies, without printing it), write only `file:line` in the note, and prepare the pull request that removes the use. Removing a value from public history is not done by a lane; the secret is treated as burned after rotation.
- Fix path: for the Android signing key, replacing an upload key is a store-side procedure (founder, Play Console; not verified here).
- Tell users: only if user data was reachable; the founder decides.
- Record: file:line only, rotation date, what was rotated. Never the value.

### 3.7 Content error in a lesson
- Shows up: a user mail or review; a gate result. Lesson files are bundled in the app (`content/` in the asset list of `pubspec.yaml`), not fetched at run time.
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

### 3.10 Putting a server function up, or back
Tool: `core:tools/live_update/live_update.py`, explained in `core:docs/96-CANLI-GUNCELLEME.md`. So far it has only run against a made-up provider; its first real run is on the trial project (section 4). Who does what: section 1.

1. Founder: the dated word, and an access key limited to the live project (permissions: `core:docs/96`, "What it needs"). He enters it in the Mac's keychain himself with the line below; it asks for the key and does not show it. The key is deleted after every use, so a new one is needed each time: about 5 minutes. He also reads out the two project refs (dashboard, project settings, General); they stand in no repository.

```
security add-generic-password -U -a motion-live-update -s yula-motion-live-update -w
```

2. Session: a clean checkout of core `main` (the tool is taken from it) and a clean checkout of the source that goes up. **For a way back that is the commit the record of the last deployment names as the way back (3.9);** if it names none, the commit that was live before the change. Neither recorded: STOP, do not guess.
3. Session, in an open Terminal window; steps 3 to 5 stay in this one window. `python3 --version` says 3.12 or newer. `MOTION_LIVE_REF` is the project that is changed, `MOTION_LIVE_OTHER_REF` the one that must not be touched:

```
export MOTION_LIVE_REF=<live ref> MOTION_LIVE_OTHER_REF=<trial ref>
cd <checkout of core main>
python3 tools/live_update/live_update.py check
python3 tools/live_update/live_update.py functions <name ...> --root <checkout of the source>
```

   The last line is the dry run: names, number of files, gateway check, version now. Without `--root` the checkout of the tool itself goes up.
4. The same line with `--go` at the end. The founder types `UPDATE`.
5. Session, read back: `check` should show a version one higher (not yet seen at the real provider); then for each name

```
curl -s -w '\n%{http_code}\n' -X POST -H 'Content-Type: application/json' -d '{}' https://$MOTION_LIVE_REF.supabase.co/functions/v1/<name>
```

   The right answers stand in the table of 3.11. `check` shows that the function is there. A 401 from a function marked "yes" comes from the gateway: it tests neither the function nor its keys. The look on a phone (signed in, membership page) tests the keys of `motion-check-membership` only; for the others they stay not verified until somebody uses them.
6. Founder deletes the access key. Session writes the record (3.9) with source commit and versions before and after.

Several functions go up in the order in which they are named. All five that touch purchases and accounts go back in this order: `motion-verify-purchase`, `motion-check-membership`, `motion-store-notifications`, `motion-offer-eligibility`, `motion-delete-account`. `motion-parental-consent` always goes alone. "FAILED" or no answer in the middle: `check`, compare the versions with those before, then the same command with only the names that are not in yet.

Migrations go up from the checkout of the tool itself, without `--root`; there is no way back for them (3.4):

```
python3 tools/live_update/live_update.py migrations
python3 tools/live_update/live_update.py migrations --go
```

"FAILED" or no answer there: wait 3 minutes, `check`, then the same command. A file that failed left nothing; the command goes on from it.

### 3.11 The nine functions and their keys

| Function | Does | Gateway checks the session | Right answer to the line of 3.10 | Its switch |
|---|---|---|---|---|
| `motion-verify-purchase` | checks and writes a purchase | yes | 401 | none |
| `motion-check-membership` | says whether the account has access | yes | 401 | none |
| `motion-offer-eligibility` | says whether an Apple offer may be shown | yes | 401 | none |
| `motion-delete-account` | deletes the account | yes | 401 | none |
| `motion-store-notifications` | takes the stores' messages | no | 404 with `not_found` | none |
| `motion-parental-consent` | parent's approval | no | 400 with `invalid_action` | in the app, for under 13 only; none for 13 and up |
| `motion-ostinato-progress` | progress on several phones | yes | 401 | `MOTION_OSTINATO_PROGRESS_MODE` |
| `motion-observe` | crash and usage counts | no | 503 while off, 400 when on | `MOTION_OBSERVE_MODE` |
| `motion-health-alarm` | the alarm | no | 503 while off, 401 when on | `MOTION_HEALTH_ALARM_MODE` |

The first six are live (panel reading of 2026-12-22, internal record). The last three reach the live project with the server update of 2.0; until then they do not exist there.

Keys: on core `main` all nine take Supabase's new key lists first (`SUPABASE_SECRET_KEYS`, `SUPABASE_PUBLISHABLE_KEYS`, entry `default`) and the old names (`SUPABASE_SERVICE_ROLE_KEY`, `SUPABASE_ANON_KEY`) if there is none (`core:supabase/functions/_shared/motion_api_keys.ts`). A source without that file knows only the old names: `test -f <checkout>/supabase/functions/_shared/motion_api_keys.ts && echo new` prints nothing for it. **Going back to such a source works only in a project whose old keys are still on;** the founder looks (project settings, API Keys) before he types `UPDATE`.

## 4. What does not exist today and limits the response

| Missing | Effect | Pointer |
|---|---|---|
| Crash sending is off | Store panels are the only crash numbers; a startup failure is reported nowhere | `lib/app/crash_report/crash_report_release.dart` (switch `ostinatoCrashReportSenderConfigured` closed) |
| The alarm is built but off | An outage is found when a user tells someone. The alarm function and the outside watch stand in core, both switched off and never tried on a hosted project | `core:docs/94-SAGLIK-ALARMI.md`, `core:.github/workflows/health-alarm.yml` |
| The trial project is not in use yet | A second hosted project exists since 2026-12-22 (internal record), apart from live, for made-up accounts only. Until our tables and functions are installed there, only the local stack can show a fault | `core:docs/93-DENEME-PROJESI-KURULUMU.md`, `core:docs/80-YEREL-SUPABASE.md` |
| No on-call | Nobody reacts outside a session the founder starts | team shape (one founder plus AI sessions) |
| No remote kill switch for paid features or consent | Containment of a bad build is a store action plus a new build | `ostinatoParentalConsentEnabled` and the paid features in `lib/app/ostinato_release_policy.dart` (build constants) |
| No function-failure log in verify-purchase | The store-check `catch` returns an error code and writes no log line, so the dashboard shows only response codes | `core:supabase/functions/motion-verify-purchase/index.ts:153-160` (no `console` call in this file or in `_shared/motion_store_provider.ts`) |
| The deploy tool has not met the real provider | The command is written (3.10); how long it takes and what the provider answers is not measured | first run on the trial project |
| No user notice channel | No status page and no in-app banner; only store text, support page, and an advisory update notice for signed-in accounts | section 3.3 |
| Live restore never rehearsed | The 4-hour recovery goal is unmeasured on live | `core:docs/89-YEDEK-POLITIKASI.md`, `core:docs/90-GERI-ALMA-PROVASI.md` section 4 ("ölçülmedi") |

## Tabletop drill record (paper walk-through, 2026-12-16)

**History, not today's state.** Pointers and results are those of 2026-12-16. Changed since then: a deploy command exists (steps 9 and 12: section 3.10), the alarm is built but off (step 1), a trial project exists. The other gaps stand.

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
| 8 | Contain a bad build | store action | available to the founder | halt rollout (3.3; what each store allows was read on 2026-12-26 and stands there); the exact panel steps are store behaviour, not verified here |
| 9 | Contain a bad server change | previous version | partly | `core:docs/90` section 2 gives the steps; no deploy command is documented |
| 10 | Stop new purchases without a build | remote switch | missing | the flag is a build constant (`lib/app/ostinato_release_policy.dart:6`) |
| 11 | Prove the fix locally | local stack | available | `tools/local_supabase/run_local_suite.sh all` (`core:docs/80-YEREL-SUPABASE.md`); the Apple and Google provider calls are not reachable offline, so a store-side fault cannot be reproduced locally |
| 12 | Ship the fix | build or deploy | partly | build path in `docs/release/YAYIN-DUZENI.md`; function deploy missing (step 9) |
| 13 | Tell users | a channel | missing | section 4; purchases stay retryable (`membership_purchase_hub.dart:8-9`) but how long the store keeps them is not verified |
| 14 | Record | a template | missing | none exists (3.9) |

Gaps found (7): no alert (1); no reason in the app or the log (3, 4); no store-status pointer (7); no remote switch (10); no documented function deploy (9, 12); no user channel (13); no record template (14). Also open: which secrets production holds (6).

Not done in this drill: no timing, no check of the Supabase dashboard, no store panel, no deploy. A drill with the founder on live is still to be run.
