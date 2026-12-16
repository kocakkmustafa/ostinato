# Ekran × durum tablosu (YENİ-32)

Makine okunur kaynak: `ekran-durum-tablosu.v1.json`; kapı: `tools/test_screen_state_table.py` (aday kümesi `test/generated/screen_candidates.json`, `tools/gen_screen_candidates.py`; üyelik kanıtı `test/reachable_screens_test.dart`).

Hücre: `dosya:satır` (durumun çizildiği yer) · `YOK — gerekçe` · `EKSİK — ne`. Çevrimdışı: yalnız üyelik ekranı ağa çıkar; diğerleri salt yerel.

Tanım: **menü derinliği** = kök yüzeyden ayar/gezinme menüsüyle ulaşılan (`kök`/`menü`) ekranların kökten adım sayısı; tavan 3. **Görev akışı derinliği** = bir derse/akışa girdikten sonraki adımlar (`akış`: kurulum kontrolü → canlı → gözden geçirme, sonuç, kamera/ayna, test akışı); gerçek derinlik yazılır, tavan yok, bilgi olarak raporlanır. Derinlik elle yazılmaz: `yol`dan türetilir (kapı yazılı değeri sınar). Akış ekranının yolu `akışBaşlangıçları` (Lesson, Reader, Practice) ekranından geçmeli; üst ekranın derinliği +1 olmalı.

| Ekran | Tür | Menü derinliği | Görev akışı derinliği | Yol |
|---|---|---|---|---|
| OnboardingScreen | kök | 0 | - | Onboarding |
| LibraryScreen | kök | 0 | - | Library |
| StageHomeScreen | kök | 0 | - | StageHome |
| FirstThreeMinutesScreen | kök | 0 | - | FirstThreeMinutes |
| SettingsScreen | menü | 1 | - | Library > Settings |
| MicrophoneHealthScreen | menü | 2 | - | Library > Settings > Mic health |
| TunerScreen | menü | 1 | - | Library > Tuner |
| InstrumentScreenRoute | menü | 1 | - | Library > Instrument |
| CourseScreenRoute | menü | 2 | - | Library > Instrument > Course |
| LessonScoredScreenRoute | menü | 3 | - | Library > Instrument > Course > Lesson |
| LessonDemoScreenRoute | menü | 3 | - | Library > Instrument > Course > Lesson |
| LessonLockedScreenRoute | menü | 3 | - | Library > Instrument > Course > Lesson |
| V1PracticeListScreen | menü | 1 | - | Library > ear course |
| V1LessonReaderScreen | menü | 2 | - | Library > ear course > Reader |
| DrillScreen | menü | 3 | - | Library > ear course > Reader > Drill |
| GuitarNoteObservationScreen | menü | 2 | - | Library > Instrument > Note observation |
| SetupWizardScreen | menü | 3 | - | Library > Instrument > list > Setup |
| PracticeLoopScreen | menü | 3 | - | Library > Instrument > list > Practice |
| OstinatoMembershipPage | menü | 2 | - | Library > Settings > Membership |
| SetupCheckScreenRoute | akış | - | 4 | Library > Instrument > Course > Lesson > Setup check |
| LiveScreenRoute | akış | - | 5 | Library > Instrument > Course > Lesson > Setup check > Live |
| ReviewScreenRoute | akış | - | 6 | Library > Instrument > Course > Lesson > Setup check > Live > Review |
| PracticeResultScreen | akış | - | 4 | Library > Instrument > list > Practice > Result |
| CameraHoldScreen | akış | - | 4 | Library > Instrument > list > Reader > Camera hold |
| MirrorHoldScreen | akış | - | 4 | Library > Instrument > list > Reader > Mirror hold |
| TestFlowScreen | akış | - | 3 | Library > ear course > Reader > Test flow |
| SelfCheckPart | akış | - | 4 | Library > ear course > Reader > Test flow > Self-check |

Durum hücreleri için JSON dosyasına bakın (27 ekran × 4 durum).
