# Ostinato — Karar kayıtları (ADR)

Biçim: ana talimat §14 "kritik sapma yetkisi". Her ADR beş maddeyi kaydeder: (1) hangi bilgi değişti, (2) hangi delil eski varsayımı çürüttü, (3) güvenlik/maliyet farkı, (4) geri dönüş, (5) hangi kullanıcı yararlanır.
Ölçüm tabanı: `origin/main` `dfd611465bc688a6a5bdafe43db09fcabd9b1e02`, `origin/release/1.0.2` `4f399e7f77a0b38cb59f2b419060f91b5f83374d`. Durum özeti: [`STATUS.md`](STATUS.md).

## ADR-001 — Kaynak gerçeği: gitar + kulak korunur ve geliştirilir
Tarih: 2026-11-08 · Durum: KABUL
Karar: Gitar ve kulak eğitimi korunur ve geliştirilir. Çello kamera koçu P2 araştırmadır. Şan W4 (`content/v1-w4-voice`) ayrı kurucu kararı gerektirir. Piyano içeriği main'de durur, uygulamada kapalı kalır. Gitar/kulak içeriği (`content/v1/gtr`, `content/v1/ear`) hiçbir belgeye bakarak silinmez.
1. Bilgi: Eski plan çelloyu önerir; kod ve mağaza gönderimi gitar + kulaktır (`ostinatoOpenInstruments={'guitar'}`, `ostinatoEarTrainingOpen=true`).
2. Delil: `content/v1/gtr` 240 ve `content/v1/ear` 50 dosya; çello için kamera dersi/kurs yok, yalnız `config/instruments.v1.json` planı ve bir ses fixture'ı. `instruments.v1.json`'daki 42 çalgı bir plandır, çalışan kapsam değil.
3. Güvenlik/maliyet: Fark yok; bayraklar (`ostinatoCameraLessonsOpen`, `ostinatoCameraPracticeAvailable`) kapalı kalır, yeni servis yok. Yasak alanlar (mağaza, fiyat, yayın) bu karardan etkilenmez.
4. Geri dönüş: Bu belge değiştirilerek; yeni kanıt (ör. çello kamera dersi koda girerse) yeni ADR ile bunu geçersiz kılar.
5. Kullanıcı: Gitar çalmayı öğrenen ve kulak eğitimi alan kullanıcı; mevcut ders ve ilerleme korunur.

