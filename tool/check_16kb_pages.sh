#!/usr/bin/env bash
# OST-062 (R0): Android 16 KB sayfa uyumu denetimi.
#
# Google Play: Android 15+ hedefli uygulamalar 64-bit cihazlarda 16 KB sayfayı
# desteklemeli; 2027-02-01'den sonra desteklemeyen güncelleme yayımlanamaz
# (https://developer.android.com/guide/practices/page-sizes). Kural: her
# 64-bit (arm64-v8a, x86_64) .so'nun TÜM PT_LOAD bölümleri en az 0x4000 (16384)
# hizalı olmalı. 32-bit (armeabi-v7a) için 16 KB şartı yoktur; bilgi satırı
# olarak basılır, başarısızlığa sayılmaz.
#
# Kullanım:
#   tool/check_16kb_pages.sh <hedef>...
#     hedef: .so dosyası | dizin (özyinelemeli .so) | .apk | .aab
#   LLVM_READELF=<yol> ile okuyucu seçilebilir (varsayılan: PATH, sonra
#   ANDROID_NDK_HOME / ANDROID_HOME / ~/Library/Android/sdk altındaki en yeni NDK).
#
# Çıkış: 0 hepsi uygun · 1 en az bir 64-bit .so uygunsuz ya da hiç .so yok ·
#        2 kullanım/araç hatası.
set -uo pipefail

REQUIRED=16384

usage() { sed -n '2,19p' "$0" | sed 's/^# \{0,1\}//' >&2; exit 2; }
[ "$#" -ge 1 ] || usage

find_readelf() {
  if [ -n "${LLVM_READELF:-}" ] && [ -x "${LLVM_READELF}" ]; then echo "${LLVM_READELF}"; return; fi
  if command -v llvm-readelf >/dev/null 2>&1; then command -v llvm-readelf; return; fi
  local root cand
  for root in "${ANDROID_NDK_HOME:-}" "${ANDROID_NDK_ROOT:-}"; do
    [ -n "$root" ] && for cand in "$root"/toolchains/llvm/prebuilt/*/bin/llvm-readelf; do
      [ -x "$cand" ] && { echo "$cand"; return; }
    done
  done
  for root in "${ANDROID_HOME:-}" "${ANDROID_SDK_ROOT:-}" "$HOME/Library/Android/sdk" "$HOME/Android/Sdk"; do
    [ -n "$root" ] || continue
    # sürüm adına göre sıralı; sonuncusu en yeni NDK
    for cand in $(ls -d "$root"/ndk/*/toolchains/llvm/prebuilt/*/bin/llvm-readelf 2>/dev/null | sort -V | tail -1); do
      [ -x "$cand" ] && { echo "$cand"; return; }
    done
  done
  return 1
}

READELF="$(find_readelf)" || { echo "HATA: llvm-readelf bulunamadı (NDK kurulu mu? LLVM_READELF ver)." >&2; exit 2; }

abi_of() {
  case "$1" in
    */arm64-v8a/*|arm64-v8a/*) echo arm64-v8a ;;
    */x86_64/*|x86_64/*) echo x86_64 ;;
    */armeabi-v7a/*|armeabi-v7a/*) echo armeabi-v7a ;;
    */x86/*|x86/*) echo x86 ;;
    *) echo unknown ;;
  esac
}

# Bir .so'nun en küçük PT_LOAD hizası (ondalık). `llvm-readelf -lW` satırı:
#   LOAD <off> <vaddr> <paddr> <filesz> <memsz> <flags...> <align>
min_load_align() {
  local hex v min=-1
  # macOS awk'ta strtonum yok: onaltılıyı bash hesaplar.
  while IFS= read -r hex; do
    hex="${hex#0x}"
    v=$((16#$hex))
    if [ "$min" -lt 0 ] || [ "$v" -lt "$min" ]; then min="$v"; fi
  done < <("$READELF" -lW "$1" 2>/dev/null | awk '$1 == "LOAD" { print $NF }')
  echo "$min"
}

fail=0
checked=0
TMPFILE=""
cleanup() { [ -n "$TMPFILE" ] && [ -f "$TMPFILE" ] && rm -f "$TMPFILE"; }
trap cleanup EXIT

report() { # etiket dosya
  local label="$1" file="$2" abi align verdict
  abi="$(abi_of "$label")"
  align="$(min_load_align "$file")"
  checked=$((checked + 1))
  if [ "$align" -lt 0 ]; then
    verdict="HATA(okunamadı)"; fail=1
  elif [ "$align" -ge "$REQUIRED" ]; then
    verdict="PASS"
  elif [ "$abi" = "armeabi-v7a" ] || [ "$abi" = "x86" ]; then
    verdict="INFO(32-bit; 16 KB şartı yok)"
  else
    verdict="FAIL"; fail=1
  fi
  printf '%-8s align=%-6s abi=%-12s %s\n' "$verdict" "$align" "$abi" "$label"
}

check_zip() {
  local zip="$1" entry
  TMPFILE="$(mktemp "${TMPDIR:-/tmp}/check16kb.XXXXXX")"
  while IFS= read -r entry; do
    unzip -p "$zip" "$entry" >"$TMPFILE" 2>/dev/null || { echo "HATA: $entry çıkarılamadı" >&2; fail=1; continue; }
    report "$zip!$entry" "$TMPFILE"
  done < <(unzip -Z1 "$zip" | grep -E '(^|/)lib/[^/]+/[^/]+\.so$')
}

for target in "$@"; do
  if [ -d "$target" ]; then
    while IFS= read -r so; do report "$so" "$so"; done < <(find "$target" -type f -name '*.so' | sort)
  elif [ -f "$target" ]; then
    case "$target" in
      *.so) report "$target" "$target" ;;
      *.apk|*.aab) check_zip "$target" ;;
      *) echo "HATA: desteklenmeyen hedef: $target" >&2; fail=1 ;;
    esac
  else
    echo "HATA: bulunamadı: $target" >&2; exit 2
  fi
done

if [ "$checked" -eq 0 ]; then echo "HATA: hiç .so bulunamadı." >&2; exit 1; fi
if [ "$fail" -eq 0 ]; then echo "SONUÇ: PASS ($checked .so; gereken hiza >= $REQUIRED)"; else echo "SONUÇ: FAIL"; fi
exit "$fail"
