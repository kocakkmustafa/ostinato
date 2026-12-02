# Hasat verisine bağlı 6 kapı — emekli kaydı ve sentetik fikstür (OST-117)

**Karar:** Orchestration H-9 (2026-12-02), dayanak DEN-MH-31 ve H-6(5). Bu kapılar `~/motion-harvest/ostinato` altındaki
eğitmen videosu türevi landmark verisini okuyordu. O veri depoya, CI'a ve "türetilmiş özet" olarak da girmez
(üçüncü taraf video türevi; hak durumu açık). Kapı kodu SİLİNMEDİ. Bugünkü biçimiyle (gerçek veriye bağlı) CI dışıdır;
mantıkları `tools/harvest_source.py`nin ürettiği SENTETİK fikstürle (tohumlu sayılar; video, kimlik, gerçek kare YOK)
CI'da koşar ve her biri bilinen bir sabotajda kırmızı yanar (`tools/test_harvest_source.py`).

**Kip:** `OSTINATO_HARVEST=auto|real|synthetic`. Varsayılan `auto`: gerçek arşiv bu makinede erişilebilirse GERÇEK
(yerel doğrulama, eskisi gibi), yoksa SENTETİK. Her kapı çıktısının başında hangi kipte koştuğunu yazar.
Sentetik kip "gerçek karelerde sınandı" demek değildir: sayıların gerçek veriyle uyumu cihaz günü işidir (OST-074).

| # | Kapı (run_gates.sh adı) | Betik | Koruduğu şey | Sentetik kipte ne sınanır | Gerçek veriyle kalan (cihaz günü / yerel arşiv) | Özellik |
|---|---|---|---|---|---|---|
| 1 | canlı yüzey sözleşmesi | `gen_posture_contract.py --check` | `assets/config/posture-contract.json` (eğitmen bandı, tolerans, cue eşiği) artefaktlarla eşit | depodan türeyen alanlar (tolerans, cue eşiği, eğitmen sayısı, şablon) varlıkla BİREBİR; bant yapısal olarak sağlam (0 ≤ alt ≤ üst ≤ cue eşiği); türetici mantığı bilinen bandı buluyor | `bandLowDeg`/`bandHighDeg` sayılarının gerçek hold-penceresi medyanlarıyla eşitliği | kamera kurulum dersi (gitar) · ses/piyano 2.x |
| 2 | gözlem işareti sözleşmesi | `validate_observation_cues.py` | gözlem işaretinin 7 yapısal şartı; şart 6/6b (içeride sus, dışarıda görün; referansı kuran pencerelerde 0 ateşleme) | aynı mantık: bölünme + sıfır ateşleme + ateşleyen/ susan kare var | gerçek eğitmen karelerinde yanlış-pozitif oranı | kamera kurulum dersi (gitar) · ses/piyano 2.x |
| 3 | pozitif-ikiz denetimi | `positive_twin_audit.py` | her "yokluk" iddiasının konuşan bir ikizi var | ikiz çiftlerinin hepsi (yalnız ilki hasat verisine bağlıydı) | yok (ilk çift gerçek karede) | duruş/gözlem işareti + ses kapıları |
| 4 | uçtan-uca oturum (3 çalgı) | `verify_end_to_end_session.py` | postür → ses faz zinciri | oturum zinciri (oturur → çalar) sentetik hold-penceresi karelerinde | gerçek eğitmen duruşunda zincir | duruş fazı (gitar kurulum) · ses/piyano 2.x |
| 5 | fixture envanteri | `fixture_check.py` | ruleset metrikleri arkasında çalışan motor var | 9 poz metriği sentetik tam-alan taramasında hesaplanabiliyor | gerçek karede dağılım | duruş ruleset'i |
| 6 | replay (3 çalgı) | `replay_check.py` | her fazın giriş koşulu ateşlenebiliyor (ölü faz yok), sessizlikte kapı açık değil | tam-alan taramada her faz ateşleniyor | gerçek akışta ateşleme oranı | duruş ruleset'i |

Sabotaj sınıfları (`harvest_source.SABOTAGES`, hepsi `test_harvest_source.py`de): `hold_over_threshold`, `never_over_threshold`,
`no_hold_windows`, `shifted_band` (sözleşme/gözlem/ikiz/uçtan-uca kapıları) ve `empty_frames` (fixture envanteri + replay: boş fikstür
yeşil sayılmaz; replay'de eskiden "fixture yok" rc 0 ile geçiyordu, OST-117 gözden geçirmesiyle rc 1 oldu).

Ek: MUT-A (`gate_mutation_test.py`) tabanında gözlem kapısı var; kapı sentetik kipte yeşil olunca MUT-A tabanı da yeşildir.

**Kapı ↔ özellik** sütunu OST-117 okumasından çıkarıldı (Kılavuz §4 K1 kapsamı: "iki kurulum dersinde kamera"; ses/piyano kursları 2.x). Kesin eşleme Yönetim'in doğrulamasındadır.
