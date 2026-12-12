"""YENI-51: the level test must not name Aguado (no concrete rights source)."""
from __future__ import annotations

import json
import re
import unittest
from pathlib import Path

APP = Path(__file__).resolve().parents[1]
UNIT = APP / 'content' / 'v1' / 'gtr' / 'gtr-s4-test-a.json'
L10N = APP / 'assets' / 'l10n'
TABLE = APP / 'lib' / 'app' / 'app_message_ids.dart'
OLD_ID = '127fc8b89dafb5a4'
# Latin (incl. Polish genitive Aguada), zh, ja, ko, ar, hi spellings.
AGUADO = re.compile(r'Aguad|阿瓜多|アグアド|아구아도|أغوادو|अगुआदो|अगुआडो', re.I)


class NoAguadoTest(unittest.TestCase):
    def test_unit_text_and_repertoire_have_no_aguado(self) -> None:
        self.assertIsNone(AGUADO.search(UNIT.read_text('utf-8')))

    def test_every_catalog_is_free_of_aguado_and_the_old_id(self) -> None:
        files = sorted(L10N.glob('*.json'))
        self.assertGreaterEqual(len(files), 14)
        for f in files:
            text = f.read_text('utf-8')
            self.assertIsNone(AGUADO.search(text), f.name)
            self.assertNotIn(f'"{OLD_ID}"', text, f.name)

    def test_id_table_does_not_keep_the_old_pair(self) -> None:
        text = TABLE.read_text('utf-8')
        self.assertNotIn(OLD_ID, text)
        self.assertIsNone(AGUADO.search(text))

    def test_sor_and_carcassi_remain(self) -> None:
        data = json.loads(UNIT.read_text('utf-8'))
        self.assertIn('Sor', data['repertoire'])
        self.assertIn('Carcassi', data['repertoire'])


if __name__ == '__main__':
    unittest.main()
