# O2-086-D · The four record fields the merge still needs

2026-12-22 · Design only; nothing here is built. Read at app main `8f3e1b76`. It answers gaps 1 to 4 in the header of `rust/src/sync/merge.rs:22-31`. The rule itself is the roadmap table 5.2.

Short names: **P** `lib/app/practice/loop/practice_progress_store.dart` · **O** `lib/app/practice/loop/practice_outcome.dart` · **T** `lib/app/test_flow/test_flow_store.dart` · **S** `lib/app/test_flow/test_flow_screen.dart` · **X** `lib/app/progress_export.dart` · **M** `rust/src/sync/merge.rs`.

## 1. Best attempt as one unit
**Today.** `withRun` raises accuracy, heard share and tempo separately (P:98-105), also from a stopped or looped run, which only fails the gate (O:285-289). The three can come from three runs. The merge takes all three from the record with the higher tempo (M:84-85).

**Recommendation.** Keep the old three and add the best real attempt beside them. It holds note counts, not percentages, so Dart and Rust compare the same whole numbers without rounding.

`"bests": [{"criteria": 1, "passed": true, "bpm": 90, "correct": 29, "different": 2, "unheard": 1, "at": "<UTC>"}]`

At most one entry per `criteria` (int, from 1); `bpm` in beats per minute; counts in notes. Accuracy = correct / (correct + different), heard = (correct + different) / all (O:217-221). Only a whole run makes an entry: not a stopped, looped or waiting one, and not one without notes. Those still change the counter and the old three, as today.

**Merge.** Per `criteria` the better attempt wins whole. Passed beats not passed. Among passed: higher tempo, accuracy, heard. Among the others: correct / all, heard, tempo. Then more notes, then the earlier time. The old three: the higher value of each field, so none falls through a merge.

**Old combined best.** It stays in `bestAccuracy`, `bestHeard`, `bestBpm`, understood as three separate highs. It never becomes an entry of `bests` and is never compared with one.

**Rejected.** Marking the old three as one "legacy attempt": that is the invented record the roadmap forbids. The present merge of the old three: a shown accuracy can fall (M:24-26).

**Test.** Phone A passed at 120 with 85 %, phone B at 60 with 100 %. The best attempt is 120 with 85 %, never 120 with 100 %. A whole run at 140 with 40 % does not beat it.

## 2. Criteria version
**Today.** There is none. The rules are in several places: accuracy per level and heard share (O:59, O:85-90), rhythm (`practice_rhythm.dart:18-21`), drills (`lib/app/drill/drill_session.dart:8`), tuner (`lib/app/tuner/tuner_guidance.dart:86`), each lesson's tempo and minimum (O:101-104).

**Recommendation.** One constant `practiceCriteriaVersion = 1` beside `PassCriteria`: one ordered number is enough to keep unlike results apart. Whoever changes one of those rules, or how a note is judged, raises it in the same pull request. A test pins the shared rule values with the number and turns red when they change alone. How notes are judged stays a review question.

**Stored.** `criteria` on each `bests` entry, each lesson check and each test part; `passedCriteria` and `completedCriteria` beside the two passes. Int, or null: from before versions (not the same as 1), or a self-report.

**Merge.** Best attempts are chosen only inside one version; every version's entry is kept. A pass, check or part keeps its version and is **never** taken back by a newer one. The present order stays (passes: earliest, then tempo; checks: strength, then earliest; M:77-79, M:104-106); if all that is equal, the higher version is kept and null is lowest.

**Rejected.** A hash of the rules: it has no order, so nobody can say which is newer. Limit: a lesson whose notes change under the same id is still compared with itself.

**Test.** Version 1 has 120 bpm, version 2 has 80 bpm: both entries stay, and the lesson passed under version 1 stays passed and keeps the next one open.

## 3. Run counter per device
**Today.** One number, raised by one per run (P:100); the merge takes the larger (M:95). The app stores no device id. The unused K16 code expected one (`lib/app/sync/lesson_progress_sync.dart:194-196`, removed by O2-091); nothing makes it.

**Recommendation.** In the header of the practice file `"deviceId": "<random UUID v4, lower case>"`; in each record, instead of `runs`, `"runsBase": 4, "runsByDevice": {"<id>": 1}` (whole numbers from 0). Shown runs = base + sum. A run raises only this device's own entry, so runs made apart add up and copies do not.

