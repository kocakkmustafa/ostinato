"""check_licenses: yasak aile, sınıflanamayan metin ve bayat SBOM KIRMIZI; temiz girdi yeşil (OST-076)."""

import contextlib
import hashlib
import io
import json
import os
import subprocess
import tempfile
import unittest
from pathlib import Path

import check_licenses as cl

MIT = (
    "MIT License\n\nCopyright (c) 2024 Someone\n\nPermission is hereby granted, free of charge, "
    "to any person obtaining a copy of this software and associated documentation files (the "
    "\"Software\"), to deal in the Software without restriction, including without limitation "
    "the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell "
    "copies of the Software.\n"
)
BSD3 = (
    "Copyright 2013 The Flutter Authors. All rights reserved.\n\nRedistribution and use in "
    "source and binary forms, with or without modification, are permitted provided that the "
    "following conditions are met:\n * Neither the name of Google Inc. nor the names of its "
    "contributors may be used to endorse or promote products derived from this software.\n"
)
APACHE = (
    "                                 Apache License\n                           Version 2.0, "
    "January 2004\n                        http://www.apache.org/licenses/\n"
)
MPL2 = "Mozilla Public License Version 2.0\n==================================\n"
GPL3 = (
    "                    GNU GENERAL PUBLIC LICENSE\n                       Version 3, 29 June "
    "2007\n\n Copyright (C) 2007 Free Software Foundation, Inc.\n"
)
AGPL3 = (
    "                    GNU AFFERO GENERAL PUBLIC LICENSE\n                       Version 3, "
    "19 November 2007\n"
)
LGPL21 = (
    "                  GNU LESSER GENERAL PUBLIC LICENSE\n                       Version 2.1, "
    "February 1999\n"
)
MYSTERY = "This software is provided for internal use only. Ask the author.\n"

POLICY = {
    "deny": ["GPL-*", "AGPL-*", "LGPL-*", "SSPL-*", "CC-*-NC*"],
    "unknown_denied": True,
    "exceptions": [],
}


def comp(name, text, version="1.0.0"):
    return {"name": name, "version": version, "licenseText": text}


class ClassifyTest(unittest.TestCase):
    def test_known_families(self):
        self.assertEqual(cl.classify(MIT), {"MIT"})
        self.assertEqual(cl.classify(BSD3), {"BSD-3-Clause"})
        self.assertEqual(cl.classify(APACHE), {"Apache-2.0"})
        self.assertEqual(cl.classify(MPL2), {"MPL-2.0"})
        self.assertEqual(cl.classify(GPL3), {"GPL-3.0"})
        self.assertEqual(cl.classify(AGPL3), {"AGPL-3.0"})
        self.assertEqual(cl.classify(LGPL21), {"LGPL-2.1"})

    def test_unknown_text_is_empty(self):
        self.assertEqual(cl.classify(MYSTERY), set())

    def test_mpl_secondary_license_definition_is_not_a_gpl_family_hit(self):
        # MPL-2.0 metni "Secondary License" tanımında GPL/LGPL/AGPL'yi ANAR; bu bir lisans DEĞİL, atıftır.
        text = (MPL2 + '1.12. "Secondary License" means either the GNU General Public License, '
                'Version 2.0, the GNU Lesser General Public License, Version 2.1, the GNU Affero '
                'General Public License, Version 3.0, or any later versions of those licenses.\n')
        self.assertEqual(cl.classify(text), {"MPL-2.0"})

    def test_ofl_permission_clause_is_not_mit(self):
        # OFL-1.1 "Permission is hereby granted, free of charge, to any person obtaining a copy of the
        # Font Software" cümlesini taşır; bu MIT DEĞİLDİR.
        ofl = ("SIL OPEN FONT LICENSE Version 1.1 - 26 February 2007\nPERMISSION & CONDITIONS\n"
               "Permission is hereby granted, free of charge, to any person obtaining a copy of the "
               "Font Software, to use, study, copy, merge, embed, modify, redistribute, and sell "
               "modified and unmodified copies of the Font Software, subject to the following conditions:\n")
        self.assertEqual(cl.classify(ofl), {"OFL-1.1"})

    def test_real_gpl_text_next_to_mpl_is_still_caught(self):
        self.assertIn("GPL-3.0", cl.classify(MPL2 + GPL3))

    def test_permissive_text_with_extra_restriction_is_flagged(self):
        for extra in ("For non-commercial use only.", "Commons Clause License Condition v1.0",
                      "Licensed under MIT or GPL-3.0.", "See COPYING for GPLv2 parts.",
                      "Dual licensed under the GNU General Public License."):
            ids = cl.classify(extra + "\n" + MIT)
            self.assertIn("LicenseRef-restricted-text", ids, extra)

    def test_clean_permissive_texts_are_not_flagged(self):
        for text in (MIT, BSD3, APACHE, MPL2):
            self.assertNotIn("LicenseRef-restricted-text", cl.classify(text))


