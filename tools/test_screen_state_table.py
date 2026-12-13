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

    # --- Derinlik: yol dizgesinden TÜRETİLİR (elle tamsayı kaynak değil) ---
    # Tanım: "menü derinliği" = kök yüzeyden ayar/gezinme menüsüyle ulaşılan (tür kök/menü)
    # ekranların kökten adım sayısı, tavan 3. "Görev akışı" = bir derse/akışa girdikten sonraki
    # adımlar (tür akış); gerçek derinlik yazılır, tavan YOK, yalnız türetilmiş değer doğru olmalı.
    def _depth(self, name, row):
        segs = [x.strip() for x in row["yol"].split(">")]
        self.assertTrue(all(segs), f"{name}: yol boş parça")
        self.assertNotIn("...", row["yol"], f"{name}: yol eksiksiz yazılmalı")
        return len(segs) - 1

    def test_depth_derived_from_path(self):
        for name, row in _load().items():
            d = self._depth(name, row)
            if "derinlik" in row:
                self.assertEqual(row["derinlik"], d, f"{name}: yazılı derinlik != yoldan türetilen")
            if "girişDerinliği" in row:
                self.fail(f"{name}: elle girişDerinliği yasak; yoldan türetilir")

    def test_menu_depth_at_most_three(self):
        for name, row in _load().items():
            self.assertIn(row["tür"], ("kök", "menü", "akış"), name)
            if row["tür"] in ("kök", "menü"):
                self.assertLessEqual(self._depth(name, row), MAX_MENU_DEPTH, f"{name} menü derinliği")

    def test_root_rows_equal_candidate_root_surfaces(self):
        roots = set(json.loads(CANDS.read_text(encoding="utf-8"))["rootSurfaces"])
        kok = {n for n, r in _load().items() if r["tür"] == "kök"}
        self.assertEqual(kok, roots, "tür=kök kümesi != candidates rootSurfaces")
        for n in kok:
            self.assertEqual(self._depth(n, _load()[n]), 0, f"{n}: kök derinliği 0 olmalı")

    def test_paths_start_at_root_and_parent_depth_consistent(self):
        rows = _load()
        kok_adlari = {n.removesuffix("Screen") for n, r in rows.items() if r["tür"] == "kök"}
        by_path = {}
        for n, r in rows.items():
            by_path.setdefault(r["yol"], []).append(n)
        for n, r in rows.items():
            segs = [x.strip() for x in r["yol"].split(">")]
            self.assertIn(segs[0], kok_adlari, f"{n}: yol bir kök yüzeyle başlamalı")
            if r["tür"] == "akış":
                parent = " > ".join(segs[:-1])
                self.assertIn(parent, by_path, f"{n}: akış satırının üst ekranı tabloda yok")
                pd = self._depth(by_path[parent][0], rows[by_path[parent][0]])
                self.assertEqual(self._depth(n, r), pd + 1, f"{n}: derinlik != üst+1")

    def test_flow_attached_to_flow_start(self):
        starts = set(json.loads(TABLE.read_text(encoding="utf-8"))["akışBaşlangıçları"])
        self.assertTrue(starts, "akışBaşlangıçları boş")
        for n, r in _load().items():
            segs = {x.strip() for x in r["yol"].split(">")}
            if r["tür"] == "akış":
                self.assertTrue(segs & starts, f"{n}: akış yolu bir ders/akış başlangıcına bağlanmıyor")
            else:
                self.assertNotIn(r["tür"], ("akış",))

    def test_menu_rows_not_under_flow_start_escape(self):
        # menü ekranı "akış" etiketiyle kaçamasın: akış etiketli satırın yolu, tür=menü bir
        # satırın yoluyla aynı olamaz (aynı ekran iki sınıfta olamaz).
        menu_paths = {r["yol"] for r in _load().values() if r["tür"] in ("kök", "menü")}
        for n, r in _load().items():
            if r["tür"] == "akış":
                self.assertNotIn(r["yol"], menu_paths, f"{n}: menü yoluyla çakışan akış")

    def test_md_matches_derived(self):
        md = (ROOT / "docs" / "gates" / "ekran-durum-tablosu.md").read_text(encoding="utf-8")
        self.assertNotIn("Yönetim kararı", md, "kaynaksız gerekçe")
        rows = _load()
        md_rows = {}
        for line in md.splitlines():
            c = [x.strip() for x in line.strip().strip("|").split("|")]
            if line.startswith("|") and c[0] in rows:
                md_rows[c[0]] = c
        self.assertEqual(sorted(md_rows), sorted(rows), "md tablosu satırları != json")
        for n, r in rows.items():
            c = md_rows[n]
            d = str(self._depth(n, r))
            self.assertEqual(c[1], r["tür"], n)
            menu_col, flow_col = (d, "-") if r["tür"] != "akış" else ("-", d)
            self.assertEqual((c[2], c[3]), (menu_col, flow_col), f"{n}: md derinlik sütunları")
            self.assertEqual(c[4], r["yol"], f"{n}: md yol")


if __name__ == "__main__":
    unittest.main()
