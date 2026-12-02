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

## 8. Amaç, kapsam, sınırlar

- **Amaç:** [`OST-026-ANALIZ-PLANI.md`](OST-026-ANALIZ-PLANI.md)'nin hücre başına yeterli olayı **tek oturumda** toplamak. Ölçülen: ürünün **bugünkü** akort, nota yargısı ve onset davranışı. Motor, eşikler ve ±5 c bandı değişmez.
- **Kayıt cihaz işidir:** yalnız H1'de ve kurucunun elindeki fiziksel cihazlarla yapılır (K-89). Bu belge tarif eder; **cihaz testi gerekir**. Ostinato Ses kayıt yapmaz.
- **Kamu verisi bunun yerine geçmez.** Ön ölçüm ([`reports/OST-009-on-olcum-2026-12-02.md`](reports/OST-009-on-olcum-2026-12-02.md)) "ÖN · görülmüş veri · cihaz değil" etiketlidir; yalnız düzeneği sınar ve hücre başına sayıyı belirler (§13).
- **Kayıt yolu sınırı (açık):** kayıtlar telefonun **kayıt uygulamasıyla (ham mod)** alınır. Ürünün kendi mikrofon hattı (oturum modu, otomatik kazanç ve gürültü bastırma ayarları) bununla birebir aynı olmayabilir; **fark bu dalgada ölçülmez**. Köprü: O2'de GTR için uygulamanın akort ekranından okuma + ekran görüntüsü (§11, D). Uygulama içi dosya yakalama aracı bu dalgada **açılmadı** (Yönetim kararı); kayıt yolu farkı görülürse aday bilettir.
- **Referans bağımsızlığı:** referans değerler Ostinato motorundan türetilmez. Akort: harici cent gösteren akort cihazı + R tonları (bilinen frekans). Nota: çalınan nota listesi (§11, B). Onset: bağımsız yöntem + cihazlar arası uzlaşı + şüpheli olayda elle kontrol (analiz planı §1).
- **Akort cihazı belirsizliği:** harici akort cihazı çözünürlüğü genelde ±1 c'tir; bu nedenle p95 hata ≈ 1–2 c altındaki farklar ayırt edilemez. Cihaz modeli ve çözünürlüğü forma yazılır.

## 9. Matris: cihaz × enstrüman × ortam

**Hücre = cihaz × enstrüman × ortam.** Her hücre için **bir alış** (T1) istenir.

| Eksen | Seçenekler | Zorunlu mu |
|---|---|---|
| Cihaz | **C1** iPhone · **C2** Android · **C3** (önerilen) düşük/orta sınıf ikinci bir Android | C1 + C2 zorunlu; C3 önerilir |
| Enstrüman | **GTR** akustik çelik tel gitar (6 tel, standart akort; **zorunlu**) · ikinci enstrüman: **NYL** naylon tel gitar varsa NYL; yoksa **UKU**; yoksa **BAS** (dört telli) | GTR zorunlu; ikinci **yalnız akort için** (S, R, A) |
| Ortam | **O1** sessiz oda · **O2** olağan ev · **O3** gürültülü | üçü de |

- **O1 — sessiz oda:** pencere/kapı kapalı; buzdolabı, klima, fan, çamaşır/bulaşık makinesi **kapalı**; TV/müzik yok; kayıtta konuşma yok.
- **O2 — olağan ev:** buzdolabı, klima, fan vb. **olağan çalışır halde bırakılır (kapatılmaz)**; kapı/pencere olağan; TV/müzik/konuşma yok.
- **O3 — gürültülü:** O2 koşulları + **üçüncü bir hoparlörden** `PINK-O3.wav` **döngüde** çalınır (dosya 60 sn; döngü). Hoparlör telefonlardan ≈100 cm; **seviye bir kez ayarlanır ve forma yazılır** (ölçüm uygulaması varsa telefon konumundaki dB(A); yoksa hoparlör ses basamağı), O3 boyunca sabit. **Konuşma, TV, müzik yok** (pembe gürültü yeterli). R tonları (§11, R) farklı bir hoparlörden çalınır; yani O3'te en çok iki hoparlör vardır.
- **Yerleşim (tüm ortamlarda aynı):** telefonlar **yan yana**, aynı yükseklikte, ≥10 cm aralıkla, mikrofon delikleri çalgıya dönük; çalgı (gitar: ses deliği; ukulele/bas: kasa) ile telefon alt kenarı arası **30 cm**. **Aynı performansı tüm cihazlar aynı anda kaydeder**; yani bir alış = bir performans, her cihaz kendi WAV'ını üretir. Mesafe ve yükseklik ölçülüp forma yazılır; ortamlar arasında değişmez.
- **Alış sayısı:** C1 + C2 ile 2 enstrüman × 3 ortam = **6 alış × 2 cihaz = 12 WAV**; C3 ile **18 WAV**. Sıra: O1 (GTR, ikinci) → O2 (GTR, ikinci) → O3 (GTR, ikinci).

