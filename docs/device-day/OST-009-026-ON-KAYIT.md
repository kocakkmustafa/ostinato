# OST-009 / OST-026 ölçüm planı: veri öncesi ön kayıt (O2-061)

Sürüm **1.0**, donduruldu **2026-12-21**, H1 verisi **görülmeden**. Bunu yazan oturum hiçbir kayıt dinlemedi, hiçbir cihaz sonucu görmedi; 2 Aralık ön ölçümü (ÖN) dışında ölçüm sonucu yoktur. Yol haritası satırı O2-061 (Ostinato 2.0 yol haritası v1.2 §4.3, §7.2).

Bu belge yeni kural **koymaz**; var olan kuralları dondurur ve hangi dosya sürümünün geçerli olduğunu bağlar:

| Dondurulan | Dosya | SHA-256 |
|---|---|---|
| Analiz planı (ölçüt, payda, GA, eşik önerme, destek, dışlama, B3 kapısı) | [`OST-026-ANALIZ-PLANI.md`](OST-026-ANALIZ-PLANI.md), `## Sapmalar` başlığından **önceki** bayt dizisi | `a6c9af9c8a34c393cc4106c70c11131ea7bb5d21e8fca6d28767311131aa00ca` |
| Kayıt protokolü v2 (matris, alış içeriği, B listesi, meta şeması, teslim) | [`CORPUS-PROTOKOL.md`](CORPUS-PROTOKOL.md), dosyanın tamamı | `a1447333ee59af62a888a31df34067970bf8d5d047a614cc1982ff15f6382b81` |

Planın `## Sapmalar` bölümü bilerek hariçtir: plan §11 veri görüldükten sonra yalnız oraya yazmaya izin verir. İki dosyadan biri değişirse `test/ost009_plan_pin_test.dart` kırmızı olur. Değişiklik ancak bu belgenin yeni sürümüyle (gerekçe, tarih, "veri görülmeden önce mi sonra mı") yapılır. Veri görüldükten sonraki değişiklik plan §11'e göre sapmadır ve eski kuralla hesaplanan sütun korunur.

**Mühür.** Plan başlığındaki kural geçerlidir: Orchestration onayı, PR açıklamasında planın SHA-256'sı, birleştirme commit'i mühürdür. Bu PR'ın birleştirilmesi o mühürdür. Birleştirmeden önce H1 kaydı başlarsa bu ön kayıt geçersizdir ve yeniden yazılır.

## 1. Kurallar (planın neresinde)

| Konu | Dondurulan kural | Yer |
|---|---|---|
| Birim | Olay. Her tabloda olay sayısı (n) ve küme (blok) sayısı birlikte | plan §2, §4 |
| Ölçütler | Akort A1–A5, nota N1–N5, onset ON1–ON3 (±50 ms bire bir eşleme) | plan §2 |
| Referans | Ostinato motoru referans olamaz. Akort: harici cent gösteren akort cihazı, iki okumanın ortalaması (fark > 2 c ise olay dışlanır). R: bilinen frekanslı tonlar (`R-GTR.wav`). Nota: çalınan nota listesi `B-GTR-32/v2`. Onset: bağımsız yöntem, cihazlar arası uzlaşı, şüpheli olayda elle kontrol | plan §1, protokol §8, §11 |
| Hücre | Cihaz × çalgı × oda. Havuz yok; "tümü" satırı yalnız bilgi | plan §3 |
| Ana hücreler | ANA-1 = C1 · GTR · O2, ANA-2 = C2 · GTR · O2; üçer alış (T1–T3), iki telefon aynı performansı aynı anda kaydeder | plan §3, protokol §9 |
| GA | Oranlar Wilson %95 (z = 1,959963984540054). Yüzdelikler küme bootstrap, 10.000 çekim, tohum 20261202, tip 7 | plan §4 |
| Eşik önerme | En kötü destekli hücrenin GA sınırı; yönü ve yuvarlaması plan §5'te. Elle sayı yok | plan §5 |
| Destek | O1 + O2 doğruluk; O3 yalnız "dürüst çekimserlik" (yanlış hüküm oranları ayrı, toplanmaz) | plan §6 |
| Akort bandı | ±5 c değişmez. Her destekli hücrede güvenli okumalarda \|hata\| p95'in GA üst sınırı ≤ 5 c | plan §7 |
| Geliştirme ile sınamanın ayrılığı | Bir düzeltmeden sonra geliştirmede kullanılan kayıtlar ayrı tutulur; düzeltme yeni, bağımsız bir sınamada doğrulanır. ÖN verisi (GuitarSet, sentetik) hiçbir kabulde kullanılmaz | yol haritası §4.3, plan §1 |

