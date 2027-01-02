#!/usr/bin/env python3
"""Satır kapsaması tabanı (OST-117, H-8/1): lcov.info'daki oran, tabandan DÜŞERSE kırmızı.

    flutter test --coverage                       # → coverage/lcov.info
    python3 tools/check_coverage.py app coverage/lcov.info
    python3 tools/check_coverage.py ostinato_audio packages/ostinato_audio/coverage/lcov.info
    python3 tools/check_coverage.py --selftest
    # Kod silen PR (OST-147 b): taban ağacın lcov'u ile ORTAK dosya kıyası; silinen dosya hariç,
    # ortak her dosyada kapsanmayan satır (LF−LH) artmamalı (oran düşüşü yalnız silinen dosyalardan
    # ve kapsanmış kodun silinmesinden gelir; LH tek başına yanlış kırmızı verir: kapsanmış satır
    # silinince LF ve LH birlikte düşer, kapsanmayan sayı aynı kalır).
    python3 tools/check_coverage.py app coverage/lcov.info --base <ana-dal-lcov.info>

Oran = lcov'da görünen `SF:` dosyalarının (önek: hedefin `prefix`i, varsayılan `lib/`)
`LH` toplamı / `LF` toplamı. Taban `tools/coverage_floor.v1.json`dadır; bugünkü ölçümün
ALTINA inmez (Kılavuz §4 K3). Taban yükseltmek serbest, düşürmek yeni ölçüm ve Yönetim kararı ister.

Tabanı düşüren (kod silen) PR, `--base` çıktısını (ana dalın lcov'una karşı) PR açıklamasına
ekler; Yönetim kararı olmadan taban düşürülmez. `--base` henüz CI'ya bağlı değil (aday OST-153:
ana dal push koşusunun lcov'unu artefakt sakla, PR işinde indirip `--base` ile denetle).

Fail-closed: lcov yok / boş / hedefte eşleşen dosya yok → çıkış 2 (yeşil sayılmaz).
Çıkış: 0 tamam · 1 taban altı · 2 ölçülemedi.
"""
import json
import re
import subprocess
import sys
import tempfile
from pathlib import Path

from generated_files import GENERATED_FILES, generated_entry

FLOOR_FILE = Path(__file__).resolve().parent / "coverage_floor.v1.json"
DIFF_MINIMUM = 80.0  # OST-128: değişen yürütülebilir satırların kapsaması (hedefte `diff_minimum` ile artırılabilir)
_HUNK = re.compile(r"^@@ -\d+(?:,(\d+))? \+(\d+)(?:,(\d+))? @@")
# Lcov'da hiç kaydı olmayan (testlerce yüklenmemiş) dosyada koda SAYILMAYAN satırlar.
_NON_CODE = re.compile(r"^\s*(//.*|[})\];,]*|import .*|export .*|part .*|library .*)$")

# OST-225 (H-29): üretilmiş ileti kimliği haritası. Dosya yalnız const literal tutar (yürütülebilir satır yok),
# bu yüzden lcov'da hiç `SF:` kaydı olmaz ve eklenen her harita girdisi "kapsanmamış" sayılırdı. Kural DAR:
# YALNIZ bu yol, YALNIZ dosya lcov'da kaydı yokken, YALNIZ aşağıdaki iki girdi kalıbına uyan eklenen satırlar
# kod sayılmaz; kapı sayıyı çıktıya açıkça yazar. Kalıplar üreticinin (tool/build_message_ids.py) çıktı
# biçimine bağlı: kaçışlı dizge dilbilgisi, 16 onaltılık kimlik, tek satır; zincirli/sahte satır uymaz.
MSGID_MAP_PATH = "lib/app/app_message_ids.dart"
_STR = r'"(?:[^"\\$]|\\.)*"'  # kaçışsız `$` yok: Dart'ta `${…}` ifade çalıştırır; üretici `$`'ı `\$` yazar
_MAP_ENTRY = re.compile(
    rf'^\s*\({_STR},\s*{_STR}\):\s*"[0-9a-f]{{16}}",?$'                        # ("en", "tr"): "kimlik",
    rf'|^\s*"[0-9a-f]{{16}}":\s*\{{(?:{_STR}:\s*(?:\d+|{_STR})(?:,\s*{_STR}:\s*(?:\d+|{_STR}))*)?\}},?$'  # "kimlik": {...},
)


