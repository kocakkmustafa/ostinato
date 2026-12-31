# ADR-008 — 13 yaş altı için veli izni akışı (SEC-OST-02)

Tarih: 2026-11-15 · Durum: KARAR (kurucu kararı "b: Veli izni akışı" 2026-11-15; §6'daki 6 açık soru 2026-11-16'da kurucu tarafından karara bağlandı; bu ADR yalnız tasarımdır, kod/bayrak/test yazılmadı) · Numara: ADR-001..007 `docs/yula-execution/DECISIONS.md` ve `docs/g2-prep/`'te kullanılmış, ADR-UX-001 ayrı seri; 008 boş.

> **Güncel durum (2026-12-31, O2-091):** 13 yaş altı veli yolu her derlemede kapalıdır ve artık bayrağı yoktur; aşağıda "bayrak KAPALI" denen davranış tek davranıştır. Veli sayfası kodda durur, yalnız testler açar. Aşağıdaki bayrak anlatımı tasarımın tarihçesidir.

> İç belge. Hukuki tavsiye değildir; mevzuat ve mağaza kuralları için hukuk/mağaza doğrulaması gerekir. Tıbbi iddia içermez. Kullanıcıya dönük metin yazılmadı.

## 1. Bağlam (bugün)

Bugünkü kural: 13 yaş altı hiçbir yerde Motion hesabı açamaz.

- Yaş kararı Core'dadır. `motion_account` paketi `ventures/motion-core/lib/packages/motion_account/lib/src/motion_age_policy.dart` içinde `MotionAgePolicy.minimumAge = 13`, `bandFor` ve `MotionAgeBand { blocked, parentalConsentRequired, teen, adult }` taşır. `blocked` = "Under 13: no account and no account data collection". Ostinato bu paketi git revizyonuna sabitlenmiş olarak tüketir (`pubspec.yaml`, `motion_account` git bağımlılığı); Core kodunu Ostinato'dan değiştiremeyiz.
- 13 ile ülkenin dijital rıza yaşı arasındaki hesap için Core'da veli onayı VAR: `MotionParentalConsent { none, pending, approved, denied, expired }` (`motion_account_client.dart`), `motion-parental-consent` edge fonksiyonu ve `motion_parental_consents` tablosu (Core `docs/compliance/YAS-VELI-VE-SAKLAMA.md` okundu; SQL/edge kaynağı okunmadı). Gerçek akış: genç OTURUM AÇIKKEN veli e-postasını girer; 10 dk yeniden gönderim, günde 5 sınır; bağlantı 7 gün geçerli; veli adresi açık metin saklanmaz, yalnız SHA-256 özeti (belge satır 35); RET hesabı SİLER (satır 39); onaylanmayan hesap kapalı kalır, kendiliğinden silinmez (düzeltme 2026-12-23: O2-054'ten beri `motion_purge_unconsented_accounts()` hesap silmez; hazırlanan silme kapalıdır). 13 altı için sunucu tetikleyicisi kaydı reddeder (`P0013`). İstemci reddedilme nedenleri `MotionConsentRequestError` (`invalidParentEmail`, `parentEmailIsTeen`, `tooSoon`, `dailyLimit`, `mailUnavailable` vb.). `docs/store/SALES-OPEN-REVIEW-AND-SANDBOX.md` §5.3 aynı gün düzeltildi. Hesap silinirse mağaza aboneliği sürer; 2.0'dan itibaren onu yeni hesaba yalnız "Restore purchases" düğmesi taşır (O2-052), 1.0.3 ve öncesi eski davranışını korur.
- Ostinato tarafı yalnız bir gerçeği saklar. `lib/app/age_gate_store.dart` `AgeGateStore`: `ostinato.age_gate.v1.json` dosyasında sabit `{"schemaVersion":1,"blocked":true}`; doğum ay/yılı, ülke, e-posta, hesap kimliği tutulmaz. `read()`: dosya yoksa engel yok; dosya var ama okunamaz/değişmişse engel sürer. `markBlocked()`: atomik yazım (`.tmp` + rename).
- Bağlama: `lib/app/motion_account_bootstrap.dart` satır 38-39 `ageGate.read()` ile `ageBlocked` hesaplar; satır 57-58 `ageBlocked`/`onAgeBlocked: ageGate.markBlocked` verir; satır 81-85 `blockUnderAge` sonucu bir kez kalıcılaştırır; satır 106-107 her hesap sayfasına `ageBlocked` olarak geri verir. Sonuç: başka bir yaş girmek aynı cihazda kaydı yeniden açmaz.
- Testler: `test/age_gate_store_test.dart` (3 test: işaretçi yok = engel yok; yeni örnekte kalıcılık ve yalnız sabit içerik; bozuk/değişmiş işaretçi engelli) ve `test/age_gate_binding_test.dart`.
- Mağaza yaş sinyali yalnız sıkılaştırır ve Core'dadır: `motion_account_page.dart` satır 235 `MotionAgePolicy.storeCheck` mağaza `<13` ise aynı kalıcı engeli uygular; Ostinato tarafında yalnız `ios/Runner/Runner.entitlements` (`com.apple.developer.declared-age-range`) vardır. `lib/app/ostinato_release_policy.dart` yaş sinyali taşımaz (yalnız teen satın alma politikası, satır 85); bayrak yeri olarak önerilmesi §7'de ayrıdır.
- 13 altı kullanıcı bugün uygulamayı hesapsız (misafir) kullanır: cihaz üstü pratik açık, hesap/satın alma yok (`docs/store/RELEASE-REVIEW.md` "EN reviewer notes", ACCOUNT, `SALES-OPEN-REVIEW-AND-SANDBOX.md` S11).
- Teen satın alma politikası (OST-K1): `ostinatoTeenPurchasePolicy = storeFamilyControls` (`ostinato_release_policy.dart` satır 85); 13 altı satın alamaz.