## 10. Adlandırma ve meta şeması

**WAV adı:** `OST009-<C1|C2|C3>-<GTR|NYL|UKU|BAS>-<O1|O2|O3>-T<n>-<YYYYMMDD>.wav` — örnek `OST009-C1-GTR-O2-T1-20261210.wav`. `T<n>` = o hücrenin n'inci alışı (cihazlar arasında aynı performansı gösterir; normalde `T1`, ek alış istenirse `T2`). Aynı adlı **meta JSON** yanında durur (`OST009-C1-GTR-O2-T1-20261210.json`). Ad küçük harf zorunlu değildir; boşluk, ad, yer adı **yok**.

**Biçim:** 16-bit PCM WAV, mono, 44,1 ya da 48 kHz (düzenek ve uygulama akort denetleyicisi bunları okur); sıkıştırma yok; **otomatik kazanç ve gürültü bastırma kapalı** (kayıt uygulamasının ham/ölçüm modu; ayar adı cihaza göre değişir, forma yazılır). Başka biçimde (m4a, 24-bit) kayıt alınırsa **dönüştürme yapılmaz, dosya olduğu gibi** teslim edilir ve forma "biçim farkı" yazılır; dönüşümü analiz tarafı yapar.

**Meta şeması `ost009-meta/1`** (örnek değerler uydurmadır; kişi adı, yer, adres **yazılmaz**):

```json
{
  "schema": "ost009-meta/1",
  "file": "OST009-C1-GTR-O2-T1-20261210.wav",
  "takeDate": "2026-12-10",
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
    "order": "tel 6→1; her telde durum 0, +, −; durum başına 3 vuruş",
    "states": [
      { "string": 6, "state": "0", "extBeforeCents": 0.0, "extAfterCents": -0.5 },
      { "string": 6, "state": "+", "extBeforeCents": 11.0, "extAfterCents": 10.5 }
    ],
    "deviations": []
  },
  "B": { "noteList": "B-GTR-32/v2", "metronomeBpm": 60, "deviations": [] },
  "C": { "pattern": "5. tel (A2) açık, sekizlik aşağı vuruş", "bpm": 100, "count": 16, "deviations": [] },
  "appReadings": [
    { "string": 6, "state": "0", "screen": "ekran/OST009-C1-GTR-O2-APP-S6-D0.png", "shownCents": 1, "extCents": 0.5 }
  ],
  "declarations": { "ownRecording": true, "noSpeechInAudio": true, "noPersonalDataInAudio": true },
  "notes": ""
}
```

`appReadings` yalnız O2 GTR alışlarında C1 ve C2 için doldurulur (§11, D); diğer alışlarda boş dizi. `deviations`: bozulan/eksik/ekstra olay ve zaman (kısa metin). Teslim edilen her JSON için şema sürümü `ost009-meta/1`'dir; kayıttan sonra alan eklenmez.

## 11. Alış içeriği: S, R, A, B, C (+ D)

Sıra sabittir: **S → R → A → B → C**. Her bölümün başında ve C'nin sonunda **gövdeye tek vuruş** (parmak eklemiyle gövde yan yüzü) bölüm işareti verir; konuşma ya da el çırpma **kullanılmaz**. Metronom (B, C) **kulaklıktan** duyulur (kapalı kulaklık, düşük ses; sızıntı kayda girmemeli).