# OST-231 (H-29 ek): yalnız sabit metin taşıyan elle yazılmış dosya (örn. *_copy.dart: `static const UiCopy` ikilileri
# ve sabit listeler). Yürütülebilir satırı olmadığı için lcov'a hiç girmez. YOL LİSTESİ YOK: DOSYANIN TAMAMINA bakan
# bir izin listesi. Dosya lcov'da kaydı yokken ve HER satırı aşağıdaki sabit kalıplardan biriyse eklenen satırlar
# kod sayılmaz; tanınmayan TEK satır (final, late, get, =>, işlev/yöntem gövdesi, kurucu, çağrı parantezi, dizgede `$`,
# ...) kuralı o dosya için kapatır — kuşkuda kırmızı. Kural çıktıya her koşuda dosya adını + sayıyı yazar.
CONST_RULE_LABEL = "sabit metin dosyası"
_Q = r"""(?:'(?:[^'\\$\n]|\\[^$\n])*'|"(?:[^"\\$\n]|\\[^$\n])*")"""  # tek satırlık dizge; `$` (kaçışlı dahil) yok
_CONST_IMPORT = re.compile(r"""^(?:import|export|part)\s+(?:'[^'$\\]*'|"[^"$\\]*")(?:\s+(?:as|show|hide)\s+[\w, ]+)?;$""")
_CONST_CLASS = re.compile(r"^(?:abstract )?(?:final |base )?class [A-Za-z_]\w*\s*\{$")
_CONST_DECL = re.compile(r"^(?:static )?const (?:(?:[A-Z]\w*|int|double|bool|num)(?:<[\w, ?]+>)? )?[a-z_]\w* =(?P<frag>.+)$")
_STR_MASK = "\x01"  # maskelenmiş dizge literali; tanımlayıcı/sayı karakteri DEĞİL
_CONST_FRAGMENT_CHARS = re.compile(r"^[\s\x01\d.,:\-\[\](){}A-Za-z_]*$")

# Sabit aç/kapa satırı (kurucu onayı, 2027-01-02): `const bool ad = true|false;` yürütülmez, lcov'a hiç yazılmaz. Kural
# DAR: YALNIZ dosyanın lcov kaydı yokken, YALNIZ satır başında başlayan ve tam bu biçimde olan eklenen satır kod
# sayılmaz (ifade, başka tür, girinti, satır sonu eki → sayılır). `\r` taşıyan satır uymaz. Sayı çıktıya yazılır.
_CONST_SWITCH = re.compile(r"const bool [a-z_]\w* = (?:true|false);", re.ASCII)
SWITCH_RULE_LABEL = "sabit aç/kapa satırı"


# K-144 (3) + O2-018 (kurucu kararı §11/9, 2026-12-19): üretilmiş köprü dosyası (flutter_rust_bridge çıktısı).
# Kural DAR ve TİPLİ: yol `tools/generated_files.py` listesinde TAM eşleşir VE dosyanın (HEAD içeriği) ilk
# satırlarında o girdinin üretici başlığı var. İkisi birden tutarsa o dosyanın eklenen satırları sayılmaz; biri
# eksikse (listede olmayan sahte başlıklı el yazısı dosya, ya da listedeki yolda başlıksız içerik) dosya eskisi
# gibi sayılır. Kaynak okunamazsa kural kapalı (sayılır). Atlanan dosya ve satır sayısı HER çıktıda yazılır
# (0 olsa da). Liste coverage:ignore bekçisiyle (check_coverage_ignore.py) ortaktır (aynı modül).
_GENERATED_PATHS = frozenset(g.path for g in GENERATED_FILES)


def generated_bridge_file(path, text):
    """True ⇔ yol tipli üretilmiş listede VE dosya başında o girdinin üretici başlığı var (iki koşul birlikte)."""
    return generated_entry(path, text) is not None


_CONST_KEYWORDS = re.compile(
    # Yalnız ayrılmış sözcükler. `late/get/set/show/hide/part/static/await…` Dart'ta tanımlayıcı olabilir (sabit adı
    # `late` gibi); tek başına bir ifade kurmazlar — bildirim olarak (`late String x;`, `get`) satır başında DECL'de ve
    # yan yana kuralıyla (`\w\s+\w`) zaten reddedilir.
    r"\b(?:if|else|for|while|do|in|is|as|new|throw|return|switch|case|default|var|final|void|this|super|try|"
    r"catch|with|extends|enum|class|assert|break|continue|rethrow)\b")


