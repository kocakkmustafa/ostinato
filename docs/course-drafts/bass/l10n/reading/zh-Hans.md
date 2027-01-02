# zh-Hans reading

Read: all 515 texts of zh-Hans.json against source.json (English and Turkish). Fixed: 14.

## Fixes
- `bass-s0-m01-02.how`: 'one at a time' read as 'once'
- `bass-s1-m01-04.goal`: '下方' pointed to the wrong string on a held bass
- `bass-s1-m02-02.goal`: E minor chord was written as the key of E minor
- `bass-s1-m03-02.title`: 'quarters' was lost
- `bass-s1-m04-01.goal`: said two strings in between; it is two strings over
- `bass-s2-m01-02.title`: unnatural; 'beats' missing
- `bass-s2-m01-04.title`: said to push the 'and' itself
- `bass-s2-m02-03.title`: tie: the app says 延音线, not 连线
- `bass-s2-m02-06.goal`: tie term as in the app
- `bass-s2-test.part2.title`: tie term as in the app
- `bass-s2-m04-06.how`: bare E, D read as broken list
- `bass-s3-m01-02.how`: '往下移' pointed toward the thinner string
- `bass-s3-m01-04.how`: '往下走' reads as descending
- `bass-s4-m04-03.how`: '上面' ambiguous for the higher-fret finger

## Open
- `bass-s0-m04-03.how` keeps the source's "thicker string below" (physically above on a held bass); see SOURCE-FAULTS.md.
- `bass-s0-m02-05.how` counts as 一 and 二 and: digits would break check.py.

No native speaker checked this, and nothing was seen on a screen.

`course.title` was added after this reading.
