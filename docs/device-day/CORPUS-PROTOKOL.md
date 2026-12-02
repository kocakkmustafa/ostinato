# QA-OST-01 — gerçek kayıt corpus protokolü

Durum (2026-12-02): **v2 (OST-009 a) — kayıt yapılmadı, cihaz sonucu yok.** Güncel kayıt planı **§8–§15**'tir (OST-026 ölçümü için: cihaz × enstrüman × ortam matrisi). **§2–§6'daki eski 3 enstrüman × 10 örnek planı YERİNİ ALDI**; tarihsel kayıt olarak durur ve artık kayıt için kullanılmaz. §1 (bugünkü durum) ve §7 (kuru koşu kanıtı) olduğu gibi korunur. Eski backlog kabulü: gerçek kayıt corpus'u; tanıma oranı + onset hatası raporu ([`README.md`](README.md)). İşaret kuralı: **önerilen** = bu belgenin önerisi, onay bekler; **doğrulanacak** = kodla kapatılamadı; **cihaz testi gerekir** = yalnız H1'de (K-89) yapılabilir.

## 1. Bugünkü durum (koddan ve dosyalardan okundu)

| Küme | Dosyalar | Kaynak | Ses dosyası |
|---|---|---|---|
| `AF-R001..R010` | `fixtures/audio-real/AF-R001-piano-a1.json` … `AF-R010-piano-b7.json` | Iowa MIS piyano (kamu verisi, "without restriction") | **git dışı**, indirilir |
| `AC-R001..R034` | `fixtures/audio-real/AC-R001-guitar-d-sharp-1.json` … `AC-R034-…` | GuitarSet, CC-BY-4.0 (kamu verisi) | **git dışı**, indirilir |

Yani mevcut `R` kümeleri **kurucunun kaydı değil, kamu verisidir**. Cihaz günü kaydı **yeni bir kümedir** ve mevcut JSON'lara dokunmaz (`D` = cihaz günü; `R` ile çakışmaz).

### Ses dosyaları git dışında nasıl tutulur (`.gitignore` 15-30, ilgili araçlar)

