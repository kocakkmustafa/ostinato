# Ders yazım kılavuzu (v1)

**Tarih:** 2026-10-31 · **Dayanak:** `00-ders-format-sozlesmesi.md` (alanlar ve kurallar), kurs listeleri `10…40`.

Bu belge plan satırından ders dosyasına geçişi tarif eder. Sözleşmedeki bir kural burada tekrar edilmez, yalnız atıf yapılır.

---

## 1. Dosya

- **Yol:** `content/v1/<kurs>/<id>.json`. Kurs kodları `gtr`, `voc`, `pno`, `ear`.
- **Bir dosya = bir ders.** Kimlik plan satırındaki `id` ile aynıdır.
- **Örnekler:**
  - `content/v1/gtr/gtr-s1-m02-02.json`: mikrofon dersi (A2+A3), mevcut dersten yeniden kullanım.
  - `content/v1/ear/ear-s1-m01-01.json`: alkış dersi (A3), eşlikli.
  - `content/v1/ear/ear-s1-m01-03.json`: ekranda yanıt dersi (D, A0), üretilen alıştırma.
- Dosyalar henüz uygulamaya paketlenmez. Model: `lib/app/curriculum/v1_lesson.dart`.

### 1.1 Alanlar (JSON)

| JSON | Sözleşme §2 | Not |
|---|---|---|
| `id`, `title` | 1, 2 | `title` plan satırındaki "EN / TR" ile **birebir** |
| `goal` | 3 | Gözlemlenebilir fiil; plan satırındaki hedefin cilalı hâli |
| `explanation` | 4 | 3–6 madde; TR toplamı ≤400 kelime |
| `referenceAudio.kinds` | 5 | `S`, `SE`, `DR`, `KL`; D/Ö dersinde boş liste. `brief`: neyin sentezleneceği |
| `practice.measurement`, `.engineSteps` | 7, 8 | Plan satırındaki kodlar, **aynı sırayla** (`D+M` → `["D","M"]`) |
| `practice.task` | 6 | Öğrenciye görev metni |
| `practice.sequence` | 6.1 | Bilimsel perde; gitar sesli perde; ses kursunda derece (`1-2-3-2-1`) |
| `practice.hands` | 6 | Yalnız piyano, isteğe bağlı: `{"right": "…", "left": "…"}` (en az biri). Tuşların eli ve basılı kalma süresi (§3.4) |
| `practice.tempo` | 6.3 | `{open, target}`; serbest tempoda alan yazılmaz |
| `practice.pass` | 6.2 | `{"levelDefault": true}` ya da `{"levelDefault": false, "text": {…}}`; D'de `minCorrect` |
| `practice.drill` | 3 (D) | D derslerinde zorunlu; geçiş/test (M!) derslerinin ekran bölümünde isteğe bağlı: `type`, `count`, `params` (§3) |
| `fallback` | 9 | Ölçümden türer: `selfCheck` (M), `held` (M!), `experimental` (M~), `camera` (K), `noEngine` (D/Ö) |
| `safety` | 10 | Kurs varsayılanı (`Ç`+`G1`/`V1`/`P1`/`E1`) + satırdaki ek kodlar |
| `prerequisites` | 11 | Boş liste = varsayılan kural (§9); yalnız istisna yazılır |
| `selfCheck` | 12 | Ö içeren derste 3–5 madde; diğerlerinde Ö yedeği için önerilir |
| `commonErrors` | 13 | 1–3 adet `{error, fix}`; `error` bir **ölçüm sonucu** dilinde |
| `adaptation` | 14 | Tek kolaylaştırma yolu |
| `repertoire`, `legacy` | 15, 16 | Varsa |
| `minutes` | 17 | 2–30 |
| `expertPending` | 6.2 | Dışarıdan onay olmadıkça `true` |

## 2. Yazım kuralları

1. **"Yanlış / wrong" kelimesi yok** (§5.4). Ölçüm dili: *Doğru*, *Farklı nota*, *Duyamadım*, *Doğru, geç / erken*. Denetleyici bu kelimeleri reddeder.
2. **`commonErrors.error` bir ölçüm sonucuyla başlar.** Uygulama sonucu bu satıra bağlar. Örnek: "Farklı nota, yarım ses yüksek." → fix: "Parmak bir perde yukarı kaymış…"
3. **Nota adları:**
   - EN harf + oktav (E2).
   - TR solfej + oktav (Mi2). Mevcut kursla aynı.
   - Almanca/Lehçe B/H farkı katalog çevirisinde korunur.