class PolicyTest(unittest.TestCase):
    def v(self, comps, policy=POLICY):
        return cl.violations(comps, policy)

    def test_clean_components_are_green(self):
        self.assertEqual(self.v([comp("a", MIT), comp("b", BSD3), comp("c", APACHE), comp("d", MPL2)]), [])

    def test_fake_gpl3_is_red(self):
        self.assertTrue(self.v([comp("evil", GPL3)]))

    def test_fake_agpl3_is_red(self):
        self.assertTrue(self.v([comp("evil", AGPL3)]))

    def test_fake_lgpl21_is_red(self):
        self.assertTrue(self.v([comp("evil", LGPL21)]))

    def test_unclassifiable_text_is_red(self):
        out = self.v([comp("mystery", MYSTERY)])
        self.assertTrue(out)
        self.assertIn("bilinmiyor", out[0])

    def test_restricted_text_hit_is_red(self):
        out = self.v([comp("sneaky", "For non-commercial use only.\n" + MIT)])
        self.assertTrue(out)

    def test_declared_license_names_are_checked_by_wording(self):
        for name in ("GNU GPL v3", "Creative Commons Attribution-NonCommercial", "LGPLv3", "Commons Clause"):
            c = {"name": "n", "version": "1", "licenses": [{"license": {"name": name}}]}
            self.assertTrue(self.v([c]), name)

    def test_declared_spdx_id_is_checked_too(self):
        c = {"name": "x", "version": "1", "licenses": [{"license": {"id": "GPL-3.0-only"}}]}
        self.assertTrue(self.v([c]))
        ok = {"name": "y", "version": "1", "licenses": [{"license": {"id": "MIT"}}]}
        self.assertEqual(self.v([ok]), [])

    def test_unmapped_licenseref_is_red_and_accepted_licenseref_is_green(self):
        c = {"name": "gms", "version": "1", "licenses": [{"license": {"name": "LicenseRef-unmapped:Foo"}}]}
        out = self.v([c])
        self.assertTrue(out)
        self.assertIn("bilinmiyor", out[0])
        pol = dict(POLICY, accepted_licenserefs={"LicenseRef-Android-SDK-License": "Google ikili SDK şartları"})
        ok = {"name": "gms", "version": "1", "licenses": [{"license": {"name": "LicenseRef-Android-SDK-License"}}]}
        self.assertEqual(self.v([ok], pol), [])
        self.assertTrue(self.v([ok]))  # politikada kabul edilmemişse kırmızı

    def test_dual_licensed_component_needs_an_explicit_exception(self):
        # GPL-2.0 + classpath exception / MIT çift lisansı: sessiz geçmez, gerekçeli istisna ister.
        c = {"name": "checker-compat-qual", "version": "2.5.3",
             "licenses": [{"license": {"id": "GPL-2.0-with-classpath-exception"}}, {"license": {"id": "MIT"}}]}
        self.assertTrue(self.v([c]))
        pol = dict(POLICY, exceptions=[{"package": "checker-compat-qual", "version": "2.5.3",
                                        "reason": "çift lisans, MIT seçildi", "date": "2026-12-02"}])
        self.assertEqual(self.v([c], pol), [])

    def test_first_party_packages_carry_the_policy_licenseref(self):
        pol = dict(POLICY, first_party={"packages": ["motion_core"],
                                        "spdx": "LicenseRef-YulaLab-AllRightsReserved"})
        self.assertEqual(self.v([{"name": "motion_core", "version": "0.13.0"}], pol), [])
        self.assertTrue(self.v([{"name": "baska_paket", "version": "1"}], pol))  # birinci taraf değil: bilinmiyor
        self.assertEqual(cl.component_ids({"name": "motion_core", "version": "0.13.0"}, pol),
                         {"LicenseRef-YulaLab-AllRightsReserved"})

    def test_exception_is_per_package_and_version_with_reason(self):
        pol = dict(POLICY, exceptions=[{"package": "gtk", "version": "1.0.0",
                                        "reason": "yalnız Linux eklentisi", "date": "2026-12-02"}])
        mpl_like = comp("gtk", GPL3)
        self.assertEqual(self.v([mpl_like], pol), [])
        self.assertTrue(self.v([comp("gtk", GPL3, version="2.0.0")], pol))  # başka sürüm: istisna YOK
        no_reason = dict(POLICY, exceptions=[{"package": "gtk", "version": "1.0.0"}])
        self.assertTrue(self.v([mpl_like], no_reason))  # gerekçesiz istisna geçersiz