- **S (≈10 sn)** — 5 sn sessizlik (telefonlara dokunulmaz, hareketsiz), ardından gövdeye **tek vuruş**. Oda tabanını ölçer ve cihazlar arası zaman hizasını verir.
- **R (≈45 sn, 8 ya da 6 ton)** — referans ses dosyası bir hoparlörden çalınır (laptop ya da küçük hoparlör; çalgı ağzı konumunda; seviye gitar sesine yakın). Dosya: GTR ve NYL için `R-GTR.wav` (8 ton: E2 A2 D3 G3 B3 E4, A2+7 c, E4−7 c), UKU için `R-UKU.wav` (6 ton), BAS için `R-BAS.wav` (6 ton). Her ton 3 sn, aralar 2 sn, başta 2 sn boşluk. Dosyalar deterministiktir; SHA-256'ları ÖN raporundadır. Frekans doğruluğunun kaynağı dosyadır (harici cihaz gerekmez).
- **A (akort, ≈9–10 sn × 18 / 12 blok)** — **açık teller**, tel 6→1 sırasıyla (dört telli: 4→1). Her telde **üç akort durumu**: **0** (≈0 c; harici cihazla ±2 c), **+** (+8…+15 c yüksek), **−** (−8…−15 c alçak). Her durum için: durumu kur → harici cihaz okuması **1** (forma) → **3 vuruş** (normal pratik gücünde; vuruş başına ≈3 sn sönüm, vuruşlar arası ≥4 sn) → okuma **2**. Referans = iki okumanın ortalaması; fark > 2 c ise olay analizde dışlanır (plan §10c). Gitar/NYL: 6 × 3 × 3 = **54 olay**; UKU/BAS: 4 × 3 × 3 = **36 olay**.
- **B (nota, ≈1 dk, 32 tek nota; yalnız GTR)** — metronom **60 bpm**; her vuruşta listedeki sırayla bir nota; vuruşta çalınır, sönmeye bırakılır. Yanlış çalınan nota: `deviations`'a yaz, aynı notayı sonraki vuruşta tekrar çal.
- **C (ritim, ≈10 sn, 16 sekizlik; yalnız GTR)** — metronom **100 bpm**; 5. tel (A2) açık, ardışık 16 sekizlik aşağı vuruş (300 ms aralık).
- **D (yalnız O2, GTR, C1 + C2; ≈10 dk, kayıt uygulaması KAPALI)** — O2 GTR alışının hemen ardından, aynı yerleşimde **uygulamanın akort ekranı** iki telefonda aynı anda açılır; her tel × her durum (6 × 3 = 18 durum) için tel çalınır, ekranda sayı oturunca **ekran görüntüsü** alınır (tel adı ve cent sayısı görünür), harici cihaz okuması forma yazılır. Ekran adı: `ekran/OST009-<C>-GTR-O2-APP-S<tel>-<D0|DP|DM>.png`. Telefonlar "rahatsız etmeyin" modunda olmalıdır (bildirim, ad ya da konum görüntüye girmesin). Toplam **2 × 18 = 36 okuma**. **cihaz testi gerekir.**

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

Liste 6 telde 0, 1, 3, 5, 7. perdeleri (30 nota) + 1. telde 8. ve 12. perdeleri (2 nota) kapsar; aynı perdeler farklı tellerde de geçer (ör. A2 hem 6·5 hem 5·0), bu bilerek böyledir (tel/zamanlama farkı).

**Olay sayıları (her olay cihaz başına bir kez sayılır; vuruşlar ayrı olaydır):**

| Alış | R | A | B | C | olay/cihaz |
|---|---|---|---|---|---|
| GTR (her ortam) | 8 | 54 | 32 | 16 | **110** |
| NYL (ikinci enstrüman) | 8 | 54 | — | — | **62** |
| UKU / BAS (ikinci enstrüman) | 6 | 36 | — | — | **42** |

Cihaz başına (3 ortam): GTR 330 + NYL 186 = **516** (UKU/BAS ile 330 + 126 = 456). İki cihazda **1032** (912); üç cihazda **1548** (1368). Ek olarak D bölümünde 36 uygulama okuması. (Emirdeki "≈1200" yaklaşık sayıdır; yukarıdaki dökümdür.)

