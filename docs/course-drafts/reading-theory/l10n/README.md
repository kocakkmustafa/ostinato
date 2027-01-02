# Reading and theory drafts in the other 12 languages

Every sentence here is **NOT APPROVED**. No native speaker has read any of them and none was seen
on a screen.

- `source.json`: the strings of the drafts (English and Turkish, with the places they stand).
- `<language>.json`: the translation by string key, and that language's note names.
- `check_l10n.py`: same keys, same numbers and fixed signs, distinct choices. `--source` rewrites
  `source.json` after the drafts change; only the new keys then need translating.
- `READING.md`: the record of the independent reading, language by language.
- `NOT-APPROVED.md`: the list of the sentences.

## For the joining step (ORD-OSTINATO-080)

- For every `{en, tr}` object of a draft take `strings[key]`; `source.json` lists the places under
  `where`. A coded or letter answer uses `noteNames` and the translated `labels`.
- `founder: true` in `source.json` marks the sentences of `../FOUNDER-LIST.md`.
- Note names follow what the app's own catalogs do in each language. Only Italian (do re mi) and
  Japanese (ド レ ミ) name notes that way; the other ten use letters. In German and Polish the app
  writes B where school notation writes H; in Arabic, French, Spanish and Portuguese learners often
  read do re mi. Changing this means changing the app's catalogs too.
- One string can serve two places that some languages would word differently (a major chord and a
  major key; "one" before different nouns). Chinese and Japanese word both so that they fit.
- Arabic holds invisible left-to-right marks beside sharps, flats, ranges and D.C./D.S.; keep them.

## Faults seen in the English or Turkish drafts (nothing was changed)

- `rt-s2-15` goal, Turkish: "E2 and F2" lost the octave numbers.
- `rt-s4-11`, Turkish: "on the and" adds "1'den sonraki", which the English does not say.
- `rt-s3-14`, Turkish: the "1 e and a" syllables are not carried over (it may be on purpose).
- `rt-s4-05`, both: half-diminished is counted among "diminished sevenths".
- A dynamics text, English: "m means medium" is loose; m stands only in mp and mf.
