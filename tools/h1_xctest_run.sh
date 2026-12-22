#!/usr/bin/env bash
# O2-100 — H1'de RunnerTests (XCTest) koşusu + depoya girebilir sonuç klasörü.
#
# Kullanım (temiz ağaçta):
#   tools/h1_xctest_run.sh <cihaz-kimliği> "<model>" "<işletim-sistemi-sürümü>"
#   örnek: tools/h1_xctest_run.sh <cihaz-kimliği> "iPhone 15 Pro" "iOS 17.5"
#
# Çıktı: docs/evidence/xctest/<commit>/{summary.json,tests.json,meta.json}  (commit'lenmesi H1'in/Yönetim'in işidir).
# Gizlilik: ham .xcresult ve xcresulttool çıktısı cihaz adı ile kimliğini taşır; yalnız depo DIŞI geçici klasörde durur
# ve çıkışta silinir. Depoya sayılar, sonuç ve test adları girer; meta'ya yalnız model + sürüm.
# Bu betik simülatör açmaz, mağazaya hiçbir şey yazmaz.
set -euo pipefail

if [ "$#" -ne 3 ]; then
  echo "kullanım: tools/h1_xctest_run.sh <cihaz-kimliği> \"<model>\" \"<işletim-sistemi-sürümü>\"" >&2
  exit 64
fi
device="$1"
model="$2"
os_version="$3"

cd "$(dirname "${BASH_SOURCE[0]}")/.."

case "$os_version" in
  "iOS "* | "iPadOS "*) ;;
  *) echo "DUR: XCTest yalnız iOS/iPadOS cihazında koşar; koşu başlamadı." >&2; exit 64 ;;
esac

if ! python3 -B tools/check_integration_result.py --check-device --model "$model" --os "$os_version"; then
  echo "DUR: model ya da sürüm yazımı kabul edilmiyor; koşu başlamadı." >&2
  exit 64
fi
# Öteki H1 betiğinin henüz commit'lenmemiş sonucu ağacı kirli SAYMAZ; geri kalan her değişiklik sayar.
stop_if_dirty() {
  if [ -n "$(git status --porcelain --untracked-files=all -- . \
      ':(exclude)docs/evidence/integration' ':(exclude)docs/evidence/xctest')" ]; then
    echo "DUR: ağaç temiz değil ($1); kirli ağaçtan koşu kanıt sayılmaz (meta dirty=false şart)." >&2
    git status --short >&2
    exit 65
  fi
}

commit="$(git rev-parse HEAD)"
stop_if_dirty "koşudan önce"
out="docs/evidence/xctest/${commit}"
if [ -e "$out" ]; then
  echo "DUR: bu commit için sonuç klasörü zaten var; üzerine yazılmaz. Kırmızı sonucu yeniden koşacaksan önce onu sil: $out" >&2
  exit 66
fi
work="$(mktemp -d)"
# Yarım koşuda ham çıktı da meta'sız sonuç da KALMAZ.
cleanup() {
  rm -rf "$work"
  if [ -d "$out" ] && [ ! -f "$out/meta.json" ]; then
    rm -f "$out/summary.json" "$out/tests.json"
    rmdir "$out" 2>/dev/null || true
  fi
}
trap cleanup EXIT

flutter_version="$(flutter --version --machine | python3 -c 'import json,sys; print(json.load(sys.stdin)["frameworkVersion"])')"
flutter pub get --enforce-lockfile
flutter build ios --config-only --debug --no-codesign --no-pub
started="$(date -u +%Y-%m-%dT%H:%M:%SZ)"

# RunnerTests hedefinde imza takımı yazılı değildir; gerçek cihaz için uygulamanınki verilir (depoda açık değer).
team="$(sed -n 's/.*DEVELOPMENT_TEAM = \([A-Z0-9]*\);.*/\1/p' ios/Runner.xcodeproj/project.pbxproj | sort -u | head -n 1)"
status=0
xcodebuild test -workspace ios/Runner.xcworkspace -scheme Runner -configuration Debug \
  -destination "id=$device" -only-testing:RunnerTests -parallel-testing-enabled NO "DEVELOPMENT_TEAM=$team" \
  -resultBundlePath "$work/run.xcresult" || status=$?
finished="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
stop_if_dirty "koşu izlenen dosyayı değiştirdi"

# Okunamayan .xcresult burada boş dosya bırakır; nedeni aşağıdaki denetim yazar.
xcrun xcresulttool get test-results summary --path "$work/run.xcresult" > "$work/summary.json" || true
xcrun xcresulttool get test-results tests --path "$work/run.xcresult" > "$work/tests.json" || true
mkdir -p "$out"
if ! python3 -B tools/check_native_xctest_result.py --sanitize "$work/summary.json" "$work/tests.json" "$out"; then
  echo "DUR: XCTest koşusu okunabilir bir sonuç bırakmadı (koşu çıkışı: $status); teslim edilecek sonuç YOK." >&2
  exit 67
fi
python3 -B tools/check_integration_result.py --emit-meta "$out/meta.json" \
  --commit "$commit" --dirty false --model "$model" --os "$os_version" \
  --started "$started" --finished "$finished" --flutter-version "$flutter_version"

if ! python3 -B tools/check_native_xctest_result.py --result "$out" --expect-commit "$commit"; then
  echo "DUR: sonuç KIRMIZI; bu klasörü commit'leme (yeniden koşmadan önce sil)." >&2
  [ "$status" -ne 0 ] || status=1
elif [ "$status" -ne 0 ]; then
  # Denetim yeşil ama koşu komutu başarısız: böyle bir klasör yeşil kanıt sanılmasın.
  echo "DUR: koşu komutu başarısız (çıkış $status); sonuç teslim edilmez, klasör silindi." >&2
  rm -f "$out/summary.json" "$out/tests.json" "$out/meta.json"
  rmdir "$out"
  exit "$status"
fi
echo "koşu çıkışı/denetim: $status — sonuç klasörü: $out"
exit "$status"
