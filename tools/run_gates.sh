#!/usr/bin/env bash
# Ostinato'nun TÜM kapıları, tek komut. Repo kökünden koşulur.
#
# Neden var: kapılar bugüne dek PROGRESS notlarından elle toplanıyordu. Bir
# kapı listeye yazılmayı unutulduğu an sessizce ölür — ve tam da "her şey
# yeşil" denen turda ölür. Koordinatör MOCORE regen'i sonrası eşiklerin
# yeniden teyidini istedi (2026-08-04); teyit tek komut olmazsa, yapılmaz.
#
# derive_posture_thresholds.py --check bu listenin KİLİT TAŞI: referans
# artefaktı yeniden üretildiğinde (regen) config'in hâlâ o artefaktla aynı
# sayıyı söylediğini sınar. Regen sonrası tek yapılacak: bu betiği koş.
set -uo pipefail
cd "$(dirname "$0")/.."

# ── Kümeler (OST-117, DEN-KT-01) ─────────────────────────────────────────────
# Her kapı BİR kümeye aittir; küme `run`/`run_dart`/`run_heavy` işlevinden gelir:
#   py     hızlı Python kapıları (Flutter/Dart gerekmez)            → run
#   dart   Dart/Flutter kapıları (analyze, test, bütünlük)           → run_dart
#   heavy  MUT-A (yerinde mutasyon, 22+ dk)                          → run_heavy
# Kullanım:
#   bash tools/run_gates.sh                 # hepsi (eski davranış: `--set all`)
#   bash tools/run_gates.sh --set fast      # py + dart (commit kancası ve CI hızlı küme)
#   bash tools/run_gates.sh --set py|dart|heavy
#   bash tools/run_gates.sh --list          # ad<TAB>küme (kapsama kapısı bunu okur)
#   bash tools/run_gates.sh --ci            # CI: HOME/`build` bağlantısı ve git ayarı YOK
# Kanca kurulumu artık tool/install_hooks.sh'tadır (bu betik git ayarına dokunmaz).
SET="all"
LIST=0
CI_MODE=0
[ "${CI:-}" = "true" ] && CI_MODE=1
while [ $# -gt 0 ]; do
  case "$1" in
    --set) SET="${2:-}"; shift 2 ;;
    --list) LIST=1; shift ;;
    --ci) CI_MODE=1; shift ;;
    *) printf 'bilinmeyen bayrak: %s\n' "$1" >&2; exit 2 ;;
  esac
done
case "$SET" in all|fast|py|dart|heavy) ;; *) printf 'bilinmeyen küme: %s\n' "$SET" >&2; exit 2 ;; esac

_in_set() {  # $1 = kapının kümesi
  case "$SET" in
    all) return 0 ;;
    fast) [ "$1" != "heavy" ] ;;
    *) [ "$1" = "$SET" ] ;;
  esac
}

# build/ kendi-kurulumu (koordinatör sevki 2026-08-11 — üç hatta birden P0):
# bu sembolik bağlantı ESKİDEN İZLENİYORDU, makineye-özgü mutlak yol taşıyordu
# (başka makinede taze klon = sarkan bağlantı = flutter test tool-crash =
# ÜRÜN kusuru sanılan kapı kırmızısı). Artık izlenmiyor (.gitignore); her
# koşum kendi yerelini kurar/onarır. M-F-444: "ortam yok" ne sessizce
# atlanır ne opak kırmızıya düşer — ADIYLA söylenir.
#
# 🔴 2026-08-14 (O-137, H-12 uygulanırken ÖLÇÜLDÜ) — **İKİ PANZEHİR BİRBİRİNİ
# İPTAL EDİYOR.** Koordinatör hükmü H-12: *cihaz derlemesi paylaşılan native
# asset'in üzerine yazıyor; simülatöre girmeden ÖNCE `flutter clean`.* Ama bu
# ağaçta `build` bir SEMBOLİK BAĞLANTIDIR ⇒ `flutter clean` **yalnız bağlantıyı
# siler**, hedefteki dosyalara HİÇ DOKUNMAZ. Ölçüldü: cihaz release derlemesinden
# sonra `build/native_assets/ios/objective_c.framework/objective_c` →
# `vtool -show-build` = **platform IOS** (cihaz); `flutter clean` koşuldu ve
# dosya **aynı boyut, aynı zaman damgasıyla YERİNDE KALDI**.
#
# > ***BİR PANZEHİR, BAŞKA BİR PANZEHİRİN ETKİ YOLUNU KESEBİLİR — VE İKİSİ DE
# > TEK TEK DOĞRUYKEN BİRLİKTE HİÇBİR ŞEY YAPMAZLAR.***
#
# ⇒ Cihaz derlemesinden sonra simülatöre dönerken zehir **SYMLINK HEDEFİNDE**
#   silinir; `flutter clean` tek başına YETMEZ:
#       rm -rf "$HOME/ostinato_buildout/app/native_assets" \
#              "$HOME/ostinato_buildout/app/ios"
# ⚠️ Ve `flutter clean` İZLENEN `.flutter-plugins-dependencies` dosyasını da
#   siler — `git checkout --` ile geri alınmalı (bu da ölçüldü).
_build_target="$HOME/ostinato_buildout/app"
if [ "$CI_MODE" -eq 1 ] || [ "$LIST" -eq 1 ]; then
  :  # CI ve --list: HOME'a yazılmaz, `build` bağlantısı kurulmaz (taze klon = depo ağacı yeter)
