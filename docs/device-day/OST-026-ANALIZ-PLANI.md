# OST-026 analiz planı (MÜHÜR ADAYI)

Durum: **TASLAK, mühür bekliyor.** Yazan: Ostinato Ses (OST-009 a katmanı). Kayıt, hücre ve ölçüt kuralları bu belgede H1 verisi görülmeden ÖNCE sabitlenir; veri görüldükten sonra ölçüt, kural ya da hücre değiştirilmez (değişirse §11 "Sapmalar", gerekçesiyle, ve o kuralla eşik AYRI sütunda). Mühür: Orchestration onayı + PR açıklamasında bu dosyanın SHA-256'sı; merge commit'i mühürdür. Dayanak: Kılavuz §4 K6 satırı ve "Doğruluk eşiği" notu (akort ürün bandı ±5 c; p95 ≤ 3 c tutmadı, E52/E56); OST-073 (B3 aç/kaldır kapısı) ve OST-082 (akort ölçütü) bu plana bağlıdır.

Bu plan motoru, ±5 c bandını ve ürün sabitlerini DEĞİŞTİRMEZ. Ölçülen şey ürünün bugünkü davranışıdır; eşik önerisi ölçümden çıkar, motor "tutsun" diye oynatılmaz.

## 1. Veri ve referanslar
- **H1 seti:** `CORPUS-PROTOKOL.md` v2 (cihaz C1 iPhone, C2 Android, ± C3 düşük sınıf Android × enstrüman GTR zorunlu, ikinci enstrüman eldeyse NYL/UKU/BAS × ortam O1 sessiz oda, O2 olağan ev, O3 gürültülü). Kayıtlar depo dışıdır; depoya yalnız JSON sözleşmeleri girer.
- **Referans yöntemleri (Ostinato motoru referans OLAMAZ):** akort = harici cent gösteren akort cihazı okuması + R bölümü bilinen frekanslı tonlar; onset = bağımsız yöntem + cihazlar arası uzlaşı + şüpheli olayda elle kontrol; nota = çalınan nota listesi (B bölümü).
- **Ön ölçüm (OST-009 a):** kamu verisi (GuitarSet, sentetik + PhoneChannel + OpenSLR 28) "ÖN · görülmüş veri · cihaz değil" etiketlidir; **eşiğe dayanak OLMAZ**, yalnız düzeneği sınar ve hücre sayısı için GA genişliği verir.

## 2. Ölçütler (tek tanım; düzenek `tool/ost009/` ile aynı)
**Birim = olay**; GA kümesi = alış (kayıt dosyası).
1. **Akort** (`akort` ve `referans-ton` olayları; ürünün akort ekranı yolu, tampon + 250 ms ticker):
   - A1 \|cent hatası\| (güvenli okumada = ilk sayı gösteren okuma): medyan, p90, **p95** (c).
   - A2 **ret oranı** = güvenli okuma üretilemeyen olay payı ("emin değilim").
   - A3 **ilk güvenli okuma süresi** p50, p95 (ms).
   - A4 **bant kararı**: \|ref\| ≤ 2 c → "akortlu" beklenir (doğru "akortlu" oranı); \|ref\| ≥ 8 c → "akortlu değil" **ve yön doğru** (doğru hüküm oranı); **yanlış "akortlu"** = \|ref\| ≥ 8 c iken "akortlu" denmesi; 2–8 c ayrı sütun (hüküm yalnız bilgi).
   - A5 tel kilidi doğru oranı (otomatik kip).
2. **Nota** (`nota` olayları; pratik yargısı `judgeNote`, beklenen nota ile):
   - N1 doğru hedefte **doğru** oranı (= doğru kabul), N2 **farklı nota** oranı (= yanlış ret), N3 **duyulamadı** oranı (çekimserlik; hata sayılmaz).
   - N4 **yanlış kabul** = AYNI ses, beklenen nota ±1 ve ±12 yarım ton iken `doğru` denmesi (dört hedef ayrı ayrı ve birleşik).
   - N5 gözlem yolu (`GuitarPitchObserver` v2): doğru / farklı / gözlem yok oranları (bilgi).
3. **Onset** (`nota` + `ritim` olayları; `AttackLocator`, ±50 ms): O1 F, O2 eşleşenlerde \|hata\| medyan ve **p95** (ms), O3 kaçan ve fazla sayıları.

Her ölçütün paydası tabloda yazılır ("n"). Payda 0 ise ölçüt "yetersiz veri" (§9).

## 3. Hücre
Hücre = **cihaz × enstrüman × ortam**. Hücre başına n ve GA yazılır. Hücreler birleştirilmez (cihaz ya da ortam üzerinden havuz yapılmaz); "tümü" satırı yalnız bilgi sütunudur ve eşik kuralına girmez.