def _const_fragment_depth(frag, depth, prev=""):
    """Sabit başlatıcı parçası ('static const … = <parça>' ya da iç satır) tanınırsa (yeni derinlik, son simge), yoksa None.

    Tanınan: dizge literalleri (tek satır, `$` yok), sayılar, tanımlayıcılar/yayma (`...ad`), `true/false/null`,
    virgül/iki nokta, parantez/köşeli/süslü kümeler, satır sonu `// yorum`. Çağrı parantezi (`ad(`), `=>`, `+`, `?`,
    `<`, `>`, `;` (yalnız en sonda ve yalnız derinlik 0'a inerken), `..`, ham/üç tırnaklı dizge TANINMAZ."""
    masked = re.sub(_Q, _STR_MASK, frag)
    masked = masked.split("//", 1)[0].rstrip()  # dizgeler maskelendi: kalan `//` gerçek satır sonu yorumu
    ends = masked.endswith(";")
    if ends:
        masked = masked[:-1].rstrip()
    masked = re.sub(r"\bconst\b", " ", masked)
    if re.search(r"\.\.\.(?![A-Za-z_])", masked):  # yayma yalnız bir tanımlayıcıyla
        return None
    masked = masked.replace("...", " ")
    if not _CONST_FRAGMENT_CHARS.match(masked) or ".." in masked:
        return None
    if re.search(r"[\w\x01)\]}]\s*[(\[{]", masked):  # çağrı `ad(`, zincirleme `)(`, dizin `ad[`, `ad {`
        return None
    if re.search(r"(?<![\w])\.|\.(?![\w])", masked):  # yalnız sayı noktası (`1.5`); başı/sonu açık nokta yok
        return None
    if re.search(r"[A-Za-z_]\w*\s*\.|\b0[xXbB]", masked):  # `a.b` üye erişimi ve onaltılık/ikili sayı da tanınmaz
        return None
    if re.search(r"-(?!\d)", masked):
        return None
    if re.search(r"\w\s+\w|\x01\s*\w|\w\s*\x01|\x01\x01", masked):  # yan yana ifade/bildirim, ham/üç tırnaklı dizge
        return None
    if _CONST_KEYWORDS.search(masked):  # `if`, `is`, `await`, `while`… tek başına satırda bile tanınmaz
        return None
    core = masked.strip()
    if core:
        # SATIRLAR ARASI geçiş: önceki satır bir ifadeyi açık bırakmışsa (tanımlayıcı/sayı/dizge/kapanışla bitiyor) bu
        # satır yalnız kapanışla başlayabilir (ya da dizge ardından dizge); `(`/`[`/`{` ile ya da tanımlayıcıyla
        # başlayan satır önceki satırın devamı (çağrı/dizin/koleksiyon-if) olabilir → TANINMAZ.
        if prev and prev not in ",:([{" and core[0] not in ")]}" and not (prev == "\x01" and core[0] == "\x01"):
            return None
        prev = core[-1]
    for ch in masked:
        if ch in "([{":
            depth += 1
        elif ch in ")]}":
            depth -= 1
            if depth < 0:
                return None
    if ends != (depth == 0):  # `;` yalnız derinlik 0'a inen son satırda; derinlik 0'da `;` şart
        return None
    return depth, prev


def const_text_file(text):
    """True ⇔ dosyanın HER satırı tanınan sabit kalıp (boş, yorum, import, sınıf başlığı/kapanışı, `static const`
    bildirimi ve başlatıcı satırları) ve dosyada en az bir `const` bildirimi var; tek tanınmayan satır → False."""
    if "\r" in text:  # Dart `\r`'yi satır sonu sayar, burada satır bölme saymaz → yorum arkasına kod gizlenebilir
        return False
    depth = classes = decls = 0
    prev = ""
    for raw in text.split("\n"):
        s = raw.strip()
        if depth > 0:
            if not s or s.startswith("//"):
                continue
            got = _const_fragment_depth(s, depth, prev)
            if got is None:
                return False
            depth, prev = got
            continue
        if not s or s.startswith("//") or _CONST_IMPORT.match(s):
            continue
        if _CONST_CLASS.match(s):
            if classes > 0:  # iç içe sınıf tanınmaz
                return False
            classes += 1
            continue
        if s == "}" and classes > 0:
            classes -= 1
            continue
        m = _CONST_DECL.match(s)
        if not m or (classes > 0 and not s.startswith("static ")):
            return False
        got = _const_fragment_depth(m.group("frag"), 0, "")
        if got is None:
            return False
        depth, prev = got
        decls += 1
    return depth == 0 and classes == 0 and decls > 0


