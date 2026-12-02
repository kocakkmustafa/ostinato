"""OST-142: yüzey bekçisi hız düzeltmesi — ESKİ algoritmayla AYNI karar + büyük girdide doğrusal süre.

Eski (ikinci dereceli) sürümler aşağıda birebir kopyadır (`_ref_*`); yeni kod her konumda aynı
cevabı vermelidir (rastgele + gerçek dosyalar), ve ~1,5 MB'lık yapay kaynakta saniyeler içinde bitmelidir
(eski hâl aynı girdide saatlerce sürerdi).
"""
import random
import re
import time
import unittest
from pathlib import Path

import surface_context as sc

ROOT = Path(__file__).resolve().parent.parent


# ── ESKİ sürümler (OST-142 öncesi, birebir) ──────────────────────────────────
def _ref_block(source, position):
    stack, i = [], 0
    while i < position:
        if source[i] in "'\"":
            i = sc._string(source, i)[0]
            continue
        if source[i] == '{':
            stack.append(i)
        elif source[i] == '}' and stack:
            stack.pop()
        i += 1
    if not stack:
        return 0, len(source)
    opening = stack[-1]
    spans = sc.arguments(source, opening)
    return opening, spans[-1][1] + 1 if spans else position


def _ref_condition_start(source, start):
    before = source[:start].rstrip()
    if not before or before[-1] in '(,:{[' or re.search(r'\breturn$', before):
        return True
    if before.endswith('=>'):
        return True
    return before.endswith('=') and not before.endswith(('==', '!=', '<=', '>='))


def _ref_line(source, position):
    return source.count('\n', 0, position) + 1


def _ref_dart_literals(source):
    tokens, i = [], 0
    while i < len(source):
        if source[i] in "'\"":
            end, value, nested = sc._string(source, i)
            tokens.append((i, end, value))
            tokens += nested
            i = end
        else:
            i += 1
    return sorted(tokens)


TOKENS = ['{', '}', '(', ')', ',', '"', "'", 'a', 'x', '\n', ' ', '  ', 'return', '.', '=', '=>',
          '$', '\\', '${', '}', '{', ';', '?', ':', 'r', '==']


def _random_sources(count, seed, max_len=70):
    rng = random.Random(seed)
    for _ in range(count):
        yield ''.join(rng.choice(TOKENS) for _ in range(rng.randint(0, max_len)))


class EquivalenceTests(unittest.TestCase):
    def test_block_matches_the_old_scan_at_every_position(self):
        for src in _random_sources(400, 142):
            for pos in range(len(src) + 1):
                self.assertEqual(sc._block(src, pos), _ref_block(src, pos), (src, pos))

    def test_condition_start_matches_the_old_prefix_slice(self):
        extra = ['', ' ', '\n\n  ', 'x' * 80 + 'return ', 'return', ' return', 'xreturn ', '=' + ' ' * 90,
                 'a ' + ' ' * 200 + '==', '(' + '\n' * 70]
        for src in list(_random_sources(300, 7)) + extra:
            for pos in range(len(src) + 1):
                self.assertEqual(sc._condition_start(src, pos), _ref_condition_start(src, pos), (src, pos))

    def test_pair_ranges_method_dot_check_unchanged(self):
        src = "x.text('a', 'b');\n  text('c', 'd');\n"
        # `x.text(` is a method of another object, not the dispatcher: skipped, the bare call kept.
        self.assertEqual(len(sc.pair_ranges(src, 'text', 1)), 1)

    def test_line_numbers_match_count(self):
        for src in _random_sources(200, 99, max_len=120):
            line = sc.line_numbers(src)
            for pos in range(len(src) + 1):
                self.assertEqual(line(pos), _ref_line(src, pos), (src, pos))

    def test_dart_literals_cache_matches_and_hands_out_fresh_lists(self):
        for src in _random_sources(300, 5, max_len=90):
            got = sc.dart_literals(src)
            self.assertEqual(got, _ref_dart_literals(src), src)
            self.assertIsNot(got, sc.dart_literals(src))  # sahip olunan kopya, paylaşılan liste değil
            got.append('mutated')
            self.assertEqual(sc.dart_literals(src), _ref_dart_literals(src), src)

    def test_real_files_block_and_lines_match(self):
        files = sorted(p for p in (ROOT / 'lib' / 'app').glob('*.dart') if 1_500 < p.stat().st_size < 40_000)[:4]
        self.assertTrue(files)
        for path in files:
            src = path.read_text(encoding='utf-8')
            line = sc.line_numbers(src)
            for pos in range(0, len(src) + 1, 11):
                self.assertEqual(sc._block(src, pos), _ref_block(src, pos), (path.name, pos))
                self.assertEqual(line(pos), _ref_line(src, pos), (path.name, pos))


class ScalingTests(unittest.TestCase):
    def test_block_and_lines_are_fast_on_a_megabyte_scale_source(self):
        # ~1,5 MB, iç içe süslü parantezli satırlar (eski `_block` her sorguda baştan taradı).
        body = ''.join(f"  if (a{i}) {{ final v{i} = locale == 'tr' ? 'x{i}' : 'y{i}'; }}\n"
                       for i in range(24_000))
        src = "class A {\n  void f() {\n" + body + "  }\n}\n"
        self.assertGreater(len(src), 1_300_000)
        t0 = time.process_time()  # CPU süresi: yüklü koşucuda duvar saati şişmez
        line = sc.line_numbers(src)
        for k in range(0, len(src), len(src) // 3000):
            sc._block(src, k)
            line(k)
            sc._condition_start(src, k)
        self.assertLess(time.process_time() - t0, 15.0)

    def test_message_id_scale_is_linear_enough(self):
        # İki katı girdi ≈ iki kat süre (ikinci derece olsaydı ≈ dört kat): kaba doğrusallık denetimi.
        def timed(n):
            src = ''.join(f"  if (a{i}) {{ g(); }}\n" for i in range(n))
            t0 = time.process_time()
            line = sc.line_numbers(src)
            for k in range(0, len(src), max(1, len(src) // 2000)):
                sc._block(src, k)
                line(k)
            return time.process_time() - t0
        timed(2000)  # ısınma
        small, big = timed(20_000), timed(80_000)
        self.assertLess(big, max(0.5, small * 12))  # 4× girdi: doğrusal ≈ 4×, ikinci derece ≈ 16×


if __name__ == '__main__':
    unittest.main()