def sbom_with_digest(root, rel, digest):
    return {"metadata": {"properties": [{"name": f"ostinato:input-sha256:{rel}", "value": digest}]}}


class FreshnessTest(unittest.TestCase):
    def test_stale_sbom_is_red_and_fresh_is_green(self):
        with tempfile.TemporaryDirectory() as d:
            (Path(d) / "pubspec.lock").write_text("a", encoding="utf-8")
            good = hashlib.sha256(b"a").hexdigest()
            bad = hashlib.sha256(b"b").hexdigest()
            self.assertEqual(cl.stale(sbom_with_digest(d, "pubspec.lock", good), d), [])
            out = cl.stale(sbom_with_digest(d, "pubspec.lock", bad), d)
            self.assertTrue(out)
            self.assertIn("pubspec.lock", out[0])

    def test_sbom_without_input_digests_is_stale(self):
        with tempfile.TemporaryDirectory() as d:
            self.assertTrue(cl.stale({"metadata": {}}, d))

    def test_sbom_made_before_the_rust_inputs_were_tracked_is_stale(self):
        # OST-152: Rust girdileri varken SBOM'da özetleri yoksa (Cargo bileşenleri de yoktur) bayat sayılır.
        with tempfile.TemporaryDirectory() as d:
            (Path(d) / "pubspec.lock").write_text("a", encoding="utf-8")
            (Path(d) / "rust").mkdir()
            (Path(d) / "rust" / "Cargo.lock").write_text("x", encoding="utf-8")
            (Path(d) / "rust" / "third_party_licenses.json").write_text("{}", encoding="utf-8")
            out = cl.stale(sbom_with_digest(d, "pubspec.lock", hashlib.sha256(b"a").hexdigest()), d)
        self.assertTrue(any("rust/Cargo.lock" in x for x in out), out)
        self.assertTrue(any("rust/third_party_licenses.json" in x for x in out), out)

    def test_missing_input_file_is_stale(self):
        with tempfile.TemporaryDirectory() as d:
            self.assertTrue(cl.stale(sbom_with_digest(d, "yok.lock", "00"), d))