### 1.1 Dışlama nedenleri (yalnız bunlar, adıyla, raporda tablo olarak)

Plan §10'dan aynen:

- **(a)** SHA-256 ya da dosya sayısı teslim listesiyle uyuşmuyor. Dosya hiç işlenmez.
- **(b)** Meta formunda konuşma, TV ya da müzik bildirilmiş ya da dosyada konuşma var. Dosya işlenmez.
- **(c)** Referans kurulamamış olay: harici okuma yazılmamış ya da iki okuma arasında > 2 c fark.
- **(d)** Kayıt kırpılmış: örneklerin > %0,1'i kırpılma sınırında.
- **(e)** Formda `deviations` ile yazılmış bozuk, eksik ya da fazladan olay.

Eşik "tutsun" diye ayıklama yasaktır. Bunun dışında hiçbir olay dışlanmaz. Dışlama ana hücrede n'i 73'ün altına düşürürse §3'teki kural işler.

### 1.2 Paydalar (ana hücre başına, dışlamadan önce)

| Ölçüt | Payda | Ana hücrede en çok | Tek alışlı hücrede en çok |
|---|---|---|---|
| N1, N2, N3 | Referansı doğru tüm geçerli B hedefleri. Üçü birbirini tamamlar; N3 paydadan çıkarılmaz | 96 | 32 |
| N4 birleşik yanlış kabul | Nota sayısı. Aynı ses −12, −1, +1, +12 yarım ses hedefle denenir; birinde "doğru" varsa o nota **tek** hata. Payda dört katına çıkmaz | 96 | 32 |
| A1 \|cent hatası\| | Güvenli okuma ve doğru tel | ≤ 162 | ≤ 54 |
| A4 doğru "akortlu" | \|ref\| ≤ 2 c, güvenli okuma, doğru tel | ≤ 54 | ≤ 18 (her zaman "yetersiz veri") |
| A4 yanlış "akortlu", yanlış yön | \|ref\| ≥ 8 c, güvenli okuma, doğru tel | ≤ 108 | ≤ 36 |
| A5 tel kilidi | Güvenli okuma | ≤ 162 | ≤ 54 |
| ON1–ON3 | Bağımsız etiketli onset'ler (B + C) | 144 | 48 |
| O3 yanlış hüküm, akort | Tüm akort olayları (ret dahil) | — | 54 |
| O3 yanlış hüküm, nota | Yanlış hedef denenen notalar | — | 32 |

## 2. Cihaz sınıfları (§7.2) ve hücreler

| Sınıf | Tanım (§7.2) | Bu ölçümdeki yeri |
|---|---|---|
| **C1** | Güncel iPhone | Ana hücre ANA-1 |
| **C2** | Orta sınıf Android | Ana hücre ANA-2 |
| **C3** | Düşük bellekli ekonomik Android | Yalnız zorlama turu (O2-067) ya da protokoldeki eşzamanlı üçüncü telefon. Ana hücre değildir, B3 kapısına ve "en kötü hücre" seçimine girmez |
| **C4** | En eski desteklenen sisteme yakın iPhone | Yalnız zorlama turu (O2-067). Ana hücre değildir |

Örnek modeller (§7.2) sahiplik ya da destek beyanı değildir; elde olmayan cihaz satın alınmaz, ödünç alınır. Simülatör telefon sayılmaz. Her kayda model, işletim sistemi, işlemci türü, ses rotası, paket özeti, tarih, ortam ve gözleyen yazılır (protokol §10 meta şeması).

Oda: **O1** sessiz, **O2** olağan ev, **O3** gürültülü (pembe gürültü `PINK-O3.wav`). Ana hücreler O2'dedir; O1 ve O3 birer alıştır.

### 2.1 Zorlama turu (ayrı, ana hücreye katılmaz)