**Süre tahmini (doğrulanacak, cihaz testi gerekir):** GTR alışı ≈13–14 dk (S 0,2 + R 0,8 + A 9–10 + B 1,5 + C 1), ikinci enstrüman ≈11–12 dk (S, R, A); üç ortam ≈ 75 dk + yer/gürültü hazırlığı; D ≈10 dk. Toplam ≈ **85–95 dk**; iki oturuma bölünebilir (O1 + O2 / O3), cihaz yerleşimi aynı kalmak koşuluyla.

## 12. Teslim

- **Yer (Yönetim onaylı, depo DIŞI):** `ventures/ostinato/data/first-party/ost-009/<YYYY-MM-DD>/` — WAV'lar, aynı adlı meta JSON'lar, `ekran/` klasörü, `TESLIM-<YYYYMMDD>.txt` (SHA-256 listesi: `shasum -a 256 OST009-*.wav > TESLIM-<YYYYMMDD>.txt`). Depoya (git) ses, görüntü ya da meta **girmez**; depoya yalnız sayılar ve manifest sözleşmeleri girer (K10).
- **Teslim kontrolü:** dosya sayısı = alış sayısı × cihaz sayısı (12 ya da 18); her WAV'ın adı kurala uyar ve aynı adlı JSON'u vardır; `TESLIM` listesindeki SHA'lar yeniden hesaplanarak tutar. Uyuşmazlıkta dosya **işlenmez**, listede adıyla yazılır (plan §10a).
- **Yedek:** kurucunun karar vereceği yer (**doğrulanacak**); ham kayıt tek kopya bırakılmaz.
- **Ses dosyası meta verisi:** kayıt uygulamasının eklediği konum/ad/etiket alanları temizlenir ya da kapatılır; WAV içinde kişi adı ya da konum bilgisi bulunmaz (§14).

## 13. Sayıların gerekçesi (ön ölçüm GA genişliğinden)

**Hedef:** hücre başına oran GA yarı genişliği **≤ %10** (Wilson %95). Bu, plan §5'teki eşik kuralının "en kötü hücre" sınırının kullanılabilir olması içindir: genişlik %10'dan fazlaysa eşik, ölçümden çok belirsizlikten çıkar.

**Gereken n (Wilson yarı genişlik ≤ %10; olaylar bağımsız sayılır):**

| Beklenen oran p | 0,5 | 0,7 | 0,8 | 0,9 | 0,95 | 0,98 |
|---|---|---|---|---|---|---|
| Gereken n | 93 | 78 | 60 | 34 | 24 | 16 |

**Bu protokolün hücre başına n değerleri ve yarı genişlikleri (aynı formül):**

| Olay grubu | n/hücre | p=0,9 | p=0,95 | p=0,98 | p=0,5 |
|---|---|---|---|---|---|
| A (GTR, NYL) | 54 | %7,9 | %6,6 | %4,7 | %12,9 |
| A (UKU, BAS) | 36 | %10,5 | %8,3 | %6,8 | %15,5 |
| B (yalnız GTR) | 32 | %10,5 | %9,2 | %7,6 | %16,4 |
| C (yalnız GTR) | 16 | %16,3 | %13,6 | %9,7 | %22,0 |

**Ön ölçümden gelen genişlikler** (ÖN · görülmüş veri · cihaz değil; tablolar: [`reports/OST-009-on-olcum-2026-12-02.md`](reports/OST-009-on-olcum-2026-12-02.md)):

