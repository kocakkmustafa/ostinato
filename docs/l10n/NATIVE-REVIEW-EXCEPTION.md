# Native review exception

Recorded 2026-12-17 (YENI-27).

## Rule

Ostinato ships in 14 languages. English and Turkish are the two source
languages. The other 12 were translated in-house.

A language with no recorded native reader stays in the app and:

1. shows a note in Settings, directly under the language selector, while that
   language is on screen (EN: "This translation has not been reviewed by a
   native speaker yet. If a sentence is unclear, the English text is the
   reference."; written in each language, key `translation-review-note`);
2. has store text that claims no native quality (the `$doc` line of each
   `docs/store/listing.<tag>.json` says native-speaker review remains UNRUN);
3. waits for a paid review only if the founder decides it. Paid review is the
   founder's step; no money is spent now.

## State per language

The code record is `lib/app/translation_review.dart`.

| Tag | State | Native reader | Date |
| --- | --- | --- | --- |
| en | source | n/a | n/a |
| tr | source | n/a | n/a |
| ar | review pending, no reader recorded | none | 2026-12-17 |
| de | review pending, no reader recorded | none | 2026-12-17 |
| es-419 | review pending, no reader recorded | none | 2026-12-17 |
| fr | review pending, no reader recorded | none | 2026-12-17 |
| hi | review pending, no reader recorded | none | 2026-12-17 |
| id | review pending, no reader recorded | none | 2026-12-17 |
| it | review pending, no reader recorded | none | 2026-12-17 |
| ja | review pending, no reader recorded | none | 2026-12-17 |
| ko | review pending, no reader recorded | none | 2026-12-17 |
| pl | review pending, no reader recorded | none | 2026-12-17 |
| pt-BR | review pending, no reader recorded | none | 2026-12-17 |
| zh-Hans | review pending, no reader recorded | none | 2026-12-17 |

No native reader is recorded for any of the 12 languages.

## How a language leaves the list

1. A named native reader reads the language's reader package and returns the
   corrections.
2. The corrections are applied to that language's catalog under `assets/l10n/`.
3. Write the reader's name and the date in the table above.
4. Change the language's line in `lib/app/translation_review.dart` from
   `reviewPending` to `nativeReviewed` (one line). The note then disappears for
   that language, and its store text may be updated by the founder's decision.

## What a reader gets

A reader package: the app's texts for one language next to their English
source, grouped by screen, with a sheet to mark each text correct or corrected
(1,188 texts at the time of writing).
