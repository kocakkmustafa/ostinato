#!/usr/bin/env python3
"""tools/check_commit_identity.py öz-testi (OST-280). Her sınama GEÇİCİ yerel git deposu kurar; hiçbir şey itilmez."""
import io
import os
import subprocess
import sys
import tempfile
import unittest
from contextlib import redirect_stdout
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import check_commit_identity as cci  # noqa: E402

OK = "108697339+kocakkmustafa@users.noreply.github.com"
WEB = "noreply@github.com"
KISISEL = "birisi@example.com"
LIST_OK = f"# yorum\nikisi {OK}\nisleyen {WEB}\n"
LIST_PATH = cci.LIST_PATH


class Repo:
    def __init__(self, root):
        self.root = Path(root)
        self.n = 0
        self.git(["init", "-q", "-b", "main"])

    def git(self, args, ae=OK, ce=OK):
        env = dict(os.environ, GIT_CONFIG_GLOBAL="/dev/null", GIT_CONFIG_NOSYSTEM="1",
                   GIT_AUTHOR_NAME="a", GIT_AUTHOR_EMAIL=ae, GIT_COMMITTER_NAME="c", GIT_COMMITTER_EMAIL=ce)
        p = subprocess.run(["git", *args], cwd=self.root, env=env, capture_output=True, text=True)
        assert p.returncode == 0, (args, p.stderr)
        return p.stdout.strip()

    def commit(self, ae=OK, ce=OK, msg="m", files=None):
        self.n += 1
        for rel, txt in (files or {f"f{self.n}.txt": str(self.n)}).items():
            p = self.root / rel
            p.parent.mkdir(parents=True, exist_ok=True)
            p.write_text(txt, encoding="utf-8")
            self.git(["add", "--", rel])
        self.git(["commit", "-q", "-m", msg], ae=ae, ce=ce)
        return self.git(["rev-parse", "HEAD"])


def run_cli(repo, base, head):
    buf = io.StringIO()
    with redirect_stdout(buf):
        rc = cci.main([f"--base={base}", f"--head={head}", f"--repo={repo.root}"])
    return rc, buf.getvalue()