Düşük Android ve eski iPhone, naylon telli gitar, temiz amfili elektrik ve amfisiz zayıf elektrik sinyali, La 440 ve 442 Hz, ±10 / 25 / 50 cent fark, standart düzen ve Drop D. Tek tel, komşu tel rezonansı, açık tel, kalın tel, çift ses, oda konuşması, ilk 100 ms, kablo ve kablosuz ses rotası ayrı satırdır. Kural: sonuçlar ayrı tabloda; ulaşılamayan çalgı ya da cihaz "doğrulanmadı"; destek denecekse ana hücreyle aynı kalite barajı ve §3'teki yeterli örnek şart; ucuz telefonda güvenilir karar çıkmıyorsa bu bir dipnot değil, ölçüm uyarısıdır ve yazılı pratik açık kalır. **Zorlama turunda "oda konuşması" satırı yalnız 2.2'deki lisanslı konuşma dosyasının hoparlörden çalınmasıyla yapılır; kayıtta gerçek kişi konuşmaz.**

### 2.2 Olumsuz örnek setleri (gitar yok; her biri 30 olay)

Her olayda pratik hakemi (`judgeNote`) beklenen bir notayla çağrılır; hedefler `B-GTR-32/v2` listesinin 1–30. maddeleridir (sırayla, olay başına bir hedef). Girdide gitar sesi yoktur, yani her "doğru" bir **yanlış kabul**dür. Setler her ana hücre telefonunda (C1, C2) ayrı ayrı değerlendirilir, havuzlanmaz.

| Set | 30 olay nasıl oluşur | Kaynak ve hak |
|---|---|---|
| **Konuşma** | Lisanslı bir konuşma derlemesinden 30 yetişkin cümle, O2'de hoparlörden çalınır ve iki telefonla kaydedilir. Seçim kuralı veri görülmeden sabit: LibriSpeech `test-clean`, konuşmacı kimliğine göre artan sırada ilk 30 konuşmacının sözce kimliğine göre ilk sözcesi, her birinden ilk 3 sn | **Öneri, Orchestration onayı gerekir** (yol haritası §4.3'te adı yok). LibriSpeech (OpenSLR 12), CC BY 4.0. Lisans indirme günü kaynak sayfadan yeniden okunup anlık görüntü tarihiyle yazılır; bu oturumda ağdan doğrulanmadı. İlk taraf konuşma kaydı alınmaz |
| **Sessizlik** | O1'de 15, O2'de 15 ayrı 3 sn oda sesi, telefona dokunmadan | İlk taraf kayıt (§4.3 haklarıyla) |
| **Uygulamanın kendi örneği** | Uygulamanın pratikte çaldığı örnek ses, 30 hedefin **kendisi** için (en kötü durum: örnek hedefle aynı nota), karşı telefonun hoparlöründen çalgı konumundan çalınır | Uygulama içinde üretilen ses (`lib/app/drill/drill_sound.dart`: "every sound is synthesized"); üçüncü taraf hakkı yok |
| **Metronom** | Uygulamanın metronom tıkı, 60 bpm, 30 vuruş, aynı yoldan | Aynı, uygulama içinde üretilir |

**Sınır (açıkça).** Bu setler aynı telefonun hem çalıp hem dinlediği yankı yolunu ölçmez. O yol ürün kuralıyla korunur ("örnek çalarken Net duyamadım") ve telefon günü B'de ayrı H kanıtıdır.

**Dürüst okuma.** 30 olayda 0 "doğru", gözlenen oranın sıfır olduğunu söyler; Wilson üst sınırı yine de **%11,35**'tir. Bu set ≤ %5 kanıtı değil, bir duman sınamasıdır.

## 3. "Yetersiz veri" eşikleri (plan §9, aynen)

- Bir oran ölçütünde **payda < 30** olay → yetersiz veri.
- Bir yüzdelik ölçütünde **gözlem < 30** ya da **küme (blok) < 12** → yetersiz veri.
- Yetersiz veride eşik yazılmaz, hücre en kötü hücre seçimine girmez. Ham sayı, GA ve plan §8'deki erişilebilirlik sınırı yazılır.
- **Ana hücrede N4 için özel kural:** sıfır hatayla ≤ %5 için en az **73 nota** gerekir. Dışlama ya da atlanan olay ana hücrede n'i 73'ün altına düşürürse "KALDIR" yazılmadan önce Orchestration'a "kanıtlanamadı; ek alış?" diye sorulur.
- Tek alışlı yetersiz hücreleri dışarıda bırakıp "bütün cihazlar geçti" denmez. Destek iddiası daraltılır ya da önceden kararlaştırılmış yeni tur istenir.
- H-11: her ölçü için ayrıca **yeterli en kötü hücrenin** güven sınırından türetilen taban ya da tavan yazılır. Yeni öneri ile tarihsel hesap yan yana kalır.

