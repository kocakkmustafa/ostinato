# Maintenance record, 2026-11-26 to 2026-12-23

O2-116, condition K11 of the 2.0 final check. Read from the git history of both public repositories on 2026-12-24: app `main` at `16fee464`, shared core `main` at `f26c2397` (the newest one on this computer; later merges are not counted). It covers source code only. Nothing here says that a change has reached the version on sale or the live server.

## Work per week
Days in UTC+3. "Commits" are without merges; "repairs" are commits whose title starts with `fix`, `düzelt` or `onar`, so a repair with another title is not counted.

| Week | App: commits / merged pull requests / repairs | Core: commits / merged pull requests / repairs |
|---|---|---|
| 2026-11-26 to 12-02 | 199 / 34 / 23 | 40 / 6 / 11 |
| 2026-12-03 to 12-09 | 502 / 133 / 78 | 93 / 23 / 16 |
| 2026-12-10 to 12-16 | 344 / 102 / 66 | 47 / 19 / 9 |
| 2026-12-17 to 12-23 | 431 / 104 / 67 | 137 / 44 / 32 |

## Dependency updates
| Date | What | Commit |
|---|---|---|
| 12-02 | app: `cryptography` and `flutter_secure_storage` removed as unused (the second came back on 12-03 for the session store) | `2518c966` |
| 12-02 | app: `pin-project-lite` 0.2.18, a withdrawn version, to 0.2.19 | `c29d98a1` |
| 12-03 | app: `permission_handler` 13.0.2, `lints` 6.1.0, `test` 1.33.0, `sha2` 0.11.1; `cupertino_icons` removed; `actions/checkout` 7.0.1, `actions/cache` 6.1.0 | `f43d16c5`, `2a51b9c8`, `b0a94e95`, `de3c6781`, `f3eecb49`, `295dea3c`, `424f60f7` |
| 12-04 | app: `sha2` 0.11.3, `camera_platform_interface` 2.15.1 | `3e0eefe0`, `6764e344` |
| 12-10 | app: `serde_json` 1.0.157; core: `fast-uri` 3.1.9 (both security, below) | `b3cd5ece`, core `35919cf` |
| 12-11 | Flutter fixed at 3.47.9 in both repositories; core: `lints` 6.1.0 in three packages, `url_launcher`, `supabase_flutter` | `e710c922`, core `1056ae9`, `c45d65c`, `24b46d4`, `1fa89f6`, `5bb7120`, `079e47b` |
| 12-13 | app: `native_toolchain_rust` 1.1.2; core: `supabase_flutter` 2.18.4 in `motion_account` | `4dc3e3a9`, core `ac3ddf0` |
| 12-17 | app: `http` 1.7.0, `test` 1.34.0, `serde` 1.0.230 | `860059cb`, `a3af5c0d` |
| 12-18 | `subosito/flutter-action` 2.24.0 in both; core: `http` 1.7.0, `test` 1.34.0 | `224d7faf`, core `523f3d1`, `8237df8`, `318c891`, `7d8c3bd` |
| 12-22 | `supabase_flutter` 2.18.5 in both | `6a82f0ab`, core `0cca4d6` |

The app was moved to 16 newer core versions in these weeks (`ref` in `pubspec.yaml`); the parts list is `sbom/ostinato.cdx.json`. Dependabot asks weekly in both repositories. Which of its requests are open today was not read.

**Raised 2026-12-31:** `MediaPipeTasksVision` on iOS from 0.10.21 to 0.10.33, `tasks-vision` on Android from 0.10.29 to 0.10.35. Measured on one test picture in six variants with the Python packages of the same versions and the app's own model: the points move by at most 0.0014 of the picture, the lean angle by at most 0.02 degrees. Not measured on a phone. iOS does not take 0.10.35: its files bring a client that sends use statistics. The camera is closed in this release.

## Security findings in dependencies
| Date | Finding | What was done |
|---|---|---|
| 12-02 | a withdrawn Rust crate (`cargo deny`) | updated, `c29d98a1` |
| 12-03 | `GHSA-xxph-c9ww-hj94` (guava) and `GHSA-735f-pc8j-v9w8` (protobuf-javalite), both brought in by other Android packages | exempted for a limited time, then safe versions forced (`1d95fe21`) and the exemption removed; none is left in `osv-scanner.toml` |
| 12-10 | `RUSTSEC-2026-0649`, `RUSTSEC-2026-0650` (`serde_json`) | updated, `b3cd5ece` |
| 12-10 | an advisory for `fast-uri` in a test tool of the core | updated, core `35919cf` |

The scan for known holes and the scan for secrets run on every pull request, on `main` and weekly, in the app since 12-03 (`ac1ac778`) and in the core since 12-10 (core `e5cd396`). iOS pods are not covered by the scan; they were read by hand on 2026-12-24 (`docs/security/OST-045-masvs-ve-bagimlilik-2026-12.md`).

## Repaired faults, by area
A choice, not the whole list; the history has all of them.

| Area | Repairs |
|---|---|
| Sign-in and account | the choice of the session store in doubtful cases (`e95756b0`); the old session moves on the first launch and a sign-out stays signed out (`4be16583`); account deletion works after the session is put in place again (`38bc2651`); a waiting deletion is named (`e055e463`) |
| Membership (core) | request limit per user (`0765e3c`); a test purchase never replaces a real one (`09bb9b4`); an incomplete check stays marked until it is complete (`4b617aa`) |
| Progress | empty, damaged and newer files are told apart (`98a26058`); two records of one lesson are joined field by field (`7e50e6f1`); a deleted record does not come back by itself (`89185e27`) |
| Microphone and sound | one start at a time (`77335f1f`), a time limit on the status question (`d9a8dad0`); no verdict when the first part of the sound is missing (`d8e95eb0`) |
| Camera (closed) | the mirror's opening window (`c5017309`); a stopped start does not fail the next one (`dbe9e48d`) |
| Lessons and texts | the first lesson is no longer the closed camera lesson (`af4729ba`); a failed course read is tried again (`59017f11`); German note names agree (`b50b0277`); guitar lessons follow their printed source (`efdf8942`) |
| Access | right-to-left layout by logical direction (`7cfb9432`); names for sliders and layers (`5e31d5fe`, `e51c4c37`); large text in the test flow (`22b141b0`) |
| Privacy | two system readings used inside shipped libraries are declared (`fd2c8386`) |

## What this record does not show
- How long a finding stayed open: the history has the date of the repair, not of the discovery.
- Faults that are open today: they are kept outside this public repository until they are repaired (`SECURITY.md`).
- Upkeep of the live server, the stores and the site.
