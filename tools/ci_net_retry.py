#!/usr/bin/env python3
"""OST-267 — CI'da paket sunucusu hatası (429/5xx/zaman aşımı) için sınırlı yeniden deneme sarmalayıcısı.

    python3 tools/ci_net_retry.py -- <komut…>

YALNIZ salt bağımlılık çözme adımında kullanılır (`ciResolveAll`); derleme ve test komutu ASLA sarılmaz
(tools/check_workflow_hardening.py kural 10 + tools/check_android_unit_results.py bunu her koşuda denetler).

Karar, BAŞARISIZ denemenin kendi çıktısına bakar:
  * izin listesi (HTTP 429, 5xx, bağlantı/okuma zaman aşımı, `Could not GET|HEAD|resolve` ve kalıcı 4xx durumu YOK)
    VARSA ve
  * test/derleme işareti (`N tests completed, M failed`, `There were failing tests`, `Compilation error`,
    `e: …` Kotlin derleyici satırı, `: error:` Java/Swift/C satırı, `… FAILED` test satırı) YOKSA
  → yeniden dener. Aksi hâlde İLK başarısız çıkış koduyla çıkar (kırmızı kırmızı kalır).
En çok MAX_RETRIES (2) ek deneme (toplam 3), 20 sn / 60 sn bekleme. Her yeniden deneme `::warning` + neden satırı yazar;
ilk 429 günlükte KALIR. Çıkış kodu SON denemeninkidir (zaman aşımı: 124, komut yok: 127).
"""
import re
import subprocess
import sys
import time

MAX_RETRIES = 2
DELAYS = (20, 60)
#: Bir denemenin üst süresi (sn): takılan bir indirme işi sonsuza dek bekletmez (işin kendi zaman aşımı 18 dk).
ATTEMPT_TIMEOUT = 420

#: Test/derleme kırmızısı işaretleri: BİRİ varsa yeniden deneme YASAK (429 aynı çıktıda olsa bile).
_VETO = (
    re.compile(r"\d+ tests? completed, \d+ failed", re.I),
    re.compile(r"There were failing tests", re.I),
    re.compile(r"Compilation error", re.I),
    re.compile(r"(?m)^\s*e: "),
    re.compile(r":\s*error:", re.I),
    # `Sınıf > test FAILED` (Gradle test günlüğü); Gradle'ın kendi `> Task :x FAILED` satırı test sayılmaz
    # (ön-çözme görevi 429'da bu satırı da yazar).
    re.compile(r"(?m)^(?!\s*> Task )\s*\S.*\bFAILED\s*$"),
    re.compile(r"\bCompilation failed\b", re.I),
)
#: Ağ belirtisi: yalnız bunlar yeniden denenebilir.
_NET = (
    (re.compile(r"status code (429)\b"), "HTTP 429 (istek sınırı)"),
    (re.compile(r"status code (5\d\d)\b"), "HTTP 5xx (sunucu hatası)"),
    (re.compile(r"HTTP response code: (429|5\d\d)\b"), "HTTP 429/5xx (sarmalayıcı indirmesi)"),
    (re.compile(r"(?:Read|Connect|Connection) timed out|SocketTimeoutException|ConnectException|"
                r"connect timed out|Connection reset|UnknownHostException|Remote host terminated", re.I),
     "bağlantı/okuma zaman aşımı"),
)
#: Kalıcı 4xx (bulunamadı/yetkisiz): yeniden denemek anlamsız ve yanıltıcı.
_PERMANENT = re.compile(r"status code (4\d\d)\b")


def classify(text):
    """(yeniden_denenebilir_mi, neden). Test/derleme işareti varsa HER ZAMAN (False, …)."""
    for rx in _VETO:
        m = rx.search(text)
        if m:
            return False, f"test/derleme işareti var ({m.group(0).strip()[:60]})"
    for m in _PERMANENT.finditer(text):
        if m.group(1) != "429":
            return False, f"kalıcı HTTP {m.group(1)}"
    for rx, why in _NET:
        m = rx.search(text)
        if m:
            line = next((ln.strip() for ln in text.splitlines() if m.group(0) in ln), m.group(0))
            return True, f"{why} · satır: {line[:160]}"
    return False, "ağ belirtisi yok"


def _warning(n, total, why):
    # `::warning` değeri tek satırdır; `%`, CR, LF GitHub'da kaçışlanır.
    safe = why.replace("%", "%25").replace("\r", "%0D").replace("\n", "%0A")
    return f"::warning title=ağ-yeniden-deneme::deneme {n}/{total} · neden: {safe}\n"


def _attempt(cmd, timeout):
    """(çıktı, çıkış_kodu, zaman_aşımı_mı)"""
    try:
        proc = subprocess.run(cmd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, errors="replace",
                              timeout=timeout)
    except subprocess.TimeoutExpired as e:
        partial = e.stdout if isinstance(e.stdout, str) else (e.stdout or b"").decode("utf-8", "replace")
        return partial or "", 124, True
    return proc.stdout, proc.returncode, False


def run(cmd, retries=MAX_RETRIES, delays=DELAYS, sleep=time.sleep, out=None, timeout=ATTEMPT_TIMEOUT):
    out = out if out is not None else sys.stdout
    retries = max(0, min(int(retries), MAX_RETRIES))  # sert tavan: ne istenirse istensin en çok 2 ek deneme
    attempt = 0
    while True:
        try:
            text, code, timed_out = _attempt(cmd, timeout)
        except OSError as e:
            out.write(f"ci_net_retry: komut başlatılamadı: {e}\n")
            return 127
        out.write(text)
        if code == 0:
            return 0
        if timed_out:
            out.write(f"ci_net_retry: zaman aşımı ({timeout} sn) — deneme sonlandırıldı\n")
            ok, why = True, f"zaman aşımı ({timeout} sn)"
        else:
            ok, why = classify(text)
        if not ok or attempt >= retries:
            out.write(f"ci_net_retry: yeniden deneme yok (çıkış {code}; {why})\n")
            return code
        attempt += 1
        out.write(_warning(attempt, retries, why))
        out.write(f"ci_net_retry: {delays[min(attempt - 1, len(delays) - 1)]} sn sonra yeniden denenecek\n")
        out.flush()
        sleep(delays[min(attempt - 1, len(delays) - 1)])


def main(argv=None):
    argv = list(sys.argv[1:] if argv is None else argv)
    if "--" not in argv or not argv[argv.index("--") + 1:]:
        print("kullanım: ci_net_retry.py -- <komut…>", file=sys.stderr)
        return 2
    return run(argv[argv.index("--") + 1:])


if __name__ == "__main__":
    raise SystemExit(main())
