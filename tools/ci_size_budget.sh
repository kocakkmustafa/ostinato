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
git fetch --no-tags --depth=1 origin main
base="$work/size-baseline.base.json"
if git cat-file -e FETCH_HEAD:tools/size_baseline.v1.json 2>/dev/null; then
  git show FETCH_HEAD:tools/size_baseline.v1.json > "$base"
else
  echo "BİLGİ: main'de tools/size_baseline.v1.json yok (ilk PR) — taban kendisiyle karşılaştırılıyor"
  cp tools/size_baseline.v1.json "$base"
fi

python3 tools/check_size_budget.py --baseline tools/size_baseline.v1.json \
  --measurement "$measurement" --base-baseline "$base"