## 4. Güven aralığı (GA) yöntemi
- Oranlar: **Wilson %95** (olaylar bağımsız sayılır; alış içi bağımlılık yüzdeliklerde bootstrap ile gösterilir).
- Yüzdelikler (medyan, p90, p95, süre, onset hatası): **küme bootstrap** (küme = manifestteki "kayıt" girdisi), 10.000 çekim, sabit tohum 20261202, yüzdelik %2,5–%97,5; yüzdelik tanımı doğrusal aradeğerleme (tip 7).
- Onset F: küme bootstrap (aynı yöntem).
- **Küme = blok (H1 için kural).** ÖN'de küme gerçek alıştır (GuitarSet: kayıt; sentetik: alış). H1'de her hücrede **tek alış** vardır; alış kümesi dejenere olur (tek küme, genişlik 0 görünür). Bu yüzden H1 manifesti her alışı **bloklara** böler: aynı WAV, ayrı kayıt kimliği, aynı hücre; blok = A: (tel × akort durumu) = 3 vuruş; B: ardışık 2 nota; C: ardışık 2 sekizlik; R: tek ton. Her blok kendi `events` ve `onsetRegions` listesini taşır (düzenek, aynı yolu gösteren çok kayıt girdisini zaten kabul eder; yalnız kimlikler tekil olmalıdır). Küme sayısı hücre başına: GTR 18 (A) + 16 (B) + 8 (C) + 8 (R); dört telli 12 (A) + 6 (R).
- **Bu GA'nın kapsamı.** Tek alışlı hücrede GA yalnız **oturum içi** örnekleme belirsizliğini kapsar; alışlar arası (gün/yerleşim/oturum) değişim GA'da **yoktur**. Her H1 hücre sonucu "tek oturum" etiketini taşır; ek alış (T2) bu sınırı gevşetir. Oran GA'sında olay bağımsız sayılır; oysa aynı bloğun 3 vuruşu aynı referansı paylaşır. Bu yüzden raporda her A oranı için **olay sayısı ve blok sayısı** birlikte yazılır; karar kapılarında (§5, §7, §8) blok sayısı tabloda görünür kalır.
Düzenek: `tool/ost009/metrics.dart`; sayılar `test/ost009_eval_test.dart` ile elle hesaplanmış değerlere karşı sınanır.

## 5. Eşik önerme kuralı (veri görülmeden sabit)
Her **destekli** hücre (§6) ve her ölçüt için GA hesaplanır; ölçütün "yönü" şudur:
- **"En az" ölçütleri** (doğru kabul N1, doğru "akortlu" A4, doğru hüküm A4, tel kilidi A5, onset F O1): önerilen taban = **desteklenen en kötü hücrenin GA ALT sınırı, %5 adımla AŞAĞI yuvarlanmış**.
- **"En çok" ölçütleri** (\|hata\| p95 A1 ve O2, ilk okuma süresi A3, ret A2, yanlış kabul N4, yanlış "akortlu" A4, yanlış ret N2): önerilen tavan = **desteklenen en kötü hücrenin GA ÜST sınırı, yukarı yuvarlanmış** (adım: cent için 0,5 c; ms için 5 ms; oran için %1).
- Öneri her satırda **dayandığı hücre ve GA ile** yazılır. Kurala uymayan, elle seçilmiş sayı yazılmaz.

## 6. Destek kuralı
- **O1 + O2: doğruluk.** Bu iki ortamda yukarıdaki kural uygulanır; hücrede olay sayısı §9'u geçmelidir.
- **O3: "dürüst çekimserlik".** O3'te doğruluk eşiği yazılmaz. O3'ün sorusu: gürültülü ortamda ürün yanlış hüküm veriyor mu? **Yanlış hüküm = yanlış ret (N2) + yanlış kabul (N4) + yanlış "akortlu" (A4)**; çekimserlik ("duyulamadı", "emin değilim") serbesttir ve hata sayılmaz. O3 için yanlış hüküm oranının GA **üst sınırı** raporlanır; karar kapısı: O3 destekli sayılması Orchestration'ın kararıdır (varsayılan: "desteklenmez, yalnız dürüst çekimserlik aranır").
- Hücre desteği, hücrede §9 olay sayısı sağlanıyorsa ve H1 notunda kayıt sorunu (örn. kırpılma, konuşma) bildirilmediyse geçerlidir.

## 7. ±5 c bant sınaması
Ürün bandı ±5 c değişmez. Sınama: her **destekli (O1/O2)** hücrede güvenli okumalarda **\|hata\| p95'in GA ÜST sınırı ≤ 5 c** mi?
- Evet (tüm destekli hücreler): "bant tutuyor"; sayılar yazılır.
- Hayır (bir ya da daha çok hücre): sonuç **"bant tutmadı"** + hangi hücreler + sayılar yazılır. Karar Orchestration'ındır; motor değişikliği AYRI bilettir ve Rust koluyla sıralıdır. Bu plan band'ı daraltmaz ya da genişletmez.
- Ek etiket (kural değil, açıklama): "bant tutmadı" satırında p95'in **nokta tahmini ≤ 5 c** ama GA üst sınırı > 5 c ise satıra **"belirsizlik kaynaklı"** yazılır (kanıt yetersiz; ek alış önerisi bu hücre için çıkar); nokta tahmini de > 5 c ise **"ölçülen sapma"**. Hüküm her iki durumda "bant tutmadı"dır; etiket yalnız hangi ek işin gerektiğini söyler.

