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
#     ikili: Android .so (ELF) · iOS/macOS Mach-O (framework ikilisi, .dylib)
#   LLVM_NM=<yol> ile ELF okuyucu seçilebilir (varsayılan PATH, sonra NDK).
#   Statik arşiv (.a) desteklenmez: tanımsız semboller bağlama anında çözülür,
#   anlamlı sonuç yalnız bağlanmış ikilide (.so/.dylib/framework) çıkar.
#
# Çıkış: 0 temiz · 1 yasak ya da beyaz liste dışı sembol · 2 kullanım/araç hatası
#        (beyaz liste boşsa ya da sembol okunamadıysa da 2: sessizce geçmez).
# Beyaz liste bilerek DAR tutulur; R1+ yeni sembol getirirse bu dosya bilinçli
# olarak (gerekçeli PR ile) genişletilir. ELF ve Mach-O listeleri AYRIDIR:
# aynı işlev iki platformda farklı adla görünür (ör. ELF `stat`/`lseek64`,
# Mach-O `stat$INODE64`/`lseek`; ELF `__errno`, Mach-O `__error`).
set -uo pipefail

LIST_ONLY=0
if [ "${1:-}" = "--list" ]; then LIST_ONLY=1; shift; fi
if [ "$#" -lt 1 ]; then
  awk 'NR > 1 && /^#/ { sub(/^# ?/, ""); print; next } NR > 1 { exit }' "$0" >&2
  exit 2
fi

# --- Yasak: ağ/soket/TLS/DNS (her zaman FAIL; ELF ve Mach-O adları) -----------
# Mach-O Objective-C sınıf içe aktarımları `OBJC_CLASS_$_<Ad>` biçimindedir.
BANNED='^(socket|socketpair|connect|bind|listen|accept|accept4|send|sendto|sendmsg|sendfile|recv|recvfrom|recvmsg|shutdown|getaddrinfo|freeaddrinfo|gai_strerror|gethostbyname|gethostbyname2|getsockname|getpeername|getsockopt|setsockopt|getifaddrs|freeifaddrs|if_nametoindex|res_[a-z_]+|SSL_.*|CFStream.*|CFSocket.*|CFHost.*|nw_.*|dlopen_preflight|OBJC_CLASS_\$_(NSURL(Session|Connection|Request|Download)|NSStream|NSInputStream|NSOutputStream|NSNetService|NSNetServiceBrowser|NWConnection|NWPathMonitor)[A-Za-z]*)$'

# --- iOS "required reason API" kategorileri (BİLGİ; beyanı gerektirir) --------
PRIVACY='^(stat|fstat|lstat|fstatat|stat64|fstat64|lstat64|stat\$INODE64|fstat\$INODE64|lstat\$INODE64|getattrlist|fgetattrlist|getattrlistat|getattrlistbulk|statfs|fstatfs|statfs64|fstatfs64|getfsstat|mach_absolute_time|mach_continuous_time|clock_gettime|clock_gettime_nsec_np|sysctl|sysctlbyname|OBJC_CLASS_\$_NSUserDefaults|OBJC_CLASS_\$_NSFileManager)$'