- `.gitignore`: `fixtures/audio-real/raw/`, `fixtures/audio-real/*.wav`, `fixtures/audio-real/*.aiff` ve yerel koşum çıktıları (`replay-report.json`, `snr-report.json`, `chord-report.json`, `chord-snr-report.json`) izlenmez; yalnız `fixtures/audio-real/*.json` (beklenen değer, tolerans, kaynak bilgisi) izlenir.
- Piyano: `tool/fetch_audio_fixtures.sh` ham AIFF'i indirir ve **kaynak AIFF'in SHA-256'sını betikte sabitlenmiş değerle doğrular**; `tool/prepare_audio_fixtures.dart` doğrulanmış AIFF'ten mono/kırpılmış WAV türetir (türetilmiş WAV'ın kendi özeti **sabitlenmez**, betik başlık notu).
- Gitar akoru: `tool/fetch_guitarset_fixtures.py` + `tool/prepare_guitarset_fixtures.dart`; kaynak ZIP girdileri SHA-256 ile sabitlenmiştir.
- `tools/fixture_check.py` ses özetlerini doğrulamaz (pose/metrik motoru sınıflandırması); bu iş için kullanılmaz.
- **Kurucu kaydı için doğrulayan araç yoktur** (kamu verisi gibi bir kaynak adresi yok). Önerilen: özet dosyası `fixtures/audio-real/DEVICE-DAY-SHA256.txt` (izlenir; yalnız özetler, ses değil), kayıttan hemen sonra `shasum -a 256 fixtures/audio-real/*-D*.wav > fixtures/audio-real/DEVICE-DAY-SHA256.txt` ile üretilir, doğrulama `shasum -a 256 -c fixtures/audio-real/DEVICE-DAY-SHA256.txt` (`.wav` dosyaları ignore'lu olduğu için git'e girmez). Asıl kayıtların kopyası repo dışında bir yedekte tutulur (yer: kurucu karar verir, **doğrulanacak**).

## 2. Klasör yapısı ve dosya adı kuralı — YERİNİ ALDI (v2: §10 adlandırma, §12 teslim)

> §2–§6 eski plandır (2026-11-18, 3 enstrüman × 10 kısa örnek). **Yerini §8–§15 aldı**; kayıt için kullanılmaz, tarihsel kayıt olarak korunur.

Hepsi `fixtures/audio-real/` içinde, mevcut düz yapıda (alt klasör yok; araçlar yalnız bu klasörü tarar).

Mevcut kalıp: `AF-Rnnn-<enstrüman>-<not>.wav` (piyano), `AC-Rnnn-<enstrüman>-<akor>.wav` (gitar akoru). Önerilen yeni kalıp **aynı biçim, `R` yerine `D`**, yüzler basamağı enstrüman:

| Önek | Anlam | Taranır mı | Örnek |
|---|---|---|---|
| `AF-D<e><nn>-<enstrüman>-<not>` | tek nota (akort) ve onset | `tool/audio_fixture_replay.dart` (`AF-*.json`) | `AF-D101-guitar-e2.wav` |
| `AC-D<e><nn>-<enstrüman>-<akor>` | akor | `tool/guitarset_chord_replay.dart` (`AC-*.json`) | `AC-D101-guitar-c-major.wav` |
| `AR-D<e><nn>-<enstrüman>-<desen>` | ritim (çok onset) | **Araç yok** (bkz. §4) | `AR-D101-guitar-q80.wav` |

`<e>`: 1 = birinci enstrüman, 2 = ikinci, 3 = üçüncü. Her WAV'ın yanında aynı adlı `.json` (izlenir). Dosya adı küçük harf, boşluk yok.

## 3. Örnek listesi: 3 enstrüman × 10 kısa örnek — YERİNİ ALDI (v2: §9 matris, §11 alış içeriği)

Enstrüman seçimi: önerilen **1 gitar** (kurs açık; kodda `ostinatoOpenInstruments = {'guitar'}`), **2 piyano/klavye** (mevcut Iowa karşılaştırması için), **3 kurucunun getirdiği üçüncü çalgı (ör. ukulele)**. **Doğrulanacak: kurucu üç çalgıyı gün sabahı kesinleştirir**; ses (vokal) seçilirse akor satırları yapılmaz ve kısa bir nota satırıyla değiştirilir.

Her enstrüman için 10 örnek: 4 akort (tek nota), 3 ritim, 3 akor. Süre: tek nota ≈3 sn (mevcut `AF-R` ile aynı), akor ≈1,2 sn tutuş, ritim 8-10 sn.

| # | Tür | Örnek (enstrüman 1: gitar) | Önerilen kimlik | Mevcut JSON ile ilişki |
|---|---|---|---|---|
| 1-4 | Akort: açık teller E2, A2, D3, G3 | tek nota, serbest sönüm | `AF-D101..D104` | Yeni JSON gerekir. `AF-R` piyano notalarıyla çakışmaz; şema `ostinato-audiofix-1` |
| 5-7 | Ritim: dörtlük 80 bp/dk, dörtlük 120 bp/dk, sekizlik 100 bp/dk (metronom kulaklıkla) | tek vurgulu telin tekrarı | `AR-D101..D103` | Mevcut karşılığı yok; şema ve araç yok (§4) |
| 8-10 | Akor: C majör, G majör, A minör | tam akor, ≈1,2 sn | `AC-D101..D103` | `AC-R` kayıtları yalnız majör (GuitarSet); minör kapsamı yok, bu satır onu kapatır. Şema `ostinato-audiofix-chord-1`; minör için `expected.chordName` yazımı (ör. `Am`) **doğrulanacak** (`ChordTemplate.name`, `chord_detector.dart`) |

Enstrüman 2 (piyano): akort C3, A3, C4, A4 → `AF-D201..D204`; ritim → `AR-D201..D203`; akor C, G, Am → `AC-D201..D203`.
Enstrüman 3 (ör. ukulele): akort G4, C4, E4, A4 (açık teller) → `AF-D301..D304`; ritim → `AR-D301..D303`; akor C, G, Am → `AC-D301..D303`.

Not: `AF-R` notaları ve `AC-R` akorları kamu verisinden yeniden üretildiği için ilişki yalnız **karşılaştırmadır** (aynı motor, aynı tolerans); yeni kayıtlar onların yerine geçmez ve onların JSON'larını değiştirmez.

## 4. JSON içeriği ve sınırlar — YERİNİ ALDI (v2: §10 meta şeması)

- Her `AF-D…json` için `AF-R001-piano-a1.json` kalıbı: `schemaVersion: ostinato-audiofix-1`, `fixtureId`, `kind`, `audio`, `recordingMeta` (kaynak: `device-day`, cihaz, oda, mikrofon mesafesi, örnekleme hızı, lisans/sahiplik beyanı), `expected.f0Hz` (12-TET, A4=440 Hz, nota adından türetilir) ve `expected.onsetMs`, `tolerances`, `labels`.
- **Tolerans (JSON'dan doğrulandı, 10/10 `AF-R`):** `centsMedian = 10`, `centsP95 = 20`, `onsetMs = 30`. Yeni kayıtlar için aynı değerler kullanılır; gevşetmek bir karar işidir.
- **Onset referansı:** `expected.onsetMs` kayıttan elle işaretlenir (ses düzenleyicide dalga biçiminden). Aynı dedektörün çıktısından türetilirse ölçüm döngüsel olur; bu yüzden `labels.annotator` alanına yöntem yazılır. Önerilen.
- **Biçim:** `tool/audio_fixture_io.dart` yalnız **16-bit PCM WAV** okur (başka biçimde `FormatException`); 24-bit kayıt **önce 16-bit'e çevrilmelidir** (replay doğrudan çalışmaz). Örnekleme 44,1 ya da 48 kHz (uygulamanın akort denetleyicisi `{44100, 48000}` kabul eder); mono önerilir (stereoysa araç mono'ya indirir).
- **Piyano aralığı sınırı:** `audio_fixture_replay.dart` aralığı 25-4200 Hz'e sabitlemiştir; bu aralık dışındaki beklenen frekans `out_of_range` raporlanır (gitar/ukulele/piyano notaları içeridedir).
- **Ritim (`AR-D…`):** mevcut replay tek `onsetMs` karşılaştırır; çok onsetli desen için şema ve araç **yoktur**. Önerilen: ritim kayıtları gün içinde alınır ve WAV olarak saklanır; JSON'ları araç/şema belli olunca yazılır (gün sonrası ayrı bilet). Ritim satırlarının tanıma oranı raporda "ölçülemedi (araç yok)" yazılır.
- Fixture JSON'ları ve `DEVICE-DAY-SHA256.txt` izlenir; ses dosyaları ve `*-report.json` izlenmez.

## 5. Kayıt koşulları — YERİNİ ALDI (v2: §9 ortamlar, §11 alış, §14 mahremiyet)

Her koşulu kayıt başına JSON `recordingMeta` içine yaz.

| Koşul | Önerilen |
|---|---|
| Oda | Sessiz, halı/perde içeren oda; klima, buzdolabı kapalı; ölçülen gürültü tabanı (dBFS, 5 sn sessizlik kaydı) notlanır |
| Mikrofon | Birincil: uygulamanın dinleyeceği **telefonun dahili mikrofonu** (cihaz 1), cihaz modeli yazılır. İsteğe bağlı ikinci kayıt: harici mikrofon (referans) |
| Mesafe | Çalgı ağzı/kasası ile telefon alt kenarı arası 30 cm (gitar, ukulele); piyano için 50 cm; mesafe ölçülüp yazılır, her örnekte aynı |
| Biçim | 44,1 ya da 48 kHz, mono, **16-bit PCM WAV** (araç sınırı, §4); sıkıştırma yok, otomatik kazanç ve gürültü bastırma kapalı (iOS "Sesi Kaydet" yerine kayıt uygulamasının ham modu; ayar adı **doğrulanacak**) |
| Gürültü tabanı | Her kayıt oturumunda 5 sn "oda sessizliği" (`AF-002-room-noise-only` türünden) ayrıca alınır; ad: `NZ-D<e>00-<enstrüman>-roomnoise.wav` (önerilen; `NZ-` öneki replay araçlarının taramasına girmez, JSON'u olmaz) |
| Tekrar | Örnek başına bir iyi alış; bozuk alış yenilenir, bozuk dosya saklanmaz ya da ayrıca etiketlenir |
| Mahremiyet | Yalnız çalgı sesi; konuşma yok. Kayıtlar repoya girmez |

## 6. Rapor şablonu (tanıma oranı + onset hatası) — YERİNİ ALDI (v2: [`OST-026-ANALIZ-PLANI.md`](OST-026-ANALIZ-PLANI.md))

Dosya: `docs/device-day/reports/QA-OST-01-<tarih>.md`. Üretim: `dart run tool/audio_fixture_replay.dart` (tek nota; `fixtures/audio-real/replay-report.json`), `dart run tool/guitarset_chord_replay.dart` (akor; `chord-report.json`). Ham JSON raporları ignore'ludur; sayılar bu markdown'a taşınır.

```
# QA-OST-01 raporu — <tarih>
- Derleme/SHA, motor: YinPitchSource (ostinato_audio), AudioConfidenceGate
- Kayıt koşulu özeti: oda, cihaz, mesafe, örnekleme, gürültü tabanı

| Kimlik | Tür | Beklenen | pitch cents medyan | cents p95 | judged % | onset hatası ms | Sonuç |
|---|---|---|---|---|---|---|---|
| AF-D101-guitar-e2 | akort | 82,41 Hz | | | | | pass/fail/skipped |

Özet:
- Akort: geçti __ / kaldı __ / atlandı __ / aralık dışı __ (toplam 12)
- Tanıma oranı (akort) = geçti / (geçti + kaldı)  : __ %
- Akor: doğru akor oranı (pencere düzeyinde ve örnek düzeyinde): __ / __ (replay akor raporu)
- Onset: medyan |hata| __ ms, p95 __ ms, eşik 30 ms; eşik içi oran __ %
- Ritim: ölçülemedi (araç/şema yok)
- Eşikler: centsMedian 10, centsP95 20, onsetMs 30
- Başarısız örneklerin nedeni (oktav hatası, düşük güven, gürültü) ve çalınan ses dosyası yolu
```

Kabul eşiği (örnek sayısı, yüzde) bu belgede **belirlenmez**; kurucu/Motion koyar. Ham sayılar raporlanır.

## 7. Kuru koşu kanıtı (2026-11-18, bu çalışma ağacı)

Komut (depo kökünden, `flutter pub get` sonrası; sır yok, ağ yok):

```
dart run tool/audio_fixture_replay.dart
```

Sonuç: **çıkış kodu 0.** Çıktının kısaltılmış hâli:

```
⏭  AF-R001-piano-a1 — SKIP (ses dosyası yok, fetch/prepare koşulmadı)
...
⏭  AF-R010-piano-b7 — SKIP (ses dosyası yok, fetch/prepare koşulmadı)
→ 0 geçti · 0 kaldı · 0 desteklenmiyor · 10 atlandı (10 toplam)
→ öz-test (bilinçli bozguna tepki verdi mi): ✓ EVET
→ rapor: fixtures/audio-real/replay-report.json
```

`replay-report.json` özeti: `pass 0, fail 0, outOfRange 0, skipped 10, total 10, selfTestCaughtCorruption true`. Yani araç çalışıyor, 10 `AF-R` fixture'ı tarıyor ve ses dosyası olmadığı için hepsini adıyla `skipped` raporluyor; **tanıma sonucu yoktur**. Öz-test, probe ses dosyası (`AF-R003-piano-c4.wav`) olmadığında `true` döner (kodda öyle tanımlı); bu yüzden bu koşu kapının **kör olmadığını** kanıtlamaz, yalnız aracın başladığını ve kapandığını kanıtlar.

`git status`: oluşan `fixtures/audio-real/replay-report.json` `.gitignore:26` kuralıyla izlenmez ve commit'e girmez (`git check-ignore -v` ile doğrulandı). Akor aracı (`guitarset_chord_replay.dart`) ve yeni `D` kümesi için koşu **yapılmadı**.

---

# v2 (2026-12-02) — OST-009 kayıt protokolü: cihaz × enstrüman × ortam

Bu bölüm (§8–§15) eski §2–§6'nın yerini alır; §1 ve §7 olduğu gibi korunur. Sayılar ve kural kaynakları: [`OST-026-ANALIZ-PLANI.md`](OST-026-ANALIZ-PLANI.md) (mühür adayı) ve karar **H-10** (Orchestration, 2026-12-02). `docs/device-day/README.md` içindeki eski özet ("40 dk" satırı bu belgeye eşitlendi; başlığındaki "≈2,5 saat / ≈3 saat" gibi eski süre ve kapsam ifadeleri **eskidir**, bu belgenin kapsamı dışındadır ve v2 ile çelişir); **geçerli olan bu belgedir**.

## 8. Amaç, kapsam, sınırlar

- **Amaç:** analiz planının hücre başına yeterli olayı toplamak. Ölçülen: ürünün **bugünkü** akort, nota yargısı ve onset davranışı. Motor, eşikler ve ±5 c bandı değişmez.
- **Kayıt cihaz işidir:** yalnız H1'de ve kurucunun elindeki fiziksel cihazlarla yapılır (K-89). Bu belge tarif eder; **cihaz testi gerekir**. Ostinato Ses kayıt yapmaz.
- **Kamu verisi bunun yerine geçmez.** Ön ölçüm ([`reports/OST-009-on-olcum-2026-12-02.md`](reports/OST-009-on-olcum-2026-12-02.md)) "ÖN · görülmüş veri · cihaz değil" etiketlidir; yalnız düzeneği sınar ve GA genişliği için kaba bir gösterge verir (§13).
- **Kayıt yolu sınırı (açık):** kayıtlar telefonun **kayıt uygulamasıyla (ham mod)** alınır. Ürünün kendi mikrofon hattı (iOS'ta `.measurement` oturum modu, Android'de `VOICE_RECOGNITION` kaynağı ve cihaza bağlı kazanç/bastırma ayarları) bununla birebir aynı olmayabilir; **fark bu dalgada ölçülmez**. Köprü: O2'de GTR için uygulamanın akort ekranından okuma + ekran görüntüsü (§11, D). Uygulama içi dosya yakalama aracı bu dalgada **açılmadı** (Yönetim kararı); kayıt yolu farkı görülürse aday bilettir.
- **Referans bağımsızlığı:** referans değerler Ostinato motorundan türetilmez. Akort: harici cent gösteren akort cihazı + R tonları (bilinen frekans). Nota: çalınan nota listesi (§11, B). Onset: bağımsız yöntem + cihazlar arası uzlaşı + şüpheli olayda elle kontrol (plan §1).
- **Akort cihazı belirsizliği:** harici akort cihazı çözünürlüğü genelde ±1 c'tir; p95 hata ≈ 1–2 c altındaki farklar ayırt edilemez. Cihaz modeli ve çözünürlüğü forma yazılır.
- **Ne kanıtlanır, ne kanıtlanmaz:** yalnız **tek oturum** içi örnekleme belirsizliği (plan §4). Gün, oda ve çalgı farkı bu dalgada ölçülmez; sonuçlar "tek oturum" etiketlidir. Ana hücrelerin yanlış kabul kanıtı **B listesindeki 32 tel·perde konumuna** dayanır; liste dışı notalara genelleme yazılmaz.

## 9. Matris: cihaz × enstrüman × ortam

**Hücre = cihaz × enstrüman × ortam.** Her hücre için **bir alış (T1)** istenir; **iki ana gitar hücresi** (H-10) için **üç alış (T1, T2, T3)** istenir.

| Eksen | Seçenekler | Zorunlu mu |
|---|---|---|
| Cihaz | **C1** iPhone · **C2** Android · **C3** (önerilen) düşük/orta sınıf ikinci bir Android | C1 + C2 zorunlu; C3 önerilir |
| Enstrüman | **GTR** akustik çelik tel gitar (6 tel, standart akort; **zorunlu**) · ikinci enstrüman: **NYL** naylon tel gitar (S·R·A·B·C, GTR ile aynı içerik); NYL eldeyse çalınır, yoksa yalnız GTR (alış sayısı azalır, §11). **UKU ve BAS 2.0 kapsamı dışındadır** (Yönetim kararı, 2026-12-02): kaydedilmez, H1 paketine girmez | GTR zorunlu; NYL varsa |
| Ortam | **O1** sessiz oda · **O2** olağan ev · **O3** gürültülü | üçü de |

- **İki ana gitar hücresi (adıyla):** **ANA-1 = C1 · GTR · O2** ve **ANA-2 = C2 · GTR · O2**. O2'de GTR için **üç ayrı performans** kaydedilir (T1, T2, T3); **her performansı tüm telefonlar aynı anda kaydeder**, yani C1 ve C2 aynı üç performanstan beslenir (C3 de varsa onun O2·GTR hücresi de üç alışlı olur; ana hücre sayılmaz). Diğer tüm hücreler tek alıştır. Gerekçe: OST-073 kapısı (B3 aç/kaldır) yalnız bu iki hücrede ≤ %5 yanlış kabul kanıtı arar (plan §8).
- **O1 — sessiz oda:** pencere/kapı kapalı; buzdolabı, klima, fan, çamaşır/bulaşık makinesi **kapalı**; TV/müzik yok; kayıtta konuşma yok.
- **O2 — olağan ev:** buzdolabı, klima, fan vb. **olağan çalışır halde bırakılır (kapatılmaz)**; kapı/pencere olağan; TV/müzik/konuşma yok.
- **O3 — gürültülü:** O2 koşulları + **üçüncü bir hoparlörden** `PINK-O3.wav` **döngüde** çalınır (dosya **120 sn**; döngü). Hoparlör telefonlardan ≈100 cm; **seviye bir kez ayarlanır ve forma yazılır** (ölçüm uygulaması varsa telefon konumundaki dB(A); yoksa hoparlör ses basamağı), O3 boyunca sabit. **Konuşma, TV, müzik yok** (pembe gürültü yeterli). R tonları (§11, R) farklı bir hoparlörden çalınır; yani O3'te en çok iki hoparlör vardır.
- **Yerleşim (tüm ortamlarda aynı):** telefonlar **yan yana**, aynı yükseklikte, ≥10 cm aralıkla, mikrofon delikleri çalgıya dönük; çalgının ses deliği (GTR ve NYL) ile telefon alt kenarı arası **30 cm**. Mesafe ve yükseklik ölçülüp forma yazılır; ortamlar arasında değişmez.
- **Sıra:** O1 (GTR → NYL) → O2 (**GTR T1 → T2 → T3**, ardından **D**, ardından NYL) → O3 (GTR → NYL).
- **Alış ve dosya sayısı:** 2 enstrüman (GTR + NYL) × 3 ortam = 6 alış + ek 2 GTR·O2 alışı = **8 performans**; C1 + C2 ile **16 WAV**, C3 ile **24 WAV**. (Ek alış olmasaydı 12 / 18 olurdu.) NYL yoksa yalnız GTR: 3 + 2 = **5 performans**, C1 + C2 ile **10 WAV** (C3 ile 15); bunu rapor açıkça yazar.

## 10. Adlandırma ve meta şeması

**WAV adı:** `OST009-<C1|C2|C3>-<GTR|NYL>-<O1|O2|O3>-T<n>-<YYYYMMDD>.wav` — örnek `OST009-C1-GTR-O2-T1-20261210.wav`. `T<n>` = o hücrenin n'inci alışı (cihazlar arasında aynı performansı gösterir): O2·GTR performanslarında (iki ana hücre ve, C3 varsa, C3·GTR·O2: tüm telefonlar aynı performansı kaydeder) `T1`, `T2`, `T3`; diğer hücrelerde `T1`. Aynı adlı **meta JSON** yanında durur (`OST009-C1-GTR-O2-T1-20261210.json`). Boşluk, ad, yer adı **yok**.

**Biçim:** 16-bit PCM WAV, mono, 44,1 ya da 48 kHz (düzenek ve uygulama akort denetleyicisi bunları okur); sıkıştırma yok; **otomatik kazanç ve gürültü bastırma kapalı** (kayıt uygulamasının ham/ölçüm modu; ayar adı cihaza göre değişir, forma yazılır). Başka biçimde (m4a, 24-bit) kayıt alınırsa **dönüştürme yapılmaz, dosya olduğu gibi** teslim edilir ve forma "biçim farkı" yazılır; dönüşümü analiz tarafı yapar. **Dönüştürme kaydı:** analiz tarafı her dönüştürmeyi `DONUSUM.txt` dosyasına yazar (analiz çalışma klasöründe, depo DIŞI; ham teslim klasörü değişmez): her dosya için **giriş adı + giriş SHA-256, tam komut satırı (örn. `afconvert -f WAVE -d LEI16 …`), çıktı adı + çıktı SHA-256**. Dönüştürülmemiş dosya için satır yoktur; düzenek SHA doğrulamasını her zaman ham teslim dosyasına karşı yapar.

**Meta şeması `ost009-meta/1`** (örnek değerler uydurmadır; kişi adı, yer, adres **yazılmaz**):

```json
{
  "schema": "ost009-meta/1",
  "file": "OST009-C1-GTR-O2-T1-20261210.wav",
  "takeDate": "2026-12-10",
  "takeIndex": 1,
  "sessionPart": "A",
  "mainCell": "ANA-1",
  "device": {
    "slot": "C1",
    "make": "…", "model": "…", "osVersion": "…",
    "recorderApp": "…", "recorderMode": "ham; AGC kapalı; gürültü bastırma kapalı",
    "caseOn": false
  },
  "format": { "sampleRateHz": 48000, "bits": 16, "channels": 1 },
  "instrument": {
    "code": "GTR", "kind": "akustik çelik tel",
    "stringSet": "…", "stringAge": "yeni|orta|eski",
    "tuningStandard": "E2 A2 D3 G3 B3 E4"
  },
  "environment": {
    "code": "O2", "roomKind": "oturma odası", "roomAreaM2": 16,
    "runningSources": ["buzdolabı", "klima"],
    "noiseSpeaker": null,
    "speech": false, "tvOrMusic": false
  },
  "placement": { "distanceCm": 30, "heightCm": 100, "micFacing": "ses deliği", "phonesSideBySide": true },
  "externalTuner": { "kind": "klips|uygulama", "model": "…", "resolutionCents": 1, "a4Hz": 440 },
  "referencePlayback": { "file": "R-GTR.wav", "sha256": "…", "speaker": "…", "levelNote": "…" },
  "S": { "silenceS": 5, "knockDone": true },
  "A": {
    "order": "tel 6→1; her telde durum −, +, 0 (her tel 0'da biter); durum başına 3 vuruş",
    "states": [
      { "string": 6, "state": "-", "extBeforeCents": -11.0, "extAfterCents": -10.5 },
      { "string": 6, "state": "+", "extBeforeCents": 11.0, "extAfterCents": 10.5 },
      { "string": 6, "state": "0", "extBeforeCents": 0.0, "extAfterCents": -0.5 }
    ],
    "afterTuneCheck": [
      { "string": 6, "extCents": 0.5, "retuned": false }
    ],
    "deviations": []
  },
  "B": { "noteList": "B-GTR-32/v2", "noteOrder": "ileri", "metronomeBpm": 60, "deviations": [] },
  "C": { "pattern": "5. tel (A2) açık, sekizlik aşağı vuruş", "bpm": 100, "count": 16, "deviations": [] },
  "appReadings": [
    { "string": 6, "state": "0", "screen": "ekran/OST009-C1-GTR-O2-APP-S6-D0.png", "shownCents": 1, "extCents": 0.5 }
  ],
  "declarations": { "ownRecording": true, "noSpeechInAudio": true, "noPersonalDataInAudio": true },
  "notes": ""
}
```

Alan notları: `takeIndex` = 1, 2 ya da 3; `sessionPart` = `A` ya da `B` (oturum iki parçaya bölünürse, §11); `mainCell` = `ANA-1` / `ANA-2` ya da `null`; `B.noteOrder` = `ileri` (T1 ve tüm tek alışlar), `ters` (O2·GTR T2; tüm telefonlar, C3·GTR·O2 dahil), `17dan` (O2·GTR T3). `appReadings` yalnız O2 GTR alışlarında C1 ve C2 için doldurulur (§11, D; D, T3'ün meta dosyasına yazılır); diğer alışlarda boş dizi. `deviations`: bozulan/eksik/ekstra olay ve zaman (kısa metin; plan §10e). `A.afterTuneCheck` = A bittiğinde her telin son 0 durumunun harici cihaz okuması (altı satır; ±2 c dışındaysa `retuned: true` ve yeniden akort sonrası okuma yazılır). Şema sürümü `ost009-meta/1`'dir; kayıttan sonra alan eklenmez.

**Meta ne taşımaz (tek kaynak ilkesi):** meta **olay zamanı (ms) taşımaz** — olay zamanlarını (vuruş onset'leri) analiz tarafı S vuruşu ve R tonlarıyla hizalayıp bağımsız onset yönteminden türetir (plan §1; Ostinato dedektörü referans olamaz). Meta WAV'ın **SHA-256'sını taşımaz**: bütünlük özeti yalnız teslim klasöründeki `SHA256SUMS`'tadır (§12); meta ile liste arasında çelişki doğmasın diye SHA iki yerde tutulmaz. Metadaki `referencePlayback.sha256` çalınan R/pembe-gürültü **dosyasının** özetidir, kaydın değil.

## 11. Alış içeriği: S, R, A, B, C (+ D)

Sıra sabittir: **S → R → A → B → C**. Her bölümün başında ve C'nin sonunda **gövdeye tek vuruş** (parmak eklemiyle gövde yan yüzü) bölüm işareti verir; konuşma ya da el çırpma **kullanılmaz**. Metronom (B, C) **kulaklıktan** duyulur (kapalı kulaklık, düşük ses; sızıntı kayda girmemeli). **GTR ve NYL** alışı S·R·A·B·C taşır.

- **S (≈10 sn)** — 5 sn sessizlik (telefonlara dokunulmaz, hareketsiz), ardından gövdeye **tek vuruş**. Oda tabanını ölçer ve cihazlar arası zaman hizasını verir.
- **R (≈42 sn, 8 ton)** — referans ses dosyası bir hoparlörden çalınır (laptop ya da küçük hoparlör; çalgı ağzı konumunda; seviye gitar sesine yakın). Dosya: GTR ve NYL için `R-GTR.wav` (8 ton: E2 A2 D3 G3 B3 E4, A2+7 c, E4−7 c). Her ton 3 sn, aralar 2 sn, başta 2 sn boşluk. Dosyalar deterministiktir (aynı üretim iki kez aynı SHA-256'yı verir; §12). Frekans doğruluğunun kaynağı dosyadır (harici cihaz gerekmez).
- **A (akort; GTR/NYL ≈10 dk = 18 durum × ≈35 sn)** — **açık teller**, tel 6→1 sırasıyla. Her telde **üç akort durumu, bu sırayla: −, +, 0**: **−** (−8…−15 c alçak), **+** (+8…+15 c yüksek), **0** (≈0 c; harici cihazla ±2 c). **Sıra bilerek −, +, 0'dır: her tel 0 durumunda biter**, böylece A bittiğinde altı tel de akortludur ve B ile C akortlu çalgıyla çalınır. **A bitince son 0 durumlarının (tel başına) harici okumaları B/C'nin akort standardını doğrular:** herhangi bir telin son 0 okuması ±2 c dışındaysa tel B'den önce yeniden akortlanır ve okuma forma yenilenir (`A.afterTuneCheck`). Her durum için: durumu kur → harici cihaz okuması **1** (forma) → **3 vuruş** (normal pratik gücünde; vuruş başına ≈3 sn sönüm, vuruşlar arası ≥4 sn) → okuma **2**. Referans = iki okumanın ortalaması; fark > 2 c ise olay analizde dışlanır (plan §10c). Gitar/NYL: 6 × 3 × 3 = **54 olay** (akortlu sınıf 18, akortsuz sınıf 36). Her alışta (T2, T3 dahil) durumlar baştan kurulur (her alışın başında teller akortlu başlar; A'nın bitişinde yine akortludur).
- **B (nota, ≈1,5 dk, 32 tek nota; GTR ve NYL)** — metronom **60 bpm**; her vuruşta listedeki sırayla bir nota; vuruşta çalınır, sönmeye bırakılır. **Sıra:** T1 (ve tüm tek alışlar) listeyi baştan sona; O2·GTR **T2 listeyi sondan başa** (32 → 1); O2·GTR **T3 listeyi 17. maddeden başlayıp çevirerek** (17 … 32, 1 … 16) (tüm telefonlar aynı performansı kaydettiğinden bu sıra C3·GTR·O2 için de geçerlidir). Yanlış çalınan nota: `deviations`'a yaz, aynı notayı sonraki vuruşta tekrar çal.
- **C (ritim, ≈1 dk, 16 sekizlik; GTR ve NYL)** — metronom **100 bpm**; 5. tel (A2) açık, ardışık 16 sekizlik aşağı vuruş (300 ms aralık).
- **D (yalnız O2, GTR, C1 + C2; ≈10 dk, kayıt uygulaması KAPALI)** — O2 GTR'nin **üçüncü alışının (T3) hemen ardından**, aynı yerleşimde **uygulamanın akort ekranı** iki telefonda aynı anda açılır; her tel × her durum (6 × 3 = 18 durum; durum sırası A ile aynı: −, +, 0) için tel çalınır, ekranda sayı oturunca **ekran görüntüsü** alınır (tel adı ve cent sayısı görünür), harici cihaz okuması forma yazılır. Ekran adı: `ekran/OST009-<C>-GTR-O2-APP-S<tel>-<D0|DP|DM>.png`. Telefonlar "rahatsız etmeyin" modunda olmalıdır (bildirim, ad ya da konum görüntüye girmesin). Toplam **2 × 18 = 36 okuma**. **cihaz testi gerekir.**

**B nota listesi `B-GTR-32/v2`** (sırayla; tel numarası, perde, nota, MIDI):

| # | tel · perde | nota (MIDI) | # | tel · perde | nota (MIDI) |
|---|---|---|---|---|---|
| 1 | 6 · 0 | E2 (40) | 17 | 3 · 1 | G♯3 (56) |
| 2 | 6 · 1 | F2 (41) | 18 | 3 · 3 | A♯3 (58) |
| 3 | 6 · 3 | G2 (43) | 19 | 3 · 5 | C4 (60) |
| 4 | 6 · 5 | A2 (45) | 20 | 3 · 7 | D4 (62) |
| 5 | 6 · 7 | B2 (47) | 21 | 2 · 0 | B3 (59) |
| 6 | 5 · 0 | A2 (45) | 22 | 2 · 1 | C4 (60) |
| 7 | 5 · 1 | A♯2 (46) | 23 | 2 · 3 | D4 (62) |
| 8 | 5 · 3 | C3 (48) | 24 | 2 · 5 | E4 (64) |
| 9 | 5 · 5 | D3 (50) | 25 | 2 · 7 | F♯4 (66) |
| 10 | 5 · 7 | E3 (52) | 26 | 1 · 0 | E4 (64) |
| 11 | 4 · 0 | D3 (50) | 27 | 1 · 1 | F4 (65) |
| 12 | 4 · 1 | D♯3 (51) | 28 | 1 · 3 | G4 (67) |
| 13 | 4 · 3 | F3 (53) | 29 | 1 · 5 | A4 (69) |
| 14 | 4 · 5 | G3 (55) | 30 | 1 · 7 | B4 (71) |
| 15 | 4 · 7 | A3 (57) | 31 | 1 · 8 | C5 (72) |
| 16 | 3 · 0 | G3 (55) | 32 | 1 · 12 | E5 (76) |

Liste **32 tel·perde konumu** içerir (**26 farklı perde yüksekliği**, yani 32 konum / 26 farklı MIDI): 6 telde 0, 1, 3, 5, 7. perdeleri (30 konum) + 1. telde 8. ve 12. perdeleri (2 konum); aynı perde yüksekliği farklı tellerde de geçer (ör. A2 hem 6·5 hem 5·0), bu bilerek böyledir (tel/zamanlama farkı). Üç alışta **aynı 32 nota** çalınır (yalnız sıra değişir); ana hücrede 96 nota olay sayılır ama **farklı tel·perde konumu 32'dir** (26 farklı perde yüksekliği; §8, §13).

**Olay sayıları (her olay cihaz başına bir kez sayılır; vuruşlar ayrı olaydır):**

| Alış | R | A | B | C | olay/cihaz |
|---|---|---|---|---|---|
| GTR (her ortam, her alış) | 8 | 54 | 32 | 16 | **110** |
| NYL (ikinci enstrüman) | 8 | 54 | 32 | 16 | **110** |

| Senaryo | olay/cihaz | 2 cihaz (C1 + C2) | 3 cihaz |
|---|---|---|---|
| tüm hücreler 1 alış, GTR + NYL | 660 | **1320** | 1980 |
| **H-10 (ana hücreler 3 alış), GTR + NYL** | 880 | **1760** | 2640 |
| tüm hücreler 1 alış, **yalnız GTR** (NYL yok) | 330 | **660** | 990 |
| **H-10 (ana hücreler 3 alış), yalnız GTR** (NYL yok) | 550 | **1100** | 1650 |

(Hesap: 1 alışlı GTR 3 ortam × 110 = 330; NYL 330; H-10 ek iki GTR·O2 alışı = 2 × 110 = 220.) Ek olarak D bölümünde 36 uygulama okuması. **Ana hücre başına:** A 162 olay (akortlu sınıf 54, akortsuz sınıf 108), B **96 nota**, C 48, R 24.

**Süre tahmini (doğrulanacak, cihaz testi gerekir).** Birim süreler: GTR/NYL alışı ≈ 14 dk (bileşenler S 0,2 + R 0,7 + A 10 + B 1,5 + C 1 = 13,4 dk; kalan ≈ 0,6 dk alış arası geçiş ve yeniden akort payıdır), D ≈ 10 dk, ortam hazırlığı/yer değişimi toplam ≈ 10 dk (O3 pembe gürültü kurulumu dahil). İki cihaz aynı anda kaydettiği için süre cihaz sayısına bağlı değildir.

| Senaryo | alış/hücre | WAV (C1 + C2) | süre |
|---|---|---|---|
| tüm hücreler 1 alış, GTR + NYL | 1 | 12 | ≈ 104 dk (98–110) |
| **H-10: ana hücreler 3, diğerleri 1; GTR + NYL** | 1 / 3 | **16** | **≈ 132 dk (124–140)** |
| tüm hücreler 1 alış, yalnız GTR | 1 | 6 | ≈ 62 dk (58–66) |
| **H-10: ana hücreler 3, diğerleri 1; yalnız GTR** | 1 / 3 | **10** | **≈ 90 dk (84–96)** |
| (bilgi) tüm hücreler 2 alış, GTR + NYL | 2 | 24 | ≈ 188 dk |
| (bilgi) tüm hücreler 3 alış, GTR + NYL | 3 | 36 | ≈ 272 dk |

H-10'un eklediği süre **iki ek GTR performansıdır (≈ 28 dk)**; üç telefon (C3) süreyi değiştirmez. Yalnız-GTR satırları NYL yoksa geçerlidir: H1 kapıda hangi satırın uygulandığını meta ve raporda yazar.

**H1 oturumu iki parçaya bölünebilir.** Bölme yeri ortamlar arasındadır; D, O2'nin parçasıdır. Örnek: **A parça = O1 + O2 (T1–T3) + D ≈ 100 dk (NYL ile), B parça = O3 ≈ 32 dk.** Kurallar: (i) iki parçada telefon yerleşimi aynı ölçüyle yeniden kurulur ve ölçü forma yazılır; (ii) çalgı aynı kalır, teller değiştirilmez; (iii) iki parça **aynı gün** ise sonuçlar "tek oturum", **farklı gün** ise "iki oturum (gün farkı)" etiketi taşır; ölçüt ve hücre tanımı değişmez (plan §4); (iv) her meta dosyasında `sessionPart` yazılır.

## 12. Teslim

- **Yer (Yönetim onaylı, depo DIŞI):** `ventures/ostinato/data/first-party/ost-009/<YYYY-MM-DD>/` — WAV'lar, aynı adlı meta JSON'lar, `ekran/` klasörü, `SHA256SUMS` (SHA-256 listesi: `shasum -a 256 OST009-*.wav > SHA256SUMS` komutuyla, aynı klasörde). Depoya (git) ses, görüntü ya da meta **girmez**; depoya yalnız sayılar ve manifest sözleşmeleri girer (K10).
- **Teslim kontrolü:** WAV sayısı = **16** (C1 + C2) ya da **24** (C3 ile); NYL yoksa **10** / **15**; ek alış yapılmadıysa 12 / 18 (NYL yoksa 6 / 9); her WAV'ın adı kurala uyar ve aynı adlı JSON'u vardır; `SHA256SUMS` listesindeki SHA'lar yeniden hesaplanarak tutar. Uyuşmazlıkta dosya **işlenmez**, listede adıyla yazılır (plan §10a).
- **Referans ses dosyaları (R, pembe gürültü) H1'e ayrıca verilir** ve H1'de **değiştirilmeden** çalınır: `R-GTR.wav` SHA-256 `ddfcc0a2…fcec3`, `PINK-O3.wav` (120 sn) `a50d6d12…758ae` (UKU/BAS dosyaları 2.0 kapsamı dışı olduğu için H1'e verilmez). Tam değerler ve yeniden üretim: ÖN raporu ve `tool/ost009/reference_tones.dart` (deterministik; aynı komut aynı SHA'yı verir). Çalınan dosyanın SHA'sı forma yazılır (`referencePlayback.sha256`).
- **Yedek:** kurucunun karar vereceği yer (**doğrulanacak**); ham kayıt tek kopya bırakılmaz.
- **Ses dosyası meta verisi:** kayıt uygulamasının eklediği konum/ad/etiket alanları temizlenir ya da kapatılır; WAV içinde kişi adı ya da konum bilgisi bulunmaz (§14).

## 13. Sayıların gerekçesi

**İlke (H-10):** yalnız iki ana gitar hücresi ≤ %5 yanlış kabul kanıtı için **üç alış** alır; öbür hücreler **tek alıştır** ve oradan yalnız **örneklemin desteklediği** sınır yazılır. Hücre başına oran GA yarı genişliği hedefi **≤ %10** (Wilson %95; olaylar bağımsız sayılır): tek alışlı hücrede bu hedef her ölçüt için **tutmaz** ve tutmayacağı baştan bellidir; tutmayan yerde ham sayı + GA yazılır, eşik yazılmaz (plan §9).

**Gereken n (Wilson yarı genişlik ≤ %10; tam p ile hesaplanmıştır):**

| Beklenen oran p | 0,5 | 0,7 | 0,8 | 0,9 | 0,95 | 0,98 |
|---|---|---|---|---|---|---|
| Gereken n | 93 | 78 | 60 | 37 | 25 | 19 |

**Yarı genişlikler (%; aynı formül, tam p):**

| Olay grubu | n/hücre | p=0,9 | p=0,95 | p=0,98 | p=0,5 |
|---|---|---|---|---|---|
| A akortlu sınıf (|ref| ≤ 2 c), GTR/NYL | 18 | %14,4 | %12,1 | %10,3 | %21,0 |
| A akortsuz sınıf (|ref| ≥ 8 c), GTR/NYL | 36 | %10,1 | %8,0 | %6,3 | %15,5 |
| A tüm olaylar (tel kilidi), GTR/NYL | 54 | %8,2 | %6,4 | %4,8 | %12,9 |
| B (GTR/NYL, tek alış) | 32 | %10,7 | %8,6 | %6,9 | %16,4 |
| **B (ana hücre, üç alış)** | **96** | **%6,1** | **%4,6** | **%3,3** | **%9,8** |
| C (GTR/NYL, tek alış) | 16 | %15,3 | %13,0 | %11,1 | %22,0 |
| R (GTR/NYL; 8 ton) | 8 | — | — | — | — |

Okuma: **sınıf paydaları ayrıdır.** "Doğru akortlu" oranının paydası yalnız akortlu sınıftaki güvenli okumadır (tek alışta en çok 18; yanlış telli ve reddedilen olaylar çıkar) ve **hiçbir tek alışlı hücrede 30'a ulaşmaz**; bu ölçüt tek alışlı hücrelerde her zaman "yetersiz veri"dir (plan §9). Yanlış "akortlu"/doğru hüküm oranı akortsuz sınıfta (en çok 36) yazılır. B (32) p = 0,9'da %10,7'dir, yani hedefi **tutmaz**; p ≥ 0,95'te tutar (%8,6). C (16) tek başına hedefi tutturmaz; onset sonuçları B ve C birleşik (48 onset) olarak okunur, C ayrı bir sonuç olarak yorumlanmaz. R tonları 8 olay/hücredir; oran yorumu için değil bilinen frekansın sağlaması içindir.

**B sayısı neden 32 ve neden artırılmadı:** H-10 tek alışlı hücrelerde **daha geniş GA'yı kabul eder**; ana hücrelerde üç alışla **96 nota** olur. 96 notada ≤ %5 üst sınır yalnız **sıfır** yanlış kabulle geçer (%3,85; bir yanlış kabul %5,67'ye çıkarır). Tek hatayı da kaldırmak için ≈ 110 nota gerekir (3 alış → 96 yetmez; 4 alış 128 olur); bu bir sapma değil **tasarım sınırıdır** ve plan §8'de yazılıdır. Sıfır hatayla ≤ %5 için en az **73 nota** (≤ %3 için 125) gerekir; hücrede olay dışlanır ya da eksik kalırsa bu alt sınıra göre plan §8'in "73'ün altı" kuralı işler.

**n = 96 neyin sayısıdır (bağımsızlık dili):** 96, **aynı 32 tel·perde konumunun üç alışta tekrarlı ölçümüdür**; 96 bağımsız nota değildir. Aynı konumda çalgı, kayıt yolu, oda ve oturum aynıdır; alışlar arası bağımlılık ölçülmez. **Etkin bağımsız n bu yüzden 32 ile 96 arasındadır.** Konum düzeyinde (katı, n = 32) okumada **sıfır hatada bile Wilson üst sınırı %10,72'dir** (≤ %5 değildir). Yani "ana hücrede n = 96'da ≤ %5" kapısı **yalnız olayların (alışların) bağımsız sayılması varsayımıyla** ulaşılabilir; varsayım kanıtlanmış değildir ve rapor bunu yazar. İki ek sonuç: (i) **ANA-1 ve ANA-2 aynı üç performanstan beslenir** (iki telefon aynı çalışı kaydeder); bu **iki bağımsız kanıt değildir**, aynı kanıtın iki telefonla okunmasıdır; (ii) OST-026 raporu birleşik yanlış kabulü **konum bazında da döker** (32 B konumunun her biri için üç alıştan kaçında yanlış kabul; hata varsa kaç konuma yayıldığı) ve bağımlılığın işaretini (aynı konumda tekrarlayan hata mı, dağınık mı) yazar. H-10 Wilson'ı sabitlemiştir; karar değişikliği istenmez, yalnız metin dürüst yazılır.

**Erişilebilirlik (kusursuz sonuçta bile Wilson sınırı):** n = 18 → alt %82,4 / üst %17,6 · 32 → %89,3 / %10,7 · 54 → %93,4 / %6,6 · 96 → %96,2 / %3,8 · 128 → %97,1 / %2,9 (tam tablo: plan §8). Bu sayılar kayıt sayısının **neden belirlendiğini** gösterir; eşik yazılırken bu sınırı aşan sıkılıkta sayı yazılmaz.

**Ön ölçümden gelen genişlikler** (ÖN · görülmüş veri · cihaz değil; tablolar: [`reports/OST-009-on-olcum-2026-12-02.md`](reports/OST-009-on-olcum-2026-12-02.md)):

- **GuitarSet (nota, 60 kayıt, 6 çalgıcı; yoğun solo hatlar):** doğru hedefte doğru %47,9 [%45,9–%49,9] (n = 2397; yarı genişlik %2,0); birleşik yanlış kabul %2,5 [%1,9–%3,2] (59/2397; yarı genişlik %0,6); **izole alt küme n = 40: doğru %55,0 [%39,8–%69,3] (yarı genişlik %14,7)**, yanlış kabul 0/40 → **üst sınır %8,8** (n = 40 ile %5 kanıtlanamaz). Bu, yukarıdaki tablonun p ≈ 0,5 sütunuyla uyumludur (n = 32: %16,4; n = 40, p = 0,55: %14,7); p = 0,9 için yarı genişliğin %10'un altına inmesi n ≥ 37 ister (n = 37: %9,94; n = 40: %9,55). Bu GA'lar olay bağımsızlığını varsayar; GuitarSet'te aynı kayıttan gelen notalar bağımlıdır (60 küme), gerçek belirsizlik daha geniştir.
- **GuitarSet onset:** F = 0,733 [0,696–0,770] (küme 60); eşleşenlerde |hata| p95 17,3 ms [16,6–17,9].
- **Sentetik akort (hücre başına 54 olay, 3 alış):** akortsuz sınıfta (n = 36) yanlış "akortlu" 0/36 → üst sınır %9,6; akortlu sınıfta (n = 18) "akortlu" denen 18/18 → alt sınır %82,4; yani tek alışlı hücrede n = 18/36 ile bu oranlar bile yetersiz veri sınırındadır (§13 tablosu). |hata| p95'in küme bootstrap GA'sı yalnız 3 kümeyle hesaplandığı için **güvenilir değildir**; H1'de blok kümesi (plan §4) bu yüzden zorunludur.
- **"Duyulamadı" ÖN'de %49,6'dır ve H1 beklentisine çevrilmez:** ÖN'de komşu yoğunluğu, çok seslilik, zayıf atak, kısa nota ve dosyanın ilk notasıyla birlikte görülür (ayrıştırma ve neden iddiası olmayan okuma: ön ölçüm raporu §3.1). B bölümü izole olduğundan ÖN'deki en yakın a priori alt küme (izole ∩ dosyanın ilk notası değil) n = 24'te 19/24 = %79,2 doğru, 5/24 = %20,8 duyulamadı [%9,2–%40,5]; H1 beklentisi ÖN'den çıkarılmaz.

**Ek alış kuralı:** yok. Önceki taslaktaki genel "ek alış (T2/T3)" kuralı **kaldırıldı** (H-10: yalnız ana hücreler üç alışlıdır). Tek istisna: plan §8'deki "ana hücrede n < 73" durumunda Orchestration'a sorulur.

## 14. Mahremiyet ve lisans

- Yalnız çalgı sesi, referans tonlar ve gürültü dosyası kaydedilir. **Konuşma, TV, müzik yok**; kayıtta biri konuşursa alış **yenilenir** (plan §10b).
- Dosya adı, meta ve ekran görüntülerinde **kişi adı, yer, adres, telefon numarası, hesap bilgisi yoktur**; ekran görüntülerinde bildirim/ad/konum gözükmemelidir ("rahatsız etmeyin"); görüntüde istenmeyen bilgi varsa kırpılır ya da yeniden alınır.
- Kayıtlar Yula Lab'ındır (`ownRecording: true`); kişisel veri içermez; depo dışı tutulur. Kamu verisi (ÖN) yalnız lisanslı kaynaktan (CC BY 4.0, Apache-2.0) alınır ve atıfla raporlanır.

## 15. Kabul ve sonraki adım

- **Bu belge kayıt yapmaz;** yalnız tarif eder. Kayıt H1'de yapılır (cihaz testi gerekir), teslim §12'ye göre yapılır, analiz OST-026'da `OST-026-ANALIZ-PLANI.md`'ye göre yürür.
- **Sıra:** OST-009 (a) PR'ı main'de + analiz planı Orchestration onayıyla mühürlü (OST-073 kapısı: ana hücrelerde birleşik yanlış kabul GA üst sınırı ≤ %5; plan §8) + H1 teslimi + Yönetim "başla" → OST-026. OST-009 (a) PR'ından sonra `BLOCKED_DEP` (H1 kaydı) olur.
- **Meta → manifest dönüşümü** (alış bloklarına bölme, plan §4) OST-026'nın ilk adımıdır; bu emirde yazılmadı.
- Protokol değişirse bu belge (v3) güncellenir; kayıttan **sonra** değişiklik sapma kaydına yazılır (plan §11).
