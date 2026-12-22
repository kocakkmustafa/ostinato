#!/usr/bin/env bash
# O2-114: Android 16 KB, paket İÇİNDEKİ konum. tool/check_16kb_pages.sh ELF bölüm
# hizasına bakar; bu betik, AAB'den üretilen telefon parçalarında her .so'nun
# sıkıştırılmadan ve 16 KB sınırında durduğunu denetler (zipalign -P 16).
#
# Kullanım: tool/check_16kb_package.sh <app.aab> <bundletool.jar> <zipalign>
# Çıkış: 0 uygun · 1 uygunsuz ya da kütüphaneli arm64 parçası yok · 2 kullanım/araç hatası.
set -uo pipefail

if [ "$#" -ne 3 ]; then
  echo "Kullanım: tool/check_16kb_package.sh <app.aab> <bundletool.jar> <zipalign>" >&2
  exit 2
fi
aab="$1"
bundletool="$2"
zipalign="$3"
for f in "$aab" "$bundletool"; do
  [ -f "$f" ] || { echo "HATA: bulunamadı: $f" >&2; exit 2; }
done
[ -x "$zipalign" ] || { echo "HATA: zipalign çalıştırılamıyor: $zipalign" >&2; exit 2; }

work="$(mktemp -d "${TMPDIR:-/tmp}/check16kbpkg.XXXXXX")" || exit 2
trap 'rm -rf "$work"' EXIT

java -jar "$bundletool" build-apks --bundle="$aab" --output="$work/out.apks" >"$work/bundletool.log" 2>&1 || {
  echo "HATA: bundletool parçaları üretemedi:" >&2
  tail -20 "$work/bundletool.log" >&2
  exit 2
}
unzip -q "$work/out.apks" -d "$work/apks" || exit 2

fail=0
checked=0
arm64=0
while IFS= read -r apk; do
  # zipinfo satırı: izinler sürüm sistem boyut tür YÖNTEM tarih saat ad
  methods="$(unzip -Z "$apk" 'lib/*' 2>/dev/null | awk '$NF ~ /\.so$/ { print $6 }')"
  [ -n "$methods" ] || continue
  checked=$((checked + 1))
  name="${apk#"$work"/apks/}"
  # grep -c reads all of its input: with pipefail, grep -q would close the pipe early
  # and the writer's SIGPIPE would turn a found line into "not found".
  if [ "$(unzip -Z1 "$apk" | grep -c '^lib/arm64-v8a/.*\.so$')" -gt 0 ]; then arm64=$((arm64 + 1)); fi
  if [ "$(printf '%s\n' "$methods" | grep -cv '^stor$')" -gt 0 ]; then
    echo "FAIL $name: sıkıştırılmış kütüphane var"; fail=1
  elif "$zipalign" -c -P 16 4 "$apk" >/dev/null 2>&1; then
    echo "PASS $name ($(printf '%s\n' "$methods" | wc -l | tr -d ' ') .so)"
  else
    echo "FAIL $name: 16 KB sınırında değil"; fail=1
  fi
done < <(find "$work/apks" -type f -name '*.apk' | sort)

if [ "$arm64" -eq 0 ]; then echo "HATA: kütüphane taşıyan arm64-v8a parçası yok." >&2; exit 1; fi
if [ "$fail" -eq 0 ]; then echo "SONUÇ: PASS ($checked parça, paket içi 16 KB)"; else echo "SONUÇ: FAIL"; fi
exit "$fail"