def git_show_head(path):
    """`git show HEAD:<path>` metni; yoksa/başarısızsa None (kural kapalı = eski fail-closed davranış)."""
    try:
        # text=True: evrensel satır sonu (`\r`/`\r\n` → `\n`), yani yorum arkasına gizlenen yalın `\r` yeni satır olur
        # ve tanınmayan satır olarak kuralı kapatır; UTF-8 dışı bayt çökertmez (errors=replace → kod karakteri tanınmaz).
        r = subprocess.run(["git", "show", f"HEAD:{path}"], capture_output=True, text=True,
                           encoding="utf-8", errors="replace", check=False)
    except OSError:
        return None
    return r.stdout if r.returncode == 0 else None


def lcov_damage(text, need_lines=False):
    """Bozuk ya da kesilmiş lcov için neden metni; sağlamsa None (O2-100). Değer yankılamaz.

    Kesik dosya eksik satırla ölçülüp yanlış oran verirdi. Her SF kaydı `end_of_record` ile kapanmalı, sayılar
    okunabilmeli ve kayıtta DA satırı varsa LF/LH onlarla tutmalı. Tam kayıt sınırından kesik dosya buradan
    ANLAŞILMAZ; onu kapsama tabanı ve değişen satır kuralı ("lcov kaydı yok") yakalar.
    `need_lines`: LF > 0 olan kayıt DA satırlarını da taşımalı (parça birleştirme toplamı DA'dan hesaplar)."""
    if "\ufffd" in text:
        return "UTF-8 metin değil"
    is_open, hits, totals = False, [], {}
    for no, raw in enumerate(text.splitlines(), 1):
        line = raw.strip()
        if line.startswith("SF:"):
            if not line[3:].strip():
                return f"satır {no}: SF kaydında dosya adı yok"
            if is_open:
                return f"satır {no}: önceki kayıt end_of_record ile kapanmamış"
            is_open, hits, totals = True, [], {}
        elif line.startswith(("DA:", "LF:", "LH:", "end_of_record")):
            if not is_open:
                return f"satır {no}: SF kaydı açılmadan veri satırı"
            if line.startswith("DA:"):
                if not re.fullmatch(r"[0-9]{1,15},[0-9]{1,15}(,.*)?", line[3:]):
                    return f"satır {no}: DA satırı okunamıyor"
                hits.append(int(line[3:].split(",")[1]))
            elif line.startswith("L"):
                if not re.fullmatch(r"[0-9]{1,15}", line[3:]):
                    return f"satır {no}: {line[:2]} sayısı okunamıyor"
                totals[line[:2]] = int(line[3:])
            else:
                if set(totals) != {"LF", "LH"}:
                    return f"satır {no}: kayıtta LF ya da LH yok"
                if totals["LH"] > totals["LF"]:
                    return f"satır {no}: LH, LF'den büyük"
                if need_lines and totals["LF"] and not hits:
                    return f"satır {no}: kayıtta DA satırı yok"
                if hits and (totals["LF"], totals["LH"]) != (len(hits), sum(1 for h in hits if h > 0)):
                    return f"satır {no}: LF/LH toplamı DA satırlarıyla tutmuyor"
                is_open = False
    return "son kayıt end_of_record ile bitmiyor (dosya kesilmiş)" if is_open else None


def parse_lcov(text):
    """{SF: [LF, LH]} — aynı dosya birden çok kayıtta gelirse toplanır."""
    files = {}
    cur = None
    for raw in text.splitlines():
        line = raw.strip()
        if line.startswith("SF:"):
            cur = line[3:]
            files.setdefault(cur, [0, 0])
        elif line.startswith("LF:") and cur is not None:
            files[cur][0] += int(line[3:])
        elif line.startswith("LH:") and cur is not None:
            files[cur][1] += int(line[3:])
        elif line == "end_of_record":
            cur = None
    return files


