#!/usr/bin/env bash
# OST-062 (R0): Rust ikilisinin tanımsız (dışarıdan içe alınan) sembol denetimi.
#
# Neden: (1) "ham ses cihazdan çıkmaz" garantisi bugün Dart `HttpOverrides`
# testiyle korunuyor; Rust soketi onu yakalamaz → ikilide ağ sembolü YASAK.
# (2) iOS'ta Apple "required reason API" sembolleri (dosya zaman damgası,
# sistem açılış zamanı, disk alanı...) `PrivacyInfo.xcprivacy` beyanı ister;
# hangi sembolün ikilide kaldığı ÖLÇÜLÜR (rust-lang/rust #114186).
# (3) Beklenmeyen yeni içe aktarım (ör. başka bir crate'in getirdiği libc
# çağrısı) beyaz liste dışı kalır ve kapıyı kırar.
#
# Kullanım:
#   tool/check_undefined_symbols.sh <ikili>...        denetle (beyaz liste + yasak)
#   tool/check_undefined_symbols.sh --list <ikili>... yalnız sembolleri yaz
#     ikili: Android .so (ELF) · iOS Mach-O (framework ikilisi, .dylib)
#   LLVM_NM=<yol> ile ELF okuyucu seçilebilir (varsayılan PATH, sonra NDK).
#
# Çıkış: 0 temiz · 1 yasak ya da beyaz liste dışı sembol · 2 kullanım/araç hatası.
# Beyaz liste bilerek DAR tutulur; R1+ yeni sembol getirirse bu dosya bilinçli
# olarak (gerekçeli PR ile) genişletilir.
set -uo pipefail

LIST_ONLY=0
if [ "${1:-}" = "--list" ]; then LIST_ONLY=1; shift; fi
[ "$#" -ge 1 ] || { sed -n '2,21p' "$0" | sed 's/^# \{0,1\}//' >&2; exit 2; }

# --- Yasak: ağ/soket/TLS/DNS (her zaman FAIL) --------------------------------
BANNED='^(socket|socketpair|connect|bind|listen|accept|accept4|send|sendto|sendmsg|recv|recvfrom|recvmsg|shutdown|getaddrinfo|freeaddrinfo|gai_strerror|gethostbyname|gethostbyname2|getsockname|getpeername|getsockopt|setsockopt|getifaddrs|freeifaddrs|if_nametoindex|res_[a-z_]+|SSL_.*|CFStream.*|CFSocket.*|nw_.*|NSURLSession.*|dlopen_preflight)$'

# --- iOS "required reason API" kategorileri (BİLGİ; beyanı gerektirir) --------
PRIVACY='^(stat|fstat|lstat|fstatat|stat64|fstat64|lstat64|getattrlist|fgetattrlist|getattrlistat|getattrlistbulk|statfs|fstatfs|statfs64|fstatfs64|getfsstat|mach_absolute_time|mach_continuous_time|clock_gettime|clock_gettime_nsec_np|sysctl|sysctlbyname|NSUserDefaults.*)$'

# --- Beyaz liste (tam eşleşme; ölçümle doldurulur) ----------------------------
ALLOWED='__ALLOWED_PLACEHOLDER__'

find_llvm_nm() {
  if [ -n "${LLVM_NM:-}" ] && [ -x "${LLVM_NM}" ]; then echo "${LLVM_NM}"; return; fi
  if command -v llvm-nm >/dev/null 2>&1; then command -v llvm-nm; return; fi
  local root cand
  for root in "${ANDROID_NDK_HOME:-}" "${ANDROID_NDK_ROOT:-}"; do
    [ -n "$root" ] && for cand in "$root"/toolchains/llvm/prebuilt/*/bin/llvm-nm; do
      [ -x "$cand" ] && { echo "$cand"; return; }
    done
  done
  for root in "${ANDROID_HOME:-}" "${ANDROID_SDK_ROOT:-}" "$HOME/Library/Android/sdk" "$HOME/Android/Sdk"; do
    [ -n "$root" ] || continue
    cand="$(ls -d "$root"/ndk/*/toolchains/llvm/prebuilt/*/bin/llvm-nm 2>/dev/null | sort -V | tail -1)"
    [ -n "$cand" ] && [ -x "$cand" ] && { echo "$cand"; return; }
  done
  return 1
}

magic() { head -c4 "$1" | od -An -tx1 | tr -d ' \n'; }

# Sembol adlarını (sıralı, tekil) yazar.
symbols_of() {
  local f="$1" m
  m="$(magic "$f")"
  case "$m" in
    7f454c46) # ELF: dinamik tablo, yalnız tanımsızlar; "@VERSION" ekini at
      local nm; nm="$(find_llvm_nm)" || { echo "HATA: llvm-nm bulunamadı" >&2; return 2; }
      "$nm" -D --undefined-only --just-symbol-name "$f" 2>/dev/null | sed 's/@.*$//' | sort -u ;;
    cffaedfe|feedfacf|cafebabe|bebafeca) # Mach-O (64-bit, fat)
      nm -u -j "$f" 2>/dev/null | sed 's/^_//' | sort -u ;;
    213c6172) # "!<ar" statik arşiv: yalnız bilgi amaçlı, yine nm ile
      nm -u -j "$f" 2>/dev/null | sed 's/^_//' | sort -u ;;
    *) echo "HATA: tanınmayan ikili biçimi ($m): $f" >&2; return 2 ;;
  esac
}

rc=0
for f in "$@"; do
  [ -f "$f" ] || { echo "HATA: bulunamadı: $f" >&2; exit 2; }
  syms="$(symbols_of "$f")" || exit 2
  count="$(printf '%s\n' "$syms" | grep -c .)"
  if [ "$LIST_ONLY" -eq 1 ]; then
    echo "# $f ($count sembol)"; printf '%s\n' "$syms"; continue
  fi
  banned="$(printf '%s\n' "$syms" | grep -E "$BANNED" || true)"
  unlisted="$(printf '%s\n' "$syms" | grep -Ev "$ALLOWED" || true)"
  priv="$(printf '%s\n' "$syms" | grep -E "$PRIVACY" || true)"
  echo "== $f ($count tanımsız sembol)"
  if [ -n "$priv" ]; then echo "NOT gizlilik-kategorisi sembolleri (xcprivacy etkisi): $(echo "$priv" | tr '\n' ' ')"; fi
  if [ -n "$banned" ]; then echo "FAIL yasak (ağ/soket) sembol: $(echo "$banned" | tr '\n' ' ')"; rc=1; fi
  if [ -n "$unlisted" ]; then echo "FAIL beyaz liste dışı: $(echo "$unlisted" | tr '\n' ' ')"; rc=1; fi
  if [ -z "$banned" ] && [ -z "$unlisted" ]; then echo "PASS"; fi
done
exit "$rc"
