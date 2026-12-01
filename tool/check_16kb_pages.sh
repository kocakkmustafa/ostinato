#!/usr/bin/env bash
# OST-062 (R0): Android 16 KB sayfa uyumu denetimi.
#
# Google Play: Android 15+ hedefli uygulamalar 64-bit cihazlarda 16 KB sayfayı
# desteklemeli; 2027-02-01'den sonra desteklemeyen güncelleme yayımlanamaz
# (https://developer.android.com/guide/practices/page-sizes). Kural: her
# 64-bit (ELF64: arm64-v8a, x86_64) .so'nun TÜM PT_LOAD bölümleri en az 0x4000
# (16384) hizalı olmalı. 32-bit (ELF32: armeabi-v7a) için 16 KB şartı yoktur;
# bilgi satırı olarak basılır, başarısızlığa sayılmaz. Bit sayısı yoldan değil
# ELF başlığından (`Class:`) okunur.
#
# Kullanım:
#   tool/check_16kb_pages.sh [--name <dosya_adı.so>] <hedef>...
#     hedef: .so dosyası | dizin (özyinelemeli .so) | .apk | .aab
#     --name: yalnız bu dosya adındaki kütüphaneleri denetle (ör. kendi Rust
#             kütüphanemiz: libostinato_native.so); verilmezse hepsi.
#   LLVM_READELF=<yol> ile okuyucu seçilebilir (varsayılan: PATH, sonra
#   ANDROID_NDK_HOME / ANDROID_HOME / ~/Library/Android/sdk altındaki en yeni NDK).
#   Not: zip içi hizalama (`zipalign -c -P 16`) bu betiğin işi değildir.
#
# Çıkış: 0 hepsi uygun · 1 en az bir 64-bit .so uygunsuz ya da hiç .so yok ·
#        2 kullanım/araç hatası.
set -uo pipefail

REQUIRED=16384
NAME_FILTER=""

usage() {
  echo "Kullanım: tool/check_16kb_pages.sh [--name <dosya.so>] <.so|dizin|.apk|.aab>..." >&2
  echo "Ayrıntı: betiğin başındaki yorum bloğu." >&2
  exit 2
}
if [ "${1:-}" = "--name" ]; then
  [ "$#" -ge 3 ] || usage
  NAME_FILTER="$2"; shift 2
fi
[ "$#" -ge 1 ] || usage

find_readelf() {
  if [ -n "${LLVM_READELF:-}" ] && [ -x "${LLVM_READELF}" ]; then echo "${LLVM_READELF}"; return; fi
  if command -v llvm-readelf >/dev/null 2>&1; then command -v llvm-readelf; return; fi
  local root cand
  for root in "${ANDROID_NDK_HOME:-}" "${ANDROID_NDK_ROOT:-}"; do
    [ -n "$root" ] || continue
    for cand in "$root"/toolchains/llvm/prebuilt/*/bin/llvm-readelf; do
      [ -x "$cand" ] && { echo "$cand"; return; }
    done
  done
  for root in "${ANDROID_HOME:-}" "${ANDROID_SDK_ROOT:-}" "$HOME/Library/Android/sdk" "$HOME/Android/Sdk"; do
    [ -n "$root" ] || continue
    cand=""
    # sürüm adına göre sıralı; sonuncusu en yeni NDK (boşluklu yol güvenli)
    while IFS= read -r c; do cand="$c"; done < <(find "$root/ndk" -maxdepth 8 -path '*/toolchains/llvm/prebuilt/*/bin/llvm-readelf' 2>/dev/null | sort -V)
    [ -n "$cand" ] && [ -x "$cand" ] && { echo "$cand"; return; }
  done
  return 1
}

READELF="$(find_readelf)" || { echo "HATA: llvm-readelf bulunamadı (NDK kurulu mu? LLVM_READELF ver)." >&2; exit 2; }

# ELF sınıfı: ELF64 | ELF32 | boş (okunamadı)
elf_class() { "$READELF" -h "$1" 2>/dev/null | awk '/Class:/ { print $2; exit }'; }

# Bir .so'nun en küçük PT_LOAD hizası (ondalık; okunamazsa -1). `llvm-readelf -lW`:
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
  local label="$1" file="$2" align class verdict
  class="$(elf_class "$file")"
  align="$(min_load_align "$file")"
  checked=$((checked + 1))
  if [ "$align" -lt 0 ] || [ -z "$class" ]; then
    verdict="HATA(okunamadı)"; fail=1
  elif [ "$align" -ge "$REQUIRED" ]; then
    verdict="PASS"
  elif [ "$class" = "ELF32" ]; then
    verdict="INFO(32-bit; 16 KB şartı yok)"
  else
    verdict="FAIL"; fail=1
  fi
  printf '%-8s align=%-6s class=%-6s %s\n' "$verdict" "$align" "${class:-?}" "$label"
}

want() { # dosya adı süzgeci
  [ -z "$NAME_FILTER" ] || [ "$(basename "$1")" = "$NAME_FILTER" ]
}

check_zip() {
  local zip="$1" entry
  [ -n "$TMPFILE" ] || TMPFILE="$(mktemp "${TMPDIR:-/tmp}/check16kb.XXXXXX")"
  while IFS= read -r entry; do
    want "$entry" || continue
    unzip -p "$zip" "$entry" >"$TMPFILE" 2>/dev/null || { echo "HATA: $entry çıkarılamadı" >&2; fail=1; continue; }
    report "$zip!$entry" "$TMPFILE"
  done < <(unzip -Z1 "$zip" | grep -E '(^|/)lib/[^/]+/[^/]+\.so$')
}

for target in "$@"; do
  if [ -d "$target" ]; then
    while IFS= read -r so; do want "$so" && report "$so" "$so"; done < <(find "$target" -type f -name '*.so' | sort)
  elif [ -f "$target" ]; then
    case "$target" in
      *.so) want "$target" && report "$target" "$target" ;;
      *.apk|*.aab) check_zip "$target" ;;
      *) echo "HATA: desteklenmeyen hedef: $target" >&2; fail=1 ;;
    esac
  else
    echo "HATA: bulunamadı: $target" >&2; exit 2
  fi
done

if [ "$checked" -eq 0 ]; then echo "HATA: hiç .so bulunamadı${NAME_FILTER:+ (süzgeç: $NAME_FILTER)}." >&2; exit 1; fi
if [ "$fail" -eq 0 ]; then echo "SONUÇ: PASS ($checked .so; gereken hiza >= $REQUIRED)"; else echo "SONUÇ: FAIL"; fi
exit "$fail"