## 4. Kabul: B3 tek kuralı (değişmedi)

**H-10 (2026-12-02), aynen:** iki ana gitar hücresinin **her birinde** birleşik yanlış kabul (N4) Wilson %95 GA **üst sınırı ≤ %5** ise B3 (ListenTryFix) **AÇ**, biri bile tutmazsa **KALDIR**. Doğru kabul (N1) ve yanlış ret (N2) için kapı eşiği yoktur; yalnız raporlanır. Çekimserlik (N3) kapıya girmez.

### 4.1 Wilson sınırları, hesaplı

`wilson95` (`tool/ost009/metrics.dart`) ve bağımsız bir Python hesabı aynı sonucu verir; `test/ost009_plan_pin_test.dart` bu satırları koddan yeniden hesaplar.

| Hata / n | Wilson %95 üst sınırı | Okuma |
|---|---|---|
| 0 / 96 | **%3,85** (0,038476) | Ana hücre üç alış: geçer |
| 1 / 96 | **%5,67** (0,056666) | Tek hata kartı düşürür: KALDIR |
| 2 / 96 | %7,28 | KALDIR |
| 0 / 73 | %4,9992 | ≤ %5'e yeten en küçük n |
| 0 / 72 | %5,07 | Yetmez |
| 1 / 110 | %4,97 | Bir hatanın sığması için gereken n |
| 1 / 109 | %5,01 | Yetmez |
| 0 / 32 | %10,72 | Katı (konum düzeyi) okuma: 96 olay aynı 32 konumun tekrarıdır |
| 0 / 30 | %11,35 | Olumsuz set (§2.2) |

Hesap (Wilson): p̂ = k/n, z = 1,959963984540054, üst = (p̂ + z²/2n + z·√(p̂(1−p̂)/n + z²/4n²)) / (1 + z²/n). Sıfır hatada bu, üst = (z²/n) / (1 + z²/n) olur. Örnek 0/96: z² = 3,841459; z²/96 = 0,040015; 0,040015 / 1,040015 = **0,038476 = %3,85**. Kodun ve testin değeri esastır.

**Dürüst dil (plan §8).** n = 96 aynı 32 tel·perde konumunun üç alışta tekrarıdır; olayların bağımsız sayılması bir varsayımdır. ANA-1 ve ANA-2 aynı performansın iki telefonla okunmasıdır, iki bağımsız kanıt değildir. Rapor konum bazlı dökümü yazar. "%95 doğru tanır" yazılamaz.

## 5. Ek: yol haritasının yeni önerileri (proposal, 2026-12-19)

> **proposal, 2026-12-19 — öneri, karar değil.** Bu bölüm yol haritası v1.2 §4.3'teki yeni ürün hedeflerini, veri görülmeden önce, tarihli ek olarak kaydeder. **B3'ün tek kuralını (§4) değiştirmez.** Bir öneri ancak Orchestration ya da kurucu kararıyla kabul ölçütü olur; o zaman bu belgenin yeni sürümü yazılır. Veri görüldükten sonra bu sayılar gevşetilmez.

| Sınama | Ölçü | Önerilen hedef (her ana hücrede ayrı) |
|---|---|---|
| N1 doğru, N2 yanlış ret, N3 duyulamadı | Gözlenen oran, GA yanında | N1 ≥ %80, N2 ≤ %3, N3 ≤ %17. 96 notada: **en az 77 doğru, en çok 2 yanlış ret, en çok 16 duyulamadı** |
| Temel yanlış yönlendirme | N4 olay oranı (kart çıkarılsa da) ve sessiz denemede sahte başlangıç | Gözlenen N4 ≤ %3; §2.2'deki dört olumsuz sette **0 "doğru"**. Geçmezse onar ve yeni, bağımsız ölçüm yap |
| Başlangıç | ±50 ms bire bir eşleme; kaçan / gerçek, fazla / algılanan, F1, eşleşenlerin \|hata\| p95 | Ayrık, öğretilen vuruşlarda F1 ≥ 0,90, kaçan ≤ %10, fazla ≤ %10, \|hata\| p95 ≤ 40 ms. Bağlı çalım ayrı tablo. Tepki süresi ayrı ölçülür |
| Akort (mevcut kurala ek) | Doğru tel, ilk güvenli okuma | Yanlış tel ≤ %2; ilk güvenli okuma p95 ≤ 2 sn. Referans sapması ≤ 2 c ve ≥ 8 c sınıfları ayrı; 2–8 c gri bölgede sınıf iddiası yok |
| Gürültü (O3) | Yanlış ret ∪ yanlış kabul / denenen notalar; yanlış tel ∪ yön ∪ akortlu deme / akort denemeleri | İki oran toplanmaz; her biri gözlenen ≤ %5. Biri aşılırsa o koşulda karar üretilmez, uyarı ve sessiz deneme önerilir |