**Merge.** Base: the larger. Map: the larger per id. A base comes only from an old-format record or from a merge. **A total is never read as a base.**

**The id** comes from `Random.secure()` on the first write of the practice file, or at the latest before the first sending. That file lies in one account's folder or in the guest root (P:303-307, `lib/app/account_data_directory.dart:14-23`), so each has its own id. It is not a hardware or advertising id.

| Case | Result |
|---|---|
| Reinstall, file lost or damaged, guest reset | New id. A count that was sent before comes back with the server record. |
| Backup restored on a second phone (the Android rules do not exclude this file: `backup_rules.xml:12-19`, `data_extraction_rules.xml`, both in `android/app/src/main/res/xml/`; iOS not verified) | Both phones have one id. The larger count wins: a lower limit, never too many. A phone that receives a higher count for its own id than it holds takes a new id for later runs. |
| Account change | The other folder, the other id. Nothing moves. |
| Guest work added to an account | The guest id's entries join the map; adding twice changes nothing. Two bases give the larger. Limit: guest work added to two accounts puts the same guest id in both. |
| Missing or malformed id | New id. Never a reason to set the file aside. |

**Rejected.** Adding the old totals of two phones: copies and separate work cannot be told apart. One id per phone for all accounts: guest and account counts would hide each other.

**Tests.** Base 4 on both phones, one run each: 6, also after three repeats and in any order. Counter-example: an export says `runs: 6` (base 4 + 2); read as base 6 and merged into that account it would give 8. No import exists today.

## 4. Passed sections of a test
**Today.** `v1_test_flow.v1.json` holds index, passed and time per part (T:20-28); a passed part stays passed (T:162-165). The test counts only when the check `test_pass` is written (S:212-217). The merge does not know the parts (M:31).

**Recommendation.** Put the parts into the merged record of the lesson, so that parts passed on two phones add up: `"parts": [{"index": 2, "passed": true, "at": "<UTC>", "criteria": 1}]`. On the phone they stay in their own file.

**Merge.** Per index: passed beats not passed; two passes keep the earlier, two failures the later; then the higher version. An index the app does not know is kept and not counted.

**After every merge** Dart, which knows the required parts, derives `test_pass` when all of them are passed: time = the latest of their pass times, version = the lowest among them (null if one has null). It joins the stored check by the rule in section 2. The test screen uses the same time instead of "now" (S:216), so all phones end with the same check.

**The index is the identity,** because a section has no id (`lib/app/curriculum/v1_lesson.dart:450-475`). The order in the three tests with parts has not changed since `0f283af6`. A test pins index, kind, `required` and task of each part: new parts only at the end, no index used again.

**Rejected.** Sending only `test_pass`: the parts would never add up. Ids in the lesson files: old records hold only indexes, so the order must be pinned anyway.

**Tests.** Phone A passed parts 0 to 3, phone B the other required ones: the test is passed, with the same time on both. A part inserted at index 2 would give the old pass to a task nobody did; the pin test must turn red.