# --- Beyaz liste (satır başına bir ad; TAM eşleşme, düzenli ifade değil) ------
# ELF: Android arm64-v8a/armeabi-v7a/x86_64 .so (rust_size_report.sh cargo-android,
# release, panic=unwind) ölçümünden (2026-12-02; arm64-v8a ve x86_64 59, armeabi-v7a
# 53 sembol; ağ sembolü yok). Yalnız 32-bit ARM'de görülen: dl_unwind_find_exidx
# (ARM EHABI yığın çözme tablosu; bionic sağlar).
# NDK'ye duyarlı: CI runner'ı (ANDROID_NDK_HOME = r27.3.13750724; hook onu kullanır)
# ek olarak __cxa_atexit, __register_atfork (üç ABI) ve getpid (arm64-v8a) içe aktarır;
# yerel NDK 30 derlemesi bunları içe aktarmaz. Hepsi bionic libc'dir (ağ değil).
# O2-145 (2026-12-23): cos exp2 log sin (iki listede de) — çalma yargıcı artık Dart'tan
# çağrılıyor; bağlayıcının önce attığı FFT, pencere, YIN ve filtre hesabı ikilide kalıyor.
# Yalnız libm matematiği: dosya, saat ya da ağ yok.
ALLOWED_ELF='
__cxa_atexit
__cxa_finalize
__register_atfork
getpid
__errno
__sF
abort
calloc
clock_gettime
close
cos
dl_iterate_phdr
dl_unwind_find_exidx
exp2
fflush
fprintf
free
fstat
fwrite
getcwd
getenv
getrandom
gettid
hypot
log
lseek64
malloc
memcmp
memcpy
memmove
memset
mmap
munmap
open
posix_memalign
pow
prctl
pthread_attr_destroy
pthread_attr_init
pthread_attr_setstacksize
pthread_create
pthread_detach
pthread_getspecific
pthread_join
pthread_key_create
pthread_key_delete
pthread_rwlock_rdlock
pthread_rwlock_unlock
pthread_rwlock_wrlock
pthread_setspecific
puts
read
readlink
realloc
realpath
sched_getaffinity
sched_yield
sin
sincos
stat
strcmp
strerror_r
strlen
syscall
sysconf
write
writev
'
# Mach-O: iOS cihaz (aarch64-apple-ios) ve simülatör (aarch64-apple-ios-sim)
# .dylib'lerinden (rust_size_report.sh cargo-ios, release, panic=unwind; 2026-12-02);
# ikisi AYNI 81 sembol, ağ sembolü YOK. Ad, `nm -u -j` çıktısından BAŞTAKİ BİR "_"
# atılarak yazılır (bu yüzden `__error`, `_dyld_*`, `_Unwind_*`, `_tlv_*` iki "_"lı
# görünür). Gizlilik-kategorisi (xcprivacy) etkili olanlar: fstat (dosya zaman damgası),
# clock_gettime (bilgi). Boş kalırsa Mach-O denetimi (yalnız --list dışında) çıkış 2 verir.
ALLOWED_MACHO='
__error
__sincos_stret
_dyld_get_image_header
_dyld_get_image_name
_dyld_get_image_vmaddr_slide
_dyld_image_count
_tlv_atexit
_tlv_bootstrap
_Unwind_Backtrace
_Unwind_DeleteException
_Unwind_GetDataRelBase
_Unwind_GetIP
_Unwind_GetIPInfo
_Unwind_GetLanguageSpecificData
_Unwind_GetRegionStart
_Unwind_GetTextRelBase
_Unwind_RaiseException
_Unwind_Resume
_Unwind_SetGR
_Unwind_SetIP
abort
bzero
calloc
CCRandomGenerateBytes
clock_gettime
close
closedir
cos
dirfd
dispatch_release
dispatch_semaphore_create
dispatch_semaphore_signal
dispatch_semaphore_wait
dispatch_time
dyld_stub_binder
exp2
free
fstat
getcwd
getenv
hypot
log
malloc
memcmp
memcpy
memmove
memset
mmap
munmap
open
opendir
posix_memalign
pow
pthread_attr_destroy
pthread_attr_init
pthread_attr_setstacksize
pthread_cond_broadcast
pthread_cond_destroy
pthread_cond_signal
pthread_cond_timedwait_relative_np
pthread_cond_wait
pthread_create
pthread_detach
pthread_join
pthread_mutex_destroy
pthread_mutex_init
pthread_mutex_lock
pthread_mutex_trylock
pthread_mutex_unlock
pthread_mutexattr_destroy
pthread_mutexattr_init
pthread_mutexattr_settype
pthread_setname_np
pthread_threadid_np
puts
readdir
realloc
sched_yield
sin
strcmp
strerror_r
strlen
sysconf
write
writev
'