elif [ -L build ]; then
  if [ ! -e "$_build_target" ]; then
    # sembolik bağlantı VAR ama hedefi SARKMIŞ — onarımı SESSİZCE yapma,
    # ADIYLA söyle (M-F-444: onarım da bir durum değişikliğidir).
    mkdir -p "$_build_target"
    printf '⚙️  build hedefi eksikti (ORTAM TUZAĞI), onarıldı → %s\n' "$_build_target"
  fi
elif [ -e build ]; then
  printf '⚠️  ORTAM YOK: "build" beklenmeyen bir GERÇEK dizin/dosya (sembolik bağlantı değil) — elle çözün, otomatik kurulum ATLANDI\n'
else
  mkdir -p "$_build_target"
  ln -s "$_build_target" build
  printf '⚙️  build → %s (ilk koşum, iCloud dışı yerel kuruldu)\n' "$_build_target"
fi

fail=0
pending_red=0
# Kanıt bekleyen kapılar (OST-211, Yönetim kararı 2026-12-03): çıkış 3 = "SONUÇ YOK — D-KT1 bekleniyor".
# Bu ne yeşildir ne kırmızı: AYRI durum (⏳), "tüm kapılar yeşil" DEMEZ, CI'ı kırmaz. Yalnız `run_evidence`
# ile bağlanan kapılar için geçerlidir; başka kapıda 3 normal başarısızlıktır.
awaiting=0
await_ok=0
# Sürüm adayında (`release/*` dalı ya da OSTINATO_RELEASE_CANDIDATE=1; O2-116/K8) bekleyen kanıt YETMEZ:
# sonuç dosyası hiç yoksa kapı KIRMIZIDIR. Denetim hata verirse de aday sayılır; dalı belli olmayan
# yerel kopya (detached HEAD) aday sayılmaz, orada OSTINATO_RELEASE_CANDIDATE=1 verilir.
_candidate="$(python3 -B -c 'import pathlib, sys; sys.path.insert(0, "tools"); import check_release_version as r; print(r.auto_candidate_branch(pathlib.Path(".")))' 2>/dev/null)" || _candidate="okunamadı"
# Bekleyen kapılar (OST-117, Yönetim kararı 2026-12-02): ürün-durumu kırmızısı olup sahibi
# bilet açılmış kapılar `tools/ci_pending_gates.tsv`de ADIYLA ve BİLETİYLE yazılır
# (ad<TAB>bilet<TAB>neden). Kırmızılıkları GİZLENMEZ (⏸ satırı + özet), yalnız bu PR'da CI'ı
# kırmaz. Yeşile dönerlerse liste bayat sayılır ve KIRMIZI olur (⛔ — satırı sil); kapı
# silinmez, eşik düşmez. check_gate_ci_coverage.py listeyi doğrular (bilet biçimi, kapı var mı).
_pending_ticket() {  # $1 = kapı adı → bilet ya da boş
  [ -f tools/ci_pending_gates.tsv ] || return 0
  awk -F'\t' -v n="$1" '$1 == n { print $2; exit }' tools/ci_pending_gates.tsv
}
_run_in() {  # $1 = küme, $2 = ad, geri kalanı komut
  local grp="$1" name="$2"; shift 2
  if [ "$LIST" -eq 1 ]; then
    printf '%s\t%s\n' "$name" "$grp"
    return 0
  fi
  _in_set "$grp" || return 0
  printf '\n──── %s  [%s]\n' "$name" "$grp"
  local ticket
  ticket="$(_pending_ticket "$name")"
  local rc=0
  "$@" || rc=$?
  if [ "$rc" -eq 3 ] && [ "$await_ok" -eq 1 ] && [ -z "$ticket" ] && [ -n "$_candidate" ]; then
    printf '   ⛔ %s — SÜRÜM ADAYINDA KANIT YOK (%s)\n' "$name" "$_candidate"
    fail=1
  elif [ "$rc" -eq 3 ] && [ "$await_ok" -eq 1 ] && [ -z "$ticket" ]; then
    printf '   ⏳ %s — KANIT BEKLİYOR (yeşil sayılmaz)\n' "$name"
    awaiting=$((awaiting + 1))
  elif [ "$rc" -eq 0 ]; then
    if [ -n "$ticket" ]; then
      # Bekleyen listede ama YEŞİL: liste bayat — kapı artık normal kapı olmalı.
      printf '   ⛔ %s bekleyen listede (%s) ama YEŞİL — tools/ci_pending_gates.tsv satırını SİL\n' "$name" "$ticket"
      fail=1
    else
      printf '   ✅ %s\n' "$name"
    fi
  elif [ -n "$ticket" ]; then
    # Bekleyen kapı: kırmızı GÖRÜNÜR kalır, sahibi bilet taşır, CI'ı bu PR'da kırmaz.
    printf '   ⏸ %s KIRMIZI — BEKLEYEN kapı, bilet %s (tools/ci_pending_gates.tsv); düzelince satırı sil\n' "$name" "$ticket"
    pending_red=$((pending_red + 1))
  else
    printf '   ⛔ %s BAŞARISIZ\n' "$name"
    fail=1
  fi
}
run()       { local n="$1"; shift; _run_in py "$n" "$@"; }
run_dart()  { local n="$1"; shift; _run_in dart "$n" "$@"; }
run_heavy() { local n="$1"; shift; _run_in heavy "$n" "$@"; }
run_evidence() { local n="$1"; shift; await_ok=1; _run_in py "$n" "$@"; await_ok=0; }  # py kümesi; çıkış 3 = kanıt bekliyor