class CliTest(unittest.TestCase):
    def run_cli(self, sbom, root, policy=POLICY):
        with tempfile.TemporaryDirectory() as t:
            sp, pp = Path(t) / "sbom.json", Path(t) / "policy.json"
            if sbom is not None:
                sp.write_text(json.dumps(sbom), encoding="utf-8")
            pp.write_text(json.dumps(policy), encoding="utf-8")
            out = io.StringIO()
            with contextlib.redirect_stdout(out):
                code = cl.main(["check_licenses.py", "--sbom", str(sp), "--policy", str(pp),
                                "--root", str(root)])
            return code, out.getvalue()

    def make(self, root, components, digest_ok=True):
        (Path(root) / "pubspec.lock").write_text("a", encoding="utf-8")
        digest = hashlib.sha256(b"a").hexdigest() if digest_ok else "0" * 64
        return {"components": components,
                "metadata": {"properties": [{"name": "ostinato:input-sha256:pubspec.lock",
                                             "value": digest}]}}

    def test_clean_fresh_sbom_is_green(self):
        with tempfile.TemporaryDirectory() as d:
            code, out = self.run_cli(self.make(d, [comp("a", MIT)]), d)
        self.assertEqual(code, 0, out)

    def test_gpl_component_is_nonzero(self):
        with tempfile.TemporaryDirectory() as d:
            code, out = self.run_cli(self.make(d, [comp("evil", GPL3)]), d)
        self.assertNotEqual(code, 0, out)

    def test_stale_sbom_is_nonzero_with_hint(self):
        with tempfile.TemporaryDirectory() as d:
            code, out = self.run_cli(self.make(d, [comp("a", MIT)], digest_ok=False), d)
        self.assertNotEqual(code, 0, out)
        self.assertIn("tools/gen_sbom.sh", out)

    def test_missing_or_empty_sbom_is_not_green(self):
        with tempfile.TemporaryDirectory() as d:
            self.assertNotEqual(self.run_cli(None, d)[0], 0)
            self.assertNotEqual(self.run_cli(self.make(d, []), d)[0], 0)


# Sentetik yollar PARÇALARDAN kurulur: bu dosya kapının kendi taramasında da temiz kalmalı (muafiyet YOK).
_U = "Us" + "ers"
_H = "ho" + "me"
_SECRET = "zzz-secret-" + "name"  # kullanıcı adı yerine geçen sentetik ad; çıktıda ASLA görünmemeli
SHAPES = {
    "unix-users": "/" + _U + "/" + _SECRET + "/.cargo/registry/src/x/LICENSE",
    "unix-home": "/" + _H + "/" + _SECRET + "/.cargo/registry/x",
    "windows-single": "C:" + "\\" + _U + "\\" + _SECRET + "\\.cargo\\x",
    "windows-double": "C:" + "\\\\" + _U + "\\\\" + _SECRET + "\\\\.cargo\\\\x",
    "dashed-users": "-" + _U + "-" + _SECRET + "-proj-scratch",
    "dashed-home": "-" + _H + "-" + _SECRET + "-proj-scratch",
}


def _git(root, *args):
    env = {k: v for k, v in os.environ.items() if not k.startswith("GIT_")}
    subprocess.run(["git", "-C", str(root), *args], check=True, capture_output=True, env=env)


