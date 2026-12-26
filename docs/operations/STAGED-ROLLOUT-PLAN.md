# Rollout plan (Ostinato 2.0): to everybody at once

**Decided by the founder on 2026-12-26: 2.0 goes to everybody at once in both stores.** No percentage steps on Google Play, no phased release on the App Store. (The file keeps its old name because other papers link to it.) The day is not set here; the public release is the founder's own decision.

Written 2026-12-16 by one AI session from files at app `main` `aec50ee2`; sections 3 to 8 written again 2026-12-26 at `0748b61d`. No store panel and no live system was read. What the stores say about stopping a release was read in their public help pages on 2026-12-26 (section 6); button names in the panels were not seen.

## 1. Starting point

- `main` is `2.0.0+13` (`pubspec.yaml:19`); per the internal record the App Store sells `1.0.2+11` and Google Play has it on the closed test track only. The build numbers of both stores stand in one place, `docs/release/store-builds.v1.json`, with the day of the reading; it is renewed for the candidate (at most 7 days old) and not repeated here. On the App Store 2.0 is an update to an app that people have; on Google Play it is the first version for everybody (section 3).
- `release/1.0.3` (`1.0.3+12`) is a separate line. This plan is written for 2.0 and may be reused for 1.0.3.
- Play: per the internal record the 14-day closed-test counter had not started, so no production date can be named. Not verified today.
- Eleven switches in `lib/app/ostinato_release_policy.dart` are closed (every `const bool ... = false`); each is decided before the candidate, not after the release.

## 2. Before the release (all must be true)

| Check | How | Who |
|---|---|---|
| CI green on the exact candidate commit | `gh run list -R kocakkmustafa/ostinato --branch <branch>` | session |
| Version guard passes with a fresh store read-back (at most 7 days) | `python3 tools/check_release_version.py --release-candidate` (`docs/release/YAYIN-DUZENI.md:32`) | session |
| Clean-tree build with receipt, device-day defines off | the receipt is written at the build; the check that the binary has them off does not exist yet (`docs/operations/OPERATIONS-HANDBOOK.md` section 3) | central session after the founder's build word (build); lane session (receipt check) |
| Store URL check done the same day | `docs/operations/OPERATIONS-HANDBOOK.md` section 6 | session |
| Baseline numbers written down | crash numbers of the current store version, read from the panels (section 4) | founder (a session only under the rule in section 7) |
| Server side matches the build | migrations applied, functions deployed, secrets set (`docs/operations/PROD-CONFIG-INVENTORY.md` section 2; production state: not verified) | the session reads and shows, the founder gives the word and types `UPDATE` (runbook 3.10) |
| Incident runbook read once | `docs/operations/INCIDENT-RUNBOOK.md` | founder |

## 3. The release

| Step | App Store | Google Play |
|---|---|---|
| Submit | "Manually release this version"; phased release **off** | managed publishing on; the production release goes to all users |
| Approved | waits as "Pending Developer Release" | waits under "Changes ready to publish" |
| Release, on the founder's day | "Release This Version"; it may take up to 24 hours to appear | "Publish changes"; public within a few minutes |
| After it | readings of section 4 at hour 24 and hour 72, then with the weekly read | the same |

- **On Google Play 2.0 is the first production release** (internal record: only a closed test so far). Google offers no percentage for a first release [G5]. Managed publishing cannot be used "when publishing an app for the first time"; for a launch with it Google recommends a closed test track first [G1], and that exists. The founder reads on the page that it is on before anything is sent; without it nothing is sent before the release day.
- The two stores do not have to open in the same minute. A stop in one store does not stop the other.

## 4. What is read after the release, and where

