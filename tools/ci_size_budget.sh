#!/usr/bin/env bash
# OST-127 boyut bütçesi kapısı — CI release işlerinin son adımı (derlemeden SONRA).
#
#   tools/ci_size_budget.sh android build/app/outputs/bundle/release/app-release.aab
#   tools/ci_size_budget.sh ios     build/ios/iphoneos/Runner.app
#
# Ek derleme YOK: iş zaten ürettiği artefaktı ölçer. Ölçüm okunamazsa (çıkış 2) ya da tavan
# aşılırsa (çıkış 1) iş kırmızıdır; adım gevşetilemez (continue-on-error / koşullu atlama yok).
# Ham ölçüm günlüğe yazılır: taban CI sayılarından yazılır (docs/gates/BOYUT-BUTCE.md).
set -euo pipefail

platform="${1:?platform (android|ios) gerekli}"
artifact="${2:?artefakt yolu gerekli}"
work="${RUNNER_TEMP:-$(mktemp -d)}"
measurement="$work/size-measurement-$platform.json"

python3 tools/measure_bundle_sizes.py "$platform" "$artifact" --out "$measurement"
cat "$measurement"

# Tabana göre kayıtsız tavan artışı denetimi: main'deki taban dosyasıyla karşılaştırılır.
# Tek bootstrap durumu: main'de taban dosyası henüz yoksa (bu kapıyı ekleyen ilk PR) kendisiyle
# karşılaştırılır; birleştikten sonra dosya main'de bulunur ve bu dal bir daha çalışmaz.
# `--depth=1` ortak klonu sığ yapar: CI dışında getirme YOK, yereldeki origin/main okunur (yoksa çıkış 2).
if [ "${GITHUB_ACTIONS:-}" = "true" ]; then
  git fetch --no-tags --depth=1 origin main
  main_ref=FETCH_HEAD
else
  main_ref=origin/main
  git rev-parse --verify --quiet "$main_ref^{commit}" >/dev/null || { echo "OKUNAMADI: yerelde origin/main yok" >&2; exit 2; }
fi
base="$work/size-baseline.base.json"
if git cat-file -e "$main_ref:tools/size_baseline.v1.json" 2>/dev/null; then
  git show "$main_ref:tools/size_baseline.v1.json" > "$base"
else
  echo "BİLGİ: main'de tools/size_baseline.v1.json yok (ilk PR) — taban kendisiyle karşılaştırılıyor"
  cp tools/size_baseline.v1.json "$base"
fi

python3 tools/check_size_budget.py --baseline tools/size_baseline.v1.json \
  --measurement "$measurement" --base-baseline "$base"