4. **Kısa cümle.** Bir madde bir kavram ya da bir hareket.
   - Öğrenciye "sen" diye hitap edilir. Mevcut kursun tonu.
   - Emir kipi kullanılır: "bas", "dinle".
5. **Öğrenci kaydı yok.**
   - "Kendini kaydet / kaydını dinle" yazılmaz.
   - Yerine referansla karşılaştırma ya da yeniden ölçme konur (§11).
6. **Tıbbi iddia yok.** Güvenlik metni kodlardan gelir (§8). Ders gövdesinde yalnız o derse özgü bir uyarı yazılır.
7. **Telifli içerik yok** (§12). Özgün dizi ya da `60-kamu-mali-repertuvar.md` listesi kullanılır. Kamu malı dersleri hukuk onayı bekler.
8. **EN ve TR birlikte yazılır.**
   - Diğer 12 dil katalogdan gelir.
   - Her `{en, tr}` çifti bir mesaj kimliği üretir. Aynı cümleyi farklı derslerde birebir aynı yazmak çeviriyi yeniden kullanır.

## 3. D alıştırma türleri (`practice.drill.type`)

Sorular çalışma anında `params`'tan üretilir. Dosyada cevap anahtarı yoktur.

| Tür | Ne sorar | Örnek `params` |
|---|---|---|
| `tempo_compare` | İkinci parça hızlı mı, yavaş mı, aynı mı | `baseBpm`, `deltaPercent`, `allowSame` |
| `pitch_direction` | İki sesten hangisi yüksek; üç notalık kontur | `range`, `minSemitones`, `notes` |
| `same_different` | İki ses ya da iki ritim aynı mı | `range`, `maxCents` |
| `interval_name` | Aralığın adı | `intervals`, `direction`, `cadence` |
| `triad_quality` | Majör / minör (/ artık / eksik) | `qualities`, `inversions` |
| `scale_degree` | Tonda hangi derece | `key`, `degrees`, `cadenceEachQuestion` |
| `key_signature` | Donanımdan ton | `keys` |
| `note_name` | Portedeki ya da klavyedeki nota | `clef`, `range` |
| `rhythm_dictation` | Duyulan ritmi dokunarak yaz | `values`, `bars`, `bpm` |
| `melodic_dictation` | Duyulan ezgiyi porteye yaz | `notes`, `range`, `key` |
| `symbol_match` | Sembol ↔ ad / anlam | `set` |
| `diagram_match` | Gitar/klavye diyagramı ↔ ad | `set` |
| `ordering` | Adımları sıraya koy | `items` |
| `half_step_place` | Duyulan dört komşu dizi notasında yarım ses nerede (1–2, 2–3, 3–4, yok) | `key`, `notes` |
| `degree_over_drone` | Drone (durak + beşli) üstünde çalınan notanın derecesi | `key`, `degrees` |
| `staff_match` | Duyulan satır iki porteden hangisi (A/B) | `key`, `notes`, `degrees` |

**Rakip kanıtından gelen kurallar** (`scratch/2026-10-31-rakip-analizi/ostinato/RAPOR.tr.md` [archived, Drive folder Yula Lab/20 Projeler/Mac arşivi 2026-12-23/] (f)):
- Tonal alıştırmada kadans **her soruda** çalınır (S1 varsayılanı; `cadenceEachQuestion: true`).
- Yanlış seçimde "senin cevabın / doğrusu" metni gösterilir ve iki ses de dinletilir. Bu davranışın ekran metni de "farklı" dilini kullanır.
- Süre puanı yok (S1).

Yeni tür gerekirse `V1Drill.types` listesine ve bu tabloya birlikte eklenir.

**`params` anahtarları geçicidir.** Alıştırma üreteci uygulamada yazılınca (PLAN F2.6) anahtarlar orada sabitlenir ve bu tablo güncellenir. Birden çok türü birleştiren geçiş ve test bölümleri (ör. akor rengi + dikte) şimdilik yalnız görev metninde tanımlıdır. Bileşen listesi F2.6 ile gelir.

### 3.1 Ritim dizisi gösterimi (`practice.sequence`)

