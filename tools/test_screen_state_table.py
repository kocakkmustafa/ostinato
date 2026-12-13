#!/usr/bin/env python3
"""YENİ-32 kapısı: ekran × durum tablosu ↔ türetilmiş aday kümesi.

Tablo: docs/gates/ekran-durum-tablosu.v1.json (insan okur özet: ekran-durum-tablosu.md).
Aday kümesi: test/generated/screen_candidates.json (tools/gen_screen_candidates.py türetir;
yürüyüş testi test/reachable_screens_test.dart üyeliği kanıtlar — burada yeniden yazılmaz).
Hücre dili: `lib/...dart «çapa» <not>` (satır numarası YOK: başka PR satır ekleyince kırılmasın) | `YOK — <gerekçe>` | `EKSİK — <ne>`.
"""
import json
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
TABLE = ROOT / "docs" / "gates" / "ekran-durum-tablosu.v1.json"
CANDS = ROOT / "test" / "generated" / "screen_candidates.json"
STATES = ("boş", "hata", "yükleniyor", "çevrimdışı")
CELL = re.compile(r"^lib/\S+\.dart «.+?»( .*)?$|^(YOK|EKSİK) — \S.*$")
ANCHOR = re.compile(r"(lib/\S+\.dart) «(.+?)»")
EKSIK_TAVAN = 2  # tavan: artarsa kırmızı; düşerse sayıyı indir
MAX_MENU_DEPTH = 3
NET = re.compile(r"hasPaidAccess|requirePaidAccess|requireCameraAccess|AccountConnection|membershipPageBuilder|pageBuilder|Supabase|package:http|HttpClient|membershipStatus|functions\.invoke|\.rpc\(|SocketException|connectivity")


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

    def test_anchor_present_in_file(self):
        for name, row in _load().items():
            self.assertTrue((ROOT / row["dosya"]).is_file(), f"{name}: dosya yok")
            for st in STATES:
                for f, anchor in ANCHOR.findall(row[st]):
                    p = ROOT / f
                    self.assertTrue(p.is_file(), f"{name}.{st}: {f} yok")
                    self.assertIn(anchor, p.read_text(encoding="utf-8"),
                                  f"{name}.{st}: çapa {anchor!r} {f} içinde yok")

    def test_eksik_ceiling(self):
        n = 0
        for r in _load().values():
            for s in STATES:
                if r[s].startswith("EKSİK"):
                    n += 1
                    self.assertRegex(r[s], ANCHOR, "EKSİK hücre de dosya «çapa» taşımalı")
        self.assertLessEqual(n, EKSIK_TAVAN, "EKSİK hücre sayısı tavanı aştı")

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
