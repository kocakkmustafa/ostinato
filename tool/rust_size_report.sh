#!/usr/bin/env bash
# OST-062 (R0): Rust'ın ikili boyuta ve derleme süresine maliyetini ölçer.
# Çıktı yalnız ölçüm satırlarıdır (anahtar=değer ya da tablo); karar vermez.
#
# Alt komutlar:
#   tool/rust_size_report.sh aab <dosya.aab> [<çıktı_dizini>]
#       .aab içindeki ABI başına lib/*.so (sıkıştırmasız ve zip içi bayt),
#       AAB'nin kendi boyutu ve `bundletool get-size total` ile cihaz profili
#       başına indirme tahmini (arm64-v8a · armeabi-v7a · x86_64).
#   tool/rust_size_report.sh ios <Runner.app>
#       .app dizininin görünür bayt toplamı, Frameworks/ altı framework başına
#       bayt ve (varsa) Rust framework'ünün Mach-O bölüm boyutları.
#   tool/rust_size_report.sh cargo-android [<hedef_dizin>]
#       Rust crate'ini NDK ile 3 ABI için `release` derler (Flutter'dan
#       bağımsız) ve .so boyutlarını yazar. PANIC=abort|unwind (varsayılan:
#       Cargo.toml'daki), STRIP=none|debuginfo|symbols ile kıyas yapılır.
#   tool/rust_size_report.sh cargo-ios [<hedef_dizin>]
#       Aynısı iOS (aarch64-apple-ios, -sim) için `.a` ve `.dylib` boyutları.
#
# Ortam: ANDROID_NDK_HOME (yoksa android/app/build.gradle.kts içindeki `ndkVersion`,
# o da yoksa ~/Library/Android/sdk/ndk/<en yeni>), API=35 (native_toolchain_rust
# 1.0.4+0 clang'ı `…35-clang` olarak sabitler; ölçüm hook ile aynı API'yi kullanır).
# Betik hiçbir şeyi silmez.
set -uo pipefail

here="$(cd "$(dirname "$0")/.." && pwd)"
cmd="${1:-}"
[ -n "$cmd" ] || { awk 'NR > 1 && /^#/ { sub(/^# ?/, ""); print; next } NR > 1 { exit }' "$0" >&2; exit 2; }
shift

human() { awk -v b="$1" 'BEGIN { printf "%.1f KiB", b / 1024 }'; }
filesize() { stat -f%z "$1" 2>/dev/null || stat -c%s "$1"; }