def percent(files, prefix):
    sel = {k: v for k, v in files.items() if k.startswith(prefix)}
    lf = sum(v[0] for v in sel.values())
    lh = sum(v[1] for v in sel.values())
    if not sel or lf == 0:
        return None, 0, 0, 0
    return 100.0 * lh / lf, lh, lf, len(sel)


def check(name, lcov_text, targets):
    """(çıkış_kodu, mesaj) — saf işlev."""
    if name not in targets:
        return 2, f"⛔ bilinmeyen hedef {name!r}; tanımlılar: {sorted(targets)}"
    spec = targets[name]
    pct, lh, lf, n = percent(parse_lcov(lcov_text), spec.get("prefix", "lib/"))
    if pct is None:
        return 2, (f"⛔ {name}: lcov'da {spec.get('prefix', 'lib/')!r} önekli satır yok — "
                   f"ölçülemedi (boş/yanlış dosya yeşil SAYILMAZ)")
    floor = float(spec["floor"])
    # OST-128: paket asgarisi (taban kuralının ÜSTÜNE eklenir; taban gevşemez). Alan yoksa uygulanmaz.
    minimum = spec.get("minimum")
    if minimum is not None and pct + 1e-9 < float(minimum):
        return 1, (f"⛔ {name}: kapsama %{pct:.2f} < paket asgarisi %{float(minimum):.2f} "
                   f"({lh}/{lf} satır, {n} dosya) — asgari altı")
    # Taban 0,1 hassasiyetinde yazılır; ölçüm aşağı yuvarlanmış tabana karşı karşılaştırılır.
    if pct + 1e-9 < floor:
        return 1, (f"⛔ {name}: kapsama %{pct:.2f} < taban %{floor:.2f} "
                   f"({lh}/{lf} satır, {n} dosya) — gerileme")
    return 0, (f"✅ {name}: kapsama %{pct:.2f} ≥ taban %{floor:.2f} ({lh}/{lf} satır, {n} dosya)")


def common_loss(base_text, new_text, prefix):
    """(çıkış_kodu, mesaj, ihlaller) — OST-147 (b): ORTAK dosyalarda kapsanmayan satır artmaz.

    `base_text` taban ağacın (kodu silmeden önceki ana dal) lcov'u, `new_text` PR'ınki.
    Ortak = iki lcov'da da `SF:` olan, `prefix` önekli dosya; silinen (yalnız tabanda) ve yeni
    (yalnız PR'da) dosya sayılmaz. DOSYA BAŞINA karşılaştırılır: birinde azalma başkasındaki
    artışı örtmez. Ölçüt kapsanmayan satır U = LF − LH (LH değil): ortak dosyada kapsanmış kod
    silinirse LF ve LH birlikte düşer, U aynı kalır → kayıp DEĞİL (yeşil); bir satırın kapsaması
    kaybolursa (LF aynı, LH −1) U +1 → KIRMIZI. İhlal: [(dosya, base_U, new_U)].
    Fail-closed: taban boş ya da ortak dosya yok → 2 (kıyaslanamayan yeşil SAYILMAZ).
    """
    base = {k: v for k, v in parse_lcov(base_text).items() if k.startswith(prefix)}
    new = {k: v for k, v in parse_lcov(new_text).items() if k.startswith(prefix)}
    common = sorted(set(base) & set(new))
    if not base or not common:
        return 2, (f"⛔ ortak dosya kıyası: taban lcov'unda {prefix!r} önekli dosya "
                   f"{len(base)}, ortak {len(common)} — kıyaslanamadı"), []

    def uncovered(v):
        return v[0] - v[1]

    bad = [(f, uncovered(base[f]), uncovered(new[f])) for f in common
           if uncovered(new[f]) > uncovered(base[f])]
    deleted = len(set(base) - set(new))
    if bad:
        lines = "; ".join(f"{f} kapsanmayan {b}→{n}" for f, b, n in bad[:10])
        more = f" (+{len(bad) - 10} dosya daha)" if len(bad) > 10 else ""
        return 1, (f"⛔ ortak dosyalarda kapsanmayan satır arttı: {len(bad)}/{len(common)} dosya — "
                   f"{lines}{more}"), bad
    return 0, (f"✅ ortak dosyalarda kapsanmayan satır artmadı ({len(common)} ortak dosya, "
               f"{deleted} silinen dosya hariç)"), []


