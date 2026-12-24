# O2-088 and O2-089 · How the phone syncs lesson progress

2026-12-22 · Built, switched off (`ostinatoProgressSyncAvailable = false`). Record fields: `O2-086-D-record-fields.md`. Service: core `docs/sync/O2-082-D-progress-table-and-service.md`.

## The three rules everything follows
1. **There is no second copy of progress.** The three files of the account are the only truth. What still has to be sent is worked out by comparing them with what the server last said, never kept as a list of old requests. A crash, a cut connection or a killed app therefore cannot lose or repeat anything, and there is no stored request that could go out under another account.
2. **A pass always reads before it writes.** The server replaces a record, it does not merge. So every pass pulls all records, merges them into the files, and only then sends what differs, on the version tag it has just read. If another phone writes in between, the server answers `conflict` with its record; that is merged and sent once more.
3. **Doubt is asked, not decided.** Where the merge would drop work that never reached the account, both sides stay and the settings card asks.

## Writing
Every change of the three files goes through the write queue of the account's folder (`AccountDataOperations`). `V1PracticeProgressStore`, `V1LessonCheckStore` and `TestFlowStore` write one result; `AccountProgress` (`lib/app/sync/account_progress.dart`) writes everything else: merges, resets, guest work. All of them take a row's deletion number from the header of the practice file. Order of a change over several files: practice file (header) first, so a row that a crash leaves behind is below the header's number and is not used. A reset with syncing on is the other way round: checks and test parts go first, because rows that have no number yet would count again under the marks; a crash in between leaves the practice results whole.

`v1_progress_sync.v1.json` beside them holds only what syncing needs: on or off, the last success, a short print of each record the server last confirmed, lessons that wait for an answer, records the server refused. Losing it costs no progress; syncing is then off.

## Deletion number
| Situation | What happens |
|---|---|
| Row without a number, server has no record or number 0 | Becomes 0, but only when the server has confirmed it. |
| Row without a number, server is above 0 | Not sent, not dropped. The card asks: add to the account, or use the account's version. |
| Reset while syncing is on | Every lesson the phone or the server has: number + 1, deleted. Already deleted: nothing is written. The mark is also sent for a lesson the server has nothing of; kept back, it would later delete what another phone sends. |
| Restart that a crash left without its result | The deletion before it is sent, so the account does not keep what was deleted. |
| The same, for lessons only the account has (made on another phone since the last pull) | The next full pull turns them into number + 1, deleted. A pass that is running sees that there was a reset (`resets` in the sync file) and starts again; nothing it read before counts. |
| Reset while syncing is off | Only this phone, as the text says. If the account has synced on this phone before, "reset pending" is kept. If the account then holds progress when syncing is turned on, the card asks: delete it there too, or keep it. |
| First run, check or part after a deletion | Number + 1, not deleted. |
| Another phone deleted, and this phone has work that never reached the account | Work stays and the card asks, as in row 2. Without such work the deletion applies, and the card says for how many lessons, also when the other phone has practised them again. |

Known limit: work of another phone that reached the account after a reset, but before that reset did, is deleted with it. The reset says "on all your phones".

An answer is only for the lessons that the card showed when it asked; what a pass found since then is asked again. What the reset dialog named (only this phone, or everywhere) is what is done, also when the sign-in or the switch changes meanwhile.

**A phone set up from a backup** has the same counter name as the old one. When the account has more runs under that name, or as many that are not this phone's, the phone takes a new name. Runs made on both before that are told apart only by their number: at most the smaller of the two counts is missing from the total. Bests and passes are not affected.

## When a pass runs
At sign-in, when the app comes to the front, when the settings open, 30 seconds after a saved result (several runs of one lesson go together; the service allows 60 requests in 10 minutes) or at once when the app goes to the background, and by "Sync now". A change of the sign-in, an answer or a reset ends a running pass and starts a new one.

The merge is a blocking call: records go through it 50 at a time, and frames get their turn in between. Open lists read their files again after a merge.

## Guest work
It joins an account only after a button and a confirmation, with the number that is current then. The guest files stay. The card offers it again only when they have changed, also after "Leave it out". A yes counts for the account that was signed in when it was given.

## Answers of the service
| Answer | The phone |
|---|---|
| no answer, 429, 503 | keeps everything, tries again after 30 s, 1, 2, 4 ... 60 minutes, and when the app comes to the front |
| 400 | sends the operations one by one; the refused one is set aside |
| 401 | waits for a new sign-in |
| 403 `age_required` | says that the age is missing; asks again when the app comes to the front |
| 403 `sync_closed` | says that syncing is not open for this account; asks again after a day, or by "Sync now"; a date further away than a day comes from a wrong clock and is not used |
| 409 | stops; the account has changed |
| 413 | halves the request; a single operation is set aside |
| `refused` | set aside until the record changes or the app knows a newer format |

A record in a format this app does not know is left alone: nothing of that lesson is merged or sent, except a deletion.

### Repeats without a limit
**Decision, 2026-12-23 (O2-105).** The general rule for 2.0 is at most one automatic repeat of a request. Four things are tried again without a number limit, because the learner must not have to do anything for them: progress, the proof of a payment that was already made, the question whether an account on this phone was deleted elsewhere, and the membership question while its answer is not known. A payment itself is never tried again.
- **Progress.** The timer waits longer each time, at the end one hour; coming back to the app also starts a pass. Nothing counts twice: every pass reads the account first and sends only what is missing there. Every write has its own operation id and names the state it was built on (`baseTag`). The service knows a request that arrives a second time by its id and answers "applied" without writing; a write built on an older state is a conflict and changes nothing.
- **Proof of a payment.** It is sent again at launch, after a sign-in, on return to the app, when the age was stated, when the membership page loads and before another purchase; always with the same transaction.
- **Deleted account.** While the app is open and the answer has not come, it is asked again every two minutes (core, `motion_account_runtime.dart`, `_receiptRetry`). It only reads; it is how the phone learns that local files of a deleted account have to go. Added to the decision on 2026-12-24 (O2-116).
- **Membership.** While the answer is not known and the app is in front, it is asked again after 5, 15, 30 and then every 60 seconds, and on return to the app (`lib/app/membership_recheck.dart`). It starts no payment.
- **Payment.** A payment starts only from a plan that the person chose. If a sign-in or the age has to come first, that one choice goes on afterwards, once. A payment that failed to start is not started again.

Tests: `test/o2_105_automatic_repeats_test.dart`; `test/o2_059_membership_panel_test.dart`, "the store fails"; every place where a connection can break: `test/o2_088_progress_sync_test.dart`, "a cut at any request gives the same result"; the service: core `ostinato_progress_test.ts`.

## Account change
Before every request and after every answer the phone checks that the same verified sign-in is still there. If not, the pass ends; its answer is not used. `expectedUserId` is the second lock, on the server.
