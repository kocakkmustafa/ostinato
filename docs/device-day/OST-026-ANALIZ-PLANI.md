# OST-026 analiz planı (MÜHÜR ADAYI)

Durum: **TASLAK, mühür bekliyor.** Yazan: Ostinato Ses (OST-009 a katmanı). Kayıt, hücre ve ölçüt kuralları bu belgede H1 verisi görülmeden ÖNCE sabitlenir; veri görüldükten sonra ölçüt, kural ya da hücre değiştirilmez (değişirse §11 "Sapmalar", gerekçesiyle, ve o kuralla eşik AYRI sütunda). Mühür: Orchestration onayı + PR açıklamasında bu dosyanın SHA-256'sı; merge commit'i mühürdür. Dayanak: Kılavuz §4 K6 satırı ve "Doğruluk eşiği" notu (akort ürün bandı ±5 c; p95 ≤ 3 c tutmadı, E52/E56); OST-073 (B3 aç/kaldır kapısı) ve OST-082 (akort ölçütü) bu plana bağlıdır. OST-073 kapı kararı **H-10** (Orchestration, 2026-12-02; Ostinato Yönetim aracılığıyla iletildi) §8'e işlenmiştir.

Bu plan motoru, ±5 c bandını ve ürün sabitlerini DEĞİŞTİRMEZ. Ölçülen şey ürünün bugünkü davranışıdır; eşik önerisi ölçümden çıkar, motor "tutsun" diye oynatılmaz. **Örneklemin kanıtlamadığı oran metne yazılmaz.**

## 1. Veri ve referanslar
- **H1 seti:** `CORPUS-PROTOKOL.md` v2 (cihaz C1 iPhone, C2 Android, ± C3 düşük sınıf Android × enstrüman GTR zorunlu + NYL (naylon gitar; yoksa yalnız GTR) × ortam O1 sessiz oda, O2 olağan ev, O3 gürültülü). **UKU ve BAS 2.0 kapsamı dışıdır** (Yönetim kararı 2026-12-02): kaydedilmez, ölçülmez, H1 paketine girmez. Kayıtlar depo dışıdır; depoya yalnız JSON sözleşmeleri girer. H1 oturumu iki parçaya bölünebilir (protokol §11); bölünme ölçüt ya da hücre tanımını değiştirmez.
- **Referans yöntemleri (Ostinato motoru referans OLAMAZ):** akort = harici cent gösteren akort cihazı okuması; R bölümü = bilinen frekanslı tonlar; onset = bağımsız yöntem + cihazlar arası uzlaşı + şüpheli olayda elle kontrol; nota = çalınan nota listesi (B bölümü).
- **Ön ölçüm (OST-009 a):** kamu verisi (GuitarSet, sentetik + PhoneChannel + OpenSLR 28) "ÖN · görülmüş veri · cihaz değil" etiketlidir; **eşiğe dayanak OLMAZ**, yalnız düzeneği sınar ve sayılar için GA genişliği verir.

