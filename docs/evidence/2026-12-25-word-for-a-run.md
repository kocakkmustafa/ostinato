# One word for "run", and which settings are meant (2026-12-25)

Written and read by our own sessions. No person outside read these sentences, and no native speaker.

## The word for a practice run

In eight languages the result screen used two to four words for one thing. The word that stays is the one the lessons of that language use most for it. Counted over the lesson texts whose English says "run" (115 texts, 60 of them about one time through the task), before the change:

| Language | Word that stays | In the lessons | Other words there |
|---|---|---|---|
| de | Durchgang | 23 | Durchlauf 6, Runde 0 (Lauf 23, mostly the musical run) |
| es-419 | pasada | 25 | none |
| fr | passage | 25 | exécution 3, essai 0, tour 0 |
| pl | przebieg | 19 | przejście 9, podejście 1 |
| pt-BR | passada | 24 | rodada 3, execução 0, tentativa 0 |
| id | putaran | 16 | kali 8, permainan 3, percobaan 1 |
| ko | 연주 | 15 | 라운드 1, 회차 0 (번 only counts) |
| zh-Hans | 遍 | 25 | 次 2, 弹奏 1, 轮 0 |

The 60 texts were picked by hand, so the numbers are good for the order, not to the unit. A second session counted all 115 texts: the numbers are higher (Durchgang 32, pasada 30) and the same word leads in every language, apart from Lauf and 번, which mean something else there.

Only app sentences were changed; no lesson text. "Try again", the label "Practice round" and the musical run keep their own words. The Indonesian "Tidak lulus pada permainan ini" stays as it is: `tools/test_l10n_p1_h_yet_durum.py` holds that exact text. The support answers and store texts about the kept recording still use the older words (de, es-419, fr, pl, pt-BR, ko, zh-Hans).

A fresh reader who did not know the rule found three of the words weak when they stand alone: fr "passage" (also a section of a piece; suggested "essai"), pl "przebieg" (suggested "podejście") and pt-BR "passada" (suggested "execução"). They stay because the lessons use them; another word would have to change lessons and app together.

## Whose settings

"Settings" is the page of the app. Where a permission or a menu of the phone is meant, the sentence and the button now say "the phone's settings", in all 14 languages.
