#!/usr/bin/env python3
"""Aralık/yazı/yarıçap token TAVANI (ratchet) — OST-108, token sistemi aşama 2.

Renk için `validate_color_tokens.py` var (aşama 1). Bu kapı kalan üç ölçeği
izler: `OstinatoSpace` (aralık), `OstinatoType` (yazı boyu), `OstinatoRadius`
(yarıçap) — `lib/app/design/ostinato_tokens.dart`.

Toplu dönüşüm bu kapının işi DEĞİL; kapı yalnız YÖN verir:
  · ham sayı sayısı > tavan  → KIRMIZI (yeni ham sayı eklendi: token kullan)
  · ham sayı sayısı < tavan  → yeşil, tavanı düşür (`--write` ile)
  · tavan dosyası yok/bozuk  → KIRMIZI (gevşeme yok)
Tavan yalnız AŞAĞI çekilir; yukarı çekmek review'da görünür bir diff'tir.

Sayılan ham sayılar (sıfır ve token ifadeleri sayılmaz):
  spacing    `EdgeInsets.*(...)` / `EdgeInsetsDirectional.*(...)` içindeki sayı
             değişmezleri + `SizedBox(width|height: N)` + `SizedBox.square(
             dimension: N)` + `spacing|runSpacing|mainAxisSpacing|
             crossAxisSpacing: N` + `Divider(height: N)` + `_gap(N)` +
             `Positioned*(left|top|right|bottom|start|end: N)` (O2-080).
             `SizedBox`/`Divider`/`Positioned*` yalnız KENDİ argümanıyla sayılır
             (içteki `hankenText(height: 1.4)` satır yüksekliğidir); değer
             iç parantezi ve satır sonuyla bütün okunur. `Positioned*`
             değerinde yarıya bölme (`/ 2`, ortalama) sayılmaz.
  typography `fontSize: N` + `hankenText/monoText(size: N)`
  radius     `BorderRadius.circular(N)` + `Radius.circular(N)` +
             `borderRadius: N` + varsayılan `borderRadius = N` (O2-080)
Kapsam dışı: `ostinato_tokens.dart` (token tanımı), yorumlar, bir `CustomPainter`
çiziminin kendi oranları (yerel adla yazılır), kutu/ikon boyu ve çizgi kalınlığı.
Kör tarayıcı: her kalıp sentetik girdide, ayrıca gerçek ağaçta en az
`MIN_TOKEN_USES` token kullanımı görülmeli.

    python3 tools/validate_layout_tokens.py            # kapı
    python3 tools/validate_layout_tokens.py --write    # tavanı bugünkü sayıya çek (yalnız düşüş)
    python3 tools/validate_layout_tokens.py --selftest
"""
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
LIB = ROOT / "lib"
CEILING = ROOT / "tools" / "layout_token_ceiling.v1.json"
CATEGORIES = ("spacing", "typography", "radius")
TOKENS_FILE = "ostinato_tokens.dart"

#: Vakum eşiği: gerçek ağaçta bu kadar ham sayı bulunmazsa tarayıcı kördür.
MIN_TOTAL = 50

NUM = re.compile(r"(?<![\w.$])\d+(?:\.\d+)?(?![\w.])")
#: Tavan 0 iken ham sayı arayan bekçi susar; ağacın okunduğunu token kullanımı
#: gösterir.
MIN_TOKEN_USES = 500
TOKEN_USE = re.compile(r"\bOstinato(?:Space|Type|Radius)\.\w+")
#: Çağrı başlangıçları; argüman metni dengeli parantezle kesilir.
PATTERNS = {
    "spacing": re.compile(r"\bEdgeInsets(?:Directional)?\.\w+\s*\("),
    "typography": re.compile(r"\b(?:hankenText|monoText)\s*\("),
    "radius": re.compile(r"\b(?:Border)?Radius\.circular\s*\("),
}
SIZEDBOX = re.compile(r"\b(?:SizedBox(?:\.square)?|(?:Vertical)?Divider)\s*\(")
POSITIONED = re.compile(r"\bPositioned(?:Directional)?(?:\.\w+)?\s*\(")
NAMED_SIDE = re.compile(r"\b(?:left|top|right|bottom|start|end):")
HALF = re.compile(r"/\s*2(?![\w.])")
GAP_CALL = re.compile(r"\b_?gap\s*\(")
NAMED_GAP = re.compile(
    r"\b(?:spacing|runSpacing|mainAxisSpacing|crossAxisSpacing):")
NAMED_RADIUS = re.compile(r"\bborderRadius\s*(?::|=(?!=))")
FONT_SIZE = re.compile(r"\bfontSize:")
NAMED_SIZE = re.compile(r"\bsize:")
NAMED_WH = re.compile(r"\b(?:width|height|dimension):")


