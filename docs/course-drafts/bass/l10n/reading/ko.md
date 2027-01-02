# Korean (ko) reading

Read: all 515 texts of ko.json against source.json (en, tr). Fixed: 15. `python3 -B check.py` run after the fixes.

## Fixes
- pass.sound: "목표 속도" -> "목표 템포", the app's term.
- pass.opens: "시작 속도" -> "시작 템포", the app's term.
- bass-s0-m02-03.goal: "계속 세요" -> "계속 세어요" (read as a different word).
- bass-s0-m02-03.how: "세기는 계속하세요" could mean "keep the strength"; now "계속 세세요".
- bass-s0-m03-02.title: "둘과 셋" did not say frets; now "두 번째, 세 번째 프렛".
- bass-s0-m04-06.title: "줄 바꿈" reads as "line break"; now "줄 이동".
- bass-s0-m05-03.title: "다리" reads as "leg"; now "징검다리".
- bass-s1-m03-06.title: "돌기" reads as "bump"; now "라운드".
- bass-s2-m03-02.title: "둘" had no note value; now names the two sixteenths.
- bass-s2-m03-03.title: same, reversed order.
- bass-s2-m05-06.title: "돌기" -> "라운드".
- bass-s2-m05-06.how: "세기를 이어" could mean "strength"; now "계속 세세요".
- bass-s3-m04-01.how: target is on the next beat one, not just the next beat.
- bass-s4-m01-01.title: "열두째" -> "열두 번째".
- bass-s4-m01-02.title: "일곱째" -> "일곱 번째".

## Open
- Intervals and note values are written as words (오도, 사분음표) where the app often writes digits (5도, 4분음표): check.py requires the digits of the English text.
- "thicker string below" (bass-s0-m04-03.how) is "위" in Korean, which matches a held bass; see SOURCE-FAULTS.md.
- No native Korean speaker checked the text; nothing was seen on a screen.

`course.title` was added after this reading.