## 5. Format 2, old files, older apps, export
- **Format number.** All three files go to `schemaVersion: 2`, each with its first new write. Reading alone rewrites nothing. Times are compared and sent as whole UTC milliseconds.
- **Deletion generation.** Rows in all three files get `generation` (int). The practice file header holds `"generations": {"<lesson>": {"generation": 2, "deleted": true}}`; rows below that number, or at it when deleted, are not used. New rows take the header's number. The first run, check or part after this phone knows of a deletion takes the number + 1 and clears `deleted`: that is the restart. Limit: if two phones delete and restart without seeing each other, the higher number wins whole (M:36-38).
- **Missing generation = not known yet,** as in every file that has never synced. The first sync writes 0 when the server has no deletion for the lesson; after it, new lessons start at 0. Otherwise the phone neither drops nor sends the rows by itself: it offers them like guest work. A reset in a file that has never synced clears the rows and stores only "reset pending"; the first sync makes that the server's number + 1, and later rows follow it.
- **Guest work** joins an account only by the learner's choice. It gets the number that is current at that moment (+ 1 on a deleted lesson); a repeated sending keeps it. A guest reset goes on deleting the files, the id included.
- **O2-085-T1** writes no generation and only keeps one it finds; O2-088 fills it.
- **Old file (1).** `runs` becomes `runsBase`; versions are null; `bests` is empty; the rest is taken as it is. The rule "no `completedAt` key means the pass was a completion" (P:69-85) is for format 1 **only**. In format 2, on the server and at the bridge a missing key means "not completed"; otherwise dropped empty keys invent a completed lesson (own test).
- **Older app, newer file.** 1.0.2 and 1.0.3 refuse any other number before they write (`practice_progress_store.dart:151` and `:299`, `test_flow_store.dart:77` on both release branches): the file stays whole. Main since O2-087 shows its "newer version" state and does not write (P:200-202, P:376-377, T:91).
- **Why not stay at 1 with extra keys.** An older app drops them on its next write. Base 4 + 3 runs becomes a plain 8 after one more run, is read later as base 8, and merges with the server's 3 to 11 instead of 8.
- **Trap.** `isNewerSchema` means "above 1" for everyone (P:164-165), also for the export (X:117), `lib/app/course/ear_weak_points_store.dart:78` and `lib/app/retention/weekly_goal_store.dart:142`. Give it the highest number each file knows.
- **Export.** Number 1 and the field list stay; no device id (X:11-13). It reads `toJson()` (X:89), so the total must be put in as `runs` and unused rows left out; its rows are read by the format 1 rules. `bests` came with the display change (O2-085-T2); the versions of a pass, check or part are still left out.

## 6. What the learner sees
- **The format step changes no shown number.** Until O2-085-T2 the screens read the old three.
- **After syncing,** runs and highs can only rise, except after a deletion; parts from two phones can complete a test and open the next level (`v1_course_catalog.dart:455-458`).
- **Before sync is switched on** the progress page must change, or its row mixes two phones: 120 bpm from one, 100 % from the other. **Founder question 1,** because a shown accuracy can fall. Recommendation: show the best attempt of the newest version once it is passed and at least as fast as the old best tempo (any whole run if there is no old tempo). Until then show the old three as separate highs, each with its own label, never as one result. **Answered yes on 2026-12-22 and built in O2-085-T2:** `lib/app/practice/loop/shown_best.dart` decides it for every reader. "Newest version" is the newest one in the record; an older one never steps in. The progress copy chooses nothing: it holds the three highs and `bests` as stored. **O2-070:** a run under the heard bar (80 %) no longer raises `bestAccuracy` and does not enter `bests` (it could outrank a measured run by its count of correct notes); an attempt or a high stored under the bar earlier is shown without an accuracy. The merge and its order stay as they are.
- **Stored data on phones** changes without loss, but one-way: **founder question 2.** Recommendation: yes. No progress is on the server yet.

## 7. What the server record needs (O2-082, O2-083)
1. Key: owner (from the verified session, never from the request), app, course, lesson. Beside it `generation`, `deleted`, a version number for conflict answers, an order number for "last opened lesson", an operation id: all as in roadmap 5.2.
2. The payload with its own `format` number: base, map per device id, old highs, `bests`, both passes and the check with version, `parts`, `lastRunAt`; the writing device id and time. The server does not merge.
3. Limits on size and values. A phone adds no new id to a record that already has 64 (its later runs are not counted). Two phones can pass 64 together, so the server refuses only far above it (256). No id is dropped in the merge or folded into the base.

## 8. Order
1. **O2-085-T1, format:** sections 1 to 5 in Dart and Rust, no screen. In Rust the old highs need millionths (rounded) instead of thousandths: 84.49 % would turn into 84.5 %, shown as 85 % (`lib/app/stage/path_layer.dart:420`).
2. **O2-086, bridge:** exactly this record; an unknown evidence name, an attempt without notes or a higher `format` is an error before the merge.
3. **O2-088, queue,** after O2-083: sending; merging into the current file under the store's write lock, so a run made meanwhile stays; a new id after a restore; `test_pass` after a merge; a reset that raises the generation (today it deletes the files, `lib/app/screens/settings_screen.dart:548-570`). The display change comes before the switch is turned on.

A field added after format 2 has been in a store release needs format 3.

**Not verified:** iOS backup behaviour, the screens of 1.0.2 and 1.0.3 with a newer file, anything on two real phones (O2-109).
