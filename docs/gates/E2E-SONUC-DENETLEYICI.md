# integration_test sonuç denetleyicisi (OST-211)

**Amaç.** H1'de gerçek cihazda koşan `integration_test` sonucunu depoda, ağsız ve cihazsız denetlemek. CI'da emülatör/simülatör
AÇILMAZ; denetleyici yalnız H1'in depoya koyduğu sonuç dosyalarını okur. Bu bir **kanıt denetimidir**: koşuyu yapmaz,
koşunun yapıldığını ve geçtiğini dosyadan doğrular.

**Durum (ilk H1 sonucuna dek).** Sonuç klasörü yokken denetleyici `SONUÇ YOK — D-KT1 bekleniyor` yazar ve **çıkış 3** verir;
`run_gates` bunu **AYRI durum** olarak gösterir: `⏳ … KANIT BEKLİYOR (yeşil sayılmaz)` + özette `⏳ n kapı KANIT BEKLİYOR`;
"TÜM KAPILAR YEŞİL" denmez, CI de kırılmaz (çıkış 0). Bu **"geçti" DEĞİLDİR**: cihaz kanıtı henüz yoktur. Çıkış 3 yalnız
`run_evidence` ile bağlanan kapıda ayrı durumdur; başka bir kapıda 3 sıradan başarısızlıktır (öz-test bunu kilitler).
Kabul "yerelde sentetik olay akışıyla kanıtlandı, gerçek cihazda denenmedi, bulutta denenmedi" diye okunur; `--machine`
biçimi gerçek H1 sonucuyla doğrulanır. O2-100'de aynı biçim, cihazsız gerçek bir `flutter test` akışıyla da sınandı.

## Cihazsız koşu (O2-100)
`test/integration_host/` altındaki her dosya, aynı adlı `integration_test` takımının **aynı test gövdelerini** cihazsız koşar.
`test/` altında olduğu için CI'daki `gates-app` parçalarına kendiliğinden girer; iş akışı dosyası değişmedi. Taklit edilenler
yalnız platform uçlarıdır (`support/host_platform.dart`: boş depolama klasörü, boş anahtar-değer deposu, bağlantısız giriş
akışı, yanıt vermeyen mağaza, boşta ses sahibi, kapalı hesap sunucusu); açılış kodu, ekranlar ve paket üretimdekidir.
**Cihaz kanıtının yerine geçmez**: gerçek derleme, eklentiler, güvenli oturum deposu (Keychain/Keystore), ses ve kamera yalnız H1'de görülür. Eşi olmayan yeni
`integration_test` dosyası öz-testi kırmızı yapar.

## H1'e verilen tek komut
```
tools/h1_integration_run.sh <cihaz-kimliği> "<model>" "<işletim-sistemi-sürümü>"
```
Temiz ağaç ister (kirliyse durur). Cihaz kimliği yalnız `flutter test -d` bayrağına gider, **hiçbir dosyaya yazılmaz**;
model ve işletim sistemi sürümü H1 tarafından elle verilir (örnek: `"Pixel 8"` `"Android 14"`). Betik yerel yol içermez.
Hesap ayarı yer tutucudur (`127.0.0.1:9`): ayarsız derleme yalnız hata sayfasını açabilirdi, canlı hesap ise gerekmez.
Betik kırmızı sonuçta "commit'leme" der; ham dosya eksik, boş, bozuk ya da kesikse çıkış 67 verir ve klasör bırakmaz.
**Koşu bitince uygulama cihazdan kaldırılır**; cihazdaki kurulum ve yerel ilerleme silinir, test cihazı kullanılmalıdır.
Model ve sürüm yazımı koşudan ÖNCE denetlenir (çıkış 64). Öteki H1 betiğinin commit'lenmemiş sonucu ağacı kirli saymaz;
ikisi aynı commit'te art arda koşabilir.

Çıktı: `docs/evidence/integration/<commit>/` altında
| Dosya | İçerik |
|---|---|
| `result.jsonl` | `flutter test integration_test --file-reporter json:…` çıktısı (ekran çıktısı DEĞİL: ona `pub get` metni ve yerel bağlantı adresi karışır); `--sanitize` yalnız izinli alanları bırakır (suite yolu, test adı, sonuç, sayılar) ve yolları depo-göreli yapar; `print` iletisi, hata metni ve yığın izi ATILIR (cihaz adı, kimlik ya da adres taşıyabilir; ayrıntı koşu ekranındadır) |
| `meta.json` | `commit` (40 küçük harf SHA, klasör adıyla aynı), `dirty` (false), `device` (**yalnız** `model` + `os`), `started`, `finished`, `flutter` |