def parse_da(text):
    """{SF: {satır: isabet}} — kaydı olan dosya DA'sız olsa da anahtar olur (dosya 'bilinir')."""
    files = {}
    cur = None
    for raw in text.splitlines():
        line = raw.strip()
        if line.startswith("SF:"):
            cur = files.setdefault(line[3:], {})
        elif line.startswith("DA:") and cur is not None:
            n, _, hits = line[3:].partition(",")
            hits = hits.split(",")[0]
            cur[int(n)] = cur.get(int(n), 0) + int(hits)
        elif line == "end_of_record":
            cur = None
    return files


def parse_diff(text):
    """{yol: [(satır_no, içerik)]} — `git diff -U0` çıktısındaki EKLENEN satırlar (silinenler yok)."""
    # Satır yalnız `\n` ile biter: `splitlines` yalın `\r`'de de böler, `+` imi kalmayan arka parça (kod) düşerdi.
    out, path, lines, i = {}, None, text.split("\n"), 0
    while i < len(lines):
        ln = lines[i]
        i += 1
        if ln.startswith("+++ "):
            tgt = ln[4:].strip()
            if tgt.startswith('"b/') and tgt.endswith('"'):  # git özel karakterli yolu tırnaklar
                tgt = tgt[1:-1]
            path = tgt[2:] if tgt.startswith("b/") else None  # /dev/null → silinen dosya
            continue
        m = _HUNK.match(ln)
        if not m or path is None:
            continue
        rem_del = int(m.group(1)) if m.group(1) is not None else 1
        start = int(m.group(2))
        rem_add = int(m.group(3)) if m.group(3) is not None else 1
        no = start
        while (rem_del or rem_add) and i < len(lines):
            body = lines[i]
            i += 1
            if body.startswith("-") and rem_del:
                rem_del -= 1
            elif body.startswith("+") and rem_add:
                out.setdefault(path, []).append((no, body[1:]))
                no += 1
                rem_add -= 1
    return out


def parse_diff_added(text):
    return {p: [n for n, _ in v] for p, v in parse_diff(text).items()}


