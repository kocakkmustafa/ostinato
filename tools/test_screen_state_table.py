#!/usr/bin/env python3
"""YENİ-32 kapısı: ekran × durum tablosu ↔ türetilmiş aday kümesi.

Tablo: docs/gates/ekran-durum-tablosu.v1.json (insan okur özet: ekran-durum-tablosu.md).
Aday kümesi: test/generated/screen_candidates.json (tools/gen_screen_candidates.py türetir;
yürüyüş testi test/reachable_screens_test.dart üyeliği kanıtlar — burada yeniden yazılmaz).
Hücre dili: `lib/...dart:<satır> <not>` | `YOK — <gerekçe>` | `EKSİK — <ne>`.
"""
import json
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
TABLE = ROOT / "docs" / "gates" / "ekran-durum-tablosu.v1.json"
CANDS = ROOT / "test" / "generated" / "screen_candidates.json"
STATES = ("boş", "hata", "yükleniyor", "çevrimdışı")
CELL = re.compile(r"^lib/\S+\.dart:\d+ «.+?»( .*)?$|^(YOK|EKSİK) — \S.*$")
MAX_MENU_DEPTH = 3
NET = re.compile(r"Supabase|package:http|HttpClient|membershipStatus|functions\.invoke|\.rpc\(|SocketException|connectivity")


def _load():
    return json.loads(TABLE.read_text(encoding="utf-8"))["ekranlar"]


class ScreenStateTable(unittest.TestCase):
    def test_rows_equal_candidates(self):
        cands = set(json.loads(CANDS.read_text(encoding="utf-8"))["candidates"])
        rows = set(_load())
        self.assertEqual(sorted(cands - rows), [], "tabloda eksik ekran")
        self.assertEqual(sorted(rows - cands), [], "tabloda fazla ekran")

    def test_no_empty_cell_and_grammar(self):
        for name, row in _load().items():
            for s in STATES:
                cell = row.get(s)
                self.assertTrue(cell and cell.strip(), f"{name}.{s} boş hücre")
                self.assertRegex(cell, CELL, f"{name}.{s} hücre dili")

    def test_evidence_points_to_existing_line(self):
        for name, row in _load().items():
            for c in [row["dosya"]] + [row[s] for s in STATES]:
                m = re.match(r"^(lib/\S+\.dart)(?::(\d+))?", c)
                if not m:
                    continue
                p = ROOT / m.group(1)
                self.assertTrue(p.is_file(), f"{name}: {m.group(1)} yok")
                if m.group(2):
                    n = len(p.read_text(encoding="utf-8").splitlines())
                    self.assertTrue(1 <= int(m.group(2)) <= n, f"{name}: {c} satır dışı")
                    a = re.match(r"^\S+:(\d+) «(.+?)»", c)
                    if a:
                        ln = p.read_text(encoding="utf-8").splitlines()
                        k = int(a.group(1))
                        near = "\n".join(ln[max(0, k - 3):k + 2])
                        self.assertIn(a.group(2), near, f"{name}: çapa {a.group(2)!r} {k}±2 satırda yok")

    def test_offline_yok_means_no_network_code(self):
        for name, row in _load().items():
            if row["çevrimdışı"].startswith("YOK"):
                txt = (ROOT / row["dosya"]).read_text(encoding="utf-8")
                self.assertIsNone(NET.search(txt), f"{name}: ağ kalıbı var, çevrimdışı YOK geçersiz")

    def test_menu_depth_at_most_three(self):
        for name, row in _load().items():
            self.assertIn(row["tür"], ("kök", "menü", "akış"), name)
            self.assertIsInstance(row["derinlik"], int, name)
            if row["tür"] != "akış":
                self.assertLessEqual(row["derinlik"], MAX_MENU_DEPTH, f"{name} menü derinliği")
            else:
                # Akış adımı bir menü ekranından <=3 dokunuşla BAŞLAR; sonrası içerik derinliğidir.
                self.assertLessEqual(row["girişDerinliği"], MAX_MENU_DEPTH, f"{name} akış girişi")


if __name__ == "__main__":
    unittest.main()