find_ndk() {
  if [ -n "${ANDROID_NDK_HOME:-}" ] && [ -d "$ANDROID_NDK_HOME" ]; then echo "$ANDROID_NDK_HOME"; return; fi
  local root want=""
  # Uygulamanın kullandığı NDK sürümü (Gradle ile aynı olsun diye önce o).
  if [ -f "$here/android/app/build.gradle.kts" ]; then
    want="$(sed -n 's/.*ndkVersion *= *"\([^"]*\)".*/\1/p' "$here/android/app/build.gradle.kts" | head -1)"
  fi
  for root in "${ANDROID_HOME:-}" "${ANDROID_SDK_ROOT:-}" "$HOME/Library/Android/sdk" "$HOME/Android/Sdk"; do
    [ -n "$root" ] || continue
    if [ -n "$want" ] && [ -d "$root/ndk/$want" ]; then echo "$root/ndk/$want"; return; fi
  done
  for root in "${ANDROID_HOME:-}" "${ANDROID_SDK_ROOT:-}" "$HOME/Library/Android/sdk" "$HOME/Android/Sdk"; do
    [ -n "$root" ] && ls -d "$root"/ndk/* 2>/dev/null | sort -V | tail -1 | grep . && return
  done
  return 1
}

case "$cmd" in
  aab)
    aab="${1:?aab yolu gerekli}"; out="${2:-$(mktemp -d "${TMPDIR:-/tmp}/rustsize.XXXXXX")}"
    [ -f "$aab" ] || { echo "HATA: $aab yok" >&2; exit 2; }
    echo "aab_path=$aab"
    echo "aab_bytes=$(filesize "$aab")"
    echo "--- lib/*.so (AAB içi; sıkıştırılmış ↔ açık bayt)"
    unzip -v "$aab" 2>/dev/null | awk '$NF ~ /lib\/[^\/]+\/[^\/]+\.so$/ { printf "%s uncompressed=%s compressed=%s\n", $NF, $1, $3 }' | sort
    echo "--- bundletool get-size total (cihaz profili başına indirme tahmini)"
    mkdir -p "$out"
    apks="$out/$(basename "${aab%.aab}").apks"
    # İmza anahtarı verilmez: bundletool .apks'i kendi geçici debug anahtarıyla
    # imzalar; yalnız boyut ölçülür, bir sır okunmaz/yazılmaz.
    bundletool build-apks --bundle="$aab" --output="$apks" --overwrite \
      >"$out/build-apks.log" 2>&1 || { echo "HATA: build-apks (günlük: $out/build-apks.log)" >&2; exit 1; }
    for prof in "arm64-v8a:34:420" "armeabi-v7a:30:320" "x86_64:34:420"; do
      abi="${prof%%:*}"; rest="${prof#*:}"; sdk="${rest%%:*}"; dpi="${rest##*:}"
      spec="$out/device-$abi.json"
      printf '{"supportedAbis":["%s"],"supportedLocales":["en","tr"],"deviceFeatures":[],"glExtensions":[],"screenDensity":%s,"sdkVersion":%s}\n' "$abi" "$dpi" "$sdk" >"$spec"
      printf '%s ' "device=$abi"
      bundletool get-size total --apks="$apks" --device-spec="$spec" 2>/dev/null | tr '\n' ' '
      echo
    done
    echo "apks=$apks"
    ;;

  ios)
    app="${1:?Runner.app yolu gerekli}"
    [ -d "$app" ] || { echo "HATA: $app yok" >&2; exit 2; }
    echo "app_path=$app"
    echo "app_apparent_bytes=$(find "$app" -type f -exec stat -f%z {} + | awk '{s += $1} END {print s+0}')"
    echo "--- Frameworks/ (framework başına görünür bayt)"
    for fw in "$app"/Frameworks/*.framework; do
      [ -d "$fw" ] || continue
      b="$(find "$fw" -type f -exec stat -f%z {} + | awk '{s += $1} END {print s+0}')"
      echo "$(basename "$fw") bytes=$b"
    done
    echo "--- Rust framework Mach-O (varsa)"
    for fw in "$app"/Frameworks/ostinato_native*.framework "$app"/Frameworks/*rust*.framework; do
      [ -d "$fw" ] || continue
      bin="$fw/$(basename "${fw%.framework}")"
      [ -f "$bin" ] || continue
      echo "binary=$bin bytes=$(filesize "$bin")"
      size -m "$bin" 2>/dev/null | head -12
      vtool -show-build "$bin" 2>/dev/null | head -12
    done
    ;;

  cargo-android)
    tgt="${1:-$here/rust/target}"; case "$tgt" in /*) ;; *) tgt="$PWD/$tgt" ;; esac; mkdir -p "$tgt"
    ndk="$(find_ndk)" || { echo "HATA: NDK yok" >&2; exit 2; }
    api="${API:-35}"
    bin="$(echo "$ndk"/toolchains/llvm/prebuilt/*/bin)"
    echo "ndk=$ndk api=$api rustc=$(cd "$here/rust" && rustc -V)"
    echo "panic=${PANIC:-profil} strip=${STRIP:-profil}"
    rc=0
    for t in aarch64-linux-android:aarch64-linux-android armv7-linux-androideabi:armv7a-linux-androideabi x86_64-linux-android:x86_64-linux-android; do
      rt="${t%%:*}"; cl="${t##*:}"
      up="$(echo "$rt" | tr 'a-z-' 'A-Z_')"
      env_args=("CARGO_TARGET_${up}_LINKER=$bin/${cl}${api}-clang" "CC_${rt//-/_}=$bin/${cl}${api}-clang" "AR_${rt//-/_}=$bin/llvm-ar" "CARGO_TARGET_DIR=$tgt")
      [ -n "${PANIC:-}" ] && env_args+=("CARGO_PROFILE_RELEASE_PANIC=$PANIC")
      [ -n "${STRIP:-}" ] && env_args+=("CARGO_PROFILE_RELEASE_STRIP=$STRIP")
      ( cd "$here/rust" && env "${env_args[@]}" cargo build --release --locked --target "$rt" ) >"$tgt/size-$rt.log" 2>&1 \
        || { echo "HATA: $rt derlenemedi (günlük: $tgt/size-$rt.log)" >&2; rc=1; continue; }
      so="$tgt/$rt/release/libostinato_native.so"
      a="$tgt/$rt/release/libostinato_native.a"
      echo "$rt so_bytes=$(filesize "$so") a_bytes=$(filesize "$a")"
    done
    exit "$rc"
    ;;

  cargo-ios)
    tgt="${1:-$here/rust/target}"; case "$tgt" in /*) ;; *) tgt="$PWD/$tgt" ;; esac; mkdir -p "$tgt"
    rc=0
    for rt in aarch64-apple-ios aarch64-apple-ios-sim; do
      env_args=("CARGO_TARGET_DIR=$tgt")
      [ -n "${PANIC:-}" ] && env_args+=("CARGO_PROFILE_RELEASE_PANIC=$PANIC")
      [ -n "${STRIP:-}" ] && env_args+=("CARGO_PROFILE_RELEASE_STRIP=$STRIP")
      ( cd "$here/rust" && env "${env_args[@]}" cargo build --release --locked --target "$rt" ) >"$tgt/size-$rt.log" 2>&1 \
        || { echo "HATA: $rt derlenemedi (günlük: $tgt/size-$rt.log)" >&2; rc=1; continue; }
      echo "$rt dylib_bytes=$(filesize "$tgt/$rt/release/libostinato_native.dylib") a_bytes=$(filesize "$tgt/$rt/release/libostinato_native.a")"
    done
    exit "$rc"
    ;;

  *) echo "HATA: bilinmeyen alt komut: $cmd" >&2; exit 2 ;;
esac
