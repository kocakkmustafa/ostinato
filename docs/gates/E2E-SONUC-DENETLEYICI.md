# integration_test sonuç denetleyicisi (OST-211)

**Amaç.** H1'de gerçek cihazda koşan `integration_test` sonucunu depoda, ağsız ve cihazsız denetlemek. CI'da emülatör/simülatör
AÇILMAZ; denetleyici yalnız H1'in depoya koyduğu sonuç dosyalarını okur. Bu bir **kanıt denetimidir**: koşuyu yapmaz,
koşunun yapıldığını ve geçtiğini dosyadan doğrular.

**Durum (ilk H1 sonucuna dek).** Sonuç klasörü yokken `run_gates` şunu yazar: `SONUÇ YOK — D-KT1 bekleniyor` (çıkış 0).
Bu **"geçti" DEĞİLDİR**: cihaz kanıtı henüz yoktur. Kabul "yerelde sentetik olay akışıyla kanıtlandı, gerçek cihazda
denenmedi, bulutta denenmedi" diye okunur; `--machine` biçimi gerçek H1 sonucuyla doğrulanır.

## H1'e verilen tek komut
```
tools/h1_integration_run.sh <cihaz-kimliği> "<model>" "<işletim-sistemi-sürümü>"
```
Temiz ağaç ister (kirliyse durur). Cihaz kimliği yalnız `flutter test -d` bayrağına gider, **hiçbir dosyaya yazılmaz**;
model ve işletim sistemi sürümü H1 tarafından elle verilir (örnek: `"Pixel 8"` `"Android 14"`). Betik yerel yol içermez.

Çıktı: `docs/evidence/integration/<commit>/` altında
| Dosya | İçerik |
|---|---|
| `result.jsonl` | `flutter test integration_test --machine` çıktısı; yollar depo-göreli yapılmış (`--sanitize`), `url`/`line`/`column` alanları atılmış |
| `meta.json` | `commit` (40 küçük harf SHA, klasör adıyla aynı), `dirty` (false), `device` (**yalnız** `model` + `os`), `started`, `finished`, `flutter` |

Klasörü commit'lemek H1/Yönetim işidir. Aynı commit için ikinci klasör açılmaz (üzerine yazılmaz).

## Ne denetlenir (hepsi KIRMIZI)
- **Protokol**: `start` olayında `protocolVersion` zorunlu; bilinmeyen **ana** sürümde (şimdilik yalnız `0.x` bilinir) KIRMIZI — sessiz kabul yok.
- **Beklenen suite listesi KODDA sabit** (`EXPECTED_SUITES`; JSON dosyası değil): en az iki — `guitar_course_smoke_test` ve
  `production_main_boot_test`. Boş/tek/yinelenen liste kırmızı. Yeni `integration_test/*_test.dart` dosyası listeye eklenmeden
  öz-test kırmızı olur; listede olmayan suite sonuçta görünürse de kırmızı.
- Her beklenen suite sonuçta var ve en az bir **görünür** başarılı testi var; toplam görünür test sayısı > 0.
- Her `testDone` `result == "success"` (gizli yükleme adımı dahil), `skipped == false`, `testStart` metadata `skip` yok; bitmemiş/çift/bilinmeyen test yok; aynı suite'te çift test adı yok.
- `error` olayı yok; tam bir `done` olayı var, akışın **son** olayı ve `success == true`.
- `meta.json`: alanlar tam bu altı; `commit` 40 küçük harf SHA (`--expect-commit` verilirse eşit); `dirty` tam `false`;
  `device` yalnız `model` + `os` (ek alan, UDID/seri no biçimli değer YOK); zamanlar saat dilimli ISO-8601, `started ≤ finished`.
- **Gizlilik**: sonuç/meta içinde mutlak yol, ev dizini kökü, tire-kodlu geçici dizin adı, dosya URL'si ya da makine/kullanıcı adı
  (yol parçası olarak) görülürse KIRMIZI. Desenler `tools/check_licenses.py` (OST-182) emsaliyle PARÇALARDAN kurulur.
  Çıktı **değer yankılamaz**: yalnız kural nedeni, sabit suite adları ve sayılar yazılır.

## Çıkış kodları
`0` yeşil (ya da `--latest` ile sonuç yok: `SONUÇ YOK — D-KT1 bekleniyor`) · `1` kural ihlali · `2` girdi okunamadı/boş/bozuk (asla yeşil sayılmaz).

## Komutlar
| Komut | Ne yapar |
|---|---|
| `python3 tools/check_integration_result.py --latest` | `docs/evidence/integration/` altındaki **en yeni** (meta `finished`) sonucu denetler; klasör adı = meta commit; bozuk meta en yeni sayılır (kırmızıyı gizleyemez). **`run_gates`'e bağlı budur.** |
| `… --result <klasör> [--expect-commit <sha>]` | Tek sonuç klasörünü denetler; makbuz/yayın anında `--expect-commit` ile |
| `… --sanitize <ham> <çıktı> --root <depo-kökü>` | Ham jsonl'i depo-göreli yapar (H1 betiği çağırır) |
| `… --emit-meta <çıktı> --commit … --dirty … --model … --os … --started … --finished … --flutter-version …` | `meta.json` üretir; geçersizse yazmaz |

`run_gates` yalnız (1) öz-testi (`tools/test_check_integration_result.py`) ve (2) `--latest` satırını koşar. `--result` ile tek-dosya
denetimi gate'e bağlı değildir.

## Sınırlar (dürüstçe)
- `--machine` olay biçimi Flutter sürümüne bağlıdır; bu depoda yalnız **sentetik** akışla sınandı. İlk gerçek H1 sonucu gelince
  biçim farkı çıkarsa denetleyici KIRMIZI verir (bilinmeyen alan değil, eksik/bozuk zorunlu alan ya da yeni ana protokol sürümü).
- Cihaz modeli/işletim sistemi H1'in elle verdiği etikettir; denetleyici yalnız biçimini ve UDID/seri no benzerliğini sınar,
  etiketin doğruluğunu sınayamaz. Sıradan harf-rakam seri numaraları (UDID biçimi dışında) yakalanamaz → H1 yalnız model adı yazar.
- Makine/kullanıcı adı savunması yalnız denetimi koşturan makinenin adlarını bilir; başka makinede üretilmiş sonuçta yol
  desenleri (yukarıdaki mutlak yol/ev dizini kuralları) asıl korumadır.
- Denetleyici sonucun **o commit'in** kodundan koştuğunu `commit` + `dirty=false` beyanına dayanarak kabul eder; kriptografik
  bağ yoktur (makbuz/imza ayrı konu).