class LocalPathLeakTest(unittest.TestCase):
    """OST-181/OST-182: izlenen HİÇBİR dosya yerel (ev dizini) yol İÇEREMEZ; kullanıcı adı desen olarak yazılmaz."""

    def repo(self, files=None, add=True, init=True):
        """Geçici git deposu; `files` {göreli yol: metin|bayt}; add=True ise izlenir (index'e girer)."""
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        r = Path(tmp.name)
        if init:
            _git(r, "init", "-q")
        for rel, body in (files or {}).items():
            p = r / rel
            p.parent.mkdir(parents=True, exist_ok=True)
            if isinstance(body, bytes):
                p.write_bytes(body)
            else:
                p.write_text(body, encoding="utf-8")
            if add and init:
                _git(r, "add", "--", rel)
        return r

    def test_clean_tracked_files_are_green(self):
        r = self.repo({"README.md": "merhaba\nhttps://example.com/homepage/\n", "lib/a.dart": "var users = 1;\n"})
        self.assertEqual(cl.local_path_leaks(r), [])

    def test_each_home_path_shape_is_red_in_any_tracked_file(self):
        for name, leak in SHAPES.items():
            out = cl.local_path_leaks(self.repo({"docs/not.md": "başlık\n" + leak + "\n"}))
            self.assertEqual(len(out), 1, name)
            self.assertTrue(out[0].startswith("docs/not.md:2:"), (name, out[0]))

    def test_the_message_never_echoes_the_path(self):
        for name, leak in SHAPES.items():
            out = cl.local_path_leaks(self.repo({"x/y.txt": "a " + leak + " b\n"}))
            joined = " ".join(out)
            self.assertNotIn(_SECRET, joined, name)
            self.assertNotIn(leak, joined, name)
            self.assertIn("yerel yol", joined, name)

    def test_reports_file_line_and_count_only(self):
        body = "temiz\n" + SHAPES["unix-users"] + " ve " + SHAPES["unix-home"] + "\ntemiz\n" + SHAPES["dashed-home"] + "\n"
        out = cl.local_path_leaks(self.repo({"a/b.md": body}))
        self.assertEqual(len(out), 1)
        self.assertTrue(out[0].startswith("a/b.md:2,4: 3 yerel yol"), out[0])

    def test_every_leaking_file_is_listed_once(self):
        out = cl.local_path_leaks(self.repo({"a.md": SHAPES["unix-home"], "b/c.txt": SHAPES["dashed-users"],
                                             "d.md": "temiz"}))
        self.assertEqual(sorted(o.split(":")[0] for o in out), ["a.md", "b/c.txt"])

    def test_untracked_files_are_not_scanned_but_the_generated_licence_files_always_are(self):
        r = self.repo({"scratch.md": SHAPES["unix-users"]}, add=False)
        self.assertEqual(cl.local_path_leaks(r), [])
        r = self.repo({"sbom/ostinato.cdx.json": '{"x": "%s"}' % SHAPES["unix-users"]}, add=False)
        out = cl.local_path_leaks(r)
        self.assertTrue(out and out[0].startswith("sbom/ostinato.cdx.json:1:"), out)

    def test_rust_json_and_sbom_are_covered_too(self):
        r = self.repo({"rust/third_party_licenses.json": '{"source_path": "%s"}' % SHAPES["unix-home"],
                       "sbom/ostinato.cdx.json": '{"x": "%s"}' % SHAPES["windows-single"]})
        self.assertEqual(len(cl.local_path_leaks(r)), 2)

    def test_binary_files_are_skipped(self):
        r = self.repo({"assets/x.bin": b"\x00\x01" + SHAPES["unix-users"].encode() + b"\x00"})
        self.assertEqual(cl.local_path_leaks(r), [])

    def test_deleted_or_symlinked_tracked_paths_do_not_crash(self):
        r = self.repo({"gone.md": "x", "link.md": "y"})
        (r / "gone.md").unlink()
        (r / "link.md").unlink()
        (r / "link.md").symlink_to(r / "nowhere")
        self.assertEqual(cl.local_path_leaks(r), [])

    def test_windows_shape_is_case_insensitive(self):
        for leak in ("C:\\" + _U.lower() + "\\" + _SECRET, "D:\\" + _U.upper() + "\\" + _SECRET):
            out = cl.local_path_leaks(self.repo({"a.txt": leak + "\n"}))
            self.assertEqual(len(out), 1, leak)

    # OST-196: unix kalıbı harf duyarlılığı. Kanonik yazım (Users, home) HER ZAMAN yakalanır (eskisi gibi, gevşeme yok).
    # Kanonik olmayan yazım yalnız ev dizini KANITI varsa yakalanır: BÜYÜK HARF kök + ad bölümü, ya da herhangi
    # harf biçiminde kök + ad bölümü + tipik ev alt dizini. Web/REST yolu ikizleri (kök adı + sıradan segment) geçer.
    def test_all_caps_home_roots_are_red(self):
        for leak in ("/" + _U.upper() + "/" + _SECRET + "/x", "x /" + _H.upper() + "/" + _SECRET):
            out = cl.local_path_leaks(self.repo({"a.txt": leak + "\n"}))
            self.assertEqual(len(out), 1, leak)
            self.assertNotIn(_SECRET, " ".join(out))

    def test_any_case_root_with_a_home_subdirectory_is_red(self):
        for root in (_U.lower(), _U.title(), _H.title(), _H.upper(), _U):
            for sub in ("Library/Caches", "Documents/x", ".config/y", "Developer/z", "AppData/Local"):
                leak = "/" + root + "/" + _SECRET + "/" + sub
                out = cl.local_path_leaks(self.repo({"a.txt": leak + "\n"}))
                self.assertEqual(len(out), 1, leak)

    def test_web_path_twins_are_not_a_home_path(self):
        twins = ("GET /" + _U.lower() + "/42/orders", "https://example.com/" + _U.lower() + "/profile",
                 "route('/" + _H.title() + "/Index')", "/" + _H.title() + "/About", "see /" + _U.lower() + "/me",
                 "/" + _U.title() + "s/list", "/" + _H.upper() + "PAGE/x", "/" + _U.lower() + "/" + _SECRET,
                 "GET /" + _U.lower() + "/42/documents", "/" + _U.lower() + "/me/downloads")
        for twin in twins:
            self.assertEqual(cl.local_path_leaks(self.repo({"web.md": twin + "\n"})), [], twin)

    def test_canonical_roots_are_still_red_with_any_following_text(self):
        for leak in ("/" + _U + "/", "/" + _H + "/x", "api /" + _H + "/Index"):
            self.assertEqual(len(cl.local_path_leaks(self.repo({"a.txt": leak + "\n"}))), 1, leak)

    def test_the_message_for_case_variants_never_echoes_the_path(self):
        out = cl.local_path_leaks(self.repo({"a.txt": "/" + _U.upper() + "/" + _SECRET + "/Library\n"}))
        self.assertNotIn(_SECRET, " ".join(out))
        self.assertNotIn(_U.upper(), " ".join(out))

    def test_kebab_case_names_are_not_a_dashed_leak(self):
        r = self.repo({"lib/ui.dart": "const k = 'nav-" + _H + "-icon'; // a-" + _U + "-b\n"})
        self.assertEqual(cl.local_path_leaks(r), [])

    def test_dashed_code_after_a_separator_or_quote_is_red(self):
        for pre in ("/tmp/", "'", '"', " ", "="):
            out = cl.local_path_leaks(self.repo({"a.txt": "x" + pre + "-" + _H + "-" + _SECRET + "-p\n"}))
            self.assertEqual(len(out), 1, pre)

    def test_a_symlink_to_a_home_path_is_red(self):
        r = self.repo({"keep.md": "x"})
        (r / "ln").symlink_to("/" + _U + "/" + _SECRET + "/x")
        _git(r, "add", "--", "ln")
        out = cl.local_path_leaks(r)
        self.assertTrue(out and out[0].startswith("ln:1:"), out)
        self.assertNotIn(_SECRET, " ".join(out))

    def test_a_tracked_file_name_with_a_dashed_code_is_red_and_the_name_is_not_echoed(self):
        name = "-" + _U + "-" + _SECRET + "-proj.txt"
        out = cl.local_path_leaks(self.repo({"docs/" + name: "temiz\n"}))
        self.assertEqual(len(out), 1)
        self.assertNotIn(_SECRET, " ".join(out))
        self.assertIn("yerel yol", out[0])

    def test_a_legit_directory_named_like_a_home_root_in_a_file_name_is_not_a_name_leak(self):
        r = self.repo({"lib/" + _H + "/screen.dart": "temiz\n"})
        self.assertEqual(cl.local_path_leaks(r), [])

    def test_line_numbers_split_on_newline_only(self):
        body = "a\x0cb\u2028c\n" + SHAPES["unix-users"] + "\n"
        out = cl.local_path_leaks(self.repo({"f.txt": body}))
        self.assertTrue(out and out[0].startswith("f.txt:2:"), out)

    def test_crlf_files_are_scanned(self):
        out = cl.local_path_leaks(self.repo({"f.txt": b"a\r\n" + SHAPES["unix-home"].encode() + b"\r\n"}))
        self.assertTrue(out and out[0].startswith("f.txt:2:"), out)

    def test_a_package_id_that_embeds_a_name_is_a_known_limit(self):
        # BİLİNEN SINIR: genel desen paket kimliği içindeki adı bulamaz (belgelenmiş; muafiyet değil).
        r = self.repo({"android/app.gradle": 'applicationId "com.example.' + _SECRET + '.app"\n'})
        self.assertEqual(cl.local_path_leaks(r), [])
        self.assertIn("BİLİNEN SINIR", Path(cl.__file__).read_text(encoding="utf-8"))

    def test_a_broken_git_repository_is_red_not_silently_green(self):
        r = self.repo(init=False)
        (r / ".git").mkdir()  # geçersiz depo: `git ls-files` başarısız olur
        out = cl.local_path_leaks(r)
        self.assertTrue(out and "okunamadı" in out[0], out)

    def test_outside_a_git_repo_only_the_generated_licence_files_are_scanned(self):
        r = self.repo({"docs/x.md": SHAPES["unix-users"], "sbom/ostinato.cdx.json": SHAPES["unix-home"]}, init=False)
        out = cl.local_path_leaks(r)
        self.assertEqual([o.split(":")[0] for o in out], ["sbom/ostinato.cdx.json"])

    def test_missing_files_are_not_a_leak(self):
        self.assertEqual(cl.local_path_leaks(self.repo()), [])

    def test_the_gate_catches_itself_never(self):
        # Kapının kendi kaynağı ve bu test dosyası kendi taramasından TEMİZ çıkmalı (desen/yol parçalardan kurulu).
        here = Path(__file__).resolve()
        r = self.repo({"tools/check_licenses.py": Path(cl.__file__).read_text(encoding="utf-8"),
                       "tools/test_check_licenses.py": here.read_text(encoding="utf-8")})
        self.assertEqual(cl.local_path_leaks(r), [])

    def test_the_tracked_tree_has_no_local_path(self):
        self.assertEqual(cl.local_path_leaks(cl.ROOT), [])

    def test_the_generator_template_writes_no_path_fields(self):
        text = (cl.ROOT / "rust" / "about.json.hbs").read_text(encoding="utf-8")
        for field in ("source_path", "manifest_path", "src_path"):
            self.assertNotIn(field, text)
        for needed in ("licenses", "used_by", "crate.name", "crate.version", "text"):
            self.assertIn(needed, text)

    def test_cli_is_red_on_a_leak_even_when_everything_else_is_fresh(self):
        with tempfile.TemporaryDirectory() as d:
            (Path(d) / "pubspec.lock").write_text("a", encoding="utf-8")
            (Path(d) / "rust").mkdir()
            (Path(d) / "rust" / "third_party_licenses.json").write_text(
                '{"source_path": "%s"}' % SHAPES["unix-users"], encoding="utf-8")
            sbom = {"components": [comp("a", MIT)],
                    "metadata": {"properties": [{"name": "ostinato:input-sha256:pubspec.lock",
                                                 "value": hashlib.sha256(b"a").hexdigest()}]}}
            code, out = CliTest().run_cli(sbom, d)
        self.assertNotEqual(code, 0, out)
        self.assertIn("yerel yol", out)
        self.assertNotIn(_SECRET, out)