| Reading | Source today | Available now |
|---|---|---|
| Play crash rate and ANR rate of the new version against the baseline | Play Console vitals (founder, panel) | yes, once production traffic exists |
| App Store crash data of the new version against the baseline | App Store Connect, Xcode Organizer (founder, panel) | yes, with enough users |
| New store reviews and ratings of the new version | panels (founder) | yes |
| Support mail and the support page | founder | yes, manual |
| In-app crash reports | none: sending is off (`lib/app/crash_report/crash_report_release.dart`, flag closed) | no |
| Purchase verification error rate | none: the store-check failure path writes no log line (`core:supabase/functions/motion-verify-purchase/index.ts:153-160`); only response codes appear in the Supabase dashboard (founder) | no (only counts of response codes, by hand, in the dashboard; not verified) |
| Sign-in failures | none in the repo; Supabase auth logs in the dashboard (founder; not verified) | no |
| Uptime of the backend | an alarm is built in core and switched off (`core:docs/94-SAGLIK-ALARMI.md`) | no |

## 5. Halt conditions

Decided by the founder on 2026-12-26, before any number of 2.0 exists: the crash rule, the rule on purchase and sign-in, and the four rows on people. The rows on ANR, reviews and lesson content are this plan's own. A condition is measurable only where a source exists.

| Condition | Measurement | Threshold |
|---|---|---|
| Crash rate of the new version is worse than the baseline | store panels (section 4) | more than twice the crashes of 1.0.2 in the same store, with at least 100 sessions of 2.0; fewer sessions or no number for 1.0.2: write "no data", it is no proof of health |
| ANR rate (Android) worse than the baseline | Play vitals | as for crashes |
| Rating or review pattern shows a new defect | store reviews | judgement of the founder; no number is measurable |
| Purchase or sign-in broken | no measurement exists (section 4); only user reports and manual dashboard counts | one credible report of "paid, no access" or "cannot sign in" on the new build halts; this rule needs no measurement |
| Personal data of a user seen by somebody else (a leak) | user or provider report, a log or a record we read | the first credible case halts |
| A person sees another person's account, membership or practice | user report | the first credible case halts |
| A wrong charge: charged without a purchase, twice, or another amount than shown | user report, order list in the store panel (founder) | the first credible case halts |
| A child's account opened without the parent's approval | user report; the monthly count of accounts without approval once its schedule is switched on (off today) | the first credible case halts |
| Wrong or unsafe lesson content found | user report | judgement of the founder; fix path: `docs/operations/INCIDENT-RUNBOOK.md` 3.7 |

