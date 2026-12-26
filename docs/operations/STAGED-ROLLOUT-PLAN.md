# Staged rollout plan (Ostinato 2.0)

PROPOSED. The founder decides the percentages, the hold times and the dates. Nothing here is agreed, scheduled or promised. The public store release of 2.0 is the founder's own decision (internal record); this plan is only the shape to use once he decides.

Written 2026-12-16 by one AI session from files at app `main` `aec50ee2`; sections 1, 2, 4, 5 and 7 read again 2026-12-26 at `253f0531`. No store panel and no live system was read. Store behaviour described below (phased release, staged rollout, halting) is general store behaviour and is marked "confirm in the panel": it was not checked against the current panels.

## 1. Starting point

- `main` is `2.0.0+13` (`pubspec.yaml:19`); the stores hold `1.0.2+11` per the internal record. The build numbers of both stores stand in one place, `docs/release/store-builds.v1.json`, with the day of the reading; it is renewed for the candidate (at most 7 days old) and not repeated here. So 2.0 reaches users as an update to an existing app, not a first install.
- `release/1.0.3` (`1.0.3+12`) is a separate line. This plan is written for 2.0 and may be reused for 1.0.3.
- Play: per the internal record the 14-day closed-test counter had not started, so no production date can be named. Not verified today.
- Eleven switches in `lib/app/ostinato_release_policy.dart` are closed (every `const bool ... = false`); each is decided before the candidate, not during rollout.

## 2. Before any stage starts (all must be true)

| Check | How | Who |
|---|---|---|
| CI green on the exact candidate commit | `gh run list -R kocakkmustafa/ostinato --branch <branch>` | session |
| Version guard passes with a fresh store read-back (at most 7 days) | `python3 tools/check_release_version.py --release-candidate` (`docs/release/YAYIN-DUZENI.md:32`) | session |
| Clean-tree build with receipt, device-day defines off | the receipt is written at the build; the check that the binary has them off does not exist yet (`docs/operations/OPERATIONS-HANDBOOK.md` section 3) | central session after the founder's build word (build); lane session (receipt check) |
| Store URL check done the same day | `docs/operations/OPERATIONS-HANDBOOK.md` section 6 | session |
| Baseline numbers written down | crash numbers of the current store version, read from the panels (section 4) | founder (a session only under the rule in section 7) |
| Server side matches the build | migrations applied, functions deployed, secrets set (`docs/operations/PROD-CONFIG-INVENTORY.md` section 2; production state: not verified) | the session reads and shows, the founder gives the word and types `UPDATE` (runbook 3.10) |
| Incident runbook read once | `docs/operations/INCIDENT-RUNBOOK.md` | founder |

## 3. Stages

Each store has its own stages; the two do not have to move together.

### iOS (App Store)
| Stage | What the founder does | Hold | Read before widening | Widen when |
|---|---|---|---|---|
| A. Approved, not released | Chooses "release manually" when submitting (setting in App Store Connect; confirm in the panel) | until the checks in section 2 are done; founder sets the date | section 2 list | all true |
| B. Phased release | Presses release with the phased option on | Apple's phased release is a fixed daily schedule over days; the schedule and its length are Apple's (confirm in the panel); the founder may pause it | section 4 readings, once a day while it runs | automatic by Apple unless paused |
| C. Everyone | Phased release ends, or the founder chooses "release to all" | none | the same readings for one more day | the founder decides |

### Android (Google Play)
| Stage | What the founder does | Hold | Read before widening | Widen when |
|---|---|---|---|---|
| A. Production release created at a small share | Creates the release with a staged percentage chosen by the founder: `<founder: first %>` | `<founder: days>`; Play vitals need production traffic to show anything, so a hold that is too short shows no data | section 4 readings | the readings show no halt condition |
| B. Wider share | Raises the percentage to `<founder: second %>` | `<founder: days>` | same | same |
| C. Full | Raises to 100 % | none | same, one more day | the founder decides |

How many steps and which percentages: the founder's choice. Two steps before full are the smallest useful shape (a first look, then a wider one); this is a suggestion, not a rule.