find_llvm_nm() {
  if [ -n "${LLVM_NM:-}" ] && [ -x "${LLVM_NM}" ]; then echo "${LLVM_NM}"; return; fi
  if command -v llvm-nm >/dev/null 2>&1; then command -v llvm-nm; return; fi
  local root cand
  for root in "${ANDROID_NDK_HOME:-}" "${ANDROID_NDK_ROOT:-}"; do
    [ -n "$root" ] || continue
    for cand in "$root"/toolchains/llvm/prebuilt/*/bin/llvm-nm; do
      [ -x "$cand" ] && { echo "$cand"; return; }
    done
  done
  for root in "${ANDROID_HOME:-}" "${ANDROID_SDK_ROOT:-}" "$HOME/Library/Android/sdk" "$HOME/Android/Sdk"; do
    [ -n "$root" ] || continue
    cand=""
    while IFS= read -r c; do cand="$c"; done < <(find "$root/ndk" -maxdepth 8 -path '*/toolchains/llvm/prebuilt/*/bin/llvm-nm' 2>/dev/null | sort -V)
    [ -n "$cand" ] && [ -x "$cand" ] && { echo "$cand"; return; }
  done
  return 1
}

magic() { head -c4 "$1" | od -An -tx1 | tr -d ' \n'; }

# Biçim: elf | macho | (tanınmadı → boş)
format_of() {
  case "$(magic "$1")" in
    7f454c46) echo elf ;;
    cffaedfe|feedfacf|cafebabe|bebafeca) echo macho ;;
    *) echo "" ;;
  esac
}

# Sembol adlarını (sıralı, tekil) yazar.
symbols_of() {
  local f="$1" fmt="$2" nm
  case "$fmt" in
    elf) # dinamik tablo, yalnız tanımsızlar; "@VERSION" ekini at
      nm="$(find_llvm_nm)" || { echo "HATA: llvm-nm bulunamadı" >&2; return 2; }
      "$nm" -D --undefined-only --just-symbol-name "$f" | sed 's/@.*$//' | sort -u ;;
    macho) # "fat" dosyada mimari başlık satırları ("... (for architecture x):") atılır
      nm -u -j "$f" | grep -v -e ':$' -e '^$' | sed 's/^_//' | sort -u ;;
  esac
}

# $syms üzerinde grep çalıştırır, çıktıyı <değişken> adlı değişkene yazar.
grep_into() {
  local __var="$1" __out __rc
  shift
  __out="$(printf '%s\n' "$syms" | grep "$@")"
  __rc=$?
  [ "$__rc" -le 1 ] || { echo "HATA: grep başarısız (kod $__rc)" >&2; exit 2; }
  printf -v "$__var" '%s' "$__out"
}

allowfile=""
trap 'rm -f "${allowfile:-}"' EXIT

rc=0
for f in "$@"; do
  [ -f "$f" ] || { echo "HATA: bulunamadı: $f" >&2; exit 2; }
  fmt="$(format_of "$f")"
  [ -n "$fmt" ] || { echo "HATA: tanınmayan ikili biçimi (statik arşiv .a desteklenmez): $f" >&2; exit 2; }
  syms="$(symbols_of "$f" "$fmt")" || exit 2
  count="$(printf '%s\n' "$syms" | grep -c .)"
  # Bağlanmış bir paylaşımlı kitaplık her zaman libc içe aktarır; 0 = okuma hatası.
  [ "$count" -gt 0 ] || { echo "HATA: $f için tanımsız sembol okunamadı (araç hatası?)" >&2; exit 2; }
  if [ "$LIST_ONLY" -eq 1 ]; then
    echo "# $f [$fmt] ($count sembol)"; printf '%s\n' "$syms"; continue
  fi
  case "$fmt" in elf) allowed="$ALLOWED_ELF" ;; macho) allowed="$ALLOWED_MACHO" ;; esac
  if [ -z "$(printf '%s' "$allowed" | tr -d '[:space:]')" ]; then
    echo "HATA: $fmt beyaz listesi boş (ölçümle doldurulmadı): $f" >&2; exit 2
  fi
  # grep çıkışı: 0 eşleşme · 1 eşleşme yok (normal) · ≥2 grep'in kendi hatası → sessiz geçme.
  grep_into banned -E "$BANNED"
  # Süreç ikamesi (<(...)) komut ikamesi içinde kapanır; beyaz liste geçici dosyadan okunur.
  allowfile="$(mktemp "${TMPDIR:-/tmp}/allowsym.XXXXXX")"
  printf '%s\n' "$allowed" | sed '/^$/d' >"$allowfile"
  grep_into unlisted -Fxv -f "$allowfile"
  rm -f "$allowfile"
  grep_into priv -E "$PRIVACY"
  echo "== $f [$fmt] ($count tanımsız sembol)"
  if [ -n "$priv" ]; then echo "NOT gizlilik-kategorisi sembolleri (xcprivacy etkisi): $(echo "$priv" | tr '\n' ' ')"; fi
  if [ -n "$banned" ]; then echo "FAIL yasak (ağ/soket) sembol: $(echo "$banned" | tr '\n' ' ')"; rc=1; fi
  if [ -n "$unlisted" ]; then echo "FAIL beyaz liste dışı: $(echo "$unlisted" | tr '\n' ' ')"; rc=1; fi
  if [ -z "$banned" ] && [ -z "$unlisted" ]; then echo "PASS"; fi
done
exit "$rc"
