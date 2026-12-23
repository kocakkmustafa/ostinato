//! Pratik ekranının nota yargısı (OST-067 R5, O2-139): mikrofon örneklerinden işarete, "duyulamadı"
//! nedenine, tek ipucuna ve tek düzeltmeye. Dart `lib/app/practice/loop/` (`practice_judge`,
//! `hearing_hint`, `listen_try_fix`) ve `lib/app/practice/setup/` (oda düzeyi) ile aynı. Dart'a
//! AÇILMAZ, ürün koduna bağlanmaz; saat girdidir, hiçbir şey yazılmaz ve gönderilmez.
#![forbid(unsafe_code)]

pub mod capture;
pub mod fix;
pub mod hearing;
pub mod note;