def diff_coverage(lcov_text, diff_text, prefix, root, minimum, source=None):
    """(çıkış_kodu, mesaj) — OST-128: DEĞİŞEN (eklenen) yürütülebilir satırların kapsaması ≥ minimum.

    Yürütülebilir = lcov'da `DA:` kaydı olan satır; diff'te eklenip DA'sı olmayan satır (yorum, `}`,
    bildirim) sayılmaz. Lcov'da hiç kaydı olmayan dosya (hiçbir test yüklememiş; yeni dosya):
    boş/yorum/`}`/import dışındaki eklenen satırlar KAPSANMAMIŞ sayılır (sessiz yeşil yok).
    Yalnız `<root>/<prefix>` altındaki `.dart` dosyaları sayılır; test/ ve başka paket yok sayılır.
    OST-225 (H-29): `MSGID_MAP_PATH` lcov'da kaydı yokken iki harita girdisi kalıbına uyan eklenen satırlar
    kod sayılmaz ve mesajda "app_message_ids.dart: N harita satırı kod sayılmadı" diye açıkça yazılır.
    OST-231 (H-29 ek): `source(yol)` dosyanın TAMAMINI (HEAD içeriği) verirse ve `const_text_file` onu tamamen
    sabit metin olarak tanırsa, lcov'da kaydı olmayan o dosyada eklenen satırlar kod sayılmaz ve mesaja
    "sabit metin dosyası <yol>: N satır kod sayılmadı" yazılır. `source` yok/None dönerse kural kapalı.
    Lcov'da kaydı olmayan dosyada `const bool ad = true|false;` biçimindeki eklenen satır da kod sayılmaz
    (`_CONST_SWITCH`); mesaj dosya adını ve sayıyı yazar."""
    da = parse_da(lcov_text)
    base = "" if root in (".", "") else root.rstrip("/") + "/"
    cov = tot = 0
    rows = []
    skipped_map = 0
    const_files = []  # (yol, sayılmayan satır) — kuralın uygulandığı dosyalar
    bridge_files = []  # (yol, sayılmayan satır) — K-144 (3) üretilmiş köprü kuralı
    switch_files = []  # (yol, sayılmayan satır) — sabit aç/kapa satırı kuralı

    for path, added in sorted(parse_diff(diff_text).items()):
        if not path.startswith(base) or not path.endswith(".dart"):
            continue
        rel = path[len(base):]
        if not rel.startswith(prefix):
            continue
        if source is not None and path in _GENERATED_PATHS and generated_bridge_file(path, source(path)):
            n = (sum(1 for ln, _ in added if ln in da[rel]) if rel in da
                 else sum(1 for _, body in added if not _NON_CODE.match(body)))
            bridge_files.append((path, n))
            continue
        if rel in da:
            code_lines = [(n, da[rel][n] > 0) for n, _ in added if n in da[rel]]
        else:
            if path == MSGID_MAP_PATH:
                entries = [n for n, body in added if _MAP_ENTRY.match(body)]
                skipped_map += len(entries)
                skip = set(entries)
                added = [(n, body) for n, body in added if n not in skip]
            elif source is not None:
                whole = source(path)
                if whole is not None and const_text_file(whole):
                    const_files.append((path, sum(1 for _, body in added if not _NON_CODE.match(body))))
                    added = []
            switches = {n for n, body in added if _CONST_SWITCH.fullmatch(body)}
            if switches:
                switch_files.append((path, len(switches)))
                added = [(n, body) for n, body in added if n not in switches]
            code_lines = [(n, False) for n, body in added if not _NON_CODE.match(body)]
        if not code_lines:
            continue
        c = sum(1 for _, hit in code_lines if hit)
        cov, tot = cov + c, tot + len(code_lines)
        miss = [n for n, hit in code_lines if not hit]
        rows.append((path, c, len(code_lines), miss, rel not in da))
    # Sessiz geçiş yok: sayılmayan harita satırları her çıktıda (yeşil ya da kırmızı) açıkça yazılır.
    note = (f" · {Path(MSGID_MAP_PATH).name}: {skipped_map} harita satırı kod sayılmadı"
            if skipped_map else "")
    note += "".join(f" · {CONST_RULE_LABEL} {p}: {n} satır kod sayılmadı" for p, n in const_files)
    note += "".join(f" · {SWITCH_RULE_LABEL} {p}: {n} satır kod sayılmadı" for p, n in switch_files)
    # K-144 (3): her çıktıda, 0 olsa da.
    note += (f" · üretilmiş köprü: {len(bridge_files)} dosya, {sum(n for _, n in bridge_files)} satır sayılmadı"
             + (" [" + ", ".join(f"{p} {n}" for p, n in bridge_files) + "]" if bridge_files else ""))
    if tot == 0:
        return 0, f"✅ değişen yürütülebilir satır yok — değişen satır kapsaması uygulanmadı{note}"
    pct = 100.0 * cov / tot
    if pct + 1e-9 < minimum:
        worst = "; ".join(
            f"{p} {c}/{t}{' (lcov kaydı yok)' if nolcov else ''} kapsanmayan satır {m[:8]}"
            for p, c, t, m, nolcov in rows if c < t)
        return 1, (f"⛔ değişen satır kapsaması %{pct:.2f} < %{minimum:.2f} ({cov}/{tot} satır) — {worst}{note}")
    return 0, (f"✅ değişen satır kapsaması %{pct:.2f} ≥ %{minimum:.2f} "
               f"({cov}/{tot} satır, {len(rows)} dosya){note}")


def git_diff(ref, path):
    """`git diff -U0 <ref>...HEAD -- <path>` metni; git/ref başarısızsa None (fail-closed: 2)."""
    try:
        # Önekler ve yol alıntılama SABİTLENİR: kullanıcının git ayarı (diff.noprefix, mnemonicPrefix,
        # core.quotePath) çıktıyı değiştirip dosyaları sessizce atlatamasın (yerelde yeşil sızıntısı).
        r = subprocess.run(["git", "-c", "core.quotePath=false", "diff", "-U0", "--no-color", "--no-ext-diff",
                            "--src-prefix=a/", "--dst-prefix=b/", f"{ref}...HEAD", "--", path],
                           capture_output=True, check=False)
    except OSError:
        return None
    # Bayt olarak okunup çözülür: metin kipi yalın `\r`'yi `\n` yapar ve satırın arka parçası kapıdan kaçardı.
    return r.stdout.decode("utf-8", errors="replace") if r.returncode == 0 else None


def load_targets(path=None):
    return json.loads(Path(path or FLOOR_FILE).read_text(encoding="utf-8"))["targets"]