def cargo_comp(name, licenses=None, version="1.0.0"):
    c = {"type": "library", "name": name, "version": version, "purl": f"pkg:cargo/{name}@{version}",
         "scope": "required", "properties": [{"name": "ostinato:ecosystem", "value": "cargo"}]}
    if licenses is not None:
        c["licenses"] = licenses
    return c


class CargoPolicyTest(unittest.TestCase):
    """OST-152: Rust (Cargo) bileşenleri de AYNI politikadan geçer; lisanssız/yasak crate KIRMIZI."""

    def v(self, comps):
        return cl.violations(comps, POLICY)

    def test_licensed_permissive_crate_is_green(self):
        self.assertEqual(self.v([cargo_comp("addr2line", [{"license": {"id": "MIT"}}])]), [])

    def test_crate_without_any_license_is_red(self):
        out = self.v([cargo_comp("nolicense")])
        self.assertEqual(len(out), 1, out)
        self.assertIn("nolicense@1.0.0", out[0])

    def test_gpl_crate_is_red(self):
        out = self.v([cargo_comp("evil", [{"license": {"id": "GPL-3.0-only"}}])])
        self.assertTrue(any("yasak lisans" in x for x in out), out)

    def test_dual_license_expression_with_a_denied_alternative_is_red_without_an_exception(self):
        out = self.v([cargo_comp("r-efi", [{"expression": "MIT OR Apache-2.0 OR LGPL-2.1-or-later"}])])
        self.assertTrue(any("LGPL-2.1-or-later" in x for x in out), out)


