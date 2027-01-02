# Boyut bütçesi kapısı (OST-127 · H-36 + ek 1)

Release paketinin boyutu sessizce şişmesin diye her release derlemesi (Android AAB, iOS Runner.app) ölçülür ve `tools/size_baseline.v1.json` içindeki tavanlarla karşılaştırılır. Aşım ya da okunamayan ölçüm CI işini kırar. Kapı gevşetilmez; sıkılaştırmak (tavan indirmek) serbesttir.

## Parçalar
| Parça | Görev |
| --- | --- |
| `tools/check_size_budget.py` | Taban dosyasını doğrular, tavanı kuraldan yeniden hesaplar, ölçümü tavanla ve (`--base-baseline` ile) main'deki tabanla karşılaştırır. Çıkış 0 yeşil · 1 kırmızı · 2 okunamadı/bozuk/boş. |
| `tools/measure_bundle_sizes.py` | CI'da zaten üretilen artefaktı ölçüm JSON'una çevirir. Ek derleme yok. |
| `tools/ci_size_budget.sh` | İki release işinin son adımı: ölç, main'in tabanını al, kapıyı koş. CI dışında `git fetch` yapmaz, yereldeki `origin/main`i okur (yoksa çıkış 2). |
| `tools/size_baseline.v1.json` | Satırlar, tavanlar, `exceptions[]`, isteğe bağlı `renewals[]` (yalnız `android.l10n_total`, aşağıda). |
| Öz-testler | `test_check_size_budget.py`, `test_measure_bundle_sizes.py`, `test_size_budget_ci_wiring.py` (katı: iki release adımı yalnız `name` + tek `run` satırı olabilir, `ci_size_budget.sh` komut satırları birebir beklenen listedir, `run_gates.sh` satırları tam biçimde bulunur; koşul/`|| :`/`exit 0`/yorumlama/silme sabotajları kırmızıdır). Hepsi `run_gates.sh --set py` içindedir. |

## Taban ve kural
K6 değişmez. Taban noktaları: T1 = `release/1.0.2+11` (4f399e7f), T2 = `main` (817e595e).

| Tür | Kural | Not |
| --- | --- | --- |
| toplam (`total`) | T1 × 1,10 (yukarı yuvarla) | bugün aşan toplam satır yalnız geçerli bir istisnayla geçer |
| bileşen (`component`) | T2 × 1,10 | |
| donuk (`frozen`) | T2 × 1,00 | l10n katalogları, poz/kamera yığını (mediapipe + model) |

- Tavan her çalıştırmada kuraldan yeniden hesaplanır; dosyadaki `ceiling_bytes` elle değiştirilmişse KIRMIZI.
- Main'deki tabana göre kayıtsız tavan artışı KIRMIZI; tek izin yeni, geçerli bir istisnadır.
- İstisna (`exceptions[]`): bilet + gerekçe (≥ 20 karakter) + tarih; tavanı bugünkü T2'yi (+%0) aşamaz ve yalnız iner.
- Main'deki tabana göre satırın kimliği yalnız sıkılaşabilir (`ROW_CHANGED`): `platform`/`kind`/`rule` değişmez, `measured_in` yalnız `local → ci` olabilir (CI'da okunan satır CI dışına alınamaz), `t1_bytes` yalnız iner. Satır silinemez (`ROW_REMOVED`).
- Ölçümde beklenen CI satırı eksikse ya da ölçümde tabanda olmayan satır varsa çıkış 1 (`MISSING_ROW`/`UNKNOWN_ROW`). Ölçüm dosyası yok, bozuk ya da boşsa çıkış 2 (yeşil görünmez).
- Bilinen sınır: yeni bir istisna kaydı, o satırın dosyadaki `t2_bytes` değeriyle sınırlıdır; `t2_bytes` main'in gerçek ölçümüne bağlanmaz. Bu yüzden her yeni istisna açık bir kayıttır (bilet + gerekçe + tarih) ve PR'da gözden geçirilir.
- Ölçülen tavan değerinin %95'inin altına inen satır için "RATCHET" notu basılır: tavan düşürülebilir.