Klasörde bu iki dosyadan başkası bulunamaz. Klasörü commit'lemek H1/Yönetim işidir. Aynı commit için ikinci klasör açılmaz (üzerine yazılmaz).

## Ne denetlenir (hepsi KIRMIZI)
- **Protokol**: `start` olayında `protocolVersion` zorunlu; bilinmeyen **ana** sürümde (şimdilik yalnız `0.x` bilinir) KIRMIZI — sessiz kabul yok.
- **Beklenen suite listesi KODDA sabit** (`EXPECTED_SUITES`; JSON dosyası değil): `guitar_course_smoke_test`,
  `production_main_boot_test` ve `first_lesson_journey_test`. Boş/tek/yinelenen liste kırmızı. Yeni `integration_test/*_test.dart` dosyası listeye eklenmeden
  öz-test kırmızı olur; listede olmayan suite sonuçta görünürse de kırmızı.
- Her beklenen suite sonuçta var ve en az bir **görünür** başarılı testi var; toplam görünür test sayısı > 0.
- Her `testDone` `result == "success"` (gizli yükleme adımı dahil), `skipped == false`, `testStart` metadata `skip` yok; bitmemiş/çift/bilinmeyen test yok; aynı suite'te çift test adı yok.
- `error` olayı yok; tam bir `done` olayı var, akışın **son** olayı ve `success == true`.
- `meta.json`: alanlar tam bu altı; `commit` 40 küçük harf SHA (`--expect-commit` verilirse eşit); `dirty` tam `false`;
  `device` yalnız `model` + `os` (ek alan, UDID/seri no biçimli değer YOK); zamanlar saat dilimli ISO-8601, `started ≤ finished`.
  `model` bilinen marka/aile ile başlamalı (`DEVICE_MODEL_PREFIXES`: Pixel, Galaxy, iPhone, iPad, SM-, …; yeni aile denetleyiciye
  eklenir); `os` `Android|iOS|iPadOS <sürüm> [(API n)]` biçiminde. Dosya denetiminde `finished` gelecekte (+10 dk'dan fazla) ya da
  `started` 2020'den önceyse KIRMIZI (yanlış saat, sonraki gerçek koşuları "en yeni" seçiminden gizlemesin).
- Olay sırası ve tipler: `testDone` kendi `testStart`'ından sonra gelir; test/suite kimlikleri tamsayıdır (bool/metin değil); test adı boş değil;
  `metadata.skip == false` ve `skipReason == null`; aynı suite yolu iki kimlikle tanımlanamaz; protokol sürümü `a.b.c` (ASCII, başında sıfır yok).
  Beklenmedik biçim çökme değil KIRMIZI verir.
- **Gizlilik**: sonuç/meta içinde mutlak yol, ev dizini kökü, tire-kodlu geçici dizin adı, dosya URL'si ya da makine/kullanıcı adı
  (yol parçası olarak), e-posta adresi ya da cihaz tanıtıcısı (tireli UDID) görülürse KIRMIZI. İzinli alanlar dışında alan taşıyan sonuç da KIRMIZI. Desenler `tools/check_licenses.py` (OST-182) emsaliyle PARÇALARDAN kurulur.
  Çıktı **değer yankılamaz**: yalnız kural nedeni, sabit suite adları ve sayılar yazılır.

## Çıkış kodları
`0` yeşil · `1` kural ihlali · `2` dosya yok/boş/bozuk/kesilmiş ya da sonuç yanlış yerde; ileti hangi dosya ve hangi neden olduğunu söyler (asla yeşil sayılmaz) · `3` hiç sonuç yok (`--latest`; `SONUÇ YOK — D-KT1 bekleniyor`; yeşil de kırmızı da değil).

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
- `--machine` olay biçimi Flutter sürümüne bağlıdır; bu depoda **sentetik** akışla ve cihazsız gerçek akışla sınandı, cihaz akışıyla SINANMADI. İlk gerçek H1 sonucu gelince
  biçim farkı çıkarsa denetleyici KIRMIZI verir (bilinmeyen alan değil, eksik/bozuk zorunlu alan ya da yeni ana protokol sürümü).
- Cihaz modeli/işletim sistemi H1'in elle verdiği etikettir; denetleyici biçimini, marka/aile ön ekini ve UDID/seri no benzerliğini sınar,
  etiketin doğruluğunu sınayamaz. Marka ön ekinden sonra yalnız bilinen model sözcükleri (`DEVICE_MODEL_WORDS`) ve rakam
  içeren kısa parçalar geçer; `iPhone <ad>` KIRMIZI, rakamlı kısa takma ad ya da kısa seri numarası YAKALANAMAZ → H1 yalnız resmî model adını yazar; ad taşıyan cihaz adı (ayarlardaki ad) kullanılmaz.
- **Bayatlık sınırı:** `--latest` en yeni sonucun commit'ini bugünkü `HEAD` ile bağlamaz (sonuç klasörü commit'lendiğinde `HEAD` zaten
  değişir). Eski bir commit'in yeşil sonucu, kod sonradan değişse de yeşil kalır; makbuz/yayın anında `--result … --expect-commit <aday>`
  kullanılır. Kanıt sahteciliğine karşı da değildir: depoya yazabilen biri dosyayı değiştirebilir (kod incelemesi/CI bunu görür).