class DenyTomlAlignmentTest(unittest.TestCase):
    """rust/deny.toml izin listesi, politikanın yasak ailesinden hiçbirini içeremez (aynı yasak aile)."""

    def test_allow_list_is_read_and_has_no_denied_family(self):
        text = (cl.ROOT / "rust" / "deny.toml").read_text(encoding="utf-8")
        allow = cl.deny_toml_allow(text)
        self.assertIn("MIT", allow)
        policy = json.loads((cl.ROOT / "tools" / "license_policy.v1.json").read_text(encoding="utf-8"))
        self.assertEqual([i for i in sorted(allow) if cl._denied(i, policy)], [])

    def test_missing_allow_list_is_an_error_not_an_empty_set(self):
        with self.assertRaises(ValueError):
            cl.deny_toml_allow("[advisories]\nyanked = 'deny'\n")


LOCK = '[[package]]\nname = "pin-project-lite"\nversion = "0.2.19"\n\n[[package]]\nname = "log"\nversion = "0.4.35"\n'


def about_json(*crates):
    return json.dumps({"licenses": [{"id": "MIT", "used_by": [{"crate": {"name": n, "version": v}}
                                                              for n, v in crates]}], "crates": []})


class RustLicensesFreshnessTest(unittest.TestCase):
    """OST-175: rust/third_party_licenses.json ↔ rust/Cargo.lock sürüm eşliği (bayat dosyada KIRMIZI)."""

    def root(self, lock, about):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        (Path(tmp.name) / "rust").mkdir()
        if lock is not None:
            (Path(tmp.name) / "rust" / "Cargo.lock").write_text(lock, encoding="utf-8")
        if about is not None:
            (Path(tmp.name) / "rust" / "third_party_licenses.json").write_text(about, encoding="utf-8")
        return tmp.name

    def test_matching_versions_are_green(self):
        self.assertEqual(cl.rust_licenses_stale(self.root(LOCK, about_json(("pin-project-lite", "0.2.19")))), [])

    def test_older_version_in_the_json_is_red_with_the_generator_hint(self):
        out = cl.rust_licenses_stale(self.root(LOCK, about_json(("pin-project-lite", "0.2.18"))))
        self.assertEqual(len(out), 1, out)
        self.assertIn("pin-project-lite", out[0])
        self.assertIn("0.2.18", out[0])
        self.assertIn("cargo about generate", out[0])

    def test_crate_absent_from_the_lock_is_red(self):
        out = cl.rust_licenses_stale(self.root(LOCK, about_json(("gone", "1.0.0"))))
        self.assertTrue(out and "gone" in out[0], out)

    def test_missing_or_unparsable_json_is_red_when_a_lock_exists(self):
        self.assertTrue(cl.rust_licenses_stale(self.root(LOCK, None)))
        self.assertTrue(cl.rust_licenses_stale(self.root(LOCK, "not json")))
        self.assertTrue(cl.rust_licenses_stale(self.root(LOCK, json.dumps({"crates": []}))))

    def test_no_rust_tree_means_nothing_to_check(self):
        with tempfile.TemporaryDirectory() as d:
            self.assertEqual(cl.rust_licenses_stale(d), [])

    def test_the_committed_file_matches_the_committed_lock(self):
        self.assertEqual(cl.rust_licenses_stale(cl.ROOT), [])

    def test_cli_is_red_on_a_stale_json_even_when_the_sbom_is_fresh(self):
        with tempfile.TemporaryDirectory() as d:
            (Path(d) / "pubspec.lock").write_text("a", encoding="utf-8")
            (Path(d) / "rust").mkdir()
            (Path(d) / "rust" / "Cargo.lock").write_text(LOCK, encoding="utf-8")
            (Path(d) / "rust" / "third_party_licenses.json").write_text(
                about_json(("pin-project-lite", "0.2.18")), encoding="utf-8")
            sbom ={"components": [comp("a", MIT)],
                    "metadata": {"properties": [{"name": "ostinato:input-sha256:pubspec.lock",
                                                 "value": hashlib.sha256(b"a").hexdigest()}]}}
            code, out = CliTest().run_cli(sbom, d)
        self.assertNotEqual(code, 0, out)
        self.assertIn("third_party_licenses.json", out)


if __name__ == "__main__":
    unittest.main()
