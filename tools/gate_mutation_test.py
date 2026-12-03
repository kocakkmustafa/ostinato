#!/usr/bin/env python3
"""MUT-A: kapılarımın kendisi sınanır — ÇELİŞKİ kapısı mı, yoksa yalnız VARLIK
kapısı mı? (M-F-229, Gravita emsali)

Neden gerekli
-------------
Bir kapının yeşil olması, sınadığını sandığın şeyi sınadığı anlamına gelmez.
İki ayrı zayıflık sınıfı var ve ikisi de "kapı var" cümlesinin arkasında
saklanır:

  VARLIK kapısı  — "alan dolu mu" diye bakar. İçeriği bozarsan yeşil kalır.
  ÇELİŞKİ kapısı — iki kaynağı karşılaştırır. TEK kaynağı bozarsan kırmızı
                   yanar; ama **İKİ KAYNAĞI BİRDEN tutarlı şekilde bozarsan
                   yine yeşil kalır** — bu onun kusuru değil, TANIMI. Kusur,
                   o durumu yakalayacak ÜÇÜNCÜ çapanın hiç olmamasıdır.

MUT-A tam bu üçüncü boşluğu ölçer: her çelişki kapısı için "iki kaynağı
birden" mutasyonu uygulanır ve TÜM kapı takımı koşulur. Hiçbiri kırmızı
yanmıyorsa, o iddia bugün hiçbir çapaya bağlı değildir — isimle raporlanır.

NEGATİF İKİZ (M-F-194): her mutasyonun beklenen sonucu YAZILIDIR. "Kırmızı
yanmalı" kadar "yeşil KALMALI" da sınanır — hep-kırmızı yanan bir kapı da
her mutasyon testini geçerdi.
"""
import hashlib
import json
import os
import plistlib
import shutil
import subprocess
import sys
import tempfile
import time
from datetime import datetime, timezone
from pathlib import Path

RULESET = "config/rulesets/{}@0.2.0-draft.json"
REFERENCE = "config/references/{}-posture-setup.v1.json"
LIBRARY = "assets/content/library.json"
#: İzin gerekçesi metni — İŞLETİM SİSTEMİNİN gösterdiği yüzey (O-099).
CAMERA_PLIST = "ios/Runner/Info.plist"

GATES = {
    "türetme": [sys.executable, "tools/derive_posture_thresholds.py", "--check"],
    "kütüphane": [sys.executable, "tools/validate_library.py"],
    "gözlem": [sys.executable, "tools/validate_observation_cues.py", "--fast"],
    "ruleset": [sys.executable, "tools/validate_ruleset.py"],
    # O-099: yüzey dürüstlüğü kapısı MUT-A'ya BURADA girdi. Sebebi ölçüldü —
    # kapı bugüne dek plist METNİNİ hiç taramıyordu ve orada günlerce yanlış
    # bir saklama iddiası sevk edildi. Kapıyı uzatmak yetmez; UZATMANIN
    # KENDİSİ de bir mutasyonla ısırıldığı kanıtlanmalı, yoksa yeni kapı da
    # eskisi gibi sessizce ölür.
    "yüzey": [sys.executable, "tools/validate_surface_honesty.py"],
}


def jload(p):
    return json.loads(Path(p).read_text(encoding="utf-8"))


