# Course factory: drafts to staging lessons

Reads the six draft formats, writes one lesson file per draft entry in one shape, lints and counts
them. Nothing here is loaded by the app: loaders, switches, `pubspec.yaml` and `content/v1/` are
the next step's.

```
python3 tools/course_factory/convert.py                  # drafts in docs/course-drafts/
python3 tools/course_factory/convert.py --ref ukulele=<git ref>   # a draft that is not merged
python3 -B -m unittest discover -s tools/course_factory -p 'test_*.py'
```

Output (not committed) in `tools/course_factory/staging/`: `<course>/<id>.json`,
`<course>/course.json`, `REPORT.md`, `SENTENCES.md`. Exit code 1: something was not converted or
has a lint fault; `REPORT.md` names it with the reason.

The converter writes no sentence of its own. Every copied sentence stays **NOT APPROVED** and is
listed in `SENTENCES.md`. Written notes are carried over unchanged under `practice.play`
(`practice.notation` names the format).

- `lesson_shape.py`: the shape, the lint, the count.
- `readers.py`: one reader and converter per draft format.
- `FORMATS.md`: what differs between the formats, and what the drafts do not supply.
- The unit tests run on made-up drafts. No workflow runs them yet.