Biçim: `4/4: q q ee q | ee q h`.

| Simge | Anlamı |
|---|---|
| `w` | Birlik |
| `h` | İkilik |
| `q` | Dörtlük |
| `e` | Sekizlik |
| `ee` | Birbirine bağlı iki sekizlik |
| Noktalı süre | Simgenin sonuna `.` eklenir (`h.`) |
| Sus | Simgenin sonuna `r` eklenir (`qr`, `hr`) |
| Bağ | Bağlı iki süre arasına `~` konur |
| Ölçü çizgisi | Ölçüler `\|` ile ayrılır |

Her denemede değişen (üretilen) satırlarda `sequence` yazılmaz.

### 3.2 Solfej ve nota adları

- **Türkçe:** Nota adları sabit-do'dur (Do = C) ve büyük harfle yazılır (Do4). Ton içindeki basamak heceleri hareketli-do'dur ve küçük harfle yazılır (do, re, mi). İlk kullanıldığı ders (`ear-s2-m05-02`) bu farkı açıklar. **Öğretmen incelemesi bekliyor.**
- **İngilizce:** Harf adları (C4) ve hece (do, re, mi) kullanılır.

### 3.3 Perdeli dizi ve teknik gösterimi (W3, 2026-11-01)

**Ölçülen tek nota dizisi.** Pratik ekranı `PracticeScore.parse` ile okur.
- Perde ve süre iki noktayla birleşir: `C4:q E4:q. D4:e C4:h | qr`. Süresiz perde dörtlük sayılır; sekizlik ya da üçleme dizisinde süre **zorunludur** (çıplak perde yarı hızda zamanlanır).
- Süreler: `w h q e`, üçleme sekizliği `t` (üçü bir vuruş), noktalı `q.`, bağ `q~e`, sus `qr`.
- Ses/kulak dereceleri: `1-2-3-2-1` (her biri dörtlük). Derece arıza (`b3`, `#4`, `b7`) ve süre (`3:e`, `b7:h`) alabilir; tek tek (`5:e 4:e b3:q`) ya da tireli yazılır.
- Ölçü başta tek kez yazılır (`3/4:`). 6/8 bölümleri aynı vuruş sayısıyla (3 dörtlük) `3/4:` altında yazılır.
- `swing` gibi nitelikler, etiketler (`1:`, `G:`, `p:`) ve süre notları (`· 30 s`) dizide yer almaz; görev metninde anlatılır.
- Birkaç alıştırma tek dizide `|` ile art arda yazılır. `×N` bütün diziyi tekrarlar; birden çok alıştırmalı dizide kullanılmaz.
- Denetim: `test/v1_lesson_content_test.dart`, ölçülen her gitar dizisinin ayrıştığını sınar. Ayrışmayan ders ölçülü pratikten sessizce düşerdi.

**Teknik gösterimi.** Bu gösterim tek nota motorunun ölçemediği hareketleri yazar. Böyle bir dizi kasıtlı olarak ayrıştırılmaz ve ders, motor bu hareketi ölçene kadar ölçülü pratikte yer almaz (`selfCheck` yedeği):

| Simge | Anlamı |
|---|---|
| `C3/E4` (boşluksuz) | Birlikte çalınan iki nota (double stop) |
| `h` / `p` | Hammer-on / pull-off |
| ` / ` (boşluklu) | Slide |
| `b`, `pb`, `r` | Bend, ön bend, bırakma |
| `vib` | Vibrato |