## 2. Karar

Kurucu kararı (2026-11-15, Motion orchestration üzerinden; kayıt: vault `20 Şirketler/Motion/⚖️ Karar — Ostinato ve Core kurucu kararları (2026-11-15).md`): SEC-OST-02 → **"b: Veli izni akışı"**. 13 yaş altı veli onayıyla girer. Önce ADR (bu belge), sonra bayrak arkasında KAPALI uygulama ve test. Mağaza/yaş derecesi değişikliği kurucuya BİLGİ olarak iletilir.

Bu ADR'nin önerdiği çerçeve:

1. Veli onayı olmadan 13 altı için hiçbir kişisel veri toplanmaz ve çevrimiçi hiçbir özellik açılmaz (bugünkü misafir davranışı aynen).
2. İzin yöntemi, saklama ve mağaza yönü §6'daki kurucu kararlarıyla belirlidir (2026-11-16). Akış, Core işi ve uygulama tamamlanana kadar bayrak arkasında KAPALI kalır (§7).
3. Yaş bandı mantığı Core'a aittir; yeni "13 altı + veli izni" bandı bir Core işi gerektirir (§5, §7). Ostinato Core'u yeniden uygulamaz.

## 3. Akış (öneri)

1. Yaş sinyali: bugünkü tarafsız yaş ekranı (yalnız ay/yıl, ön seçim yok) + mağaza yaş sinyali (yalnız sıkılaştırır). Değişmez.
2. 13 altı sonucu: bugün kalıcı engel. Bayrak AÇIKKEN engel yerine "veli izni gerekli" durumu: çocuğun hesabı oluşturulmaz; yalnız veli iletişim adımı gösterilir.
3. Veli izni yolu. Kurucu seçimi (a) (§6-1); seçenekler ve gerekçe:
   - (a) E-posta artı doğrulama bağlantısı: veli adresine bağlantı gider; veli bağlantıda beyan ve onay verir. Bugün 13+ yolunda Core'da var; en az sürtünme. ABD COPPA'da çocuğun verisi yalnız dahili amaçlarda kullanılıyorsa kabul edilen "e-posta artı" yöntemi sayılır; veli beyanının sahte olma riski yüksek, hukuk doğrulaması gerekir.
   - (b) Mağaza aile mekanizması: iOS "Ask to Buy"/Aile Paylaşımı ve Play ebeveyn onayı. Hesap izni için değil satın alma onayıdır; tek başına veri izni yerine geçmez (kesin değil, doğrulama gerekir).
   - (c) Daha güçlü doğrulama (küçük bir kart doğrulama işlemi, kimlik kontrolü, görüntülü doğrulama): hukuken en güvenli, ama maliyet, sürtünme ve ek kişisel veri getirir; bugün hiçbir altyapısı yok. Seçilmedi; hukuk ister ise sonradan eklenir (§6-1).