def strip_comments(src: str) -> str:
    """Yorumlar ve metin içindeki parantezler boşaltılır (`Text(':(')`)."""
    out, i, n, q = [], 0, len(src), None
    while i < n:
        ch = src[i]
        if q:
            out.append(" " if ch in "()[]{}" else ch)
            if ch == "\\" and i + 1 < n:
                out.append(src[i + 1]); i += 2; continue
            if ch == q: q = None
            i += 1; continue
        if ch in ("'", '"'):
            q = ch; out.append(ch); i += 1; continue
        if ch == "/" and i + 1 < n and src[i + 1] == "/":
            while i < n and src[i] != "\n":
                out.append(" "); i += 1
            continue
        if ch == "/" and i + 1 < n and src[i + 1] == "*":
            while i < n and not (src[i] == "*" and i + 1 < n and src[i + 1] == "/"):
                out.append("\n" if src[i] == "\n" else " "); i += 1
            out.append("  "); i += 2; continue
        out.append(ch); i += 1
    return "".join(out)


def call_args(src: str, end: int) -> str:
    """`end` açılış parantezinin HEMEN ardı; dengeli kapanışa dek metin."""
    depth, i, n = 1, end, len(src)
    while i < n:
        if src[i] == "(":
            depth += 1
        elif src[i] == ")":
            depth -= 1
            if depth == 0:
                break
        i += 1
    return src[end:i]


def own_args(args: str) -> str:
    """Yalnız bu çağrının kendi argümanları: çocuk widget'lar boşaltılır."""
    out, depth = [], 0
    for ch in args:
        if ch in ")]}":
            depth -= 1
        out.append(ch if depth <= 0 or ch == "\n" else " ")
        if ch in "([{":
            depth += 1
    return "".join(out)


def values(name, src: str, own: bool = False):
    """`name` adlı argümanların TAM değeri: iç parantezler ve satır sonları
    dahil, kendi düzeyindeki virgüle ya da kapanışa dek. `own`: yalnız bu
    çağrının kendi argümanları aranır."""
    for m in name.finditer(own_args(src) if own else src):
        depth, i = 0, m.end()
        while i < len(src):
            if src[i] in "([{":
                depth += 1
            elif src[i] in ")]}":
                depth -= 1
            if depth < 0 or (depth == 0 and src[i] in ",;"):
                break
            i += 1
        yield src[m.end():i]


def nonzero_literals(expr: str) -> int:
    return sum(1 for m in NUM.finditer(expr) if float(m.group(0)) != 0)


def count_source(src: str) -> dict:
    src = strip_comments(src)
    c = dict.fromkeys(CATEGORIES, 0)
    for m in PATTERNS["spacing"].finditer(src):
        c["spacing"] += nonzero_literals(call_args(src, m.end()))
    for m in SIZEDBOX.finditer(src):
        for w in values(NAMED_WH, call_args(src, m.end()), own=True):
            c["spacing"] += nonzero_literals(w)
    for m in POSITIONED.finditer(src):
        for w in values(NAMED_SIDE, call_args(src, m.end()), own=True):
            # Yarıya bölme (`(kutu - öğe) / 2`) bir boşluk değeri değildir.
            c["spacing"] += nonzero_literals(HALF.sub("", w))
    for m in GAP_CALL.finditer(src):
        c["spacing"] += nonzero_literals(call_args(src, m.end()))
    for w in values(NAMED_GAP, src):
        c["spacing"] += nonzero_literals(w)
    for w in values(FONT_SIZE, src):
        c["typography"] += nonzero_literals(w)
    for m in PATTERNS["typography"].finditer(src):
        for w in values(NAMED_SIZE, call_args(src, m.end())):
            c["typography"] += nonzero_literals(w)
    for m in PATTERNS["radius"].finditer(src):
        c["radius"] += nonzero_literals(call_args(src, m.end()))
    for w in values(NAMED_RADIUS, src):
        # `Radius.circular(N)` yukarıda sayıldı; burada yalnız çıplak sayı.
        for m in reversed(list(PATTERNS["radius"].finditer(w))):
            w = w[:m.start()] + w[m.end() + len(call_args(w, m.end())):]
        c["radius"] += nonzero_literals(w)
    return c


def count_literals(lib) -> dict:
    total = dict.fromkeys(CATEGORIES, 0)
    for path in sorted(Path(lib).rglob("*.dart")):
        if path.name == TOKENS_FILE:
            continue
        for k, v in count_source(path.read_text(encoding="utf-8")).items():
            total[k] += v
    return total


