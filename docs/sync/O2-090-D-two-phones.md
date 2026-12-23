# O2-090 · Two accounts and two phones against a real server

Test: `tools/two_phones/two_phones_test.dart`, started by `tools/two_phones/run.py`. How syncing works: `O2-088-D-phone-sync.md`. The switch `ostinatoProgressSyncAvailable` stays off in the app; the test turns syncing on for itself.

## What is real
- Server: the migrations and functions of motion-core at a named commit, with Auth, gateway and database.
- Phone: the app's own account start (`initializeMotionAccount`), stores, merge library, syncing, reset, account deletion and copy of the data. Each phone has its own folder and its own sign-in.
- Not real: the network line, which the test can cut, and what needs a device: the process-wide Supabase instance, the keychain and the screens. Sign-in is by password only. A restart opens the app again in the same process.

## What it shows
| Test | Expected |
|---|---|
| Copy | Runs, a self-check and test parts of both phones, some made offline: the copy is equal on both phones and on a third, new one, and is exactly what the account holds. A field of the server that the test does not know makes it red. |
| Reset | Phone B is offline and has unsent work. After the reset nothing comes back on A, B or a new phone, also after restarts. The unsent work is asked about, never sent by itself. |
| Late push | A push that phone B wrote before the reset and that arrives after it does not undo the reset. |
| Account deletion | Without a line it fails and nothing is lost. Then it overtakes a push of phone B, and its answer is lost. Both phones hold nothing of the account after their next start, signing in is refused, the other account on phone B is untouched. |
| Two accounts | Each reads only its own records: through the service, past it by a direct table read, and on one phone after a change of the account. A reset of one leaves the other whole. |
| Cut | One story of runs, a reset and a new run. Each of the 8 requests of phone A and the first 4 of phone B is lost, once before it arrives and once after the server has done it. The end is always the same. |

Afterwards the runner searches every table of the schemas `public` and `auth` for the id of the deleted account. The provider's own sign-in log is not counted. What stays is the receipt of the deletion: a digest of the id and its time.

First the runner shows that the test can fail: with a reset that is not sent, and with an account deletion that is not sent, the matching test must be red for that reason. A deletion that arrives while the server is working on a push is covered by core's own test of the service.

The copy covers lesson progress. Not in it, because they are no result of the person: the time of the record's last change, the split of the run count by phone, and the marks that syncing uses (`generation`, `versionTag`, `seq`, `deviceId`, `format`).

## Run it
Local, no cost (needs Colima, the Supabase CLI and `psql`, core `docs/80`):

    python3 tools/two_phones/run.py local --core <motion-core checkout> --core-ref origin/main

In the trial project (core `docs/93`; the same variables as there, and `MOTION_TRIAL_PUBLISHABLE_KEY`):

    python3 tools/two_phones/run.py trial --core <motion-core checkout> --core-ref <installed commit>

It switches the progress service of that project on and at the end off, and makes the two accounts of O2-090 new before each test. For that it removes all made-up accounts of the kit, so not while another row works with them. The cut stories run on the local stack only.