4. İzin bekleme durumu (çocuğun yapabilecekleri): yalnız bugünkü misafir kapsamı. Hiçbir kişisel veri, hesap, çevrimiçi özellik ya da satın alma yok. Ham ses ve video cihazdan çıkmaz (mevcut politika; mikrofon cihaz üstünde işlenir). Çocuğa bağlı olarak sunucuya yalnız bekleme kaydı gider: cihaz bekleme jetonunun özeti, veli adres özeti ve tarih (§4, §6-6); veli e-postası yalnız gönderim anında işlenir.
5. İzin reddi: çocuk hesabı hiç açılmaz; mevcut `AgeGateStore` engeli ile aynı sonuç (kalıcı); karar anında bekleme kaydındaki veli adres özeti de silinir, yalnız izin durumu, tarih ve yöntem kalır (§6-4).
6. Süre aşımı: bekleme penceresi dolunca (30 gün yalnız hesapsız bekleyen cihaz isteği içindir: Core'un bakım işlevi 30 günden eski istekleri siler, zamanlaması kapalıdır ve bu yol açılmadan önce açılmalıdır; bekleyen 13+ hesabı kendiliğinden silinmez; 13+ yolunda `MotionParentalConsent.expired` var) bekleyen kayıt ve veli adres özeti silinir; çocuk yeniden başlatabilir (kurucu kararı §6-5: 30 günde sil, yeniden iste; gönderim sınırları aynı).
7. İzin geri çekme: veli onayı istediği an geri çekebilir. Geri çekme: hesap kısıtlanır, bir süre içinde silinir (süre Core tasarımında belirlenir; bu ADR yeni süre koymaz); çocuğun cihaz üstü yerel pratik kaydı cihazda kalır.
8. Veli panosu ve silme hakkı: veli, çocuğun hesabına bağlı veriyi görebilmeli ve silebilmeli. Asgari: silme isteği bağlantısı (hesap silme akışı bugün uygulama içinde var). Tam veli panosu bu ADR'de önerilmez; ilk sürümde e-posta bağlantıları (onayı geri çek, sil) yeterli sayılır.

## 4. Saklanan veri (en az)

Sunucu (Core/Supabase; şema Core işidir):
- yaş bandı (`under_13_consented` gibi bir bant; doğum günü asla yok, bugünkü ay/yıl kuralı sürer),
- izin durumu (`pending/approved/denied/expired/withdrawn`), tarihler (istek, karar), doğrulama yöntemi etiketi,
- cihaz bekleme jetonu özeti (§6-6): yalnız hesapsız bekleyen izin kaydı için; jeton rastgeledir ve çocuğa ait değildir,
- veli e-postası: Core bugün ham adresi saklamaz, yalnız SHA-256 özetini (`YAS-VELI-VE-SAKLAMA.md` satır 35); adres yalnız gönderim anında işlenir. Bu ADR bunu korur. Kurucu kararı (§6-4): veli adres özeti karar anında (onay ya da ret) silinir; süre aşımında bekleyen kayıtla birlikte 30 günde silinir. Kalıcı kayıt yalnız izin durumu, tarih ve yöntemdir. Sonuç: izin ispatı bu kayıtla sınırlıdır, adres özeti tutulmaz. Karar 4 yalnız veli adres özetini kapsar; jeton özeti ayrıdır (aşağıda).

Cihaz: bugünkü `ostinato.age_gate.v1.json` korunur; izin durumu için yeni dosya EKLENMEZ (durum Core'dan okunur), böylece cihazda ek kişisel veri oluşmaz. (OST-044/H-28 sonrası hesap silmede bu dosya silinir; yalnız "yaş sınırı altı / veli izni gerekir" sonucu asgari işaret olarak kalır: aşağıda "Silinme iki taraflıdır" paragrafı.)

Saklanmaz: veli adres özeti karar sonrasında, doğum günü, çocuğun adı/e-postası (hesap açılana kadar), ham ses/video, kimlik belgesi görüntüsü, kart numarası, konum, reklam kimliği.

Silinme iki taraflıdır. Sunucu: `motion-delete-account` Auth kullanıcısını siler; `motion_profiles`, `motion_entitlements`, `motion_age_declarations`, `motion_parental_consents` FK cascade ile gider, anonim makbuz yazılır (`YAS-VELI-VE-SAKLAMA.md` satır 64); bu Core işidir. Ostinato: `deleteAccountData` / `AccountDeletionCoordinator` YALNIZ yerel dosyaları siler (`lib/app/account_data_directory.dart`, `deleteAccountData`: doğrulanmış hesap silmesi sonrası); sunucudaki izin/veli kaydına dokunmaz. OST-044 (H-28) ile tek genişleme: aynı silme denemesinin içinde destek kökündeki iki kişisel dosya da temizlenir (`lib/app/account_root_files.dart`): veli izni bekleme jetonu her zaman silinir; yaş kapısı dosyası silinir, yalnız sonuç "yaş sınırı altı / veli izni gerekir" ise `{"schemaVersion":1,"blocked":true}` asgari işareti kalır (doğum tarihi, yıl, yaş, hesap kimliği yok; reddedilmiş çocuk silme sonrası da kapalı). İşaret yazılamazsa eski dosya yerinde kalır, bir ret notu (reddedilmiş jeton) varsa işaret yazılana dek jeton da kalır (ret kaybolmaz), silme başarısız sayılmaz ve açılışta (`settleDeviceRestriction`) yeniden denenir. Kök temizliği hesap klasörü silinmeden ÖNCE koşar: silinmiş bir klasör `localAccountIds`'ta görünmediği için makbuz tekrarı yarım kalan bir kök temizliğini tamamlayamazdı. Ayar dosyaları ve misafir kökü yerinde kalır. İki taraf birlikte çalışır: sunucu silmesi makbuz üretir, Ostinato makbuzla yerel veriyi siler. Hesap açılmadan önceki bekleyen kayıt (§6-6): jeton özeti ve veli adres özeti 30 günde ya da karar anında silinir (§6-4, §6-5); ayrıntılı silme mekaniği Core tasarımındadır.

## 5. Mağaza yaş derecesi etkisi

Bu bölüm doğrulanmış resmi metne ve belirtilen yerlere dayanır; "kesin değil" işaretli yerler hukuk/mağaza doğrulaması ister. Bugünkü iç tahmin: App Store 4+ / Google Play Everyone (`docs/store/listing.json` `$ageRating.expectedTier`, "TAHMIN, nihai sonuç mağaza süreci").

Apple:
- Yaş derecesi anketi içerik ve yeteneklere (reklam, kullanıcı içeriği, sohbet, web erişimi) bakar; veli izni akışı derece değerini tek başına artırmaz, ama "In-App Controls: Parental Controls / Age Assurance" yanıtları geçerlidir. Anket alanları ve değer tabloları OS sürümüne göre değişir (iOS 26+ yeni aralıklar). Kaynak: https://developer.apple.com/help/app-store-connect/reference/app-information/age-ratings-values-and-definitions (okundu).
- Kids kategorisine girmek zorunlu değil. Girilirse (Kılavuz 1.3, 5.1.4; https://developer.apple.com/app-store/review/guidelines/ okundu): uygulama dışı bağlantı, satın alma fırsatı ve dikkat dağıtıcılar yalnız ebeveyn kapısı arkasında olabilir; kişisel veya cihaz bilgisi üçüncü taraflara gitmemeli; üçüncü taraf analitik ve reklam olmamalı (sınırlı istisnalar). 5.1.4: doğum tarihi ve veli iletişimi yalnız yasal uyum amacıyla istenebilir; ebeveyn kapısı veri rızası yerine geçmez. "For Kids" gibi terimler yalnız Kids kategorisi için ayrılmıştır (2.3.8). Ostinato'nun ücretli abonelikleri Kids kategorisiyle çakışır; bu yüzden kurucu kararı Kids'e girmemektir (§6-2).

Google Play:
- Hedef kitle çocukları içeriyorsa Families politikası geçerli (kaynak: https://support.google.com/googleplay/android-developer/answer/9893335, okundu): Play Console "Target audience and content" doğru beyan edilmeli; hassas veri (mikrofon, kamera dahil) açıklanmalı; yalnız çocuklara hedefli uygulamalar AAID aktarmaz, AD_ID izni istemez; reklam SDK'ları onaylı olmalı; karma kitlede tarafsız yaş ekranı ve çocuk için kişiselleştirilmiş reklam yok. Data safety formu çocuklardan toplanan veriyi yansıtmalı. Bugün 13 altı misafir olarak kullanabiliyor; Play'e hangi hedef kitle beyan edildiği bu ADR için doğrulanmadı (Play Console okunmadı).
- Değişim: hedef kitlede "13 altı" yaş grubu işaretlenirse Families politikası, Data safety ve IARC yeniden gözden geçirilmeli; uygulama güncellemesi gerekir.

Hukuki dayanaklar (hukuki tavsiye değil; doğrulanmadı, hukuk gerekir):
- COPPA: 13 altı çocuğa yönelik çevrimiçi hizmetlerde doğrulanabilir veli onayı; 16 CFR Part 312 (§312.5 yöntemler). 2025 değişikliklerinin ayrıntısı bu belgede doğrulanmadı. Kaynak: https://www.ecfr.gov/current/title-16/chapter-I/subchapter-C/part-312 (erişilemedi/okunmadı).
- GDPR Art. 8: bilgi toplumu hizmetinde çocuğun rızası 16 (üye devlet 13'e kadar indirebilir); altında veli onayı, çaba ile doğrulama. Core `rules` tablosu ülke bazlı değerleri taşır (`motion_age_policy.dart`); Core kendi notunda "counsel review" ister.
- KVKK: Türkiye'de 18 yaş altı için yasal temsilci; Core tablosu TR=18 (`motion_age_policy.dart`). KVKK'da çocuk verisine özel açık bir yaş eşiği kuralı olmayabilir; hukuk gerekir.

Kurucu kararlarının etkisi: Kids kategorisi hedeflenmez, Play karma kitle kuralları geçerli kalır (§6-2); 13 altı abonelik mağaza aile onayıyla açıktır (§6-3), bu nedenle Apple/Play beyanlarında "In-App Controls" ve Families/Data safety yanıtları gözden geçirilir (kesin değil, mağaza doğrulaması gerekir).

Özet etki (kurucuya BİLGİ): (1) Apple yaş derecesi anketi ve Play hedef kitle/Data safety yeniden gözden geçirilir; derece değişmesi beklenmez ama kanıtlanmadı. (2) Kids kategorisine girilmezse Apple Kids kısıtları (analitik, reklam, ebeveyn kapısı) zorunlu olmaz; ancak Play karma kitle kuralları (tarafsız yaş ekranı, çocuk için kişiselleştirilmiş reklam yok, Data safety) geçerli kalır; ayrıca 13 altı gerçek kullanıcı olduğu için gizlilik politikası ve mağaza beyanları güncellenmeli. (3) Mağaza metinleri ("Under 13 no account can be created", `docs/store/RELEASE-REVIEW.md` "EN reviewer notes", ACCOUNT) bayrak açılırken değişir; şimdi değiştirilmedi.

## 6. Kurucu kararları (2026-11-16)

Kaynak: vault `20 Şirketler/Motion/⚖️ Karar — Ostinato ve Core kurucu kararları (2026-11-15).md`, ADR-008/1..6 satırları. Önceki açık sorular karara bağlandı.

1. **İzin yöntemi: "a: E-posta + doğrulama".** Veliye e-posta ve doğrulama bağlantısı gider; veli bağlantıda beyan ve onay verir. Hukuk ek doğrulama isterse (c) güçlü doğrulama sonradan eklenir. Sonuç: yeni ek altyapı yok; 13+ yolundaki Core mekanizması (bağlantı, gönderim sınırları) örnek alınır; veli beyanı sahtelik riski §8'de kalır.
2. **Kids/Families kategorisi: "a: Hayır".** Karma kitle; kategoriye girilmez. Sonuç: Apple Kids kategorisi kısıtları (üçüncü taraf analitik/reklam yasağı, ebeveyn kapısı zorunluluğu) zorunlu olmaz; Families kısıtları karma kitle kapsamında Play'de geçerlidir; Play'de karma kitle kuralları (tarafsız yaş ekranı) geçerli kalır; "For Kids" ifadeleri kullanılmaz (§5).
3. **13 altı abonelik: "b: Aile onayıyla evet".** Satın alma, mağazanın aile onayı mekanizmasıyla açıktır (Apple Ask to Buy / Play ebeveyn onayı). Uygulama, veli izni yokken satın alma göstermez. Sonuç: §1'deki "13 altı satın alamaz" kuralı bayrak KAPALI iken aynen sürer; bayrak AÇIKKEN yalnız veli izni durumu "onaylı" olan çocuk için satın alma yüzeyi görünür ve onay mağazadadır. `ostinatoTeenPurchasePolicy` (OST-K1) mantığının 13 altı için genişletilmesi uygulama biletinde ele alınır; fiyat ve abonelik tanımlarına dokunulmaz (kapsam dışı, §9).
4. **Veli adres özeti: "a: Özeti de sil".** Karar anında özet silinir; yalnız izin durumu, tarih ve yöntem kalır. Sonuç: izin ispatı bu üç alanla sınırlıdır; özet tutulmadığı için aynı veli adresine tekrar-istek sınırı özetle değil jeton ve Core sınırlarıyla uygulanır (§6-5).
5. **Süre aşımı: "a: 30 günde sil, yeniden iste".** Bekleyen kayıt 30 günde silinir; çocuk yeni istek başlatabilir. Gönderim sınırları Core'dakiyle aynıdır: bağlantı 7 gün geçerli, 10 dk yeniden gönderim, günde 5 istek. Sonuç: süre aşımı kalıcı engel yazmaz; "yeniden başlatma" kuralı Core'a yazılır (Core bileti).
6. **Hesapsız bekleyen kimlik: "b: Cihaz bekleme jetonu".** Cihaz başına rastgele, çocuğa ait olmayan jeton; sunucu kaydı yalnız jeton özeti + veli adres özeti + tarih. Çocuk e-postası/hesabı izinden SONRA oluşur. Sonuç: Core'daki "veli isteği açık oturumlu genç hesabı ister" ve `P0013` davranışı 13 altı bu yol için genişletilir (Core işi); §3'teki "çocuk hesabı oluşturulmaz" ilkesi korunur. Jeton cihazda yeni kişisel veri sayılmaz ama saklama yeri (dosya/güvenli depo) uygulama biletinde belirlenir. Karar 4 yalnız veli adres özetini siler. Karar 6'nın uygulama sonucu (kurucu kararı değil): jeton özeti onay anında silinmez; çocuk hesabı izne bağlanana kadar, ret olursa ret anına kadar, süre aşımında 30 güne kadar tutulur. Böylece cihaz onay durumunu Core'dan jetonla okuyabilir. Hesap izne bağlanınca, ret ya da 30 gün sonunda jeton özeti silinir.

Ek bağımlılık (karar değil): akış Core'da yeni bir yaş bandı ve sunucu değişikliği ister; Ostinato bunu Core'dan bir sürümle tüketir. Core işi Motion orchestration üzerinden ayrı biletle istenir. Gereksinim notu: vault `20 Şirketler/Motion/📋 Core Gereksinim — Veli izni bandı (ADR-008) (2026-11-16).md`.

## 7. Uygulama planı (sonraki bilet; bu görevde YAPILMADI)

Sıra (bayrak KAPALI): (1) Core bileti: 13 altı + veli izni bandı, bekleme jetonu, sunucu fonksiyonları ve silme/yeniden başlatma kuralları; Core revizyonu hazır ve test edilmiş; (2) Ostinato'da `pubspec.yaml` Core pin güncellemesi; (3) bayrak `ostinatoParentalConsentEnabled=false` ile uygulama ve test (aşağıdaki liste, ek olarak: jeton kalıcılığı, özet silme, aile onaylı satın alma yüzeyi yalnız "onaylı"da); (4) bayrağı açma, mağaza metinleri ve beyan güncellemesi ayrı görev emri ister; bayrağı açma onayını Ostinato Orchestration verir (beş kurucu işinden biri değil, ortak karardır; K-86). 2.0'ın mağazada halka açılması ayrıca kurucu sözü ister. 13 yaş altı veli izni bayrağı için hukuki inceleme yapılmadı. Core hazır olmadan (2)-(3) başlamaz.

- Bayrak: `ostinatoParentalConsentEnabled`, `lib/app/ostinato_release_policy.dart` içinde, varsayılan `false`, dokümantasyon yorumlu (diğer bayraklarla aynı kalıp). KAPALIyken davranış bugünküyle birebir (kalıcı 13 altı engeli).
- Önkoşul: Core'da 13 altı + veli izni bandı ve sunucu fonksiyonu; Core revizyonunun `pubspec.yaml`'a sabitlenmesi. Core hazır değilse uygulama bileti başlamaz.
- Dosyalar (öneri): `lib/app/age_gate_store.dart` (yalnız "kalıcı engel" anlamını korur; izin verilmiş çocuk için engel işaretçisi yazılmaz, mevcut işaretçi izinle SİLİNMEZ: bkz. aşağıda), `lib/app/motion_account_bootstrap.dart` (bayrak açıkken `ageBlocked` yerine izin akışı), `lib/app/ostinato_release_policy.dart` (bayrak), `docs/store/*` (yalnız bayrak açılırken, kurucu bilgisi ile).
- AgeGateStore etkisi: bugünkü "geri alınamaz engel" kuralı korunur. Bayrak AÇIKKEN 13 altı sonuç iki yola ayrılır: izin akışı başlatılır (işaretçi yazılmaz) ya da veli reddederse işaretçi yazılır. Bayrak sonradan açılırsa eski cihazlardaki mevcut işaretçi de kalıcı engel olarak kalır; kaldırmak için kullanıcı eylemi (veli akışı) gerekir. Bunun için Ostinato Orchestration'ın ayrı görev emri gerekir (tek taraflı otomatik açma yok).
- Test listesi (öneri): bayrak kapalıyken mevcut 3 + binding testleri aynen geçer; bayrak açıkken 13 altı sonucu izin akışına gider ve hesap oluşturmaz; izin bekleme: hiçbir ağ çağrısı/hesap yok; ret: kalıcı engel yazılır; süre aşımı: engel yazılmaz, yeniden başlatma sınırlı; geri çekme: hesap kısıtlanır; bozuk işaretçi engelli kalır; işaretçide doğum/ülke/e-posta yok; hesap silme izin kaydını da siler; ham ses/video çıkışı yok (mevcut egress testi bozulmaz: `test/ost_p0_02_egress_test.dart`).
- Geri alma: bayrağı `false` bırakmak ya da PR'ı geri almak; cihazdaki işaretçi dosyası değişmez, sunucu kayıtları Core'un silme akışına bağlı.

### 7a. Yaş sınırı kuralları (O2-044, 2026-12-22; bayrak KAPALI)

- **Ülke yaşları:** tek tablo Core'dadır (`MotionAgePolicy.rules`, bilinmeyen ülke için `defaultRule`). Değerler için hukuk cevabı kabul edildi (kurucu sözü 2026-12-22, O1-O3). Uygulama yaş tekrarlamaz; `lib/app/parental_consent/age_rules.dart` karar verilen tablo sürümünü tutar. Core her tablo değişikliğinde sürümü elle yükseltir; yeni sürümü yazan kişi yaşları da teste sabitler. Kararsız tabloyla bayrak açılırsa `test/o2_044_age_gate_test.dart` kırmızı olur.
- **Ay değişimi:** doğum ayı henüz dolmamış sayılır. Yol başladıktan sonra 13 olan çocuk veli onayıyla ve gerçek doğum ayıyla devam eder. Cevabın verildiği gün 13 ya da daha büyük olan bir doğum ayı veli yolunda kabul edilmez (O2-057); böylece velinin geri alması açılan hesaba ulaşır. Sunucu kendi istek kaydına göre aynı kuralı uygular.
- **Bilinmeyen ülke:** Core sayfasıyla aynı sıra: mağaza hesabı, sonra cihaz; ikisi de yoksa bilinmez kalır ve en sıkı varsayılan geçerlidir.
- **Önceki engel:** eski işaretçi izin yolunu açmaz (istek de jeton da oluşmaz). Ret, altta açık kalan hesap sayfasını da kapatır. Yarım kalmış engel yazımı engel sayılır.
- **Çevrimdışı bekleme:** yol başladıysa başka bir yaş girmek kaydı açmaz, yeniden başlatmadan sonra da; yaşı eksik açık bir hesabın sonradan sorulan yaşı için de geçerlidir. Yol, onaylı hesap açılınca ya da hesap silinince (H-28) baştan başlar, ama cihaz sıradan kayda dönmez (bkz. 7b). Onay cihazda saklanmaz; hesap yalnız o anda okunan onayla açılır.
- **Sıfırlanmış saat:** 2026-12-01'den önceki tarih o gün sayılır; o gün 13 yaşını doldurmuş olan yanlışlıkla kalıcı engellenmez.

### 7b. Açılışta yaş sorusu ve çocuğun dönüşü (O2-057, 2026-12-23; iki bayrak da KAPALI)

- **Soru:** `ostinatoAgeQuestionAtOpening` açıkken, yaşını hiç beyan etmemiş açık hesaba her açılışta bir kez sorulur; "Şimdi değil" ile kapanır, sonraki açılışta yeniden gelir. Yalnız sahnede (uygulamanın ilk sayfası), o önde ve boşken sorulur: tanıtım, ders, çalışan ya da duraklatılmış alıştırma, bekleyen ya da açık sonuç, açık pencere ya da süren satın alma üstüne açılmaz; onlar kapanınca gelir. Yaş arada başka yerde beyan edildiyse sorulmaz. Çevrimdışı ya da belirsizse sorulmaz. Metinler 14 dilde Core'dadır.
- **Cevaba kadar sınır:** ortak profil kaydı, satın alma ve çökme raporu izni kapalıdır. Hesap sayfası yaşı okuyamamışsa profil kaydından hemen önce yaş bir kez daha sorulur; okunamayan yaş cevap sayılmaz. Yaş okunamazsa (çevrimdışı) planlar görünür; satın alma kuralını sunucu uygular (`MOTION_PURCHASE_AGE_RULE`). Çalışma, ilerleme ve ödenmiş hak sürer; hesap silinmez.
- **"13 altı" notu:** veli yolu açıkken cevap ayrı bir dosyada kalır: `ostinato.under_thirteen.v1.json`, yalnız şema sürümü ve cevabın ayı (`answeredIn`, `YYYY-MM`; doğum ayı, hesap ya da e-posta yok; engel işaretçisi değişmez). Onaylı hesap açılınca da hesap silinince de kalır (H-28 kaydı değil, cihaz korumasıdır). Yazılamazsa veli sayfasıyla birlikte ve sonraki açılışta yeniden denenir; açılışta ay artık bilinmediği için not aysız yazılır (en sıkı okuma). Not varken sıradan kayıt kapalıdır, veli sayfası açılır; bu cihazdan çökme raporu gitmez.
- **Büyüyen çocuk:** cevap günü 13'ten küçük, bugün 13 ya da daha büyük olan doğum ayıyla sıradan kayıt açılır (ülkenin kendi izin kuralıyla). Cevabın verildiği ay içinde hiçbir doğum ayı bunu sağlamaz. Sonraki aylarda, o ay henüz 13 olmamış ama bugün 13 olan bir ay yazan küçük çocuk geçebilir: her beyan gibi bu da beyana dayanır; kabul edilen sınır.
- **Bozuk not:** ay okunamıyorsa en sıkı okuma geçerlidir; 13 ve üstü bir ay ne sıradan kayda ne veli yoluna uyar. Çıkış yolu destek adresidir; metin bunu söyler.
- **Aynı cihazda başka biri:** not cihaza aittir, kişiye değil. Yetişkine de aynı metin çıkar ve destek adresini verir. "Başka cihazda yanıtla" yazmaz: bu, engellenen çocuğa yol gösterirdi. Yaşı eksik bir yetişkinin yaş bekleyen satın alması bu cihazda silinmez ama bekler; çözüm destek adresidir.
- **Açık hesapta "13 altı" cevabı:** ikinci hesaba götürmez. Hesap sınırlı kalır; veli yolu açıkken cihaz kalıcı engellenmez.
- **Ekran listesi:** `ParentalConsentPage` bayrak kapalı olduğu için `tools/gen_screen_candidates.py` dışlamasında kalır; veli yolunu açan değişiklik dışlamayı kaldırır.
- **Geri dönüş:** bayrağı kapat. Veli yolu kapanınca "13 altı" notu olan cihazda sıradan kayıt AÇILMAZ: hesap sayfası bugünkü engeli gösterir, arkadaki istemci de başka yaşı reddeder. Not yazılamamış ama veli yolu başlamışsa bekleme jetonu aynı işi görür. Tek istisna "Büyüyen çocuk" kuralıdır: açık ve yaşı eksik bir hesap, cevaptan sonra 13 olan bir doğum ayını yazabilir. Not da jeton da yoksa kayıt eskisi gibidir. Notu okumayan eski bir uygulama sürümüne dönmek bu korumayı kaldırır; bu yüzden geri dönüş bayrakla yapılır, eski sürümle değil.

## 8. Riskler

- Core'a bağımlılık: yeni bant Core'dadır; gecikirse akış açılamaz.
- Veli beyanı sahte olabilir; seçilen yöntem hukuken yeterli olmayabilir (hukuk doğrulaması şart).
- 13 altı kitle mağaza beyanlarını (Play hedef kitle, Data safety, Apple anket) ve gizlilik politikasını (`https://yulalab.com/privacy/motion`) etkiler; hatalı beyan mağaza riski taşır.
- Mikrofon verisi çocuk için "hassas" sayılır (Play Families); ham ses cihazdan çıkmama taahhüdü testle korunmalı.

## 9. Kapsam dışı

Kod, bayrak, test, `pubspec.yaml`, `tools/` değişikliği; Core kodu; mağaza/yaş derecesi gönderimi; gizlilik politikası ve mağaza metinleri; fiyat/abonelik; Supabase prod; Kids kategorisi başvurusu; veli panosu arayüzü (tam sürüm).