Hangi derslerin bu gruba girdiğini test listeler. Motor tarafı (A2'de legato/bend ve çift nota) ayrı ön kayıt ister.

### 3.4 Piyanoda iki el (`practice.hands`, O2-163)

`sequence` ekranda görünen ve mikrofonun ölçtüğü dizidir; `hands` onu değiştirmez. `hands` aynı çalışı tuş tuş yazar: hangi el, hangi tuşlar birlikte, tuş ne kadar basılı. MIDI klavye yargısı (`rust/src/practice/key_judge.rs`) bunu okur.

```json
"hands": {
  "right": "qr E4 F4 G4 | F4 E4 D4 E4",
  "left": "C3_w~w:w | wr"
}
```

- Her satır §3.3'teki perdeli dizi gibidir. Yalnız perde, sus, ölçü çizgisi, baştaki ölçü ve sondaki `×N` yazılır; ritim simgesi, derece ve akor adı yazılmaz.
- **Birlikte basılan notalar:** `C3/E3/G3:w` (boşluksuz, tek süre).
- **Basılı kalma süresi:** yazılmazsa tuş kendi süresi kadar basılıdır. Farklıysa perdenin hemen ardına `_` ile yazılır: `C3_h.:q` (sonraki nota bir vuruş sonra, tuş üç vuruş basılı).
- **Staccato:** sürenin yarısı ya da daha azı yazılır (`C4_e:q`). Daha kısa çalmak hata değildir, uzun tutmak hatadır. Tuş tam yarıda kalkacaksa sus yazılır (`C4:e er`).
- **Süresi söylenmeyen nota:** `C3_:w`. Pedalın taşıdığı ya da dersin yalnız ne zaman basılacağını söylediği notalar; süresi yargılanmaz.
- İki el aynı anda aynı tuşa yazılmaz (ortak başlangıç notası tek ele yazılır). İki satırın ölçüsü ve uzunluğu aynıdır; çalmayan el sus yazar.
- `hands` yalnız **ölçülen** çalışı yazar. İsteğe bağlı, ölçülmeyen ikinci çalıştaki el yazılmaz.
- Ders eli söylemiyorsa ya da dizisi yoksa `hands` yazılmaz; tahmin edilmez.
- Denetim: `rust/parity/tests/practice_keys.rs` her dersin satırlarını okur, `sequence`deki her notayı aynı vuruşta arar ve dizide olmayan notası bulunan dersleri adıyla listeler.

## 4. İş akışı

1. Plan satırını oku: kodlar, satırdaki referans ve güvenlik kodları, `Mevcut` sütunu.
2. Mevcut ders varsa (`R:` / `V:`), metnini `assets/content/*.json`'dan al. `R:` derslerinde açıklama korunur, ölçülen pratik eklenir.
3. Dosyayı yaz. Ardından kontrolleri çalıştır:
   ```
   python3 tool/curriculum_lint.py --check
   flutter test test/v1_lesson_content_test.dart
   python3 tool/build_message_ids.py --pending content/v1
   (cd rust && cargo test --locked -p ostinato_parity --test r6_lesson_check)
   ```
   - İlki plan bağını ve yasak kelimeyi denetler.
   - İkincisi alan biçimini denetler.
   - Üçüncüsü yeni kimlikleri ve dillerin eksiklerini listeler.
   - Dördüncüsü ritim ve hedefi, iki dilin sayı ve notalarını, kaynak kaydını denetler (kurallar: `rust/src/lesson/check/`).
4. Bir dalga (modül ya da seviye) bitince:
   - örneklem okuması: dersin %10'u, en az 3 ders;
   - rapor satırı: `scratch/2026-10-23-ekip-dagitimi/raporlar/ostinato.tr.md` [no longer available (2026-12-25)].
5. Açık sorulara bağlı dersler (`README.md` "Açık sorular") kurucu kararına kadar yazılmaz.

### 4.1 Tek komutla yeni ders (YENİ-11)

Yeni bir modül dersi artık elle ≈9 yere yazılmaz. Bir spec JSON'u (alanlar: `tool/lesson_tool.py` başı ve örnek: `tool/test_lesson_tool.py` içindeki `SPEC`) yazılır:

```
python3 tool/lesson_tool.py new spec.json      # ders dosyası + plan satırı + modül/seviye başlık sayısı, sonra sync
python3 tool/lesson_tool.py check              # türetilmiş her dosya güncel mi (CI'da koşar)
python3 tool/lesson_tool.py evidence <id> --sha <HEAD>   # sayım, erişim, alıştırma, hak, etiket, dil kanıtı; tek SHA'ya bağlı
```

Elle yazılmayan (üretilen): `counts.v1.json`, `content/meta/lesson_counts.v1.json` (`test/lesson_counts_test.dart` buradan okur), `70-motor-bagimliligi.md`'nin sayı tabloları ve toplamları, gitar bütünlük manifesti, mesaj kimlik tablosu. Modül sonu dışında bir yere ya da seviye testine ders eklemek, ya da 70'in düz yazı yorumlarını (Okuma paragrafları) güncellemek hâlâ elle yapılır.
