# Flute and recorder course drafts: translations

**NOT APPROVED.** Every sentence in the twelve language files here (`ar`, `de`, `es-419`, `fr`,
`hi`, `id`, `it`, `ja`, `ko`, `pl`, `pt-BR`, `zh-Hans`; 514 strings each) is a draft. Nothing is used
by the app. This file is the list: all keys of all twelve files.

`python3 check.py` compares them with the English draft: same keys, digits, percent signs,
placeholders and note letters (B to H; not A, which is also the English article, and not
sharps or flats written as words). It does not judge language.

Each file was read once in full by a reader that did not write it (sense, promises, terms).
No native speaker or musician checked them.

## Keys and joining

`course.title`, `<lesson id>.title|goal|text|check` for the lessons and level tests, `passText.app.<stage>`,
`passText.test.<stage>` and `passText.self` for the pass sentences of `../course.json`.
The pass sentences may still change in Turkish and English; translate a changed one again.

## Choices to keep

- Note names are the letters the app already writes. German and Polish mark B and B flat where a
  reader could take them for another note.
- Note values follow the app: kanji or Chinese words in `ja` and `zh-Hans`, digits in `ko` (`8분음표`).
- The draft holds no course title: `course.title` here follows the heading of `../README.md`
  ("Flute and recorder course"). It holds no stage names either.
- The Arabic file holds invisible direction marks (U+2066, U+2069) around notes with a sharp or
  flat, so the sign stays on the right side. Not seen on a screen yet.

## For the course order (found while translating; Turkish and English were not changed)

- `course.title` is missing in `../course.json`. Add English "Flute and recorder course" and Turkish
  "Flüt ve blok flüt kursu" (not approved).
- `flt-s3-01`, `flt-s4-02`, `flt-s4-03` (`text`): "finger it like the low note" is followed by only
  some of the fingers. A learner may read the short list as complete (most so in `flt-s4-03`).
- `flt-s4-01.text`: high E flat "adds the right little finger" to high D, which already uses it.
  Check with a fingering chart.
- `flt-s3-21.text`: says the tempo number in 6/8 counts quarter notes. Confirm against the app.
- `flt-s3-31.text`: English "F, C and G sharp" can be read as only G sharp; Turkish has all three.
- `flt-s3-23.check` ("each phrase" / "both phrases") and `flt-s4-28.check` ("every note" / "all
  beats"): Turkish and English differ; the translations follow the English.
- Turkish has one word more than English in `flt-s0-02.goal` ("deep") and `flt-s3-03.text` ("only").