- Yol/ad tespiti bilinen sınır: `abc-<ev-kökü>-ad` (harf bitişik tire-kodlu) ve kök adı olmayan tek bölümlü yollar yakalanmaz
  (OST-182 kapısıyla aynı bilinçli yanlış-alarm koruması).
- Makine/kullanıcı adı savunması yalnız denetimi koşturan makinenin adlarını bilir; başka makinede üretilmiş sonuçta yol
  desenleri (yukarıdaki mutlak yol/ev dizini kuralları) asıl korumadır.
- Denetleyici sonucun **o commit'in** kodundan koştuğunu `commit` + `dirty=false` beyanına dayanarak kabul eder; kriptografik
  bağ yoktur (makbuz/imza ayrı konu).

## XCTest teslimi (O2-100)
`tools/h1_xctest_run.sh <cihaz-kimliği> "<model>" "<iOS sürümü>"` iOS `RunnerTests` takımını koşar ve
`docs/evidence/xctest/<commit>/{summary.json,tests.json,meta.json}` bırakır. Ham `.xcresult` cihaz adını ve kimliğini taşır;
yalnız depo dışı geçici klasörde durur, çıkışta silinir. Depoya giren alanlar izin listesidir: sayılar, sonuç, test adları.
`python3 tools/check_native_xctest_result.py --latest` (ya da `--result <klasör>`) denetler:
- Beklenen 45 test KODDA sabittir (`EXPECTED_TESTS`); öz-test listenin `ios/RunnerTests` kaynağıyla eşit olduğunu denetler.
  Koşan testler tam bu liste olmalı ve hepsi `Passed` olmalı; eksik, atlanan, fazla ya da yinelenen test KIRMIZI.
- `meta.json`, gizlilik ve dosya kuralları (yok/boş/bozuk/kesik → çıkış 2) yukarıdakiyle aynıdır; cihaz iOS/iPadOS olmalıdır.
- **Sürüm adayında** (`release/*` dalı ya da `OSTINATO_RELEASE_CANDIDATE=1`; O2-116/K8, 2026-12-26) sonuç dosyası hiç yoksa kapı KIRMIZIDIR; ortam değeri geçersizse ya da denetim hata verirse de aday sayılır. Dalı belli olmayan yerel kopya (detached HEAD, CI değişkeni yok) aday SAYILMAZ: orada `OSTINATO_RELEASE_CANDIDATE=1` ver. `tools/ci_pending_gates.tsv`de bileti olan kapı bu kuralın dışındadır (bugün böyle satır yok).
- Sonuç yoksa çıkış 3, `KANIT BEKLİYOR`. `run_gates` öz-testi ve `--latest` denetimini koşar (kurucu kararı 2026-12-22):
  sonuç yokken AYRI durum (⏳), sonuç kurala uymuyorsa ya da bozuksa KIRMIZI. İlk sonuç depoya girdikten sonra bir XCTest
  eklenir, silinir ya da adı değişirse yeni H1 sonucu gelene dek kapı KIRMIZIDIR (eski sonuç yeni testi kanıtlamaz).
  Sonucun yaşı denetlenmez: başka bir Swift değişikliği eski sonucu kırmızıya çevirmez.