## 2. Ölçütler (tek tanım; düzenek `tool/ost009/` ile aynı)
**Birim = olay**; GA kümesi §4'te tanımlıdır. Tüm tablolarda **olay sayısı (n) ve küme sayısı** birlikte yazılır.
1. **Akort** (`akort` olayları: harici cihaz referanslı; ürünün akort ekranı yolu, tampon + 250 ms ticker). **R tonları (`referans-ton`) AYRI tabloda** raporlanır (bilinen frekans; harici cihaz referansının sağlaması olarak okunur), akort tablosuna havuzlanmaz.
   - A1 \|cent hatası\| (güvenli okumada = ilk sayı gösteren okuma; ürün başka tel seçtiyse o olay hata dağılımına girmez, A5'te ve O3 yanlış hükmünde sayılır): medyan, p90, **p95** (c).
   - A2 **ret oranı** = güvenli okuma üretilemeyen olay payı ("emin değilim"; en az bir analiz adımı çalışmış olmalıdır: hiç analiz adımı çalışmazsa, örneğin pencere kayıt sonunu aşarsa, olay ret sayılmaz, adıyla "atlanan" listesine yazılır; pencere kayıt sonunda kısmen kesilip güvenli okuma çıkmazsa olay ret sayılır ve bu rapor edilir); ret nedeni son okuma türüne göre dökülür (`couldNotMeasure`, `playAgain`, `octaveUnclear`, `chooseString`, `tooHigh`, `listening`).
   - A3 **ilk güvenli okuma süresi** p50, p95 (ms).
   - A4 **bant kararı** (**payda = o sınıfa düşen güvenli okuma VE doğru tel**; ürün başka teli seçtiyse okunan cent o telin sapmasıdır, hedefin bant kararı değildir: yanlış telli olay A4 paydasına ve paydaya göre hiçbir A4 oranına girmez; A5'te ve O3 yanlış hükmünde sayılır): \|ref\| ≤ 2 c → "akortlu" beklenir (doğru "akortlu" oranı); \|ref\| ≥ 8 c → "akortlu değil" **ve yön doğru** (doğru hüküm oranı); **yanlış "akortlu"** = \|ref\| ≥ 8 c iken "akortlu" denmesi; **yanlış yön** = \|ref\| ≥ 8 c iken "akortlu" denmediği halde yanlış yönün gösterilmesi **ya da yön göstermeyen bir okumanın** verilmesi (düzenek ikisini birlikte sayar); 2–8 c ayrı sütun (hüküm yalnız bilgi).
   - A5 tel kilidi doğru oranı (otomatik kip; payda = güvenli okuma); **yanlış tel** = ürünün başka teli seçmesi.
2. **Nota** (`nota` olayları; pratik yargısı `judgeNote`, beklenen nota ile):
   - N1 doğru hedefte **doğru** oranı (= doğru kabul), N2 **farklı nota** oranı (= yanlış ret), N3 **duyulamadı** oranı (çekimserlik; hata sayılmaz; neden `HearingReason`'a göre dökülür).
   - N4 **yanlış kabul** = AYNI ses, beklenen nota ±1 ve ±12 yarım ton iken `doğru` denmesi. Dört hedef ayrı ayrı raporlanır; **birleşik yanlış kabul** = bir nota için dört yanlış hedeften **en az birinde** `doğru` denmesi, **payda = nota sayısı** (aynı sesi paylaşan denemeler bağımsız sayılmaz). OST-073 kapısı yalnız birleşiği kullanır.
   - N5 gözlem yolu (`GuitarPitchObserver` v2): doğru / farklı / gözlem yok oranları (bilgi).
   - Nota pencere süresi: B notaları için olayın `durationMs` değeri **bir vuruş (60 bpm → 1000 ms)**; ürünün pratik döngüsünün isteyeceği süredir. (GuitarSet ÖN'de açıklamadaki nota süresi kullanıldı; ÖN değerleri H1'e taşınmaz.)
3. **Onset** (`nota` + `ritim` olayları; `AttackLocator`, ±50 ms): **ON1** F; **ON2** eşleşenlerde \|hata\| medyan ve **p95** (ms); **ON3** kaçan ve fazla sayıları. (Ortamlar O1–O3'tür; onset ölçütleri ON1–ON3 adlanır.)

Her ölçütün paydası tabloda yazılır ("n"). Payda 0 ise ölçüt "yetersiz veri" (§9).

## 3. Hücre ve ana hücreler
Hücre = **cihaz × enstrüman × ortam**. Hücre başına n, küme ve GA yazılır. Hücreler birleştirilmez (cihaz ya da ortam üzerinden havuz yapılmaz); "tümü" satırı yalnız bilgi sütunudur ve eşik kuralına girmez.

**İki ana gitar hücresi** (H-10; adıyla): **ANA-1 = C1 · GTR · O2** ve **ANA-2 = C2 · GTR · O2** (olağan ev ortamında gitar, iki zorunlu telefon). Gerekçe: ürünün gerçek kullanım koşulu O2'dir; O1 iyimser, O3 doğruluk kapsamı dışıdır (§6). Bu iki hücre **3 alış (T1, T2, T3)** ile kaydedilir; **aynı performansı C1 ve C2 aynı anda kaydeder**, yani ek iki performans iki hücreyi birlikte besler. Diğer tüm hücreler **tek alıştır**. **Tek istisna (bilgi, ana hücre değil):** C3 varsa **C3 · GTR · O2** hücresi de aynı üç performanstan beslendiği için fiilen üç alışlıdır; ama **ana hücre DEĞİLDİR** (OST-073 kapısına ve eşik kuralının "en kötü hücre" seçimine girmez; hücre olarak n ve küme ile raporlanır, kapı kararı yalnız ANA-1 ve ANA-2'ye bakar). Protokol §9 ile aynı kural.

## 4. Güven aralığı (GA) yöntemi
- Oranlar: **Wilson %95** (olaylar bağımsız sayılır).
- Yüzdelikler (medyan, p90, p95, süre, onset hatası): **küme bootstrap**, 10.000 çekim, sabit tohum 20261202, yüzdelik %2,5–%97,5; yüzdelik tanımı doğrusal aradeğerleme (tip 7). Onset F: küme bootstrap (aynı yöntem). Düzenek testindeki bootstrap "altın değerleri" (nokta 3,24; GA 2,06–4,0) **elle hesaplanmış değildir**: düzeneğin kendi ilk koşusundan sabitlenmiştir ve yalnız aynı tohumla tekrar üretilebilirliği (regresyon) korur; yöntemin doğruluğunu bağımsız olarak kanıtlamaz (tek kümeli [1, 2, 3, 4] medyan GA = 2,5 ve düz veri durumları mantıkla önceden bilinen, ayrıca asserted değerlerdir).
- **Küme = blok (H1 için kural).** ÖN'de küme gerçek alıştır (GuitarSet: kayıt; sentetik: alış). H1'de hücre başına bir ya da (ana hücrelerde) üç alış vardır; alış kümesi dejenere ya da çok az olur. Bu yüzden H1 manifesti her alışı **bloklara** böler: aynı WAV, ayrı kayıt kimliği, aynı hücre; blok = A: (tel × akort durumu) = 3 vuruş; B: ardışık 2 nota; C: ardışık 2 sekizlik; R: tek ton. Her blok kendi `events` ve `onsetRegions` listesini taşır (düzenek aynı yolu gösteren çok kayıt girdisini kabul eder ve dosyayı bir kez yükler; kimlikler tekil olmalıdır). Küme sayısı hücre başına (tek alış): GTR/NYL 18 (A) + 16 (B) + 8 (C) + 8 (R).
- **Bu GA'nın kapsamı.** GA yalnız **oturum içi** örnekleme belirsizliğini kapsar; gün/yerleşim/oturum arası değişim GA'da **yoktur** (ana hücrelerde üç alış aynı oturumdadır; alışlar arası fark gözlenir ama oturum farkı gözlenmez). Her H1 hücre sonucu **"tek oturum"** etiketini taşır (H1 iki parçaya bölünürse: iki parça aynı gün ise "tek oturum", farklı günlerde ise **"iki oturum (gün farkı)"**; protokol §11). Ana hücrelerin üç alışı **aynı 32 tel·perde konumunu** (26 farklı perde yüksekliği) çalar (yalnız sıra değişir); B için kanıt bu 32 konum içindir, liste dışı notalara genelleme yazılmaz. **Bağımsızlık dili:** Oran GA'sında (Wilson) olay bağımsız sayılır; bu **bir varsayımdır**, kanıt değildir: aynı bloğun 3 vuruşu aynı referansı paylaşır, ana hücrede **aynı 32 konum üç alışta tekrar ölçülür** (n = 96 tekrarlı ölçümdür; etkin bağımsız n 32–96, §8). Bu yüzden raporda her A oranı için **olay ve küme (blok) sayısı** birlikte yazılır.
Düzenek: `tool/ost009/metrics.dart`; sayılar `test/ost009_eval_test.dart` ile elle hesaplanmış değerlere karşı sınanır (bootstrap altın değerleri hariç: §4'teki nota bakınız).

## 5. Eşik önerme kuralı (veri görülmeden sabit)
Her **destekli** hücre (§6) ve her ölçüt için GA hesaplanır; ölçütün "yönü" şudur:
- **"En az" ölçütleri** (doğru kabul N1, doğru "akortlu" A4, doğru hüküm A4, tel kilidi A5, ON1 F): önerilen taban = **desteklenen en kötü hücrenin GA ALT sınırı, %5 adımla AŞAĞI yuvarlanmış**.
- **"En çok" ölçütleri** (\|hata\| p95 A1 ve ON2, ilk okuma süresi A3, ret A2, yanlış kabul N4, yanlış "akortlu" ve yanlış yön A4, yanlış ret N2, **duyulamadı N3** (kullanılabilirlik göstergesi: hata sayılmaz ve kapıya girmez; yalnız K6'ya "çekimserlik tavanı" önerisi için; Ostinato Yönetim isteği 2026-12-02)): önerilen tavan = **desteklenen en kötü hücrenin GA ÜST sınırı, yukarı yuvarlanmış** (adım: cent için 0,5 c; ms için 5 ms; oran için **%1, yukarı (H-11)**).
- **N3 "duyulamadı" ve K6 (H-11):** "duyulamadı" B3 kapısına girmez, ama **ayrı bir ölçüttür**: cihaz verisi gelince K6'ya "duyulamadı ≤ %X" eşiğini **Orchestration yazar** (bu belge ve OST-026 raporu sayı yazmaz); oran yüksek kalırsa "telefonda ölçülmüş ses tanıma" koşulu **sağlanmış sayılmaz**. OST-026 raporu, ön ölçümde gözlenen yüksek duyulamadı oranının **nedenini ayıracaktır** (duyulamadı nedeni dökümü, atak şiddeti vekili dilimleri, nota süresi, komşu yoğunluğu, dosya başı; hata ya da ürün kusuru iddiası yerine ölçülen ayrıştırma).
- Öneri her satırda **dayandığı hücre ve GA ile** yazılır. Kurala uymayan, elle seçilmiş sayı yazılmaz. **Yazılan sayı, hücre n'sinin kanıtlayabildiği sınırı (§8 erişilebilirlik tablosu) aşamaz**: tek alışlı hücrede (B = 32 nota) örneklemin desteklemediği sıkılıkta eşik yazılmaz.

## 6. Destek kuralı
- **O1 + O2: doğruluk.** Bu iki ortamda yukarıdaki kural uygulanır; hücrede ölçütün paydası §9'u geçmelidir.
- **O3: "dürüst çekimserlik".** O3'te doğruluk eşiği yazılmaz. O3'ün sorusu: gürültülü ortamda ürün **yanlış hüküm** veriyor mu? Yanlış hüküm, olay başına: **akort olayında** yanlış "akortlu" ∪ yanlış yön ∪ yanlış tel; **nota olayında** yanlış ret (N2) ∪ birleşik yanlış kabul (N4). Çekimserlik ("duyulamadı", "emin değilim") serbesttir ve hata sayılmaz. İki oran **ayrı** raporlanır (**akort olaylarında payda = tüm akort olayı** (ret dahil, çünkü çekimserlik hata değildir ve paydayı küçültmez); **nota olaylarında payda = yanlış hedef denenen nota** (düzenekte pratik olarak her nota); düzenek her ikisini `yanlis_hukum_(o3)` olarak ve nedenlerine dökerek yazar: akortta yanlış "akortlu" / yanlış yön / yanlış tel, notada yanlış ret / birleşik yanlış kabul / ikisi birden), **toplanıp tek sayı yapılmaz**; her ikisinin GA **üst sınırı** yazılır. O3 destekli sayılması Orchestration'ın kararıdır (varsayılan: "desteklenmez, yalnız dürüst çekimserlik aranır").
- Hücre desteği, hücrede ölçütün paydası §9'u sağlıyorsa ve H1 notunda kayıt sorunu (örn. kırpılma, konuşma) bildirilmediyse geçerlidir.

## 7. ±5 c bant sınaması
Ürün bandı ±5 c değişmez. Sınama: her **destekli (O1/O2)** hücrede güvenli okumalarda **\|hata\| p95'in GA ÜST sınırı ≤ 5 c** mi? (Gözlem < 30 ya da küme < 12 ise bu hücre için sonuç "yetersiz veri"dir, "tutmadı" değildir.)
- Evet (tüm destekli hücreler): "bant tutuyor"; sayılar yazılır.
- Hayır (bir ya da daha çok hücre): sonuç **"bant tutmadı"** + hangi hücreler + sayılar yazılır. Karar Orchestration'ındır; motor değişikliği AYRI bilettir ve Rust koluyla sıralıdır. Bu plan bandı daraltmaz ya da genişletmez.
- Ek etiket (kural değil, açıklama): "bant tutmadı" satırında p95'in **nokta tahmini ≤ 5 c** ama GA üst sınırı > 5 c ise satıra **"belirsizlik kaynaklı"** yazılır; nokta tahmini de > 5 c ise **"ölçülen sapma"**. Hüküm her iki durumda "bant tutmadı"dır; etiket yalnız belirsizliğin nereden geldiğini söyler.

## 8. OST-073 kapı ölçütü (B3 ListenTryFix aç/kaldır) — H-10
**Karar H-10 (Orchestration, 2026-12-02):** "yalnız iki ana gitar hücresinde 3 alış (yanlış kabul ≤ %5 kanıtı); öbür hücreler tek alış, yalnız örneklemin desteklediği sınır yazılır. B3: iki ana gitar hücresinde yanlış kabul üst sınırı ≤ %5 ise AÇ, değilse KALDIR. Örneklemin kanıtlamadığı oran metne yazılmaz."

Kapı, bu karara göre **tek ölçüt**tür:
- **c (yanlış kabul):** her **ana hücrede** (ANA-1 ve ANA-2) **birleşik yanlış kabul** (N4) Wilson GA **üst sınırı ≤ %5**. İki hücrenin **her biri** tutarsa **B3 AÇ**; biri bile tutmazsa **B3 KALDIR**.
- **a (doğru kabul alt sınırı) ve b (yanlış ret üst sınırı): kapı eşiği YOKTUR** (Orchestration yalnız c'yi koydu). N1 ve N2 her hücrede ölçülür ve yalnız **örneklemin desteklediği** GA ile raporlanır; a ve b için sayısal eşik yazılmaz.
- Çekimserlik (N3) kapıya girmez ama oranı raporlanır (çok yüksek çekimserlik kullanıcı deneyimi riski olarak not edilir).

**Ana hücrede n.** Üç alış × 32 nota = **n = 96 nota** (yanlış kabul birleşiği nota başına bir kez sayılır). Wilson üst sınırı hata sayısına göre:

| ana hücrede n | 0 hata | 1 hata | 2 hata | 3 hata |
|---|---|---|---|---|
| 32 (tek alış) | %10,7 | %15,7 | %20,2 | %24,2 |
| 64 (iki alış) | %5,7 | %8,3 | %10,7 | %12,9 |
| **96 (üç alış, H-10)** | **%3,85** | **%5,67** | %7,28 | %8,79 |

**Bağımsızlık (dürüst dil).** n = 96 **aynı 32 tel·perde konumunun üç alışta tekrarlı ölçümüdür** (26 farklı perde yüksekliği); 96 bağımsız nota değildir. Etkin bağımsız n 32 ile 96 arasındadır; **katı (konum düzeyinde, n = 32) okumada sıfır hatada bile Wilson üst sınırı %10,72'dir**. Bu yüzden kapı **yalnız olayların bağımsız sayılması varsayımıyla** ulaşılabilir; kapı sonucu raporlanırken bu varsayım ve katı sınır yazılır. **ANA-1 ve ANA-2 aynı üç performanstan beslenir** (iki telefon aynı çalışı kaydeder): bunlar **iki bağımsız kanıt değil**, aynı performansın iki telefonla okunmasıdır; "iki hücrede de tuttu" demek iki bağımsız doğrulama anlamına gelmez. **Konum bazlı döküm** raporlanır (32 B konumunun her biri için üç alıştan kaçında yanlış kabul; hata varsa kaç konuma yayıldığı). H-10 Wilson'ı sabitlemiştir; karar değişikliği istenmez, metin dürüst yazılır.

Yani **n = 96'da (olay bağımsızlığı varsayımıyla) %5 kapısı yalnız SIFIR yanlış kabulle geçer**; tek yanlış kabul bile üst sınırı %5,67'ye çıkarır ve B3 KALDIR olur. Sıfır hatayla bile ≤ %5 için en az **73 nota** gerekir (≤ %3 için 125); **bir** yanlış kabulün %5'e sığması için ≈ **110 nota** gerekir, yani üç alış (96) buna yetmez; bu bir tasarım sınırıdır, sapma değil. Dışlama ya da atlanan olay nedeniyle ana hücrede n 73'ün altına inerse ≤ %5 kanıtlanamaz: bu durumda "KALDIR" yazılmadan önce Orchestration'a "kanıtlanamadı; ek alış?" diye sorulur (karar onundur).

**Erişilebilirlik tablosu (tek alışlı hücreler ve her yer için).** Kusursuz sonuçta bile Wilson sınırının varabileceği en iyi değer (n = bağımsız sayılan olay):

| n | 16 | 18 | 24 | 32 | 36 | 54 | 64 | 96 | 108 | 128 |
|---|---|---|---|---|---|---|---|---|---|---|
| tümü doğru → GA alt sınırı | %80,6 | %82,4 | %86,2 | %89,3 | %90,4 | %93,4 | %94,3 | %96,2 | %96,6 | %97,1 |
| hiç hata yok → GA üst sınırı | %19,4 | %17,6 | %13,8 | %10,7 | %9,6 | %6,6 | %5,7 | %3,8 | %3,4 | %2,9 |

Tek alışlı hücrede (B = 32 nota) **%90'ın üstünde bir alt sınır ya da %10'un altında bir üst sınır yazılamaz**; yazılırsa örneklemin kanıtlamadığı bir oran yazılmış olur. Bu hücrelerde yalnız ölçülen GA ve tablo sınırı raporlanır.

**H1 süre tablosu (alış sayısına göre; iki cihaz aynı anda, ikinci enstrüman NYL; NYL yoksa yalnız GTR; UKU/BAS 2.0 dışı; tahmin, cihaz testi gerekir):**

| senaryo | alış/hücre | WAV (C1+C2) | olay/cihaz | olay (2 cihaz) | süre |
|---|---|---|---|---|---|
| tüm hücreler 1 alış, GTR + NYL | 1 | 12 | 660 | 1320 | ≈ 104 dk (98–110) |
| **H-10: ana hücreler 3, diğerleri 1; GTR + NYL** | 1 / 3 | 16 | 880 | 1760 | **≈ 132 dk (124–140)** |
| tüm hücreler 1 alış, yalnız GTR | 1 | 6 | 330 | 660 | ≈ 62 dk (58–66) |
| **H-10: ana hücreler 3, diğerleri 1; yalnız GTR (NYL yok)** | 1 / 3 | 10 | 550 | 1100 | **≈ 90 dk (84–96)** |
| (bilgi) tüm hücreler 2 alış, GTR + NYL | 2 | 24 | 1320 | 2640 | ≈ 188 dk |
| (bilgi) tüm hücreler 3 alış, GTR + NYL | 3 | 36 | 1980 | 3960 | ≈ 272 dk |

C3 eklenirse her senaryoda WAV ve olay yarım kat artar, **süre değişmez** (üç telefon aynı performansı kaydeder). H-10'daki ek süre iki ek performanstır (≈ 26–30 dk) ve **iki ana hücreyi birlikte besler**. Süreler: GTR ve NYL alışı ≈ 14 dk; sabit işler: uygulama okumaları (D) ≈ 10 dk, ortam hazırlığı/yer değişimi ≈ 10 dk (ayrıntı: protokol §11). **H1 oturumu iki parçaya bölünebilir** (A parça: O1 + O2 + ek alışlar + D; B parça: O3).

## 9. "Yetersiz veri" kuralı
Hücrede, bir oran ölçütü için **payda < 30** ya da bir yüzdelik ölçütü için **gözlem < 30 ya da küme (blok) sayısı < 12** ise o hücre/ölçüt **"yetersiz veri"** sayılır: **eşik yazılmaz**, hücre en kötü hücre seçimine girmez; ham sayı, GA ve §8 erişilebilirlik sınırı **yazılır**. **Ek alış istenmez** (H-10: yalnız ana hücrelerde 3 alış vardır); tek istisna §8'deki "ana hücrede n < 73" durumudur.
- **Paydaların gerçek değerleri** (düzenek paydayı sınıf başına yazar): akortlu sınıf (|ref| ≤ 2 c) hücre başına en çok **18**, akortsuz sınıf (|ref| ≥ 8 c) en çok **36** (reddedilen olaylar ve **yanlış telli olaylar çıkar**, §2 A4; paydanın gerçek değeri tabloda yazılır). Bu yüzden **"doğru akortlu" oranı hiçbir tek alışlı hücrede 30'a ulaşmaz** ve her zaman "yetersiz veri" olur: ham sayı ve GA yazılır, eşik yazılmaz (n = 18'de kusursuz sonuçta bile GA alt sınırı %82,4).
- **N1–N4 için tasarım hedefi:** tek alışlı hücrede (B = 32) oran GA yarı genişliği ≤ %10 hedefi p = 0,9'da **tutmaz** (%10,7), p ≥ 0,95'te tutar (%8,6); ana hücrelerde (n = 96) p = 0,9'da %6,1'dir. Hedefin tutmadığı hücreler yukarıdaki kuralla yazılır (ham sayı + GA; eşik yok); B sayısı H-10 kararıyla artırılmamıştır (`CORPUS-PROTOKOL.md` §13).

## 10. Dışlama kuralı
Kayıt/olay yalnız şu nedenlerle ve **adıyla** dışlanır: (a) SHA-256 ya da dosya sayısı teslim listesiyle uyuşmuyor (dosya hiç işlenmez); (b) meta formunda konuşma/TV/müzik bildirilmiş ya da dosyada konuşma var (dosya işlenmez, Yönetim'e bildirilir); (c) referansı kurala göre kurulamamış olay (harici cihaz okuması forma yazılmamış; ya da aynı akort durumunun vuruş öncesi ve sonrası okuması arasında > 2 c fark var; referans = iki okumanın ortalaması, fark ≤ 2 c ise geçerli); (d) kayıt kırpılmış (örtük kırpılma > %0,1 örnek); (e) **forma `deviations` ile yazılmış bozuk, eksik ya da ekstra olay** (yanlış çalınan nota, kaçırılan vuruş, fazladan vuruş): olay adıyla dışlanır; ekstra vuruş onset referansında "fazla" sayılmasın diye ilgili onset bölgesi dışına alınır. Dışlama nedeni ve adı raporda tablo olarak durur. **Eşik "tutsun" diye ayıklama yasaktır**; bunun dışında hiçbir olay dışlanmaz.

## 11. Sapma kaydı
Mühürden sonra veri görüldüğünde ölçüt, kural ya da hücre değişirse: sapma burada **"Sapmalar"** bölümüne yazılır (ne, neden, hangi sayıyı etkiliyor); o kuralla hesaplanan eşik **ayrı sütunda** verilir, mühürlü kuralla hesaplanan sütun bozulmaz. Bu bölüm dışında dosya mühürden sonra değişmez.

## Sapmalar
_(henüz yok)_
