# Ekran × durum tablosu (YENİ-32)

Makine okunur kaynak: `ekran-durum-tablosu.v1.json`; kapı: `tools/test_screen_state_table.py` (aday kümesi `test/generated/screen_candidates.json`, `tools/gen_screen_candidates.py`; üyelik kanıtı `test/reachable_screens_test.dart`).

Hücre: `dosya:satır` (durumun çizildiği yer) · `YOK — gerekçe` · `EKSİK — ne`. Çevrimdışı: yalnız üyelik ekranı ağa çıkar; diğerleri salt yerel.

Menü ≤3 kuralı menü/kök ekranlarına uygulanır; akış ekranı girişi ≤3 (Yönetim kararı, 2026-12-13). Menü derinliği: `menü`/`kök` ekranlar kökten ≤3 dokunuş. `akış` (kurulum kontrolü, canlı, değerlendirme, sonuç, kamera/ayna, test akışı) bir menü ekranından ≤3 dokunuşla başlar; ardındaki adımlar görev akışıdır (derinlik sütunu bilgi içindir).

| Ekran | Tür | Derinlik | Yol |
|---|---|---|---|
| OnboardingScreen | kök | 0 | kök |
| LibraryScreen | kök | 0 | kök |
| StageHomeScreen | kök | 0 | kök |
| FirstThreeMinutesScreen | kök | 0 | kök |
| SettingsScreen | menü | 1 | Library > Settings |
| MicrophoneHealthScreen | menü | 2 | Library > Settings > Mic health |
| TunerScreen | menü | 1 | Library > Tuner |
| InstrumentScreenRoute | menü | 1 | Library > Instrument |
| CourseScreenRoute | menü | 2 | Library > Instrument > Course |
| LessonScoredScreenRoute | menü | 3 | ... > Course > Lesson |
| LessonDemoScreenRoute | menü | 3 | ... > Course > Lesson |
| LessonLockedScreenRoute | menü | 3 | ... > Course > Lesson |
| V1PracticeListScreen | menü | 1 | Library > ear course |
| V1LessonReaderScreen | menü | 2 | Library > ear course > Reader |
| DrillScreen | menü | 3 | Library > ear course > Reader > Drill |
| GuitarNoteObservationScreen | menü | 2 | Library > Instrument > Note observation |
| SetupWizardScreen | menü | 3 | Library > Instrument > list > Setup |
| PracticeLoopScreen | menü | 3 | Library > Instrument > list > Practice |
| OstinatoMembershipPage | menü | 2 | Library > Settings > Membership (ölçülmedi: giriş account_connection.dart:85 membershipPageBuilder) |
| SetupCheckScreenRoute | akış | 4 | ders (3) > Setup check |
| LiveScreenRoute | akış | 5 | ders (3) > Setup check > Live |
| ReviewScreenRoute | akış | 6 | ders (3) > ... > Review |
| PracticeResultScreen | akış | 4 | Practice (3) > Result |
| CameraHoldScreen | akış | 3 | Reader (2) > Camera hold |
| MirrorHoldScreen | akış | 3 | Reader (2) > Mirror hold |
| TestFlowScreen | akış | 3 | Reader (2) > Test flow |
| SelfCheckPart | akış | 3 | Test flow parçası (aynı rota) |

Durum hücreleri için JSON dosyasına bakın (27 ekran × 4 durum).