run "ruleset şeması + linter"        python3 tools/validate_ruleset.py
run "kütüphane dürüstlük kuralları"  python3 tools/validate_library.py
run "gitar yolu içerik şeması"         python3 tools/validate_guitar_journey.py
run_dart "gitar yolu paket bütünlüğü"       dart run tool/build_guitar_integrity_manifest.dart --check
run "gitar yolu kapı öz-testi"          python3 -B -m unittest tools/test_validate_guitar_journey.py
run "nota gözlemi atıf kapsamı"          python3 -B -m unittest discover -s tools -p test_validate_references_scope.py
run "içerik-atıf süpürmesi"        python3 tools/validate_references.py
run "START HERE şeridi (türetim)"    python3 tools/validate_starters.py
run "starter kapısı öz-testi"        python3 tools/validate_starters.py --selftest
run "koşum envanteri (kapsam)"       python3 tools/validate_runner_inventory.py
run "CI kapsaması (kapı ↔ iş)"       python3 tools/check_gate_ci_coverage.py
run "CI kapsama kapısı öz-testi"     python3 tools/check_gate_ci_coverage.py --selftest
run "kapsama tabanı öz-testi"        python3 -B -m unittest discover -s tools -p test_check_coverage.py
run "Rust üretim kapsaması denetleyicisi öz-testi (YENİ-45)" python3 -B tools/check_rust_native_coverage.py --selftest
run "coverage:ignore bekçisi (OST-145)"  python3 tools/check_coverage_ignore.py
run "coverage:ignore bekçisi öz-testi"   python3 -B -m unittest discover -s tools -p test_check_coverage_ignore.py
run "ölü kod kapısı (OST-123; muafsız ölü dosya = kırmızı)" python3 -B tools/check_dead_code.py
run "ölü kod kapısı öz-testi (OST-123; kasıtlı ölü dosyada kırmızı)" python3 -B -m unittest discover -s tools -p test_check_dead_code.py
RELEASE_GUARD_CI=""
if [ "$CI_MODE" -eq 1 ]; then RELEASE_GUARD_CI="--ci"; fi  # CI: boş release/* listesi = sığ klon = yeşil DEĞİL (OST-219)
run "sürüm bekçisi (OST-010)"           python3 -B tools/check_release_version.py $RELEASE_GUARD_CI
run "sürüm adayı kuralları (OST-219/H-42; release/* dalında commit'li mağaza kaydı ≤ 7 gün ister)" python3 -B tools/check_release_version.py --auto-candidate
run "sürüm bekçisi öz-testi (OST-010)"  python3 -B -m unittest discover -s tools -p test_check_release_version.py
run "boyut bütçesi tabanı geçerli (OST-127; tavan kuraldan yeniden hesaplanır)" python3 -B tools/check_size_budget.py --baseline tools/size_baseline.v1.json
run "boyut bütçesi denetleyici öz-testi (OST-127)" python3 -B -m unittest discover -s tools -p test_check_size_budget.py
run "boyut ölçüm çıkarıcı öz-testi (OST-127)" python3 -B -m unittest discover -s tools -p test_measure_bundle_sizes.py
run "boyut bütçesi CI bağlama bekçisi (OST-127)" python3 -B -m unittest discover -s tools -p test_size_budget_ci_wiring.py
run "test kitaplığı pakette yok: denetleyici + CI bağı öz-testi (O2-086)" python3 -B -m unittest discover -s tools -p test_check_no_probe_library.py
run "izin eklentisi sürüm kapısı (OST-223; tam sabit + Android >=14.1.0)" python3 -B tools/check_permission_handler_pin.py
run "izin eklentisi sürüm kapısı öz-testi (OST-223)" python3 -B -m unittest discover -s tools -p test_check_permission_handler_pin.py
run "seviye testi Aguado atfı yok (YENİ-51)" python3 -B -m unittest discover -s tool -p test_yeni51_aguado.py
run "CI sertleştirme bekçisi (OST-089)"  python3 tools/check_workflow_hardening.py
run "CI sertleştirme bekçisi öz-testi"   python3 -B -m unittest discover -s tools -p test_check_workflow_hardening.py
run "commit kimliği kapısı öz-testi (OST-280)"  python3 -B -m unittest discover -s tools -p test_check_commit_identity.py
run "birleşik manifest izin beyaz listesi öz-testi (OST-057)" python3 -B -m unittest discover -s tools -p test_verify_merged_manifest_no_camera.py
run "MUT-A hijyeni (izlenen dosya kirlenmez)" python3 -B -m unittest discover -s tools -p test_gate_mutation_hygiene.py
run "gitar teknik derlemesi testleri" python3 -B -m unittest discover -s tools -p test_guitar_techs_corpus.py
run "hasat fikstürü: yeşil + sabotajda kırmızı" python3 -B -m unittest discover -s tools -p test_harvest_source.py
run "integration_test sonuç denetleyicisi öz-testi (OST-211)" python3 -B -m unittest discover -s tools -p test_check_integration_result.py
run "Android birim testi: kaynak ↔ pin eşliği + CI adım bağı (OST-129)" python3 -B tools/check_android_unit_results.py --check-sources --check-workflow
run "Android birim testi sonuç denetleyicisi öz-testi (OST-129; 0 test = kırmızı)" python3 -B -m unittest discover -s tools -p test_check_android_unit_results.py
run "CI ağ yeniden denemesi öz-testi (OST-267; test/derleme kırmızısı yeniden denenmez)" python3 -B -m unittest discover -s tools -p test_ci_net_retry.py
run "native XCTest sonuç denetleyicisi öz-testi (OST-129; H1 sonucu yoksa KANIT BEKLİYOR=3)" python3 -B -m unittest discover -s tools -p test_check_native_xctest_result.py
run_evidence "integration_test H1 sonucu (OST-211; sonuç yoksa 'SONUÇ YOK — D-KT1 bekleniyor')" python3 -B tools/check_integration_result.py --latest
run_evidence "XCTest H1 sonucu (O2-100)" python3 -B tools/check_native_xctest_result.py --latest
run "gizlilik manifesti ↔ kod"       python3 tools/validate_privacy_manifest.py
run "gizlilik kapısı öz-testi"       python3 tools/validate_privacy_manifest.py --selftest
run "release imzası (sessiz düşme)"  python3 tools/validate_release_signing.py
run "imza kapısı öz-testi"           python3 tools/validate_release_signing.py --selftest
run "çalışma-anı çekmesi (görünür)"  python3 tools/validate_runtime_fetch.py
run "çekme kapısı öz-testi"          python3 tools/validate_runtime_fetch.py --selftest
run "kalıcılık duruşu (görünür)"     python3 tools/validate_persistence.py
run "kalıcılık kapısı öz-testi"      python3 tools/validate_persistence.py --selftest
run "şablon-varlık denetimi (D8)"    python3 tools/validate_template_assets.py
run "şablon-varlık öz-testi"         python3 tools/validate_template_assets.py --selftest
run "mağaza metni mekanik kısıt (H-78)" python3 tools/validate_store_listing_limits.py
run "mekanik kısıt kapısı öz-testi"  python3 tools/validate_store_listing_limits.py --selftest
run "mağaza metni UTF-8 regresyonları" python3 -B -m unittest discover -s tools -p test_validate_store_listing_limits.py
run "mağaza metni ↔ ders sayımı (OST-209)" python3 tools/validate_store_listing_counts.py
run "ders sayımı kapısı öz-testi"    python3 tools/validate_store_listing_counts.py --selftest
run "ders sayımı kapısı testleri (OST-209)" python3 -B -m unittest discover -s tools -p test_validate_store_listing_counts.py
run "pratik edilebilir ders sayımı testleri (YENİ-43)" python3 -B -m unittest tools/test_count_practicable.py
run "mağaza durum notu + tarihsel belge bekçisi (OST-116)" python3 -B -m unittest discover -s tools -p test_store_ost116_durum.py
run_heavy "MUT-A (kapılar ısırıyor mu)"     python3 tools/gate_mutation_test.py
run_heavy "MUT-A log öz-testi (doluyor mu)" python3 tools/gate_mutation_test.py --selftest-log
run "pozitif ikiz (kapı desenleri)"   bash -c 'python3 tools/validate_surface_honesty.py --selftest && python3 tools/validate_color_tokens.py --selftest'
run "l10n vaat taraması öz-testi"     python3 -B -m unittest discover -s tools -p test_l10n_promise_guard.py
run "l10n P1 düzeltme bekçileri (OST-103)" python3 -B -m unittest discover -s tools -p 'test_l10n_p1_*.py'
run "l10n kurs bölme testleri" python3 -B -m unittest discover -s tools -p test_l10n_course_split.py
run "l10n iade rehberi metni bekçisi (OST-230)" python3 -B -m unittest discover -s tools -p test_l10n_ost230_iade_rehberi.py
run "l10n yeni sürüm bildirimi bekçisi (OST-270; YENİ-58)" python3 -B -m unittest discover -s tools -p test_l10n_ost270_yeni_surum.py
run "l10n üyelik geçerlilik metni bekçisi (OST-077; YENİ-58)" python3 -B -m unittest discover -s tools -p test_l10n_ost077_gecerlilik.py
run "l10n P2-A sus belirteci bekçisi (OST-103)" python3 -B -m unittest discover -s tools -p test_l10n_p2_a_rest_belirteci.py
run "l10n ders kökü kalıcı kuralları (OST-015/OST-284)" python3 -B -m unittest discover -s tools -p test_l10n_ost015_ders_koku.py
run "yüzey dürüstlüğü (vaat+yetenek)" python3 tools/validate_surface_honesty.py
run "yüzey bekçisi hız düzeltmesi (eski=yeni, OST-142)" python3 -B -m unittest discover -s tools -p test_surface_context_speed.py
run "renk token kapısı öz-testi (pozitif kontrol + hedef kapsama)" python3 -B -m unittest discover -s tools -p test_validate_color_tokens.py
run "renk token kapısı"               python3 tools/validate_color_tokens.py
run "layout token tavanı öz-testi (OST-108)" python3 -B -m unittest discover -s tools -p test_validate_layout_tokens.py
run "layout token tavanı (aralık/yazı/yarıçap, ratchet)" python3 tools/validate_layout_tokens.py
run "kapsam-dışı üretici öz-testi (YENİ-53)" python3 -B -m unittest discover -s tools -p test_gen_out_of_scope.py
run "kapsam-dışı listesi (türetim)"   python3 tools/gen_out_of_scope.py --check
run "öksüz-anahtar + şema sürümü"     python3 tools/validate_orphan_keys.py
run "canlı yüzey sözleşmesi"       python3 tools/gen_posture_contract.py --check
run "canlı ses sözleşmesi"          python3 tools/gen_audio_contract.py --check
run "eşik türetimi (artefakt↔config)" python3 tools/derive_posture_thresholds.py --check
run "gözlem işareti sözleşmesi"     python3 tools/validate_observation_cues.py
run "uzman-bekleyen envanteri"        python3 tools/gen_expert_inventory.py --check
run "uzman envanteri --check öz-testi (yazma 0)" python3 -B -m unittest discover -s tools -p test_gen_expert_inventory.py
run "git kancaları (çalışma ağacı uyarısı, kişisel yol)" python3 -B -m unittest discover -s tools -p test_git_hooks.py
run "placeholder kaydı"               python3 tools/gen_placeholder_register.py --check
run "gezilebilirlik aday kümesi"     python3 tools/gen_screen_candidates.py --check
run "aday-kümesi öz-testi"           python3 tools/gen_screen_candidates.py --selftest
run "ekran × durum tablosu (YENİ-32)"  python3 -B -m unittest tools/test_screen_state_table.py
run "A4 engel taksonomisi"           python3 tools/validate_block_taxonomy.py
run "taksonomi öz-testi"             python3 tools/validate_block_taxonomy.py --selftest
run "kapalı yol (iki yön)"           python3 tools/validate_closed_paths.py
run "kapalı yol öz-testi"            python3 tools/validate_closed_paths.py --selftest
run "DEFTER tazeliği"                python3 tools/defter_freshness.py
run "tazelik kapısı öz-testi"        python3 tools/defter_freshness.py --selftest
run "yer tutucu ↔ KULLANICI yüzeyi" python3 tools/validate_placeholder_surface.py
run "yer tutucu kapısı öz-testi"     python3 tools/validate_placeholder_surface.py --selftest
run "pozitif-ikiz denetimi"        python3 tools/positive_twin_audit.py
run "fixture envanteri"               python3 tools/fixture_check.py
run "replay (3 çalgı)"                python3 tools/replay_check.py
run "uçtan-uca oturum (3 çalgı)"      python3 tools/verify_end_to_end_session.py
run_dart "ostinato_posture testleri"    bash -c 'cd packages/ostinato_posture && dart test'
run_dart "kabuk widget testleri"        flutter test
run_dart "ostinato_audio testleri"         bash -c 'cd packages/ostinato_audio && dart test'
run_dart "dart analyze (audio+postür)"  bash -c 'cd packages/ostinato_audio && dart analyze && cd ../ostinato_posture && dart analyze'
run_dart "flutter analyze (kabuk)"      flutter analyze lib test

