//! Seviye motoru (OST-068 R6, O2-142): katalog, açılma durumu ve bölüm bölüm geçilen sınav.
//!
//! Dart `v1_course_catalog.dart`, `v1_practice_catalog.dart`, `practice_progress_store.dart` ve
//! `test_flow_store.dart`'ın saf kurallarının portu. Saf mantık:
//! dosya, ağ, saat yok; Dart'a AÇILMAZ, ürün koduna bağlanmaz.
//!
//! * [`catalog`]: dersler → birimler, her birimin kapısı ve bir dersin bu sürümde nasıl çalıştığı;
//! * [`state`]: öğrencinin kayıtlarından açık birimler, ders durumları ve sıradaki ders;
//! * [`test_parts`]: sınav bölümlerinin birleşmesi ve onlardan çıkan geçiş.
#![forbid(unsafe_code)]

pub mod catalog;
pub mod state;
pub mod test_parts;
