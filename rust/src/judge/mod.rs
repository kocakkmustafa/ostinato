//! Pratik ekranının nota yargısı (OST-067 R5, O2-139): mikrofon örneklerinden işarete, "duyulamadı"
//! nedenine, tek ipucuna ve tek düzeltmeye. Dart `lib/app/practice/loop/` (`practice_judge`,
//! `hearing_hint`, `listen_try_fix`) ve `lib/app/practice/setup/` (oda düzeyi) ile aynı. Dart'a
//! yalnız nota yargısı açılır (`api::judge_practice_note`, O2-145); üründe kararı Dart verir. Saat
//! girdidir, hiçbir şey yazılmaz ve gönderilmez.
#![forbid(unsafe_code)]

pub mod capture;
pub mod fix;
pub mod hearing;
pub mod note;