[ "$LIST" -eq 1 ] && exit 0
printf '\n──── KAPSAM (bu koşum neyi kapsadı) — küme: %s\n' "$SET"
python3 tools/validate_runner_inventory.py --kapsam
printf '   %s python kapisi · MUT-A mutasyon suiti · pozitif ikiz\n' "$(grep -cE '^run(_heavy)? .*python3' "$0")"
printf '   KAPSAM DISI: tools/evidence (elle tazelenir) · cihaz-duzeyi render (O-036)\n'
printf '\n════════════════════════════════════\n'
if [ "$pending_red" -gt 0 ]; then
  printf '⏸ %s BEKLEYEN kapı KIRMIZI (bilet sahipli, tools/ci_pending_gates.tsv) — bunlar yeşil sayılmaz\n' "$pending_red"
fi
if [ "$awaiting" -gt 0 ]; then
  printf '⏳ %s kapı KANIT BEKLİYOR (SONUÇ YOK — D-KT1 bekleniyor) — bunlar yeşil sayılmaz\n' "$awaiting"
fi
if [ "$fail" -eq 0 ] && [ "$pending_red" -eq 0 ] && [ "$awaiting" -eq 0 ]; then
  printf '✅ TÜM KAPILAR YEŞİL\n'
elif [ "$fail" -eq 0 ]; then
  printf '✅ çalışan kapılar yeşil — %s bekleyen kapı biletli kırmızı, %s kapı kanıt bekliyor\n' "$pending_red" "$awaiting"
else
  printf '⛔ EN AZ BİR KAPI KIRMIZI — yukarıda adıyla yazılı\n'
fi
exit "$fail"