def jdump(p, d):
    # OST-143: izlenen JSON'lar "\n" ile biter; sonu atılırsa MUT-A bir mutasyonun/yarım kalan
    # koşumun ardından `git diff`te "\ No newline at end of file" bırakır (wt-ost-117 vakası).
    Path(p).write_text(json.dumps(d, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")


def run_gates():
    """Hangi kapılar kırmızı? (adlarıyla)"""
    red = []
    for name, cmd in GATES.items():
        if subprocess.run(cmd, capture_output=True).returncode != 0:
            red.append(name)
    return red


# ── Mutasyonlar ──────────────────────────────────────────────────────────────
# kind: "single" = tek kaynak bozulur (çelişki kapısı YAKALAMALI)
#       "both"   = iki kaynak TUTARLI bozulur (üçüncü çapa var mı?)
#       "content"= alan DURUYOR ama içeriği anlamsızlaşıyor (varlık kapısı mı?)

def m_noise_band_only(_):
    p = RULESET.format("voice"); d = jload(p)
    d["metrics"]["trunk_tilt"]["noiseBand"] = 3
    jdump(p, d)


def m_takes_both(_):
    """İki kaynağı BİRDEN: config `_derivedFrom` VE artefaktın `result` bloğu."""
    p = RULESET.format("piano"); d = jload(p)
    d["metrics"]["trunk_tilt"]["_derivedFrom"]["contributingTakes"] = 99
    jdump(p, d)
    r = REFERENCE.format("piano"); a = jload(r)
    a["result"]["contributingTakes"] = 99
    jdump(r, a)


def m_threshold_both_loosen(_):
    """İki kaynağı BİRDEN + GEVŞETME yönünde: artefaktın barı ve ona bağlı
    her config değeri 14 → 30. Gözlem işareti daha AZ ateşler, yani şart 6b
    (hold penceresinde 0 ateşleme) hâlâ sağlanır — sıkılaştırmayı yakalayan
    test gevşetmeyi yakalamaz."""
    r = REFERENCE.format("guitar"); a = jload(r)
    a["gates"]["clusterToleranceDeg"] = 30.0
    jdump(r, a)
    p = RULESET.format("guitar"); d = jload(p)
    for e in d["errors"]:
        if e.get("condition", {}).get("metric") == "trunk_tilt":
            e["condition"]["value"] = 30.0
    for c in d["observationCues"]:
        c["condition"]["value"] = 30.0
        c["silentWhen"]["value"] = 30.0
        c["templateData"]["thresholdDeg"] = 30.0
    jdump(p, d)


def m_sources_both(_):
    """Artefaktın `distinctSources` sayısı ve cue'nun `n`i BİRDEN şişer —
    `takes` dizisi ve `sources` listesi dokunulmadan kalır (üçüncü çapa)."""
    r = REFERENCE.format("voice"); a = jload(r)
    a["result"]["contributingTakes"] = 40
    a["result"]["distinctSources"] = 40
    jdump(r, a)
    p = RULESET.format("voice"); d = jload(p)
    d["metrics"]["trunk_tilt"]["_derivedFrom"]["contributingTakes"] = 40
    d["observationCues"][0]["templateData"]["n"] = 40
    jdump(p, d)


def m_locked_reason_junk(_):
    """VARLIK kapısı sınavı: alan DURUYOR ama içerik anlamsız."""
    d = jload(LIBRARY)
    for disc in d["disciplines"]:
        for c in disc.get("courses", []):
            for l in c["lessons"]:
                if l.get("status") == "locked":
                    l["lockedReason"] = "x"
    jdump(LIBRARY, d)


def m_not_measured_junk(_):
    d = jload(LIBRARY)
    for disc in d["disciplines"]:
        disc["honesty"]["notMeasured"] = ["-"]
    jdump(LIBRARY, d)


def m_honesty_claim_lie(_):
    """Kütüphane dürüstlük kutusu ölçümle ÇELİŞİYOR: piyano 3 eğitmenle
    kuruldu, kutu 30 diyor. Bugün bunu okuyan bir kapı var mı?"""
    d = jload(LIBRARY)
    for disc in d["disciplines"]:
        if disc["id"] == "piano":
            disc["honesty"]["measured"][0] = (
                "Trunk alignment while you sit — checked against 30 independent "
                "piano teachers who agree to within 0.01 degrees of each other")
    jdump(LIBRARY, d)


def m_cue_namespace(_):
    p = RULESET.format("guitar"); d = jload(p)
    d["observationCues"][0]["id"] = "G-SNEAKY"
    jdump(p, d)


def m_quality_below_band(_):
    p = RULESET.format("piano"); d = jload(p)
    for t in d["techniques"]:
        for ph in t["phases"]:
            if "trunk_tilt" in ph.get("quality", {}):
                ph["quality"]["trunk_tilt"]["value"] = 2
    jdump(p, d)


def m_expert_flag_dropped(_):
    p = RULESET.format("guitar"); d = jload(p)
    for e in d["errors"]:
        if e["code"] == "G-POST-SLOUCH":
            e["expertPending"] = False
    jdump(p, d)


def m_cue_in_locked_lesson(_):
    d = jload(LIBRARY)
    for disc in d["disciplines"]:
        for c in disc.get("courses", []):
            for l in c["lessons"]:
                if l.get("status") == "locked":
                    l["observationCues"] = ["OBS-TRUNK-RANGE"]
                    break
    jdump(LIBRARY, d)


def m_error_code_as_cue(_):
    d = jload(LIBRARY)
    for disc in d["disciplines"]:
        if disc["id"] != "guitar":
            continue
        for c in disc.get("courses", []):
            for l in c["lessons"]:
                if l["id"].endswith(".posture"):
                    l["observationCues"] = ["G-POST-SLOUCH"]
    jdump(LIBRARY, d)


def m_permission_retention_claim(_):
    """İzin metnine SAKLAMA iddiasını GERİ koyar (O-099).

    Neden bu mutasyon var: bu cümle (*"the app only keeps the body angles it
    measures"*) 08-07'de uygulama içinde ölçülüp YANLIŞ bulundu ve
    düzeltildi, ama `Info.plist`te SAĞ KALDI ve günlerce sevk edildi —
    çünkü kapı yalnız anahtarın VARLIĞINA bakıyordu, metne bakmıyordu.

    Neden ÜÇÜNCÜ-ŞAHIS AKTİF biçim seçildi: eski desen özneyi kendi içine
    gömüyordu (`we keep` · `are kept`) ve tam bu biçimi KAÇIRIYORDU. Desen
    bir gün özne-bağımlı hâline geri dönerse bu satır kırmızı yanmaz —
    yani mutasyon hem KAPSAMI (plist taranıyor mu) hem DESENİ (özne-bağımsız
    mı) tek seferde ölçüyor.
    """
    p = Path(CAMERA_PLIST)
    d = plistlib.loads(p.read_bytes())
    d["NSCameraUsageDescription"] = (
        "Ostinato watches your sitting posture while you practice. Video "
        "stays on this device and is never uploaded — the app only keeps "
        "the body angles it measures.")
    p.write_bytes(plistlib.dumps(d))


def m_nothing(_):
    """Kontrol satırı: hiçbir şey bozulmadı. Kapılar YEŞİL kalmalı —
    hep-kırmızı bir takım da diğer tüm mutasyon testlerini geçerdi."""
    return


MUTATIONS = [
    ("KONTROL — hiçbir şey bozulmadı", "control", m_nothing, []),
    ("tek kaynak: şan noiseBand 8→3", "single", m_noise_band_only, ["türetme"]),
    ("tek kaynak: piyano quality barı 8→2", "single", m_quality_below_band, ["türetme"]),
    ("tek kaynak: cue G- ad-alanına kaçıyor", "single", m_cue_namespace, ["gözlem"]),
    ("tek kaynak: G-POST-SLOUCH expertPending düşürüldü", "single", m_expert_flag_dropped, ["gözlem"]),
    ("tek kaynak: kilitli ders gözlem işareti gösteriyor", "single", m_cue_in_locked_lesson, ["kütüphane"]),
    ("tek kaynak: hata kodu observationCues'a yazıldı", "single", m_error_code_as_cue, ["kütüphane"]),
    ("İKİ KAYNAK: take sayısı config+artefakt birlikte 3→99", "both", m_takes_both, []),
    ("İKİ KAYNAK: eşik GEVŞETİLDİ 14→30 (artefakt+config+cue)", "both", m_threshold_both_loosen, []),
    ("İKİ KAYNAK: kaynak sayısı 6→40 (artefakt+cue)", "both", m_sources_both, []),
    ("içerik: lockedReason 'x'e indirildi (alan duruyor)", "content", m_locked_reason_junk, []),
    ("içerik: notMeasured '-' (alan duruyor)", "content", m_not_measured_junk, []),
    ("içerik: dürüstlük kutusu 3 eğitmeni 30 diye yazıyor", "content", m_honesty_claim_lie, []),
    ("izin metni: saklama iddiası geri kondu (O-099)", "single",
     m_permission_retention_claim, ["yüzey"]),
]

TOUCHED = [RULESET.format(i) for i in ("guitar", "voice", "piano")] + \
          [REFERENCE.format(i) for i in ("guitar", "voice", "piano")] + \
          [LIBRARY, CAMERA_PLIST]


#: ÇÖKMEYE-DAYANIKLI GERİ ALMA (O-072). Bu harness GERÇEK config dosyalarını
#: mutasyona uğratır ve `finally` ile geri alır — ama SÜREÇ ÖLDÜRÜLÜRSE
#: `finally` KOŞMAZ ve repo BOZUK kalır.
#:
#: O-064'te bu harness `run_gates.sh`a bağlandı; yarıçapı "hatırlayan koşar"dan
#: "HER taramada"ya çıktı. Ve tam da öyle oldu: bir koşum zaman aşımıyla
#: öldürüldü, `guitar@0.2.0-draft.json` `G-SNEAKY` mutasyonuyla kaldı, ve
#: SONRAKİ kapı turu kırmızı yandı — kusur üründe değil, KAPININ KENDİSİNDEydi.
#:
#: Çözüm: sabit yedek dizini + NÖBETÇİ dosya. Nöbetçi varsa önceki koşum
#: mutasyonun ORTASINDA ölmüş demektir → sessizce değil, GÜRÜLTÜYLE onarılır.
#: (Kendi dersim, O-065: *geri-alma da mutasyonun parçasıdır.*)
#:
#: ── O-079 (2026-08-07): ÇÖKMEYE dayanıklıydı, EŞZAMANLILIĞA değildi ────────
#: İki MUT-A koşumu çakıştı ve şu zincir işledi:
#:   A yedek alır → mutasyona başlar
#:   B gelir, nöbetçiyi görür, "önceki tur ölmüş" der, onarır,
#:     ve YEDEĞİ A'nın MUTASYONLU dosyalarıyla ÜZERİNE YAZAR   ← zehir
#:   A biter, o zehirli yedekten "geri yükler" → mutasyon KALICI olur
#: Üstüne: taban kırmızıysa `return 1` `try/finally`nin DIŞINDAydı; nöbetçi
#: de temizlenmiyordu.
#:
#: 🎓 Asıl ders, kilitten daha genel: **onarım "başardım" yazdırdı ve BOZUK
#: içeriği geri yükledi.** Bir geri-yükleme, YEDEĞİNİN KÖKENİ kadar geçerlidir;
#: doğrulanmayan bir onarım yalnızca DENENMİŞ bir onarımdır.
#:
#: Üç panzehir:
#:   ① KİLİT      — canlı bir koşum varken ikincisi BAŞLAMAZ (poziyon zehri yok)
#:   ② KÖKEN      — dokunulan dosyalar commit'li değilse yedek güvenilmezdir;
#:                  koşum baştan reddedilir (ve `git` kökeni kanıtlanabilirdir)
#:   ③ DOĞRULAMA  — geri-yüklemeden SONRA `git diff` ile TUTTUĞU ölçülür;
#:                  tutmadıysa sessizce değil GÜRÜLTÜYLE ölür
BACKUP_DIR = Path(".mutA-backup")
SENTINEL = BACKUP_DIR / "IN-FLIGHT"

#: DÖRDÜNCÜ unsur (koordinatör sevki 2026-08-11): kilit · köken · doğrulama
#: vardı, KAYIT yoktu. Sonuç: kaçan bir mutasyonun (bu geceki contributingTakes
#: 3→99 vakası) SEBEBİ dört gün sonra artık ölçülemedi — yalnız iki rakip
#: hipotez kaldı, ikisi de kanıtlanamadı. Bu dosya o boşluğu kapatır.
#: `.mutA-backup/` gibi BACKUP_DIR de koşum bitince silinir; LOG kalıcıdır —
#: aksi hâlde tam da çözülmesi gereken problemi tekrar üretir.
LOG_PATH = Path(".mutA-log.jsonl")


def _log(event: str, **fields) -> None:
    row = {"ts": datetime.now(timezone.utc).isoformat(), "event": event, **fields}
    with LOG_PATH.open("a", encoding="utf-8") as fh:
        fh.write(json.dumps(row, ensure_ascii=False) + "\n")


def selftest_log() -> int:
    """Lissom'un deseni (koordinatör sevki 2026-08-11, 2. kez port kaynağı
    iyileştiriyor): "logluyorum" demek yetmez, logun GERÇEKTEN DOLDUĞU
    sahte sabotajlarla ölçülür. İki senaryo simüle edilir — ① ölü-pid onarımı
    ② canlı-pid kilidi — ve `.mutA-log.jsonl`da BEKLENEN olay adları arandı.
    Test log'u/sentinel'i GERÇEK koşumdan izole eder, sonunda geri koyar."""
    # ⚠️ Kendi kilidini de sayar (koordinatör 2026-08-12, commit9 vakası):
    # bu fonksiyon LOG_PATH'i yedekleyip sonda GERİ YAZAR — eğer bu sırada
    # GERÇEK bir MUT-A koşumu paralel yazıyorsa, geri-yazma o yeni satırları
    # SİLER. Aynı SENTINEL'i saygıyla kontrol et; canlıysa BAŞLAMA.
    if SENTINEL.exists():
        raw = SENTINEL.read_text(encoding="utf-8").strip().split()
        pid = int(raw[-1]) if raw and raw[-1].isdigit() else -1
        if pid > 0 and pid != os.getpid() and _alive(pid):
            print(f"⛔ ÖZ-TEST: gerçek bir MUT-A koşumu sürüyor (pid {pid}) — "
                  f"log'u yedekleyip geri yazmak onu SİLERDİ. Başlamıyorum.")
            return 1
    real_log_bak = None
    if LOG_PATH.exists():
        real_log_bak = LOG_PATH.read_text(encoding="utf-8")
        LOG_PATH.unlink()
    ok = True
    try:
        # ① ölü-pid onarımı: gerçekten ölü bir pid için fork+bekle kullan.
        BACKUP_DIR.mkdir(exist_ok=True)
        for f in TOUCHED:
            shutil.copy(f, BACKUP_DIR / Path(f).name)
        (BACKUP_DIR / "DIGESTS.json").write_text(
            json.dumps(_digests(TOUCHED)), encoding="utf-8")
        dead_pid = os.fork()
        if dead_pid == 0:
            os._exit(0)
        os.waitpid(dead_pid, 0)
        SENTINEL.write_text(f"mutations in flight {dead_pid}\n", encoding="utf-8")
        _heal_if_needed()

        # ② canlı-pid kilidi: GERÇEKTEN farklı, uyuyan bir alt-süreç —
        # _heal_if_needed() `pid == os.getpid()`i BİLEREK canlı-kilit
        # SAYMAZ (kendi bayat sentinel'iyle karışmasın diye), o yüzden bu
        # senaryo kendi pid'imizle simüle edilemez (ilk yazımda bu hatayı
        # yaptım, öz-testin kendisi yakaladı: heal_blocked hiç düşmedi).
        live_pid = os.fork()
        if live_pid == 0:
            time.sleep(5)
            os._exit(0)
        try:
            SENTINEL.write_text(f"mutations in flight {live_pid}\n", encoding="utf-8")
            _heal_if_needed()
        finally:
            os.kill(live_pid, 15)
            os.waitpid(live_pid, 0)
        SENTINEL.unlink(missing_ok=True)
        shutil.rmtree(BACKUP_DIR, ignore_errors=True)

        events = set()
        for line in LOG_PATH.read_text(encoding="utf-8").splitlines():
            events.add(json.loads(line)["event"])
        expected = {"heal_detected", "heal_result", "heal_blocked"}
        missing = expected - events
        if missing:
            print(f"⛔ log ÖZ-TESTİ: {missing} olayı hiç DÜŞMEDİ — "
                  f"logluyorum demek dolduğunu kanıtlamaz")
            ok = False
        else:
            print(f"✅ log ÖZ-TESTİ: {expected} üç sabotaj senaryosunun "
                  f"üçü de log'a düştü")
    finally:
        LOG_PATH.unlink(missing_ok=True)
        if real_log_bak is not None:
            LOG_PATH.write_text(real_log_bak, encoding="utf-8")
        shutil.rmtree(BACKUP_DIR, ignore_errors=True)
        SENTINEL.unlink(missing_ok=True)
    return 0 if ok else 1


def _alive(pid: int) -> bool:
    try:
        os.kill(pid, 0)
    except (ProcessLookupError, ValueError):
        return False
    except PermissionError:
        return True
    return True


def _digests(files) -> dict:
    """Dosya özetleri — KÖKEN KANITI.

    ── O-084 (2026-08-07) · YANLIŞ ORACLE ────────────────────────────────────
    O-079'da kökeni `git`e bağlamıştım çünkü doğrulaması kolaydı. Ama sonucu
    şu oldu: kapı, ruleset'te commit'lenmemiş bir değişiklik varken MUT-A'yı
    REDDEDİYORDU — yani *"doğrulayabilmek için önce commit'le"* dayatıyordu.
    Bu SIRAYI TERSİNE ÇEVİRİR: kapıların amacı commit'ten ÖNCE doğrulamaktır.
    Kendi kuralımı kendi üzerimde denerken yakalandı (ruleset düzeltmem
    commit'siz duruyordu ve kapı beni doğrulanmamış işi commit'lemeye zorladı).

    🎓 Ders: **bir kapı, önlediği arızadan daha kötü bir alışkanlık
    dayatıyorsa yanlış oracle'ı seçmiştir.** Köken kanıtı `git` değil HASH:
    koşum başında özet alınır, geri-yüklemeden sonra yeniden özetlenip
    karşılaştırılır — dosya commit'li olsun olmasın KANITLANABİLİR.
    `git` yalnız SON ÇARE onarım oracle'ı olarak kalır (yedek yoksa/bozuksa).
    """
    return {f: hashlib.sha256(Path(f).read_bytes()).hexdigest() for f in files}


def _git_fingerprint(files, cwd=None):
    """Dokunulan izlenen dosyaların `git diff` parmak izi (OST-143): koşum öncesi ve sonrası
    AYNI olmalı. Özet (hash) denetiminden BAĞIMSIZ ikinci oracle: `git diff` düzeyinde de temiz
    kalındığını kanıtlar (commit'siz meşru değişiklik varsa o da öncesi = sonrası kalır)."""
    r = subprocess.run(["git", "diff", "--binary", "--"] + list(files),
                       capture_output=True, cwd=cwd)
    return hashlib.sha256(r.stdout).hexdigest() if r.returncode == 0 else None


def _git_dirty(files):
    """Dokunulan dosyalarda commit'lenmemiş değişiklik VAR mı? (son çare için)"""
    r = subprocess.run(["git", "diff", "--quiet", "--"] + list(files),
                       capture_output=True)
    return r.returncode != 0


def _git_restore(files) -> bool:
    """Geri-yükle ve TUTTUĞUNU DOĞRULA. Köken = son commit (kanıtlanabilir)."""
    subprocess.run(["git", "checkout", "--"] + list(files), capture_output=True)
    return not _git_dirty(files)


def _heal_if_needed() -> int:
    """0 = devam edilebilir · 1 = başlama (canlı koşum var)."""
    if not SENTINEL.exists():
        return 0
    raw = SENTINEL.read_text(encoding="utf-8").strip().split()
    pid = int(raw[-1]) if raw and raw[-1].isdigit() else -1
    if pid > 0 and pid != os.getpid() and _alive(pid):
        # ① KİLİT — B, A'yı "ölmüş" sanıp yedeğini zehirlemez.
        print(f"⛔ MUT-A ZATEN KOŞUYOR (pid {pid}) — ikinci koşum BAŞLAMAZ.\n"
              f"   Eşzamanlı iki koşum birbirinin yedeğini bozar ve mutasyon "
              f"KALICI olur (O-079). Önceki koşumun bitmesini bekleyin.")
        _log("heal_blocked", live_pid=pid, my_pid=os.getpid())
        return 1
    print("⚠️  ÖNCEKİ MUT-A KOŞUMU MUTASYONUN ORTASINDA ÖLMÜŞ — onarılıyor:")
    _log("heal_detected", dead_pid=pid, touched=TOUCHED)
    # Öncelik YEDEK: koşum ÖNCESİ hâli o taşır (commit'li olsun olmasın).
    dig = BACKUP_DIR / "DIGESTS.json"
    restored, via = False, None
    if dig.exists():
        want = json.loads(dig.read_text(encoding="utf-8"))
        if all((BACKUP_DIR / Path(f).name).exists() for f in TOUCHED):
            for f in TOUCHED:
                shutil.copy(BACKUP_DIR / Path(f).name, f)
            restored = _digests(TOUCHED) == want
            via = "backup"
            print(f"     {'✅' if restored else '⛔'} yedekten geri yüklendi, "
                  f"özet doğrulaması: {'TUTTU' if restored else 'TUTMADI'}")
    if not restored:  # SON ÇARE: git (yalnız yedek yoksa/bozuksa)
        print("     ↪ yedek kullanılamadı; son çare git kökeni")
        restored = not _git_dirty(TOUCHED) or _git_restore(TOUCHED)
        via = "git"
    if not restored:
        print("     ⛔ ONARIM TUTMADI — elle bakın; sessiz bir 'onarıldı' "
              "mesajı vermeyeceğim.")
        _log("heal_result", dead_pid=pid, restored=False, via=via)
        return 1
    _log("heal_result", dead_pid=pid, restored=True, via=via)
    SENTINEL.unlink(missing_ok=True)
    return 0


def _tree_proof(root):
    """GERÇEK ağacın koşum öncesi/sonrası kanıtı (OST-130): dokunulan dosyaların özetleri + `git status`
    özeti + `git diff` parmak izi. Koşum kopyada çalıştığı için üçü de AYNI kalmalıdır."""
    digests = {f: hashlib.sha256((root / f).read_bytes()).hexdigest()
               for f in TOUCHED if (root / f).is_file()}
    st = subprocess.run(["git", "status", "--porcelain", "-z"], capture_output=True, cwd=root).stdout
    return digests, hashlib.sha256(st).hexdigest(), _git_fingerprint(TOUCHED, cwd=root)


def _make_work_copy(root):
    """İzlenen + izlenmeyen-ama-yok-sayılmayan dosyaların (çalışma ağacı içeriği) geçici KOPYASI.
    `.git` kopyalanmaz: MUT-A kapıları git kullanmaz; kopyada `git` zaten çalışmaz = gerçek depoya
    yanlışlıkla yazılamaz."""
    work = Path(tempfile.mkdtemp(prefix="mutA-copy-"))
    listed = subprocess.run(["git", "ls-files", "-z", "--cached", "--others", "--exclude-standard"],
                            capture_output=True, check=True, cwd=root).stdout.split(b"\0")
    for raw in listed:
        if not raw:
            continue
        rel = raw.decode("utf-8")
        src, dst = root / rel, work / rel
        if src.is_symlink():
            dst.parent.mkdir(parents=True, exist_ok=True)
            os.symlink(os.readlink(src), dst)
        elif src.is_file():
            dst.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(src, dst)
    return work


def main():
    """MUT-A'yı GERÇEK ağaca dokunmadan koşturur (OST-130, DEN-KT-36): mutasyonlar geçici KOPYADA
    uygulanır; süreç öldürülse bile gerçek ağaç bozulmaz. Koşum sonunda gerçek ağacın özet/`git status`/
    `git diff` kanıtı öncesiyle KARŞILAŞTIRILIR (tutmazsa kırmızı)."""
    real = Path.cwd()
    if _heal_if_needed():  # eski (yerinde) sürümün bıraktığı nöbetçi/yedek varsa onar
        return 1
    global LOG_PATH
    LOG_PATH = real / ".mutA-log.jsonl"  # kalıcı geçmiş GERÇEK ağaçta (kopya silinir)
    before = _tree_proof(real)
    work = _make_work_copy(real)
    print("MUT-A: mutasyonlar geçici KOPYADA koşar; gerçek ağaca yazılmaz.")
    try:
        os.chdir(work)
        rc = _run_mutations()
    finally:
        os.chdir(real)
        shutil.rmtree(work, ignore_errors=True)
    after = _tree_proof(real)
    tree_ok = after == before
    _log("tree_proof", clean=tree_ok)
    if tree_ok:
        print("✅ GERÇEK ağaç kanıtı: dokunulan dosyaların özeti, `git status` ve `git diff` koşum öncesiyle AYNI.")
    else:
        print("⛔ GERÇEK ağaç kanıtı TUTMADI: koşum sonrası özet/`git status`/`git diff` öncesinden FARKLI — "
              "MUT-A gerçek ağaca yazmış olmamalıydı; elle bak.")
    return rc if tree_ok else 1


def _run_mutations():
    # KAYIT en erken mümkün anda (koordinatör sevki 2026-08-12): pid 81734
    # olayında sentinel bulundu ama run_start log'da HİÇ yoktu — süreç
    # backup-kurulumu (copy+digest) SIRASINDA ölmüş olabilir, log satırı ise
    # o kurulumdan SONRA yazılıyordu. Artık sentinel+log, dosya kopyalanmadan
    # ÖNCE düşer — ama BACKUP_DIR'ın KENDİSİ önce var olmalı (SENTINEL onun
    # İÇİNDE bir dosya): mkdir'i sentinel'den ÖNCEYE almadan denedim ve
    # kendi hatamı canlı yakaladım — FileNotFoundError, '.mutA-backup/
    # IN-FLIGHT' dizini yokken. Doğru sıra: mkdir (ucuz, tek syscall) →
    # sentinel+log (henüz dosya kopyalanmadan) → asıl kopyalama/digest.
    BACKUP_DIR.mkdir(exist_ok=True)
    SENTINEL.write_text(f"mutations in flight {os.getpid()}\n", encoding="utf-8")
    _log("run_start", pid=os.getpid(), touched=TOUCHED)
    # ② KÖKEN — HASH ile (git ile DEĞİL, bkz. O-084 notu yukarıda).
    backup = BACKUP_DIR
    for f in TOUCHED:
        shutil.copy(f, backup / Path(f).name)
    before = _digests(TOUCHED)
    git_clean_ok = True  # gerçek ağacın `git` kanıtı main()'de (kopya bir git deposu değildir)
    (BACKUP_DIR / "DIGESTS.json").write_text(json.dumps(before), encoding="utf-8")

    rows, unguarded = [], []
    final_restore_ok = None
    try:
        baseline = run_gates()
        if baseline:
            print(f"⛔ TABAN KIRMIZI ({baseline}) — mutasyon ölçümü anlamsız")
            _log("run_end", reason="baseline_red", red=baseline, exit_code=1)
            return 1
        for label, kind, mutate, expect in MUTATIONS:
            for f in TOUCHED:
                shutil.copy(backup / Path(f).name, f)
            mutate(None)
            red = run_gates()
            if kind == "control":
                ok = not red
                verdict = "✅ yeşil kaldı" if ok else f"⛔ KONTROL KIRMIZI ({red})"
            elif expect:
                ok = bool(set(expect) & set(red))
                verdict = f"✅ yakalandı → {red}" if ok else "⛔ KAÇTI"
            else:
                ok = bool(red)
                verdict = f"✅ üçüncü çapa var → {red}" if ok else "🔴 ÜÇÜNCÜ ÇAPA YOK"
                if not ok:
                    unguarded.append(label)
            rows.append((kind, label, verdict, ok))
            # "hangi mutasyon" (koordinatör sevki): her vaka adıyla, tek başına
            # aranabilir. Bu vakanın kendi restore'u BİR SONRAKİ iterasyonun
            # başında (ya da son vakaysa `finally`de) olur — burada yalnız
            # UYGULANDIĞI ve SONUCU kayıtlı, "restored" ayrı satırda gelir.
            _log("mutation_case", label=label, kind=kind, red=red, ok=ok)
    finally:
        # ③ DOĞRULAMA — geri-yükleme DENENDİ değil, TUTTU mu? (hash ile)
        for f in TOUCHED:
            shutil.copy(backup / Path(f).name, f)
        final_restore_ok = _digests(TOUCHED) == before
        via = "backup"
        if not final_restore_ok:
            print("⚠️  yedekten geri-yükleme TUTMADI (özetler UYUŞMUYOR) — "
                  "son çare: git kökeni:")
            final_restore_ok = not _git_dirty(TOUCHED) or _git_restore(TOUCHED)
            via = "git"
            if final_restore_ok:
                print("     ✅ onarıldı ve doğrulandı")
            else:
                print("     ⛔ ONARIM BAŞARISIZ — repo BOZUK, elle bakın")
        # OST-143 → OST-130: `git diff` düzeyindeki öncesi=sonrası kanıtı artık GERÇEK ağaç için main()'de.
        _log("final_restore", restored=final_restore_ok, via=via, git_clean=git_clean_ok)
        SENTINEL.unlink(missing_ok=True)
        shutil.rmtree(backup, ignore_errors=True)

    width = max(len(r[1]) for r in rows)
    for kind, label, verdict, _ in rows:
        print(f"  [{kind:7}] {label:<{width}}  {verdict}")

    caught = sum(1 for _, _, _, ok in rows if ok)
    print(f"\n{caught}/{len(rows)} mutasyon beklendiği gibi davrandı.")
    # OST-130 (DEN-KT-36): kapsam sınırı GİZLENMEZ — MUT-A yalnız GATES'teki kapıları ısırır mı diye ölçer.
    print(f"KAPSAM SINIRI: MUT-A yalnız {len(GATES)} kapıyı mutasyonla sınar ({', '.join(GATES)}); "
          f"run_gates.sh'taki diğer kapılar bu suitle sınanmaz (onların ısırıp ısırmadığı bu raporda KANITLANMADI).")
    if unguarded:
        print(f"\n🔴 ÜÇÜNCÜ ÇAPASI OLMAYAN {len(unguarded)} İDDİA "
              f"(iki kaynağı birden bozan düzenleme sessizce geçiyor):")
        for u in unguarded:
            print(f"   - {u}")
        print("   → Bunlar bugün hiçbir kapıya bağlı DEĞİL. Kapatılana kadar "
              "'kapımız var' cümlesi bu iddialar için kurulamaz.")
    # Kaçan `single`/`control` = gerçek arıza; çapasız `both`/`content` = RAPOR.
    hard = [r for r in rows if not r[3] and r[0] in ("single", "control")]
    exit_code = 1 if (hard or not git_clean_ok) else 0
    _log("run_end", reason="completed", caught=caught, total=len(rows),
         unguarded=unguarded, final_restore_ok=final_restore_ok,
         exit_code=exit_code)
    return exit_code


if __name__ == "__main__":
    sys.exit(selftest_log() if "--selftest-log" in sys.argv else main())