def selftest():
    targets = {"t": {"floor": 80.0, "prefix": "lib/"}}
    ok = "SF:lib/a.dart\nLF:10\nLH:9\nend_of_record\nSF:lib/b.dart\nLF:10\nLH:7\nend_of_record\n"  # 80,0
    low = "SF:lib/a.dart\nLF:10\nLH:9\nend_of_record\nSF:lib/b.dart\nLF:10\nLH:6\nend_of_record\n"  # 75,0
    other = "SF:test/x.dart\nLF:10\nLH:10\nend_of_record\n"
    cases = [
        ("tam tabanda geçer", ok, 0),
        ("tabanın altı kırmızı", low, 1),
        ("başka önek ölçülemedi", other, 2),
        ("boş lcov ölçülemedi", "", 2),
        ("LF=0 ölçülemedi", "SF:lib/a.dart\nLF:0\nLH:0\nend_of_record\n", 2),
    ]
    bad = []
    for ad, text, want in cases:
        got, _ = check("t", text, targets)
        if got != want:
            bad.append(f"{ad}: {got} ≠ {want}")
    if check("yok", ok, targets)[0] != 2:
        bad.append("bilinmeyen hedef 2 vermedi")
    with tempfile.TemporaryDirectory() as d:
        f = Path(d) / "floor.json"
        f.write_text(json.dumps({"targets": targets}), encoding="utf-8")
        if load_targets(f) != targets:
            bad.append("taban dosyası okunamadı")
    if bad:
        print("⛔ öz-test:", *bad, sep="\n  - ")
        return 1
    print("✅ check_coverage öz-testi: eşit=geçer, altı=kırmızı, ölçülemedi=2 (fail-closed)")
    return 0


def main(argv):
    if argv[1:] == ["--selftest"]:
        return selftest()
    base = None
    diff_ref = None
    args = argv[1:]
    while len(args) >= 4 and args[2] in ("--base", "--diff"):
        if args[2] == "--base":
            base = Path(args[3])
        else:
            diff_ref = args[3]
        args = args[:2] + args[4:]
    if len(args) != 2:
        print(__doc__)
        return 2
    name, lcov = args[0], Path(args[1])
    if not lcov.is_file():
        print(f"⛔ {name}: {lcov} yok — kapsama ölçülmedi")
        return 2
    targets = load_targets()
    new_text = lcov.read_text(encoding="utf-8", errors="replace")
    damage = lcov_damage(new_text)
    if damage:
        print(f"⛔ {name}: lcov dosyası bozuk: {damage} — kapsama ölçülmedi, yeşil SAYILMAZ")
        return 2
    code, msg = check(name, new_text, targets)
    print(msg)
    if diff_ref is not None and name in targets:
        spec = targets[name]
        root = spec.get("root", ".")
        if not Path(root).is_dir():  # yanlış kök hiçbir dosyayla eşleşmez = sessiz yeşil; fail-closed
            print(f"⛔ {name}: hedefin `root` yolu {root!r} bir dizin değil — değişen satır kapsaması "
                  f"ölçülemedi (depo kökünden koş), yeşil SAYILMAZ")
            return 2
        text = git_diff(diff_ref, root)
        if text is None:
            print(f"⛔ {name}: `git diff {diff_ref}...HEAD` alınamadı (taban bulunamadı / sığ klon) — "
                  f"değişen satır kapsaması ölçülemedi, yeşil SAYILMAZ")
            return 2
        dcode, dmsg = diff_coverage(new_text, text, spec.get("prefix", "lib/"), root,
                                    float(spec.get("diff_minimum", DIFF_MINIMUM)), source=git_show_head)
        print(dmsg)
        code = 2 if 2 in (code, dcode) else max(code, dcode)
    if base is None:
        return code
    if name not in targets:  # check() zaten 2 verdi
        return code
    if not base.is_file():
        print(f"⛔ {name}: taban lcov'u {base} yok — ortak dosya kıyası yapılamadı")
        return 2
    code2, msg2, _ = common_loss(base.read_text(encoding="utf-8", errors="replace"), new_text,
                                 targets[name].get("prefix", "lib/"))
    print(msg2)
    return max(code, code2) if 2 not in (code, code2) else 2


if __name__ == "__main__":
    sys.exit(main(sys.argv))