## 4. What is read before widening, and where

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

Measurable only where a source exists. Thresholds are the founder's: he writes the numbers into the table before stage A starts, so no threshold is chosen while looking at the data.

| Condition | Measurement | Threshold |
|---|---|---|
| Crash rate of the new version is worse than the baseline | store panels (section 4) | `<founder: how much worse, per store>` |
| ANR rate (Android) worse than the baseline | Play vitals | `<founder: how much worse>` |
| Rating or review pattern shows a new defect | store reviews | judgement of the founder; no number is measurable |
| Purchase or sign-in broken | no measurement exists (section 4); only user reports and manual dashboard counts | any credible report of "paid, no access" or "cannot sign in" on the new build halts; this rule needs no measurement |
| Personal data of a user seen by somebody else (a leak) | user or provider report, a log or a record we read | the first credible case halts; the founder confirms this rule before stage A |
| A person sees another person's account, membership or practice | user report | the first credible case halts; as above |
| A wrong charge: charged without a purchase, twice, or another amount than shown | user report, order list in the store panel (founder) | the first credible case halts; as above |
| A child's account opened without the parent's approval | user report; the monthly count of accounts without approval once its schedule is switched on (off today) | the first credible case halts; as above |
| Wrong or unsafe lesson content found | user report | halts widening until the fix path in `docs/operations/INCIDENT-RUNBOOK.md` 3.7 is decided |

The first four rows on people (a leak, a mixed-up account, a wrong charge, a child's account) are S1: tell the founder at once. Halting the store does not stop the server. If a function caused it, go back by runbook 3.10; if a migration caused it there is no way back: runbook 3.4.

Missing measurements, stated plainly: in-app crash counts, purchase-verification error counts, sign-in error counts and backend uptime. Each is unmeasurable until the matching tool exists (crash sending approved and enabled; a log line in the verify-purchase failure path; an uptime check). This plan does not pretend otherwise.

## 6. How to halt

Neither store lets a published binary be rolled back (runbook 3.3). Halting stops spreading; the cure is a newer build.
- iOS: the founder pauses the phased release in App Store Connect (confirm in the panel). Users who already have 2.0 keep it.
- Android: the founder halts the staged rollout in Play Console (confirm in the panel). Users who already have 2.0 keep it.
- Then follow `docs/operations/INCIDENT-RUNBOOK.md` section 3.3 and 3.1 as the symptom requires. A new build needs a higher build number (`docs/release/YAYIN-DUZENI.md:19`).

## 7. Who presses what

| Action | Who |
|---|---|
| Choose manual release, phased release, staged percentages, hold times, halt thresholds | founder |
| Submit, release, pause, halt, widen, expedite | founder (store panels) |
| Build and upload | central session, only after the founder's build word, from a clean tree with a receipt (`docs/release/YAYIN-DUZENI.md:6-8`) |
| Check CI, version guard, URL check, write the record line | lane AI session, read-only |
| Daily store readings during rollout | founder; a session only under the rule below |
| Deploy functions, apply migrations | the session prepares, starts the tool and reads back; the founder gives the dated word and types `UPDATE` himself (`docs/operations/INCIDENT-RUNBOOK.md` sections 1 and 3.10) |
| Change secrets and settings of the server | founder |
| Write the fix and the pull request | AI session |

The release build and the submission are prepared in the central session (the project's top session on the founder's machine), from a clean tree, with a receipt, and only after the founder's build word; a lane session never builds, writes to a store or submits. Every store panel action, the phased-release controls and the public release are the founder's.

A session may do a store read during a rollout only with a read-only tool and only with the founder's OK for that rollout, because `docs/release/YAYIN-DUZENI.md:7` covers store reads only at release-candidate time. By default the readings are the founder's.

## 8. Open decisions for the founder

1. Percentages and hold times for Play; whether to use phased release on iOS at all.
2. The halt thresholds in section 5.
3. Whether to build the missing measurements before the public release: enabling crash sending needs his approval; a log line in verify-purchase is a core change.
4. Dates: none are set here.
