//! Ders biçimi (OST-068 R6, O2-140): v1 ders dosyasının Dart ile aynı kabul kümesi ve aynı ret
//! nedeniyle okunması. Saf mantık: dosya, ağ, saat yok; Dart'a AÇILMAZ, ürün koduna bağlanmaz.
//!
//! * [`json`]: çekirdeğin katı JSON okuyucusu;
//! * [`envelope`]: çekirdeğin ders zarfı ve müzik uzantısı (dosyanın bugünkü yolu);
//! * [`v1`]: v1 ders kuralları (`lib/app/curriculum/v1_lesson.dart`);
//! * [`check`]: okunan derslerin yazım denetimi (O2-141; Dart ikizi yok).
//!
//! Üç giriş: [`v1::V1Lesson::decode`] (düz dosya, bugünkü yol), [`v1::V1Lesson::decode_envelope`]
//! (zarf biçimindeki dosya) ve [`v1::V1Lesson::from_json`] (zarftan önceki eski yol).
#![forbid(unsafe_code)]

pub mod check;
pub mod envelope;
pub mod json;
pub mod v1;