class T(unittest.TestCase):
    def setUp(self):
        self._td = tempfile.TemporaryDirectory()
        self.r = Repo(self._td.name)
        self.base = self.r.commit(files={LIST_PATH: LIST_OK, "a.txt": "a"})

    def tearDown(self):
        self._td.cleanup()

    # (iii) temiz
    def test_temiz(self):
        h = self.r.commit()
        rc, out = run_cli(self.r, self.base, h)
        self.assertEqual(rc, 0, out)
        self.assertIn("liste kaynağı = taban", out)

    # (i) izinsiz yazar
    def test_izinsiz_yazar_kirmizi(self):
        h = self.r.commit(ae=KISISEL)
        rc, out = run_cli(self.r, self.base, h)
        self.assertEqual(rc, 1, out)
        self.assertIn("yazar adresi izinli listede değil", out)

    # (ii) izinli yazar + izinsiz işleyen
    def test_izinsiz_isleyen_kirmizi(self):
        h = self.r.commit(ce=KISISEL)
        rc, out = run_cli(self.r, self.base, h)
        self.assertEqual(rc, 1, out)
        self.assertIn("işleyen adresi izinli listede değil", out)

    # izinsiz yazarlı VE izinsiz işleyenli örnek commit (kabul ölçütü)
    def test_ikisi_de_izinsiz_kirmizi(self):
        h = self.r.commit(ae=KISISEL, ce="baska@example.org")
        rc, out = run_cli(self.r, self.base, h)
        self.assertEqual(rc, 1, out)
        self.assertEqual(out.count("⛔ " + h[:12]), 2, out)

    # (iv) noreply@github.com işleyen olarak geçer, yazar olarak KIRMIZI
    def test_web_isleyen_gecer_yazar_kirmizi(self):
        self.assertEqual(run_cli(self.r, self.base, self.r.commit(ce=WEB))[0], 0)
        b2 = self.r.git(["rev-parse", "HEAD"])
        rc, out = run_cli(self.r, b2, self.r.commit(ae=WEB))
        self.assertEqual(rc, 1, out)

    # (v) Co-Authored-By kimlik sayılmaz
    def test_co_authored_by_sayilmaz(self):
        h = self.r.commit(msg=f"m\n\nCo-Authored-By: Biri <{KISISEL}>")
        rc, out = run_cli(self.r, self.base, h)
        self.assertEqual(rc, 0, out)

    # (vi) birleşim commit'i kendi kimliğiyle denetlenir; main'den gelenler aralık dışı
    def test_birlesim_commiti_denetlenir(self):
        self.r.git(["switch", "-q", "-c", "kol"])
        self.r.commit()
        self.r.git(["switch", "-q", "main"])
        main_tip = self.r.commit(ae=KISISEL, ce=KISISEL, files={"m.txt": "m"})  # base'den ERİŞİLEBİLİR olacak
        self.r.git(["switch", "-q", "kol"])
        self.r.git(["merge", "-q", "--no-ff", "-m", "birleşim", "main"], ae=KISISEL, ce=KISISEL)
        head = self.r.git(["rev-parse", "HEAD"])
        rc, out = run_cli(self.r, main_tip, head)
        self.assertEqual(rc, 1, out)
        self.assertIn(head[:12], out)  # birleşim commit'inin kendisi suçlu
        self.assertNotIn("⛔ " + main_tip[:12], out)  # main'den gelen izinsiz commit aralık dışı

    def test_birlesim_commiti_temiz(self):
        self.r.git(["switch", "-q", "-c", "kol"])
        self.r.commit()
        self.r.git(["switch", "-q", "main"])
        main_tip = self.r.commit(files={"m.txt": "m"})
        self.r.git(["switch", "-q", "kol"])
        self.r.git(["merge", "-q", "--no-ff", "-m", "birleşim", "main"])
        rc, out = run_cli(self.r, main_tip, self.r.git(["rev-parse", "HEAD"]))
        self.assertEqual(rc, 0, out)

    # (vii) VAR OLAN GEÇMİŞE BAKMAZ
    def test_var_olan_gecmis_taranmaz(self):
        eski = self.r.commit(ae=KISISEL, ce=KISISEL)  # base'in içinde/öncesinde
        base = eski
        h = self.r.commit()
        rc, out = run_cli(self.r, base, h)
        self.assertEqual(rc, 0, out)
        self.assertEqual(run_cli(self.r, self.base, h)[0], 1)  # aralık eskiyi kapsarsa kırmızı (kapı çalışıyor)

    # (viii) listede kişisel adres → liste geçersiz
    def test_listede_kisisel_adres_kirmizi(self):
        with self.assertRaises(cci.Kirmizi):
            cci.parse_list(LIST_OK + f"ikisi {KISISEL}\n")

    def test_liste_bicim_hatalari(self):
        for kotu in ("yazar\n", "bilinmeyen a@users.noreply.github.com\n", f"ikisi {OK} fazla\n", "# yalnız yorum\n"):
            with self.assertRaises(cci.Kirmizi, msg=kotu):
                cci.parse_list(kotu)
        # noreply@github.com yalnız TAM eşleşmeyle
        with self.assertRaises(cci.Kirmizi):
            cci.parse_list("ikisi x@noreply.github.com\n")
        with self.assertRaises(cci.Kirmizi):
            cci.parse_list("ikisi foo@users.noreply.github.com.evil.com\n")

    # (ix) liste TABANDAN okunur: baştaki gevşetme kabul edilmez
    def test_liste_tabandan_okunur(self):
        # PR kendi listesine GEÇERLİ biçimli yeni bir noreply adresi ekler ve o adresle commit atar:
        gev = self.r.commit(ae="x@users.noreply.github.com", ce="x@users.noreply.github.com",
                            files={LIST_PATH: LIST_OK + "ikisi x@users.noreply.github.com\n"})
        rc, out = run_cli(self.r, self.base, gev)
        self.assertEqual(rc, 1, out)
        self.assertIn("liste kaynağı = taban", out)

    # önyükleme: tabanda dosya yok → çalışma ağacı listesi, günlükte yazar
    def test_onyukleme(self):
        td = tempfile.TemporaryDirectory()
        try:
            r = Repo(td.name)
            base = r.commit()
            head = r.commit(files={LIST_PATH: LIST_OK})
            rc, out = run_cli(r, base, head)
            self.assertEqual(rc, 0, out)
            self.assertIn("ÖNYÜKLEME", out)
            (r.root / LIST_PATH).unlink()
            rc, out = run_cli(r, base, head)  # ne tabanda ne ağaçta
            self.assertEqual(rc, 1, out)
        finally:
            td.cleanup()

    # (x) çözülemeyen ref / seçenek benzeri ref → KIRMIZI (sessiz geçmez)
    def test_gecersiz_ref_kirmizi(self):
        for bad in ("0" * 40, "yok-boyle-bir-ref", "--output=/tmp/x", ""):
            rc, out = run_cli(self.r, bad, self.base)
            self.assertEqual(rc, 1, (bad, out))
        self.assertEqual(run_cli(self.r, self.base, "")[0], 1)
        self.assertEqual(run_cli(self.r, self.base, "--output=/tmp/x")[0], 1)

    # the cloud session address: exactly that one, through the repository's own list
    def test_cloud_session_address(self):
        real = (Path(__file__).resolve().parents[1] / LIST_PATH).read_text(encoding="utf-8")
        allowed = cci.parse_list(real)
        addr = "noreply@anthropic.com"
        self.assertEqual(cci.violations([("a" * 40, addr, addr)], allowed), [])
        for bad in ("x@anthropic.com", "noreply@anthropic.com.example.com", "noreply@anthropic.co",
                    "x-noreply@anthropic.com", "noreply@mail.anthropic.com", KISISEL):
            self.assertEqual(len(cci.violations([("a" * 40, bad, bad)], allowed)), 2, bad)
            with self.assertRaises(cci.Kirmizi, msg=bad):
                cci.parse_list(LIST_OK + f"ikisi {bad}\n")

    def test_listed_address_still_passes(self):
        real = (Path(__file__).resolve().parents[1] / LIST_PATH).read_text(encoding="utf-8")
        self.assertEqual(cci.violations([("a" * 40, OK, WEB)], cci.parse_list(real)), [])

    def _merge(self, ae, ce):
        self.r.git(["switch", "-q", "-c", f"kol{self.r.n}"])
        self.r.commit()
        self.r.git(["switch", "-q", "main"])
        tip = self.r.commit()
        self.r.git(["switch", "-q", f"kol{self.r.n - 2}"])
        self.r.git(["merge", "-q", "--no-ff", "-m", "merge", "main"], ae=ae, ce=ce)
        return run_cli(self.r, tip, self.r.git(["rev-parse", "HEAD"]))

    def test_github_merge_by_a_personal_noreply_author(self):
        for ae in ("some-one@users.noreply.github.com", "12345+Some-One@users.noreply.github.com"):
            rc, out = self._merge(ae, WEB)
            self.assertEqual(rc, 0, (ae, out))
            self.r.git(["switch", "-q", "main"])

    def test_github_merge_other_authors_refused(self):
        for ae in (KISISEL, "49699333+dependabot[bot]@users.noreply.github.com",
                   "some-one@users.noreply.github.com.example.com", "some-one@evil-users.noreply.github.com",
                   "a.b+some-one@users.noreply.github.com", "abc+some-one@users.noreply.github.com"):
            rc, out = self._merge(ae, WEB)
            self.assertEqual(rc, 1, (ae, out))
            self.r.git(["switch", "-q", "main"])

    def test_personal_noreply_outside_a_github_merge_refused(self):
        other = "12345+some-one@users.noreply.github.com"
        base = self.r.git(["rev-parse", "HEAD"])
        rc, out = run_cli(self.r, base, self.r.commit(ae=other, ce=WEB))  # not a merge
        self.assertEqual(rc, 1, out)
        rc, out = self._merge(other, OK)  # a merge, but not made by GitHub
        self.assertEqual(rc, 1, out)

    def test_bos_aralik_gecer(self):
        self.assertEqual(run_cli(self.r, self.base, self.base)[0], 0)

    # .mailmap ile izinsiz adres izinliymiş gibi gösterilemez (`%ae` ham adres; `%aE` mailmap'lidir)
    def test_mailmap_maskeleyemez(self):
        h = self.r.commit(ae=KISISEL, ce=KISISEL, files={".mailmap": f"Iyi <{OK}> <{KISISEL}>\n"})
        rc, out = run_cli(self.r, self.base, h)
        self.assertEqual(rc, 1, out)
        self.assertIn(KISISEL, out)

    def test_buyuk_kucuk_harf(self):
        h = self.r.commit(ae=OK.upper(), ce=OK.upper())
        self.assertEqual(run_cli(self.r, self.base, h)[0], 0)

    # sahte günlükle ayrıştırıcı birimi
    def test_violations_sahte_gunluk(self):
        allowed = cci.parse_list(LIST_OK)
        rows = [("a" * 40, OK, OK), ("b" * 40, WEB, OK), ("c" * 40, OK, KISISEL), ("d" * 40, OK, WEB)]
        bad = cci.violations(rows, allowed)
        self.assertEqual(sorted((s[0], r) for s, r, _ in bad), [("b", "yazar"), ("c", "işleyen")])


if __name__ == "__main__":
    unittest.main(verbosity=1)
