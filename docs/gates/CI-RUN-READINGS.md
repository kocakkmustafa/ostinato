# CI runs: what was run twice, and how long the jobs take (O2-116 · K2, K10)

Read 2026-12-25 about 07:00 (+03) from the public GitHub pages of both repositories, without signing in. A run is found at
`https://github.com/kocakkmustafa/ostinato/actions/runs/<number>` (core: `motion-core`). This page changes no gate, no time limit and no job.

## K2 · Is main green without running anything a second time?

**Not met, read 2026-12-26 about 03:40.** Core: yes, five of five. App: four of the last five mains are green in every workflow, all at the first attempt; in the fifth, `ios-runner-tests` ran into its time limit.

| App main | `checks` run | `ios-runner-tests` run | Result |
|---|---|---|---|
| `253f0531` | 51804121261 | 51804121322 | green, first attempt |
| `80f8f813` | 51769571792 | 51769571856 | green, first attempt |
| `2dfb6990` | 51753835183, green | 51753835154, **cancelled** after 45 minutes (limit 40), not run again | **not complete**: the iPhone tests gave no result (job 159992693342). The cause is not known: the page keeps no steps, the log needs a sign-in |
| `a5e47ad8` | 51738475054 | 51738474945 | green, first attempt |
| `a425753d` | 51730911264 | 51730911205 | green, first attempt |

- The five other workflows (`gates-heavy`, `player-packages`, `licenses`, `security`, `dead-code`) were green on all five, first attempt.
- `ios-runner-tests` is not a required check, and it was green on the two mains after that one. It is still a run without a result.
- `9c02d79e`, `933beeb9` and `beda8739` before them were green in all seven workflows. **Counted from today, three more green app mains in a row close K2.**
- Core, the last five: `a4b36c56` (`ci` 51812244847), `6e31d3d7` (51730921573), `ba069824` (51712694838), `9105c2d8` (51529004272), `7a9ff8bf` (51521701396), each with `rls` and `security`: green, first attempt.
- App pull requests since 2026-12-25 00:30 UTC: one second attempt (run 51709798222, in the table below).

### The reading of 2026-12-25

One of the last five app mains was red, and one test on a pull request (#591) needed a second run.

App, the last five mains at that hour with all workflows (`checks.yml` named here):

| Main | `checks` run | Result |
|---|---|---|
| `933beeb9` | 51709718334 | green, first attempt |
| `beda8739` | 51707379178 | green, first attempt |
| `07262f5f` | 51700461981 | **red**, first attempt, not run again: `gates-app (2)` (job 159820354396), so `gates` (job 159823435259); `gates-coverage` skipped. The cause was not read: the log needs a sign-in |
| `51866c83` | 51689598024 | green, first attempt |
| `f42d1dae` | 51682929544 | green, first attempt |

Core, the last five mains at that hour (`ci.yml` named here; `rls` and `security` were green too):

| Main | `ci` run | Result |
|---|---|---|
| `ba069824` | 51712694838 | green, first attempt |
| `9105c2d8` | 51529004272 | green, first attempt |
| `7a9ff8bf` | 51521701396 | green, first attempt |
| `d4e9ef14` | 51490850730 | green, first attempt |
| `8a4fcc8e` | 51490805447 | green, first attempt |

Every run with a second attempt among the last 200 pull request runs of each repository, and the older reruns of failed tests and downloads the Git manager wrote down (those without a run number):

| Repository | Run | Branch, head | What happened |
|---|---|---|---|
| app (runs since 2026-12-24 07:54 UTC) | 51709798222, `checks` | `claude/night-seen`, `990312ef` | first attempt red in `test/o2_091_temporary_switches_test.dart` (real purchase plugin channel); attempt 2 green (Git manager's note, 2026-12-25 07:19) |
| core (runs since 2026-12-22 03:03 UTC) | 51263244498, `rls` | `claude/o2-060`, `e0fa6879` | attempt 2 green; the first attempt: the npm registry answered 502 (Git manager's note on #126) |
| app, 2026-12-23 | pull request #548 | - | a time limit in `account_resource_drain_registry_test`; run again |
| app, 2026-12-24 | main `16fee464`, `ios-runner-tests` | - | the download of Flutter was cut; run again |
| app, 2026-12-23 | main `2bb2b176`, `player-android` | - | Maven Central answered 429 for a test file; run again |
| app, 2026-12-23 | main `bfa1b36c`, `player-android` | - | the same kind of download failure; run again |
| app, 2026-12-23 | pull request #530 (into `release/1.0.3`) | - | a timing failure in `own_recording_test`, seen before on #507; run again |
| app, 2026-12-22 | main `2189f55e` | - | one failed part run again; the cause was not written down |

Three kinds are known: a test that watches the clock, a test that reaches a real plugin, and a download that fails.
Runs older than these windows were not read one by one, so there may be more.

## K10 · Does every job end within its goal?

**The goal (accepted 2026-12-26): 10 minutes for every automatic job, 20 minutes for `ios-runner-tests` and `android-release-build`.**
It is a goal for reading this page. No time limit in a workflow was changed, and no job was split.

Why these two get 20 minutes:
- `ios-runner-tests` builds the whole iPhone app, starts a simulator and runs every XCTest. The build and the simulator take most of the time, and splitting the tests would repeat both on a second Mac.
- `android-release-build` builds the real release package (Dart, Kotlin, Rust and the player), then reads it (16 KB pages, sizes, manifest) and runs the Kotlin tests on it. A split would build the same package twice.
- Both run next to the other jobs, so nobody waits for the sum. A job of these two over 20 minutes, or any other over 10, is a finding again.

**Not met, read 2026-12-26, because of one run.** On the six app mains `9c02d79e` to `253f0531`:

| App job | Six runs | |
|---|---|---|
| `ios-runner-tests` | five times 15.2 to 19.1 min, once **45.0** | run 51753835154 on `2dfb6990`, stopped by the time limit; the same run keeps K2 open |
| `android-release-build` | 8.3 to 11.9 min | inside its goal |
| `gates-app`, slowest of the six parts | 8.4 min | every other job is shorter |

In a normal `ios-runner-tests` run, starting the simulator takes 3 to 5 minutes, and building and testing 8 to 11. In core the longest job of the newest two mains took 5.4 minutes (offline tool tests).
K10 closes together with K2: three more mains without such a run.

The reading of 2026-12-25 was inside the goal: the longest runs were 19.1 and 11.7 minutes, and every other job was under 8. The table shows the job times on the five app mains read that day.

| App job | Longest | Where |
|---|---|---|
| `ios-runner-tests` | **19.1 min** (10.8 to 19.1) | run 51700462052 |
| `android-release-build` | **11.7 min** (10.2 to 11.7) | run 51707379178 |
| `gates-app`, slowest of the six parts | 7.9 min | |
| `ios-release-build` | 7.4 min | |
| `rust-r0-check` | 7.3 min | |
| `rust-r0-cov` | 6.4 min | |
| `mut-a` (after the merge) | 6.3 min | |
| `gates-surface` | 6.1 min | |
| `player-android` | 4.2 min | |

Every other app job is shorter. In core the longest are `Line coverage of all packages` (5.1 min), the offline tool tests (4.7 min; the two suites added by O2-116 bring about one minute more) and `motion_account` (3.2 min).

## To read it again

`https://api.github.com/repos/kocakkmustafa/<repository>/actions/runs?branch=main&event=push` lists the runs with `run_attempt`;
`.../actions/runs/<number>/jobs?filter=all` gives the start and the end of every job, of every attempt.