The first four rows on people (a leak, a mixed-up account, a wrong charge, a child's account) are S1: tell the founder at once. "Halt" means the store steps of section 6. They do not stop the server. If a function caused it, go back by runbook 3.10; if a migration caused it there is no way back: runbook 3.4.

Missing measurements, stated plainly: in-app crash counts, purchase-verification error counts, sign-in error counts and backend uptime. Each is unmeasurable until the matching tool exists (crash sending approved and enabled; a log line in the verify-purchase failure path; an uptime check). This plan does not pretend otherwise.

## 6. How to halt, and what a halt does not do

Read in the stores' own help pages on 2026-12-26. The Google and Apple help pages show no date of their own; Google's API page says "Last updated 2025-12-18".

**A halt never reaches a phone that already has 2.0.** It stops new installations, and only as far as the table says. Neither store's pages name a way to give people 1.0.2 back. For these people only two things help: a repair on the server (runbook 3.10), if the fault is there, and a new build with a higher number. Because everybody is offered 2.0 at once, most phones that update by themselves may have it before the first number can be read.

| | App Store | Google Play, while 2.0 is the only production release | Google Play, once a second production release exists |
|---|---|---|---|
| Before it is public | "Cancel This Release" on the version page after "Release This Version" [A1]. Still waiting for the release: "remove this version from review", then the review starts over [A2] | do not press "Publish changes" [G1] | the same |
| Pause | none: the pause belongs to the phased release [A3] | none: "You cannot halt your first release on a track." [G2] | "Halt rollout", also at 100 %: new users, and everybody who does not have the halted version yet, get the version before, unless that one breaks a policy [G2] |
| Stop | take the app out of the store: Pricing and Availability, at the bottom "Remove App From Sale"; within 24 hours [A4] | unpublish: managed publishing off first, then Advanced settings, App Availability, Unpublish [G3] | the same, if the halt is not enough |
| Who already has the app | keeps it, still gets updates, and may load it again from the purchase history while the contract with Apple is active [A4] | keeps it and still gets updates [G3] | keeps the version they have |
| Cure | a new version. Apple: with a legal or usability issue in the current version "you must submit an app update"; if that is not possible, the app must be removed [A5]. An expedited review can be asked for in a matter of genuine urgency, without a promise [A6] | a new release with a higher version code [G3]; the review can take up to seven days, or longer in exceptional cases [G1] | the same |
| After the cure is public | for a legal or usability fault: take 2.0.0 out of the last-compatible versions [A5] | Play's recovery tool can show everybody on 2.0.0 a full-screen request to update; it can be dismissed and comes back at every cold start. It needs the newer version in every track that holds the old one, Play App Signing and an app bundle [G4] | the same |

Only what these pages say stands in the table. For anything else the store's support is asked; nobody guesses.

**Order on the day**
1. Is it the server? Then runbook 3.10 first: it helps everybody, 2.0 included.
2. Is it the app? Where the table offers no milder way, a halt under section 5 is the line "Stop": the app leaves the store until the repair is out. The founder presses it.
3. Repair build, higher number, both stores; App Store with the request for an expedited review.
4. Follow `docs/operations/INCIDENT-RUNBOOK.md` 3.3 and 3.1 as the symptom requires.

**Sources**
- [A1] developer.apple.com/help/app-store-connect/manage-your-apps-availability/select-an-app-store-version-release-option
- [A2] developer.apple.com/help/app-store-connect/manage-submissions-to-app-review/remove-a-submission-from-review
- [A3] developer.apple.com/help/app-store-connect/update-your-app/release-a-version-update-in-phases
- [A4] developer.apple.com/help/app-store-connect/manage-your-apps-availability/manage-availability-for-your-app-on-the-app-store
- [A5] developer.apple.com/help/app-store-connect/manage-your-apps-availability/make-a-version-unavailable-for-download
- [A6] developer.apple.com/help/app-review/after-submitting-for-review/request-expedited-review
- [G1] support.google.com/googleplay/android-developer/answer/9859654
- [G2] support.google.com/googleplay/android-developer/answer/16285429; the same in developers.google.com/android-publisher/tracks
- [G3] support.google.com/googleplay/android-developer/answer/9859350
- [G4] support.google.com/googleplay/android-developer/answer/13812041
- [G5] support.google.com/googleplay/android-developer/answer/9859348

## 7. Who presses what

| Action | Who |
|---|---|
| Choose the release day; change the rule "everybody at once" or a halt condition | founder |
| Submit, release, halt, take out of the store, ask for an expedited review | founder (store panels) |
| Build and upload | central session, only after the founder's build word, from a clean tree with a receipt (`docs/release/YAYIN-DUZENI.md:6-8`) |
| Check CI, version guard, URL check, write the record line | lane AI session, read-only |
| Store readings after the release | founder; a session only under the rule below |
| Deploy functions, apply migrations | the session prepares, starts the tool and reads back; the founder gives the dated word and types `UPDATE` himself (`docs/operations/INCIDENT-RUNBOOK.md` sections 1 and 3.10) |
| Change secrets and settings of the server | founder |
| Write the fix and the pull request | AI session |

The release build and the submission are prepared in the central session (the project's top session on the founder's machine), from a clean tree, with a receipt, and only after the founder's build word; a lane session never builds, writes to a store or submits. Every store panel action and the public release are the founder's.

A session may do a store read after the release only with a read-only tool and only with the founder's OK for that release, because `docs/release/YAYIN-DUZENI.md:7` covers store reads only at release-candidate time. By default the readings are the founder's.

## 8. Open decisions for the founder

Decided on 2026-12-26: everybody at once, and the halt conditions of section 5. Open:
1. The day.
2. Whether to build the missing measurements before the public release: enabling crash sending needs the founder's approval; a log line in verify-purchase is a core change.
