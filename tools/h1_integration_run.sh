#!/usr/bin/env bash
# OST-211 — H1'de GERÇEK cihazda integration_test koşusu + depoya girebilir sonuç klasörü.
#
# Kullanım (H1'e verilen TEK komut; temiz ağaçta, depo kökünde ya da herhangi bir yerden):
#   tools/h1_integration_run.sh <cihaz-kimliği> "<model>" "<işletim-sistemi-sürümü>"
#   örnek: tools/h1_integration_run.sh <cihaz-kimliği> "Pixel 8" "Android 14"
#
# Çıktı: docs/evidence/integration/<commit>/{result.jsonl,meta.json}  (commit'lenmesi H1'in/Yönetim'in işidir).
# Gizlilik: cihaz kimliği YALNIZ `flutter test -d` bayrağına gider, hiçbir dosyaya yazılmaz; meta'ya yalnız
# model + işletim sistemi sürümü girer; yollar depo-göreli yapılır; mutlak yol/ev dizini kalırsa denetleyici KIRMIZI verir.
# Ham akış dosya raporlayıcısından gelir: ekrana yazılan `pub get` ve bağlantı satırları (yerel adres taşır) sonuca
# karışmaz. Dosya eksik, boş ya da kesikse betik nedenini yazıp durur, klasör bırakmaz.
# Hesap ayarı yer tutucudur: misafir açılışı sunucu istemez; canlı hesaba bağlanılmaz.
# Bu betik simülatör/emülatör AÇMAZ; bağlı gerçek cihazı kullanır. Mağazaya hiçbir şey yazmaz.
set -euo pipefail

if [ "$#" -ne 3 ]; then
  echo "kullanım: tools/h1_integration_run.sh <cihaz-kimliği> \"<model>\" \"<işletim-sistemi-sürümü>\"" >&2
  exit 64
fi
device="$1"
model="$2"
os_version="$3"

cd "$(dirname "${BASH_SOURCE[0]}")/.."

flutter pub get --enforce-lockfile
commit="$(git rev-parse HEAD)"
if [ -n "$(git status --porcelain)" ]; then
  echo "DUR: ağaç temiz değil; kirli ağaçtan koşu kanıt sayılmaz (meta dirty=false şart)." >&2
  exit 65
fi
out="docs/evidence/integration/${commit}"
if [ -e "$out" ]; then
  echo "DUR: bu commit için sonuç klasörü zaten var; üzerine yazılmaz." >&2
  exit 66
fi
mkdir -p "$out"
# Yarım kalan koşuda yollu ham çıktı (raw.jsonl) ya da meta'sız sonuç depoda KALMAZ (yanlışlıkla commit'lenmesin).
cleanup() {
  rm -f "$out/raw.jsonl"
  if [ ! -f "$out/meta.json" ]; then
    rm -f "$out/result.jsonl"
    rmdir "$out" 2>/dev/null || true
  fi
}
trap cleanup EXIT

flutter_version="$(flutter --version --machine | python3 -c 'import json,sys; print(json.load(sys.stdin)["frameworkVersion"])')"
started="$(date -u +%Y-%m-%dT%H:%M:%SZ)"

status=0
flutter test integration_test --no-pub -d "$device" --file-reporter "json:$out/raw.jsonl" \
  --dart-define=MOTION_SUPABASE_URL=http://127.0.0.1:9 \
  --dart-define=MOTION_SUPABASE_PUBLISHABLE_KEY=h1-placeholder || status=$?
finished="$(date -u +%Y-%m-%dT%H:%M:%SZ)"

if ! python3 -B tools/check_integration_result.py --sanitize "$out/raw.jsonl" "$out/result.jsonl" --root "$(pwd -P)"; then
  echo "DUR: cihaz koşusu okunabilir bir sonuç dosyası bırakmadı (koşu çıkışı: $status); teslim edilecek sonuç YOK." >&2
  exit 67
fi
rm "$out/raw.jsonl"
python3 -B tools/check_integration_result.py --emit-meta "$out/meta.json" \
  --commit "$commit" --dirty false --model "$model" --os "$os_version" \
  --started "$started" --finished "$finished" --flutter-version "$flutter_version"

if ! python3 -B tools/check_integration_result.py --result "$out" --expect-commit "$commit"; then
  echo "DUR: sonuç KIRMIZI; bu klasörü commit'leme (kişisel yol ya da başarısız test taşıyabilir)." >&2
  [ "$status" -ne 0 ] || status=1
fi
echo "koşu çıkışı/denetim: $status — sonuç klasörü: $out (sonucu H1 commit'ler; denetleyici run_gates'te en yeni sonucu okur)"
exit "$status"
