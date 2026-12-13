"""de.gtr.json: B7 satırlarında B = H notu tutarlı olmalı.

Depo kuralı: Almanca kursta İngilizce harf adları yazılır; B notu hecelenen her
satır "(B = H in der deutschen Benennung)" notunu taşır. Yalnız akor simgesi
(B7, Bm7, B5) geçen satır not gerektirmez.
"""
import json
import re
import unittest
from pathlib import Path

APP = Path(__file__).resolve().parents[1]
NOTE = 'B = H in der deutschen Benennung'


class DeGtrBHTest(unittest.TestCase):
    def test_b7_lines_that_spell_note_b_carry_the_h_note(self) -> None:
        msgs = json.loads((APP / 'assets/l10n/de.gtr.json').read_text('utf-8'))['messages']
        bad = []
        for k, v in msgs.items():
            if 'B7' not in v or NOTE in v:
                continue
            rest = re.sub(r'\bB(?:m7|7|5)\b', '', v)
            rest = re.sub(r'\bB7\b', '', rest)
            if re.search(r'\bB\d?\b', rest):
                bad.append((k, v))
        self.assertEqual(bad, [])

    def test_the_note_is_not_doubled(self) -> None:
        msgs = json.loads((APP / 'assets/l10n/de.gtr.json').read_text('utf-8'))['messages']
        self.assertEqual([k for k, v in msgs.items() if v.count(NOTE) > 1], [])


if __name__ == '__main__':
    unittest.main()