## 8. OST-073 kapı ölçütü (B3 ListenTryFix aç/kaldır)
Kapı üç ölçütten oluşur (**sayılar Orchestration onayıyla, H1 verisinden ÖNCE yazılır**; yer tutucu):
- **doğru kabul** (N1) GA **alt** sınırı ≥ **a** = `[a]` ;
- **yanlış ret** (N2) GA **üst** sınırı ≤ **b** = `[b]` ;
- **yanlış kabul** (N4, birleşik ±1 ve ±12) GA **üst** sınırı ≤ **c** = `[c]` .
**Erişilebilirlik (a, b, c seçilirken okunur).** Wilson sınırı hücredeki olay sayısına bağlıdır; **kusursuz sonuçta bile** sınırın geçebileceği en iyi değer şudur (n = hücredeki bağımsız sayılan olay):

| n | 16 | 32 | 36 | 54 | 64 | 96 | 128 |
|---|---|---|---|---|---|---|---|
| tümü doğru → GA alt sınırı | %80,6 | %89,3 | %90,4 | %93,4 | %94,3 | %96,2 | %97,1 |
| hiç hata yok → GA üst sınırı | %19,4 | %10,7 | %9,6 | %6,6 | %5,7 | %3,8 | %2,9 |

B bölümünde hücre başına **32 nota** vardır (tek alışlı hücre): bu n ile **a ≥ %90 ya da b ≤ %10 kapıdan geçemez** (kusursuz sonuç bile %89,3 / %10,7 verir); üst sınırı ≤ %5 kanıtlamak sıfır hatayla en az **73 olay**, ≤ %3 için **125 olay** ister. Yanlış kabul (N4) için aynı sesle dört yanlış hedef denenir (128 deneme) ama bu denemeler **aynı 32 sesi paylaşır**, bağımsız değildir; n = 32 alınır. Orchestration a, b, c'yi bu tabloyla birlikte koyar: ya sayılar tabloyla uyumlu olur ya da ek alış (T2, T3; her alış +32 nota) istenir. Eşiği tabloyla uyumsuz koymak "veri yetersiz"i "motor kötü" olarak okutur.

Değerlendirme: **destekli her O1/O2 hücrede** (GTR zorunlu); bir hücre bile tutmazsa kapı GEÇMEDİ ve hangi hücre/ölçüt olduğu sayıyla yazılır. Çekimserlik (N3) kapıya girmez ama oranı raporlanır (çok yüksek çekimserlik kullanıcı deneyimi riski olarak not edilir). `[a] [b] [c]` onaylanmadan mühür atılmaz.

## 9. "Yetersiz veri" kuralı
Hücrede, bir oran ölçütü için **payda < 30** ya da bir yüzdelik ölçütü için **gözlem < 30 ya da küme (blok) sayısı < 12** ise o hücre/ölçüt **"yetersiz veri"** sayılır: eşik yazılmaz, hücre en kötü hücre seçimine girmez, **ek H1 isteği** (hücre ve istenen sayı) raporlanır. Hedef: hücre başı oran GA yarı genişliği ≤ %10 (`CORPUS-PROTOKOL.md` v2 §sayı gerekçesi).

## 10. Dışlama kuralı
Kayıt/olay yalnız şu nedenlerle ve **adıyla** dışlanır: (a) SHA-256 ya da dosya sayısı teslim listesiyle uyuşmuyor (dosya hiç işlenmez); (b) meta formunda konuşma/TV/müzik bildirilmiş ya da dosyada konuşma var (dosya işlenmez, Yönetim'e bildirilir); (c) referansı kurala göre kurulamamış olay (harici cihaz okuması forma yazılmamış; ya da aynı akort durumunun vuruş öncesi ve sonrası okuması arasında > 2 c fark var; referans = iki okumanın ortalaması, fark ≤ 2 c ise geçerli); (d) kayıt kırpılmış (örtük kırpılma > %0,1 örnek). Dışlama nedeni ve adı raporda tablo olarak durur. **Eşik "tutsun" diye ayıklama yasaktır**; bunun dışında hiçbir olay dışlanmaz.

## 11. Sapma kaydı
Mühürden sonra veri görüldüğünde ölçüt, kural ya da hücre değişirse: sapma burada **"Sapmalar"** bölümüne yazılır (ne, neden, hangi sayıyı etkiliyor); o kuralla hesaplanan eşik **ayrı sütunda** verilir, mühürlü kuralla hesaplanan sütun bozulmaz. Bu bölüm dışında dosya mühürden sonra değişmez.

## Sapmalar
_(henüz yok)_