SYNTHETIC = ("final a = EdgeInsets.all(12); final b = BorderRadius.circular(8); "
             "final c = TextStyle(fontSize: 14); hankenText(size: 15); "
             "SizedBox(width: 3, child: Text(s, style: hankenText(height: 1.4))); "
             "SizedBox.square(dimension: 48); Divider(height: 28); "
             "Wrap(spacing: 8); Positioned(top: 16); _gap(14); "
             "GlassCard(borderRadius: 18); G({this.borderRadius = 22});")
SYNTHETIC_COUNT = {"spacing": 7, "typography": 2, "radius": 3}


def synthetic_control():
    """Sorun listesi (boş = tarayıcı canlı)."""
    got = count_source(SYNTHETIC)
    want = SYNTHETIC_COUNT
    return [] if got == want else [f"sentetik ham sayılar yakalanmadı: {got} != {want}"]


def selftest() -> int:
    problems = synthetic_control()
    clean = count_source("final a = EdgeInsets.all(OstinatoSpace.md); "
                         "final b = BorderRadius.circular(OstinatoRadius.sm);")
    if any(clean.values()):
        problems.append(f"token kullanımı ham sayı sayıldı: {clean}")
    if problems:
        print("⛔ ÖLÜ DESEN:", *problems, sep="\n   - ")
        return 1
    print("✅ pozitif ikiz TEMİZ — ham sayı yakalandı, token sayılmadı")
    return 0


def load_ceiling(path):
    try:
        data = json.loads(Path(path).read_text(encoding="utf-8"))
        return {k: int(data[k]) for k in CATEGORIES}
    except (OSError, ValueError, KeyError, TypeError) as e:
        print(f"⛔ tavan dosyası okunamadı/bozuk ({path}): {e!r}")
        return None


def token_uses(lib) -> int:
    return sum(len(TOKEN_USE.findall(strip_comments(p.read_text(encoding="utf-8"))))
               for p in Path(lib).rglob("*.dart") if p.name != TOKENS_FILE)


def main(lib=None, ceiling_path=None, write=False) -> int:
    real_tree = lib is None or Path(lib).resolve() == LIB
    lib = LIB if lib is None else Path(lib)
    ceiling_path = CEILING if ceiling_path is None else Path(ceiling_path)
    if not lib.is_dir() or not any(lib.rglob("*.dart")):
        print(f"⛔ VAKUM: {lib}/ altında .dart yok — tarayıcı hedefi kaçırdı")
        return 1
    problems = synthetic_control()
    if problems:
        print("⛔ SENTETİK POZİTİF KONTROL:", *problems, sep="\n   - ")
        return 1
    counts = count_literals(lib)
    ceiling = load_ceiling(ceiling_path)
    if ceiling is None:
        return 1
    # Gerçek ağaç boşsa (tavan > 0 iken sayı 0) tarayıcı kör olabilir.
    if sum(ceiling.values()) >= MIN_TOTAL and sum(counts.values()) < MIN_TOTAL // 5:
        print(f"⛔ VAKUM: tavan {ceiling} iken yalnız {counts} sayıldı — tarayıcı kırık")
        return 1
    if real_tree and (uses := token_uses(LIB)) < MIN_TOKEN_USES:
        print(f"⛔ VAKUM: lib/ içinde yalnız {uses} token kullanımı görüldü "
              f"(en az {MIN_TOKEN_USES}) — tarayıcı ağacı okumuyor")
        return 1
    over = [k for k in CATEGORIES if counts[k] > ceiling[k]]
    if over:
        print("⛔ HAM SAYI TAVANI AŞILDI (yeni ham sayı eklendi):")
        for k in over:
            print(f"   - {k}: {counts[k]} > tavan {ceiling[k]} — "
                  f"`OstinatoSpace`/`OstinatoType`/`OstinatoRadius` token'ı kullan "
                  f"(lib/app/design/ostinato_tokens.dart)")
        return 1
    lower = [k for k in CATEGORIES if counts[k] < ceiling[k]]
    if write:
        new = {k: min(ceiling[k], counts[k]) for k in CATEGORIES}
        ceiling_path.write_text(json.dumps(new, indent=2) + "\n", encoding="utf-8")
        print(f"tavan yazıldı: {new}")
        return 0
    msg = (f"✅ layout token tavanı TEMİZ — ham sayı {counts} ≤ tavan {ceiling}")
    if lower:
        msg += f"\n   ℹ tavanı düşür (`--write`): {', '.join(lower)}"
    print(msg)
    return 0


if __name__ == "__main__":
    if "--selftest" in sys.argv:
        sys.exit(selftest())
    sys.exit(main(write="--write" in sys.argv))