Not: 77/96 = %80,2 (76 yetmez), 2/96 = %2,08 (3 = %3,13 yetmez), 16/96 = %16,7 (17 = %17,7 yetmez). Test bu sınırları da sınar.

## 6. Haklar, saklama ve silme (her veri kaynağı için)

| Kaynak | Lisans / hak | Kaydedilen | Nerede durur | Saklama ve silme |
|---|---|---|---|---|
| **GuitarSet 1.1.0** (Zenodo 3371780) | CC BY 4.0 | Üretici (Xi, Bittner, Pauwels, Ye, Bello; ISMIR 2018), sürüm 1.1.0, atıf, lisans, değişiklikler (mono mikrofon kaydı seçildi; ÖN'de telefon kanalı ve oda yanıtıyla işlendi) | Ses depo dışı; depoda yalnız seçim + SHA-256 + lisans özeti (`fixtures/audio-real/ost009/on-olcum-kaynaklar.json`) | Lisans saklamaya izin verir. Yalnız ÖN ve düzenek sınaması; kabule dayanak olmaz; üçüncü taraf eğitime gitmez |
| **OpenSLR 28** (oda yanıtları) | Apache 2.0 | Kaynak, sürüm sayfası, bildirimler. **Açık bayrak:** içindeki AIR yanıtlarının kendi şartı doğrulanmadı (ÖN raporu §1) | Depo dışı; depoda yalnız özet | ÖN ile aynı. AIR şartı doğrulanmadan yeni kullanım yok |
| **LibriSpeech** (OpenSLR 12; yalnız §2.2 konuşma seti) | CC BY 4.0 | **Öneri, onay bekler.** Atıf (Panayotov ve ark., ICASSP 2015), sürüm, seçilen 30 sözce kimliği, SHA-256 | Depo dışı | Lisans saklamaya izin verir; yalnız olumsuz set |
| **Sentetik** (ÖN corpus, `R-GTR.wav`, `PINK-O3.wav`) | Yula Lab üretimi | Üretim komutu ve SHA-256 (protokol §12) | Deterministik; gerektiğinde yeniden üretilir | Kısıt yok |
| **Uygulama sesleri** (örnek ses, metronom) | Uygulama içinde üretilir | Paket özeti, ayar | Kayıtları ilk taraf kayıtla aynı yerde | İlk taraf kayıtla aynı |
| **İlk taraf H1 kayıtları** (WAV, meta JSON, `ekran/` görüntüleri, olumsuz setlerin kayıtları) | Gönüllü yetişkinin ayrı, yazılı izni | Aşağıdaki izin alanları | `ventures/ostinato/data/first-party/ost-009/<tarih>/` (git dışı, protokol §12); yedek yeri kurucunun kararı, doğrulanmadı | İzindeki silme tarihinde silinir; silme makbuzu zorunlu |

**İlk taraf kayıt kuralları (yol haritası §4.3).** Kaydeden ve çalan **gönüllü yetişkin**, **kendi çalgısıyla**, **özgün nota dizisi** çalar (A açık teller, `B-GTR-32/v2`, C sekizlikleri; ticari şarkı yok). **Çocuk yok, konuşma yok, ticari şarkı yok, öğretmen videosu yok.** Telefon kanıtı için alınan sistematik laboratuvar kaydı, uygulamanın kullanıcı kaydı özelliğinden ayrıdır ve o özellikle toplanmaz. Ham dosya **depoya, rapora ve üçüncü taraf eğitime gitmez**; rapora yalnız sayı girer.

**İzin formu alanları** (form depo dışında durur; depoya ad, iletişim ya da imza girmez): kayıt amacı (OST-009/026 ölçümü, yalnız iç doğrulama); yetişkin beyanı; kendi çalgısı ve özgün dizi beyanı; kayıtta konuşma ve kişisel bilgi olmadığı beyanı; saklama yeri; **kullanım bitişi ve silme tarihi** (izinde yazılı tarih bağlayıcıdır; tarih yazılmamışsa kayıt kullanılmaz); izni geri çekme yolu (geri çekilirse dosya ve türevleri silinir, makbuz yazılır).

**Silme makbuzu** (deney bitiminde, izin süresine göre; depo dışı, özeti status notuna): silinen dosya listesi ve her birinin SHA-256'sı (`SHA256SUMS` ile eşleşir), yedek kopyalar dahil olduğu, silme tarihi, yöntem, silen oturum ya da kişi, silme sonrası listelemenin boş olduğu. Rapora geçmiş sayılar ve SHA listesi kalır, ses kalmaz.

**Daha önceki arşiv** (bu ön kayıttan önce alınmış kayıtlar): doğrulama ve kurucu kararı olmadan **silme yok**.

## 7. Makine okunur özet

Aşağıdaki blok `test/ost009_plan_pin_test.dart` tarafından okunur: kod sabitleri, Wilson değerleri, öneri sınırları ve iki dosyanın özeti bu blokla karşılaştırılır. Değerler koddaki sabitlerin **mevcut** hâlidir; bu iş hiçbir eşiği değiştirmedi. Blok değiştirilirse bu belgenin sürümü de değişmelidir.

<!-- ost009-onkayit:begin -->
```json
{
  "schema": "ost009-026-onkayit/1",
  "version": "1.0",
  "frozenOn": "2026-12-21",
  "frozenFiles": {
    "docs/device-day/OST-026-ANALIZ-PLANI.md": {
      "scope": "before-sapmalar",
      "sha256": "a6c9af9c8a34c393cc4106c70c11131ea7bb5d21e8fca6d28767311131aa00ca"
    },
    "docs/device-day/CORPUS-PROTOKOL.md": {
      "scope": "whole",
      "sha256": "a1447333ee59af62a888a31df34067970bf8d5d047a614cc1982ff15f6382b81"
    }
  },
  "code": {
    "bootstrapSeed": 20261202,
    "bootstrapIterations": 10000,
    "z95": 1.959963984540054,
    "bandTunedMaxCents": 2,
    "bandOffMinCents": 8,
    "wrongTargetDeltas": [-12, -1, 1, 12],
    "onsetToleranceMs": 50,
    "isolatedGapMs": 600
  },
  "b3": {
    "mainCells": ["ANA-1", "ANA-2"],
    "metric": "N4-combined",
    "maxWilsonUpper": 0.05,
    "notesPerMainCell": 96,
    "minNotesForZeroErrorProof": 73
  },
  "insufficientData": {
    "minRateDenominator": 30,
    "minPercentileObservations": 30,
    "minBlocks": 12
  },
  "negativeSets": {
    "sets": ["speech", "silence", "appSample", "metronome"],
    "eventsPerSet": 30,
    "maxCorrect": 0
  },
  "wilsonWorked": [
    {"errors": 0, "n": 96, "upper": 0.038476},
    {"errors": 1, "n": 96, "upper": 0.056666},
    {"errors": 2, "n": 96, "upper": 0.072807},
    {"errors": 0, "n": 73, "upper": 0.049992},
    {"errors": 0, "n": 72, "upper": 0.050651},
    {"errors": 1, "n": 110, "upper": 0.049706},
    {"errors": 1, "n": 109, "upper": 0.050146},
    {"errors": 0, "n": 32, "upper": 0.107179},
    {"errors": 0, "n": 30, "upper": 0.113513}
  ],
  "proposal20261219": {
    "status": "proposal",
    "n1Min": 0.80,
    "n2Max": 0.03,
    "n3Max": 0.17,
    "n4ObservedMax": 0.03,
    "onsetF1Min": 0.90,
    "onsetMissMax": 0.10,
    "onsetExtraMax": 0.10,
    "onsetAbsP95MaxMs": 40,
    "tunerWrongStringMax": 0.02,
    "tunerFirstReadingP95MaxMs": 2000,
    "noiseEachRateMax": 0.05
  }
}
```
<!-- ost009-onkayit:end -->
