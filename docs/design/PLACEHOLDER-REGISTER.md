# Placeholder kaydı (ÜRETİLİR — elle düzenleme)

`python3 tools/gen_placeholder_register.py` ile üretilir. Kaynak: `lib/**/*.dart`taki `PLACEHOLDER(kategori): ... — unblocked by: ...` işaretleri + `assets/content/library.json`daki `locked`/`demoOnly` dersler. Bu dosyayı ELLE DÜZENLEME — kaynağı düzenle, betiği koş.

**Toplam: 8 kalem.**

## asset — görsel/foto (0)

_Kayıtlı kalem yok._

## copy — metin (0)

_Kayıtlı kalem yok._

## data — içerik/ölçüm (6)

- **`lib/app/screens/lesson_demo_screen.dart:247`**
  yalnız statik kayıtlı referans aralığı. Kamera kapalıdır; kullanıcıya ait ölçüm veya imleyici yoktur. unblocked by: motion_core'daki StandardJoints.leftElbow/ rightElbow CameraPostureAdapter'a bağlanıp gerçek zamanlı bir açı üretilince (canlı kamera pratiği kaldırıldı, OST-074). closedPaths: none-known user-surface: demo-live-gap-note
- **`library.json: guitar.foundations.arms`**
  You see the range the teachers we recorded occupy for elbows and forearms, next to a figure of your own trunk. What you do NOT see is your own elbow angle: there is no live elbow measurement in this build, which is also why the arms in that figure are drawn as dashed lines and carry no joint dots. And even with it you would not get a mark, because there is nothing honest to mark you against. unblocked by: A measurement that separates style from mistake on this joint chain — e.g. a harvest where takes are labelled by teaching intent, so agreement can be computed within intent rather than across it.
- **`library.json: guitar.foundations.foot_support`**
  Nothing below your hips is measured. Our posture reference is built from upper-body landmarks only, because guitar teaching footage is filmed waist-up — knees and ankles are usually not in frame at all. Without leg landmarks we cannot tell a footstool from a crossed leg. unblocked by: gerekçenin kendisi (yukarıdaki cümle eksik ölçümün adını taşır)
- **`library.json: guitar.foundations.open_chords`**
  Chord recognition was proven on synthetic audio (8/8 chords, zero false judgements) — and as of 2026-08-19 it has also been measured on real guitar recordings, three independent takes, 34 real chord samples. The result was not good: 15.3% accuracy on the triad chords this course actually teaches, far short of the 90% we would need before grading you on it. The gap is not a mystery: most misses are the engine correctly refusing rather than guessing on a harder signal than this drill asks for (a professional's rhythmic comping, not the single held chord you would strum and sustain), and the rest split between a couple of specific chord pairs it confuses. We won't grade you against a measurement that keeps failing on real playing, however well we understand why it fails. unblocked by: gerekçenin kendisi (yukarıdaki cümle eksik ölçümün adını taşır)
- **`library.json: guitar.foundations.strum_timing`**
  Blocked twice over, and either block alone would be enough. First: a strum is one gesture that produces six near-simultaneous note attacks, and the step that maps those attacks onto a single chord event does not exist. Second: even with that step built, we have no teacher data on how far off the beat counts as a mistake for strumming — so there would be nothing to compare you against. We will not open this on a number we invented. unblocked by: gerekçenin kendisi (yukarıdaki cümle eksik ölçümün adını taşır)
- **`library.json: guitar.foundations.chords_beyond_eight`**
  This course teaches eight open chords, and the engine now refuses anything else by name. It did not always. Until 2026-08-04 a played Bb came back as 'Dm' in 28 of 29 windows — confidently — because the engine was only allowed to consider the eight chords of the drill, so the nearest of the eight always won. It now also weighs chords outside the drill and refuses when the winner is not one this lesson teaches. Opening a lesson on the other chords would mean grading you against a recogniser we have not measured on them. unblocked by: gerekçenin kendisi (yukarıdaki cümle eksik ölçümün adını taşır)

## flow — kapalı adım (2)

- **`lib/app/screens/onboarding_screen.dart:40`**
  yaş bandı / vasi onayı (O4) — bu akışta YOK. unblocked by: çocuk rejiminin tasarlanıp tasarlanmayacağına dair kurucu kararı; karar "evet" olursa kapı BURAYA girer (karşılamadan sonra, kütüphaneden önce), çünkü akışı durdurabilecek tek nokta burasıdır. source-only: adım AKIŞTA HİÇ YOK — var olmayan bir adımın kullanıcı cümlesi de olamaz; çocuk rejimi tasarlanırsa yüzey O ZAMAN doğar. closedPaths: none-known
- **`lib/app/screens/settings_screen.dart:32`**
  çocuk rejimi (ayrı akış/izin/UI) bu ekranda YOK — unblocked by: kurucu ürün kararı (tasarlanıp tasarlanmayacağı bile henüz KARARLAŞTIRILMADI, bu yüzden burada bir toggle/iskele de YOK — var olmayan bir karara sahte bir yer tutucu inşa etmek kendisi bir taklit olurdu). source-only: ekranda çocuk rejimine dair kullanıcı cümlesi YOK ve olmamalı — olmayan bir rejimi anlatmak onu varmış gibi gösterirdi. closedPaths: none-known / Canlı çalgı cümlesi — SAYI ve ADLAR `library.json`dan TÜRER. / Elle yazılmış bir "üç çalgı" cümlesi, dördüncüsü eklendiği gün sessizce / yanlış olur ve hiçbir test kırılmaz (O-068).
