#!/usr/bin/env bash
# SBOM'u (sbom/ostinato.cdx.json) yeniden üretir (OST-076). AĞIR İŞ: tam çözümleme yapar;
#   holding/bin/agir-is-kilidi calistir -- bash tools/gen_sbom.sh
# Önkoşullar (yerel makine; CI'da koşmaz, CI yalnız `check_licenses.py --check-fresh` denetler):
#   1. flutter pub get --enforce-lockfile        (.dart_tool/package_config.json)
#   2. (cd ios && pod install)                    (ios/Pods acknowledgements + Podfile.lock)
#   3. Gradle dağıtımı yerelde var (android/gradle/wrapper/gradle-wrapper.properties sürümü)
# Üretici: tools/gen_sbom.py (cdxgen 12.9.3 yoklaması ve neden kullanılmadığı o dosyanın başında).
set -euo pipefail
cd "$(dirname "$0")/.."

ver="$(grep -Eo 'gradle-[0-9][0-9.]*-(all|bin)\.zip' android/gradle/wrapper/gradle-wrapper.properties | head -1 | sed -E 's/^gradle-//; s/-(all|bin)\.zip$//')"
if [ -z "$ver" ]; then
  echo "⛔ gradle-wrapper.properties içinde Gradle sürümü okunamadı." >&2
  exit 2
fi
gradle_bin="$(ls -d "$HOME"/.gradle/wrapper/dists/gradle-"$ver"-*/*/gradle-"$ver"/bin/gradle 2>/dev/null | head -1 || true)"
if [ -z "$gradle_bin" ]; then
  gradle_bin="$(command -v gradle || true)"
fi
if [ -z "$gradle_bin" ]; then
  echo "⛔ Gradle $ver bulunamadı (yerel wrapper dağıtımı ya da PATH). Bir kez 'flutter build apk --release' koş." >&2
  exit 2
fi

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
(cd android && "$gradle_bin" :app:dependencies --configuration releaseRuntimeClasspath --console=plain --no-daemon) > "$tmp/gradle-deps.txt"
python3 tools/gen_sbom.py --gradle-deps "$tmp/gradle-deps.txt" --out sbom/ostinato.cdx.json
python3 tools/check_licenses.py