## ADR-002 — "690 ders" iddiası yerine ölçülen dosya/ders sayıları
Tarih: 2026-11-08 · Durum: KABUL
Karar: Dosya ile ders ayrı yazılır (test dosyası = adında `-test` geçen). main: **450 dosya = 440 ders + 10 test** (gtr 240 = 235+5, pno 160 = 157+3, ear 50 = 48+2). Mağazada açık: **290 dosya = 283 ders + 7 test** (gitar+kulak). Şan W4 dalı (`content/v1-w4-voice`): 240 dosya = 236 ders + 4 test; yalnız EN+TR, 12 dilin çevirisi ve id tablosu eksik. "690 ders" iddiası aslında 450+240 = 690 DOSYA sayısıdır; ders olarak okunursa 676 (+14 test dosyası) ve yalnız şan dalı main'e girerse doğrudur.
1. Bilgi: 690 = 240 + 160 + 50 + 240 dosya; şan kalemi main'de yok.
2. Delil: `git ls-tree origin/main content/v1/<kurs>` dosya sayıları gtr 240, ear 50, pno 160, voc 0 (main ve release/1.0.2'de aynı); piyano `lib/app/screens/instrument_screen.dart` ile kapalı.
3. Güvenlik/maliyet: Olmayan içerik vaat edilmez; yanlış mağaza/site beyanı riski azalır. Maliyet farkı yok.
4. Geri dönüş: Şan dalı birleşip ölçüm yenilenirse bu ADR'nin sayıları güncellenir (yeni ADR).
5. Kullanıcı: Mağaza/site okuyucusu ve karar veren kurucu; dürüst kapsam.

## ADR-003 — README ve `docs/ostinato-plan.md` karar hiyerarşisinde eski kabul edilir
Tarih: 2026-11-08 · Durum: KABUL
Karar: `README.md` ("ilk motor: çello", "hazırlık aşaması") ve `docs/ostinato-plan.md` (Temmuz 2026, "çello önerilir") eski/yanlış kabul edilir; silinmez. Kodla çelişirse kod doğrudur. Hiyerarşi: imzalı build > aktif kaynak ve CI > config > `CLAUDE.md`/`AGENTS.md` > README > eski plan. README'ye eskime bandı eklemek AYRI iştir; bu PR README'ye dokunmaz.
1. Bilgi: Her iki belge kodun gerisinde.
2. Delil: Çello kamera kursu yok, kamera bayrakları kapalı, mağazada gitar + kulak var (ADR-001).
3. Güvenlik/maliyet: Eski belgeye bakarak yanlış kapsam kurma riski azalır; maliyet farkı yok.
4. Geri dönüş: Belgeler olduğu gibi durur; hiyerarşi bu ADR'yi geri alarak değişir.
5. Kullanıcı: Depoya giren ajan ve geliştirici; eski plan yüzünden doğrulanmış gitar işinin silinmesi önlenir.

## ADR-004 — Sürüm kaynağı ve düzeltme akışı
Tarih: 2026-11-08 · Durum: KABUL
Karar: main `pubspec.yaml` sürümü `1.0.1+10`'dur. Mağaza sürümü `1.0.2+11` yalnız `release/1.0.2`'dedir (`4f399e7`). 1.0.2 düzeltmeleri önce main'e girer, sonra release'e cherry-pick edilir. Kaynak: Ostinato oturum devri 2026-11-05 madde ⑥ (vault `20 Şirketler/Motion/🔄 Oturum Devri 2026-11-05 — Ostinato.md`); uygulama pratiği, kurucu emri değil. Kural uygulanmış: release-only c184e24 ve 7847c54, main'deki 710e6bb ve ce6aabb ile aynı başlıklı cherry-pick'lerdir. Sürüm numarasını değiştirmek görev emri ister (`AGENTS.md`).
1. Bilgi: AUDIT-01 U4 ve bazı notlar main için "1.0.0+8" der; bu yanlıştır, gerçek `1.0.1+10`. Düzeltme burada kaydedildi.
2. Delil: `pubspec.yaml` `version: 1.0.1+10` (origin/main `dfd6114`); `git show origin/release/1.0.2:pubspec.yaml` `1.0.2+11`. main'de olup release'te olmayan 19, release'te olup main'de olmayan 4 commit.
3. Güvenlik/maliyet: Yanlış build/sürüm numarasıyla gönderim riski azalır; mağaza işleri ayrı görev emrinde kalır; 2.0'ın halka açılması kurucu sözü ister.
4. Geri dönüş: Akış değişirse yeni ADR; release dalına bu PR ile dokunulmaz.
5. Kullanıcı: Mağazadaki 1.0.2 kullanıcısı; düzeltmeler main'de kaybolmaz.

## ADR-005 — Kayıt saklama: yalnız ephemeral; kalıcı/şifreli saklama ve export OST-P0-08B'ye ertelendi
Tarih: 2026-11-08 · Durum: KABUL (kapsam kararı Motion orchestration, OST-P0-08 engel yanıtı)
Karar: `RecordingRetentionPolicy` yalnız `ephemeral` | `denied` üretir. Kalıcı saklama isteği (onay ve yetişkin olsa da) her yolda `denied`. `RetentionAudience {adult, child, unknown}`: bayrak `ostinatoRecordingRetentionOpen` açıkken yalnız adult için mevcut ephemeral own_recording sürer; child/unknown'da kapalı. Uygulamada yaş sinyali yok; varsayılan `unknown`. Bayrak kapalıyken (varsayılan) FK2 davranışı birebir aynı. Açıkken ek olarak: uygulama arka plana gidince take ve RAM tamponu silinir (`RecorderBackgroundGuard`), "tümünü sil" (`OwnRecorder.deleteAll`) geçici klasörü boşaltır. Export yok.
Envanter (koddan): ses `OwnRecorder`'da RAM'de (en çok 180 sn, 16-bit PCM); tur özetlenince `getTemporaryDirectory()/own_recording/take-N.wav` olarak ŞİFRESİZ yazılır; sonraki tur, hata/iptal, ders ekranı kapanışı ve ders açılışındaki süpürme (çökme artığı) siler. Ağ API'si yok. Kalıcı dizin yalnız `ostinato.own_recording.v1.json` (açık/kapalı anahtarı, ses yok) için `getApplicationSupportDirectory`.
Şifreleme neden yapılmadı: doğrudan bağımlılıklarda (`pubspec.yaml`) şifreleme paketi yok; `pointycastle` ve `crypto` yalnız geçişli (doğrudan kullanmak yeni pub girdisi demek, `crypto` yalnız özet üretir) ve `lib/`te Keychain/Keystore anahtar deposu yok; anahtarı kayıtla aynı dizine koymak şifrelemeyi anlamsız kılar, elle şifre yazmak güvensiz. Bu yüzden OST-P0-08B ayrı bilet: bağımlılık/anahtar deposu kararı, şifreli cihaz-içi saklama, açık kullanıcı eylemiyle şifresiz export (child/unknown'da kapalı).
1. Bilgi: Kullanıcı metni yalnız "kayıt bu oturumda, cihazda kalır, oturum bitince silinir" der; saklama/export vaadi yok. 12 dilin çevirisi anadil kontrolünden geçmedi.
2. Delil: `test/ost_p0_08_recording_retention_test.dart` (15 test), `test/ost_p0_02_egress_test.dart` (yeni yol 0 istemci/0 soket + statik tarama).
3. Güvenlik/maliyet: Ham ses cihazdan çıkmaz, kalıcı dosya oluşmaz; yeni ücretli kaynak 0 USD.
4. Geri dönüş: Bayrak `false` kalır; OST-P0-08B yeni ADR ile bunu genişletir.
5. Kullanıcı: Yetişkin kullanıcı kendi turunu dinler; çocuk ve yaşı belirsiz kullanıcı kayıt almaz.

Bilinen sınırlar (ADR-005):
- (a) `writeAsBytes` yarıda kesilirse (disk dolu) kısmi `take-N.wav` kalır; sonraki ders açılışındaki süpürme siler.
- (b) Uygulama öldürülürse artık dosya sonraki ders açılışına kadar kalır.
- (c) `settings_screen.dart` "Kendi kaydımı dinle" anahtarı bayrak açıkken child/unknown'a görünür ama işlevsizdir; `takeNote`/`settingBody` arka plan silmesini anmaz. Bayrak açılmadan önce düzeltilecek (OST-P0-08B ya da bayrak açma bileti).
- Arka plan temizliği yalnız `paused`/`hidden`/`detached`'da tetiklenir; `inactive` (izin penceresi, bildirim perdesi) tur ortasını silmez.

## ADR-006 — Hayalet Ekran (OST-P0-07): rehberler ölçülü başarıyla kademeli azalır, bayrak arkasında
Tarih: 2026-11-09 · Durum: KABUL (bayrak `ostinatoGhostScreenOpen = false`; numara 006: ADR-005 main'de OST-P0-08 (#71) tarafından alındı)
Karar: Mevcut pratik ekranına küçük bir anahtar ("Öğrendikçe rehberleri azalt", varsayılan kapalı) bağlanır. Açıkken üç gerçek rehber (yazılı dizi/tab şeridi, "Önce dinle" referans sesi, görsel vuruş) 4 aşamada azalır: öğren (3) → pekiştir (2) → hatırla (1: vuruş) → kendi başına (0). İlerleme: yalnız `ListenTryFix`'in `FixClear` sonucunda (duyuldu + dersin kendi doğruluk eşiği; yeni skor yok), art arda 2 koşu. Ölçüm güvenilmezse (`FixUnmeasured`) seviye, seri ve tamamlama sayacı değişmez; "yetkinlik kazanıldı" iddiası hiçbir yolda yoktur. Art arda 3 ölçülü-ama-net-olmayan koşuda bir seviye geri; kullanıcı "Rehberi göster" (oturum boyunca açar, ilerletmez/cezalandırmaz) ve "Daha çok rehbere dön" ile her an döner. Başla/durdur/çıkış hiçbir seviyede gizlenmez. Durum yalnız ekranın belleğinde; yeni depolama yok.
1. Bilgi: §7.4 OST-P0-07 ve arayüz talimatı §5.2.D rehbersiz tamamlamayı ister; ölçüm güvenilir değilse yetkinlik iddia edilmemelidir.
2. Delil: `test/ghost_screen_test.dart`. Mutasyon: `classify`'da `FixUnmeasured`'u başarı saymak `classify: yalnız FixClear başarıdır, FixUnmeasured güvenilmezdir` testini; `afterAttempt`'te ölçülemeyeni başarıya çevirmek `ölçülemeyen koşu ASLA ilerletmez…` dahil 3 policy testini kırmızı yapar; `classifyRun`'daki `summary.gate.eligible` koşulunu silmek `tam koşu başarı sayılır; durdurulmuş/döngü/bekle koşusu sayılmaz` ve iki durdurulmuş-koşu ekran testini kırmızı yapar. Gerçek kullanıcıyla öğrenme kanıtı YOK.
   Bilinen sınırlar: (a) `A,U,A` iki "art arda" başarı sayılır (ölçülemeyen koşu seriyi bozmaz; testle bilerek sabit); (b) durdurulmuş, döngülü ve bekle modlu koşular (`PassGate.eligible` değil) ilerletmez, ölçülmemiş sayılır; (c) aşama değişimi sonuç ekranı açılmadan `setState` ile yapılır, ekran okuyucu `liveRegion` duyurusu arkadaki rotada kalabilir, cihazda doğrulanmadı; (d) gerçek kullanıcıyla öğrenme kanıtı yok.
3. Güvenlik/maliyet: Ağ, ham ses, yeni bağımlılık, kalıcı depolama yok; maliyet farkı yok.
4. Geri dönüş: bayrak kapalı bırakılır (varsayılan) ya da PR geri alınır; veri bağımlılığı yok.
5. Kullanıcı: kademeli öğrenen gitar/kulak kullanıcısı; rehberi her an geri açabilir.
Güncelleme 2026-12-22 (O2-073): bayrak ve cihaz günü define'ı silindi; anahtar sahne dışındaki ölçülü pratikte Başlat'ın altında, sahnede araç rafındaki Yardım'dadır, varsayılanı hâlâ kapalıdır. Başlat, Durdur ve Devam odağı birbirine devreder. Geri dönüş artık yalnız PR'ın geri alınmasıdır.

## ADR-007 — Şifreli cihaz-içi take deposu (OST-P0-08B): `cryptography` + `flutter_secure_storage`, saklama KAPALI
Tarih: 2026-11-14 · Durum: KABUL (bileşen kuruldu; politika ve UI dokunulmadı)
Karar: AES-256-GCM için `cryptography` ^2.9.0 (saf Dart, Apache-2.0), anahtar için `flutter_secure_storage` ^11.2.0 (BSD-3, iOS Keychain / Android Keystore köprüsü; elle native köprü yok). `EncryptedTakeStore` (take id → `<id>.take`: sürüm 1B + nonce 12B + mac 16B + şifreli metin; her yazımda yeni rastgele nonce; id AAD'ye bağlı) ve `KeyStore` soyutlaması (`SecureKeyStore` üretimde; testte bellek içi). "Hepsini sil" önce anahtarı siler. `exportTo` yalnız açık çağrıyla çözülmüş WAV yazar. HİÇBİR akışa/UI'a bağlı değil; `persistentArchive` kararı `denied` kalır (ADR-005 regresyon testi); bayrak eklenmedi/açılmadı.
Seçim: `cryptography` 2.9.0 ve `flutter_secure_storage` 11.2.0 pub.dev'de güncel; `flutter_secure_storage` Android minSdk 24 = `flutter.minSdkVersion` (Flutter 3.47.5'te 24), iOS Darwin ayağı 13.0 ≤ projenin 15.0. Yeni ücretli servis 0 USD; paketler ağ kullanmaz.
Reddedilenler: (a) `pointycastle` doğrudan: düşük seviye GCM, mac/nonce/AAD elle yönetilir (hata yüzeyi büyük); zaten geçişli, ama güvenli API değil. (b) `encrypt` paketi: bakımsız/AES-GCM'de kimlik doğrulama ve AAD zayıf. (c) Anahtarı dosyayla aynı dizinde/SharedPreferences'ta tutmak: şifrelemeyi anlamsız kılar. (d) Elle Keychain/Keystore köprüsü: bakım yükü, plugin yeterli. (e) `cryptography_flutter` (native hızlandırma): ek bağımlılık; 180 sn tek take için saf Dart yeterli olacak şekilde ölçülmedi (açık, bkz. devir notu).
Bekçi sınıflaması: `test/ost_p0_02_egress_test.dart` içe aktarma ve token taraması YENİ importları kırmadı (ağ/hesap değil). Yalnız "dart:io yalnız bilinen yerel-dosya dosyalarında" izin listesi `encrypted_take_store.dart` için kırıldı; listeye tek satır (yerel dosya, ağ yok gerekçesiyle) eklendi, desen gevşetilmedi.
Android: Auto Backup anahtarı ve şifreli dosyaları ayrı geri yükleyip çözülemez dosya üretmesin diye plugin'in gerçek dosyaları (kaynaktan doğrulandı: veri `FlutterSecureStorage.xml`, sarılmış anahtar `FlutterSecureKeyStorage.xml`, yapılandırma yazma yolu `FlutterSecureStorageConfiguration:FlutterSecureStorage.xml` (`NamespacedConfigSource.java:35`; eski `FlutterSecureStorageConfiguration.xml` yalnız geri okuma, yine de dışlandı); `FlutterSecureStorageConfig.java`) ve `files/encrypted_takes/` yedekten çıkarıldı: `backup_rules.xml` ile `data_extraction_rules.xml` (cloud-backup + device-transfer); XML'i test doğrular.
Eşzamanlılık/dayanıklılık: tüm işlemler (put/read/delete/deleteAll/exportTo) tek süreç içi seri kuyruktan geçer (ilk anahtar üretimi, aynı id'ye eşzamanlı yazım, deleteAll↔put yarışı); geçici dosya adı benzersiz, hata/yarıda kalmada silinir; `delete(id)` o id'nin artık `.tmp` dosyalarını da siler. `SecureKeyStore` var ama bozuk (base64 değil / 32 bayt değil) anahtarda sessizce yeni anahtar ÜRETMEZ, `TakeStoreException(corrupt)` fırlatır. `exportTo` hedefin yanına geçici dosya yazıp rename eder; mevcut hedefi varsayılan olarak EZMEZ (`targetExists`), yalnız `overwrite: true` ile atomik değiştirir. Çok-süreçli kilit yok (tek uygulama süreci varsayımı).
1. Bilgi: ADR-005 bu bileti ertelemişti; kullanıcıya görünen bir değişiklik yok.
2. Delil: `test/ost_p0_08b_encrypted_store_test.dart` (gidiş-dönüş, "RIFF" yok, nonce farkı, bayt bozma, yanlış anahtar, silme, hepsini sil+anahtar, export, id güvenliği, politika regresyonu).
3. Güvenlik/maliyet: Ham ses düz metin olarak kalıcı dizine yazılmaz (geçici dosya da yalnız şifreli metin); 0 USD.
4. Geri dönüş: PR geri alınır ya da kullanılmaz; çağıran yok.
5. Kullanıcı: yok (henüz erişilemez).

## ADR-009 — Kendi kaydım (OST-024): düz geçici WAV; ömür, çökme sınırı ve dürüst metin
Tarih: 2026-12-02 · Durum: KABUL (kod ve metin aynı PR; cihaz doğrulaması H1'de: aşağıdaki "cihaz testi gerekir" maddeleri) · Numara: `design/ADR-008-veli-izni-akisi.md` kendi dizininde 008'i taşır; bu kayıt DECISIONS.md'nin devamı olarak 009.
Karar: "Kendi kaydımı dinle" açıkken tur, RAM'de tutulur ve tur özetlenince `getTemporaryDirectory()/own_recording/take-N.wav` olarak ŞİFRESİZ düz WAV yazılır. Şifreleme ve kalıcı saklama yoktur: kalıcı/şifreli saklama 2.x kapsamındadır (B7). ADR-005 (yalnız ephemeral) ve ADR-007 (şifreli take deposu, kullanılmıyor, kod silindi) bu kararla yerini alır / kapsam dışı kalır; eski metinleri değişmez.
Ömür (hepsi koddan): (1) sonraki tur başlayınca (`reset`), (2) tur hata/iptal olunca, (3) ders ekranı kapanınca (`dispose`), (4) uygulama ön plandan çıkınca: `RecorderBackgroundGuard` `paused`/`hidden`/`detached`'da siler, `inactive`'de (izin penceresi, bildirim perdesi) ve `resumed`'da silmez; bekçi ders ekranına KOŞULSUZ bağlıdır (ayar, kitle ya da bayrak koşulu yok), (5) artık dosya süpürmesi: uygulama açılışında (`main.dart`, tek çağrı, beklenmez, hata yutulur) ve her ders açılışında. Silme garantisi yazılırken gelen duraklamaya da uyar (`_generation`).
Çökme/zorla kapatma SINIRI: bu yollarda hiçbir silme çalışmaz. Garanti "bir sonraki uygulama açılışı"dır (ders açmak gerekmez) ve işletim sisteminin geçici alanı boşaltması. iOS'ta zorla kapatmada `detached` gelmeyebilir; garanti yine bir sonraki açılıştır. Açılış süpürmesi ile yeni bir turun yarışı yok sayılır (tek dizin silme; ders açıp mikrofonla bir tur bitirmek saniyeler sürer); yarış için ayrı koruma yazılmadı.
Yedek dışılığı (dayanak, cihazda DOĞRULANMADI → H1 C3-3): Android `getTemporaryDirectory()` = `getCacheDir()`; yedek kuralları (`backup_rules.xml`, `data_extraction_rules.xml`) yalnız `<exclude>` içerir, `<include>` yok; Android belgesi: "Auto Backup excludes files in directories returned by `getCacheDir()`" (https://developer.android.com/identity/data/autobackup, erişim 2026-12-02). iOS'ta `path_provider_foundation` (2.6.0) `getTemporaryDirectory()` için `NSCachesDirectory` (`Library/Caches`) kullanır (`tmp/` değil); bu dizinin yedek dışılığına dair Apple belgesi bu oturumda okunamadı (sayfa gövdesiz döndü): kullanıcı metni bu yüzden "yedeğe girmez" DEMEZ.
Tur sürerken arka plana gitme: ekran, çalışan turu arka planda durdurmaz (yalnız önizlemeyi iptal eder); `paused` gelince RAM tamponu ve varsa take silinir, tur geri dönüşte sürerse yalnız dönüşten sonraki ses yazılır ve sonuç ekranı turun kuyruğunu çalar. Gizlilik açısından güvenli yöndür; ürün kararı olarak kabul edildi, davranış H1'de C3-1'e eklenen adımla (tur sürerken arka plana al, geri dön, sonucu dinle) gözlenir. iOS'ta `paused`'da silme asenkrondur ve arka plan görevi yoktur: süreç dondurulursa dosya bir sonraki açılışa kalır (cihazda doğrulanmadı).
Beyan: Apple "Collect" yalnız cihaz dışına aktarımı sayar, yalnız cihazda işlenen veri toplanmış sayılmaz (https://developer.apple.com/app-store/app-privacy-details/, erişim 2026-12-02); Google Play: "Collect" = veriyi uygulamadan cihaz dışına iletmek, yalnız cihazda işlenen veri bildirilmez (https://support.google.com/googleplay/android-developer/answer/10787469, erişim 2026-12-02). Ses cihazdan çıkmadığı için beyan DEĞİŞMEZ (belgeye göre). Yedeğin Play'de "toplama" sayılıp sayılmadığı belgede geçmez: DOĞRULANMADI; HOLD-051 panel turunda App Privacy / Data Safety ile karşılaştırılır (ENGEL değil).
13–17 yaş: kural saf fonksiyondur (`ownRecordingCardFor`): 13 yaş altı kart görünmez, hiçbir bantta varsayılan açık değil, diğer bantlar bugünkü davranış (kart görünür, kapalı). Ürüne BAĞLANMADI; yaş kapısına bağlama OST-085'tedir.
Metin: üç kayıt metni, ana sayfa mikrofon metni ve iOS mikrofon izin metni (en kaynak + 14 dil) "oturum sonunda silinir" iddiasını bırakıp arka planı ve beklenmedik kapanışta bir sonraki açılışı söyler; dosyanın şifresiz ve geçici olduğunu söyler; rakam ve oran içermez. Yeni kimlikler eklendi, eski kimlikler tabloda kaldı.
1. Bilgi: ADR-005'in bilinen sınırları (b) "artık dosya sonraki ders açılışına kadar kalır" artık "sonraki uygulama açılışına kadar" olur; (c) bayrak silindiği için kalktı.
2. Delil: `test/ost_024_gecici_kayit_test.dart`, `test/ost_024_dogru_metin_test.dart`; S1 ile `test/b7_removal_guard_test.dart` ve `test/ost_p0_08_recording_retention_test.dart` "bağlı değil" iddiaları "bağlı + davranış" iddialarına çevrildi (Yönetim KABUL 2026-12-02).
3. Güvenlik/maliyet: ağ yolu, yeni bağımlılık, yeni yazma API'si yok (`dart:io` izin listesi değişmedi); 0 USD.
4. Geri dönüş: PR geri alınır; açılış süpürmesi ve bekçi bağı bağımsız commit'lerdir.
5. Kullanıcı: kendi turunu dinleyen kullanıcı; dosya uygulamadan çıkınca silinir, beklenmedik kapanışta bir sonraki açılışta silinir.
Cihaz testi gerekir (H1): C3-1 tur bitir, sonuç ekranında arka plana al, dizin boş (iOS: Library/Caches/own_recording; ayrıca tur sürerken arka plana al, geri dön, sonucu dinle); C3-2 zorla kapat, dosya durur, uygulamayı aç, derse girmeden dizin boş; C3-3 yedekte `own_recording` yok; C3-6 sonuç ekranında "Dinle" çalarken bildirim perdesi take'i SİLMEZ.