## Ölçüm tanımı
- **Android:** AAB dosya boyutu (`android.aab_total`); bileşenler zip `compress_size` (`unzip -v` ile aynı sayı): `libapp.so`, `libflutter.so`, `libostinato_native.so` (arm64-v8a), l10n katalogları toplamı, poz/kamera yığını.
- **iOS:** `Runner.app` içindeki düz dosya baytları toplamı (`find -type f` eşdeğeri, sembolik bağlar sayılmaz) ve `ostinato_native.framework`.
- **Sınır:** iOS satırı, mağazanın gösterdiği indirme boyutu (App Thinning) DEĞİL, `.app` içinde görünen bayttır; imzasız ölçülemeyen gerçek indirme boyutu ayrı kayıttır (Orchestration mağaza kaydı).

## Bugünkü durum (T2)
- `ios.runner_app_total`: T2 (CI ölçümü 85 197 184, PR #273 koşusu 47250078413, #295 dahil) kural tavanının (85 967 561) altında (−770 377 bayt); H-48 kompakt katalog biçimi öncesi 85 994 045 idi ve istisna gerekiyordu. İstisna kaydı silindi; `exceptions[]` boş. (Yerel ölçüm 87 020 925 idi; CI ölçümü esas alındı.)
- **Ses kursu (2027-01-01):** ses kursunun dil dosyalarıyla `android.l10n_total` CI'da 6 839 999 ölçüldü, tavanın (6 821 159) 18 840 bayt üstünde. Tavan yükseltilmedi, paketteki dosyalar küçültüldü (`tool/l10n_compact/compact_json.dart`): 12 haneli kimlikler, İngilizce ve Türkçede yalnız çoğul biçimler (kaynak metinleri uygulama zaten taşır). Yerel hesap: yaklaşık 5 409 846 (aynı hesap eski biçimde CI ölçümünü bire bir verdi); kesin sayı CI Android işinindir. 14 dilde okuma: `test/l10n_packed_catalog_test.dart`.
- **Piyano kursu (2027-01-01):** piyano dil dosyaları aynı küçük paket biçimiyle girer, tavan değişmez. Yerel hesap: 4 kursla yaklaşık 6 532 000; kesin sayı CI Android işinindir.
- Üç Android indirme satırı (`android.download_arm64`, `_armeabi_v7a`, `_x86_64`) yerel/H1 ölçümüdür (`measured_in: local`); CI'da okunmaz. T2 değerleri kural tavanını aşıyor ve **kayıtsızdır**: istisna YAZILMADI, karar Orchestration'ındır.
- Poz/kamera yığını T1 ile T2'de aynı (12 668 833): tavan +%0.
- B4 çelişki kaydı: indirme satırları (`measured_in: local`) için T2 > kural tavanı olduğundan CI kapısı bu satırlara bakmaz; çelişki çözülene dek kayıt burada tutulur.
- CI'da okunan satırların T2 değeri CI release işlerinin ölçümüdür (`source: ci`; PR #273 koşusu 47203147795, Android işi 144599991522, iOS işi 144599992124): `android.aab_total` 117 959 888 · `libapp_arm64` 5 346 094 · `libflutter_arm64` 5 478 870 · `libostinato_native_arm64` 231 093 · `l10n_total` 7 426 548 · `pose_camera_stack` 12 668 833 · `ios.runner_app_total` 85 994 045 · `ios.ostinato_native_framework` 494 089. Sonraki CI ölçümü (kompakt katalog biçimi, #295 dahil; koşu 47250078413, head 5c0ecc2e, Android işi 144763269926, iOS işi 144763270461): `l10n_total` 7 372 919 (donuk tavan buna indi; #273 öncesi 7 426 548) · `ios.runner_app_total` 85 197 184 (tavan kuraldan: 85 967 561) · `android.aab_total` 117 974 127 · `libapp_arm64` 5 356 161; diğer satırların T2 değeri değişmedi ve hepsi tavan altındadır. T1 ve yerel indirme satırları yerel ölçümdür.

## Yenileme kaydı: `android.l10n_total` (OST-283 · KARAR H-56)
Dil katalogları donuk satırdır (T2 × 1,00); yeni dil/metin kaçınılmaz olarak tabanı büyütebilir. Elle tavan yükseltmek KIRMIZI kalır; tek ek yol, YALNIZ `android.l10n_total` için `renewals[]` kaydıdır. Satır listesi kapı kodunda sabittir (`RENEWABLE_ROWS`, testle tam bir öğeye kilitli); poz/kamera yığını ve öbür satırlara yol yoktur.
- **Yenileme yolu toplam satır tavanlarını DEĞİŞTİRMEZ**: `android.aab_total` ve diğer toplam satırların tavanları birikimli artışın üst sınırı olmaya devam eder.
- **Her kayıt dayandığı kararın numarasını taşır** (`decision: H-<n>`, ayrıca `ticket: OST-<n>`). Kullanıcıya görünen metin ekleyen PR'lar için kalıcı karar H-53'tür (uygulanışı H-56). Başka her neden (yeni dil, biçim değişikliği, toplu içerik aktarımı, %1'i aşan artış) ayrı bir Orchestration kararı ister. Ayrı gözden geçiren, artışın yalnız o PR'ın eklediği metinlerden geldiğini doğrular.
- **Kaydı getiren PR'ın ilk koşusu ölçümü öğrenmek için KIRMIZI olur**: Android işi ölçümü günlüğe basar, kayıt o değerle yazılır. Bu beklenen akıştır ve kırmızıyken birleşme yoktur.

Kayıt alanları (hepsi zorunlu, başka alan yok): `row`, `decision`, `ticket`, `reason` (≥ 20 karakter), `date` (gerçek YYYY-MM-DD), `previous_bytes`, `new_bytes`, `ci_run`, `ci_job`. `renewals[]` yalnız eklemedir.
- **Her kayıt, dosyadaki bütün kayıtlar için** (yeni/eski ayrımı yok, önceki taban verilmeden de): alan biçimleri; `new_bytes > previous_bytes`; artış ≤ önceki değerin %1'i (`RENEWAL_OVER_LIMIT`); `row` ∈ `RENEWABLE_ROWS` (`RENEWAL_ROW`); `renewals` liste ve her kayıt nesne (`RENEWAL_FIELD`).
- **Taban karşılaştırması (main ucuna göre):** eski kayıtlar bire bir aynı ve aynı sırada (`RENEWAL_HISTORY_CHANGED`, silinirse `RENEWAL_REMOVED`); PR başına TAM BİR yeni kayıt (`RENEWAL_COUNT`); `previous_bytes` = ana daldaki geçerli tavan (`RENEWAL_PREVIOUS`); `new_bytes` = dosyadaki yeni `t2_bytes` = yeni tavan (`RENEWAL_NEW`); kayıt var artış yoksa KIRMIZI (`RENEWAL_WITHOUT_RAISE`); artış var kayıt yoksa bugünkü gibi `CEILING_RAISED`. Tabanı AŞAĞI indirmek kayıt istemez ve pay bırakılmaz (taban CI ölçümüne bire bir eşitlenir).
- **PAY YOK:** kaydı getiren PR'da CI'ın ölçtüğü `android.l10n_total` `new_bytes`'a BİRE BİR eşit olmalı (`≤` değil): eşit değilse `RENEWAL_NOT_EXACT`, Android ölçümünde satır yoksa/okunamıyorsa `RENEWAL_NOT_MEASURED`. Eşitlik tutunca günlüğe tek satır basılır: `RENEWAL EXACT android.l10n_total ölçüm=<M> new_bytes=<M>`. Sonraki PR'larda yeni kayıt yoksa olağan kural (≤ tavan) geçerlidir.
- **iOS işi** bu satırı ölçmez (l10n yalnız Android ölçümünde): yalnız yapısal denetimi koşar ve günlüğe "bire bir eşitlik bu işte DEĞİL, Android işinde denetlenir" bilgisini basar; yeşil satır yanlış güven vermesin. Eşitlik denetimi Android release işindedir (zorunlu kontrol). Yalnız taban doğrulaması koşusunda (ölçümsüz) ne kanıt ne bilgi satırı basılır.
- **Taban kaynağı:** `tools/ci_size_budget.sh` main ucunu CI'da `git show FETCH_HEAD:tools/size_baseline.v1.json` ile alır (CI dışında yereldeki `origin/main`); PR kendi önceki değerini gevşetemez. Bilinen sınırlar: `ci_run`/`ci_job` çevrimdışı doğrulanamaz (yalnız biçim: pozitif tamsayı; bağlayıcı olan Android işinin bire bir eşitliğidir ve PR gövdesi koşu/iş bağlantısını taşır, ayrı gözden geçiren günlükteki ölçümü `new_bytes` ile elle karşılaştırır); kapının betiği PR başından koşar, PR kapıyı kendi içinde değiştirebilir (kural seti + gözden geçiren + Orchestration okuması karşılar); kapı kodu değişikliği (ör. %1 sınırını aşmak) Orchestration'ın ayrı kararıdır.

## Kararlaştırılmış tek yükseltme: Rust kitaplığı (O2-145)
Pratik nota yargısı, piyano tuş yargısı ve ses alıştırmalarının Dart'a açılan çağrıları kitaplığı büyütür. İki bileşen satırının T2 değeri, üç çağrı birden içindeyken ölçülen release derlemesine alındı: `android.libostinato_native_arm64` 340 340 (tavan 254 203 → 374 374), `ios.ostinato_native_framework` 676 800 (tavan 543 498 → 744 480). Kural (T2 × 1,10) değişmedi. İzin kapı kodundadır (`AGREED_RAISES`, testle kilitli): yalnız bu adım, bir kez geçer; main'e girdikten sonra eski tavan artık tutmadığı için aynı kayıt yeni bir artışa yaramaz. Ölçüm yereldir (`source: local`); iOS değeri tahmindir (çerçeve payı CI'da 27 321 ile 43 281 bayt arasında ölçüldü). Üç çağrı da main'e girince T2, CI ölçümüne indirilir. Aşağıda ve yukarıda "tek ek yol `renewals[]`" diyen cümleler bu bir kerelik adım dışında geçerlidir.

## Kararlaştırılmış tek yükseltme: kamera kitaplığı (OS-14, 2027-01-01)
MediaPipe Tasks Android 0.10.29 → 0.10.35 kamera yığınını 404 375 bayt (%3,2) büyütür. `android.pose_camera_stack` satırının T2 değeri CI ölçümüne alındı: 13 073 208 (tavan 12 668 833 → 13 073 208, pay yok). Kural (T2 × 1,00) ve T1 değişmedi; `android.aab_total` tavanı aynı kaldı. İzin yine `AGREED_RAISES` kaydıdır (testle kilitli): yalnız bu adım, bir kez geçer. Yukarıdaki "poz/kamera yığınına yol yoktur" ve "T1 ile T2'de aynı" cümleleri bu adımdan önceki durumu anlatır.

## Yeniden ölçme ve aşım süreci
1. Kapı kırmızıysa önce paketi küçültmeyi dene (kullanılmayan varlık, dil katalogları, kod).
2. Aşım ürün gereğiyse yalnız toplam satır için bir istisna açılır: bilet, gerekçe, tarih, tavan ≤ bugünkü T2. Bileşen/donuk satırlar için istisna yoktur.
3. Tabanı yenilemek (yeni T1/T2) bir Orchestration kararıdır; elle tavan yükseltmek kırmızıdır. Tek istisna mekanizma: yalnız `android.l10n_total` için, karar numarası taşıyan, kayıt başına en çok %1 artışlı, PR başına tek ve pay bırakmayan (CI ölçümüne bire bir eşit) `renewals[]` kaydı ("Yenileme kaydı" bölümü); farkı birleşmeden önce Orchestration okur. Tabanı AŞAĞI indirmek kayıt istemez.
4. Ölçüm CI'dan okunur; yerel ölçüm yalnız tahmindir.