- **Büyük n dar GA verir ama H1'e taşınmaz.** GuitarSet notaları (n = 2397, 60 kayıt): "doğru" oranı %47,9 [%45,9–%49,9], yarı genişlik ≈ %2. H1 hücresinde n 32–54'tür; genişlik yukarıdaki tablodan okunur.
- **Güvenli okuma payı hücreye göre çok değişir.** Sentetik akort, hücre başına 54 olay: güvenli okuma 54/54 (PC-A O1, O2; PC-B O1), 44/54 (PC-A O3), **15/54 (PC-B O2)**, **0/54 (PC-B O3)**; ret oranı %0, %18,5, %72,2, %100. Yüzdelik ölçütler (|hata| p95) yalnız güvenli okumalara dayanır; PC-B O2'de bu **15 gözlem ve 1 alış** demektir ve plan §9'un "yetersiz veri" eşiğine (≥ 30 gözlem, ≥ 12 küme) takılır.
- **Yönü:** kötü mikrofon yolu × gürültülü ortam gibi zor hücrelerde tek alışın (A = 54 olay) yüzdelik ölçüt için **yetmeyebileceği** ÖN'de görüldü; bu bir ürün hatası değil, ürünün "emin değilim" demesidir. O3 için bu zaten beklenen davranıştır (plan §6: dürüst çekimserlik); O2 için ek alış kuralı (aşağıda) devreye girer.
- **Karar:** hücre başına n **değişmedi** (A: 54 / 36, B: 32, C: 16, R: 8 / 6). Gerekçe: p ≥ 0,9 için A hedefi tutturur (%7,9), B ve dört telli A sınırdadır (%10,5), 0 hatalı üst sınır kanıtı için gereken n (≥ 73) tek alışla elde edilemez; bu sınırlar plan §8'deki erişilebilirlik tablosuna yazıldı, a/b/c o tabloyla seçilir.

**Ek alış (T2, en çok T3) kuralı:** analiz bir hücre için (i) "yetersiz veri" (plan §9), (ii) "belirsizlik kaynaklı" (plan §7) ya da (iii) kapı sayılarının erişilebilirlik tablosundan sıkı koyulmuş olduğu için kararsız sonuç derse, **yalnız o hücrenin** alışı aynı içerikle tekrar istenir; yeni hücre eklenmez. Her ek alış, hücreye B'de +32 nota, A'da +54 (36) olay ekler. Süre: bir ek GTR alışı ≈ 13–14 dk.

**Okuma:** yüksek başarı oranlarında tek alış A (GTR, NYL; 54) için hedefi tutturur (p ≥ 0,9); A (UKU, BAS; 36) ile B (32) p = 0,9'da sınırdadır (%10,5), p ≥ 0,95'te tutar; C (16) tek başına hedefi tutturmaz (onset sonuçları bu yüzden O1–O3 için ayrı bir F değeri değil hücre bazlı kaba gösterge olarak okunur; plan §9 "yetersiz veri" kuralı geçerlidir).

## 14. Mahremiyet ve lisans

- Yalnız çalgı sesi, referans tonlar ve gürültü dosyası kaydedilir. **Konuşma, TV, müzik yok**; kayıtta biri konuşursa alış **yenilenir** (analiz planı §10b).
- Dosya adı, meta ve ekran görüntülerinde **kişi adı, yer, adres, telefon numarası, hesap bilgisi yoktur**; ekran görüntülerinde bildirim/ad/konum gözükmemelidir ("rahatsız etmeyin"); görüntüde istenmeyen bilgi varsa kırpılır ya da yeniden alınır.
- Kayıtlar Yula Lab'ındır (`ownRecording: true`); kişisel veri içermez; depo dışı tutulur. Kamu verisi (ÖN) yalnız lisanslı kaynaktan (CC BY 4.0, Apache-2.0) alınır ve atıfla raporlanır.

## 15. Kabul ve sonraki adım

- **Bu belge kayıt yapmaz;** yalnız tarif eder. Kayıt H1'de yapılır (cihaz testi gerekir), teslim §12'ye göre yapılır, analiz OST-026'da `OST-026-ANALIZ-PLANI.md`'ye göre yürür.
- **Sıra:** OST-009 (a) PR'ı main'de + analiz planı Orchestration onayıyla mühürlü (OST-073 kapı sayıları a/b/c plana yazılı) + H1 teslimi + Yönetim "başla" → OST-026.
- **Meta → manifest dönüşümü** (alış bloklarına bölme, plan §4) OST-026'nın ilk adımıdır; bu emirde yazılmadı.
- Protokol değişirse bu belge (v3) güncellenir; kayıttan **sonra** değişiklik sapma kaydına yazılır (plan §11).
