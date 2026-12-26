//! Mikrofonun hâli: canlı şerit ve kurulum kartı (Dart `HearingMonitor`, `practice_judge.dart`), art
//! arda "duyulamadı"nın tek ipucu (`hearing_hint.dart`), oda düzeyi (`setup_audio_controller.dart`,
//! `latency_calibration.dart`). Eşikler arayüz tetikleridir, doğruluk iddiası değildir; hiçbiri bir
//! notanın işaretini değiştirmez.

use std::collections::VecDeque;
use std::f64::consts::LN_10;

use super::note::NoteJudgement;
use crate::dsp::attack_locator::dart_max;
use crate::dsp::onset::dart_cmp;
use crate::practice::{HearingReason, PracticeEvent, PracticeMark};

/// İpucunun seçildiği son duyulmayan nota sayısı.
pub const HINT_WINDOW: usize = 8;
/// Bir neden, notaların en az bu payındaysa baskındır; bundan az notada hiçbir şey baskın değildir.
const DOMINANT_SHARE: f64 = 0.5;
const MIN_NOTES: usize = 2;
/// Son net sonuçtan beri bu kadar belirsiz sonuç başka bir yol önerir (yol haritası, O2-116 S14).
const UNCLEAR_FOR_ANOTHER_WAY: u64 = 2;
/// Art arda bu kadar sonuçsuz nota (sessizlik dâhil) kurulum kartını açar.
const SILENT_FOR_SETUP_CARD: u64 = 3;
/// Bundan kısa nota ya da komşuya boşluk "kısa/sık" sayılır.
const SHORT_NOTE_MS: f64 = 150.0;
/// Mikrofonun bir şey duyduğu sayılması için oda düzeyinin üstünde gereken pay.
const DEAF_MARGIN_DB: f64 = 6.0;
/// Bunun altı "hiç ses gelmedi" demektir (Dart `HeardCause.silenceDb`); hafif gürültü sestir.
const SILENCE_DB: f64 = -100.0;
/// Kurulumda "tel duyuldu" için oda düzeyinin üstünde gereken pay.
pub const HEARD_ABOVE_FLOOR_DB: f64 = 12.0;

/// Bir parçanın düzeyi, dBFS (Dart `chunkLevelDb`; [`super::capture::rms_db`]'den alt sınırı ve
/// işlem sırası farklıdır).
#[must_use]
pub fn chunk_level_db(x: &[f64]) -> f64 {
    if x.is_empty() {
        return -120.0;
    }
    let e = x.iter().fold(0.0, |e, v| e + v * v);
    20.0 * dart_max((e / x.len() as f64).sqrt(), 1e-6).ln() / LN_10
}

/// Parça düzeylerinin üst ortancası; parça yoksa `empty` (kurulum −120, pratik −70).
#[must_use]
pub fn median_level_db(levels: &[f64], empty: f64) -> f64 {
    let mut s = levels.to_vec();
    s.sort_by(dart_cmp);
    s.get(s.len() / 2).copied().unwrap_or(empty)
}

/// Öğrencinin sözcükleriyle oda düzeyi (Dart `RoomNoise`).
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum RoomNoise {
    Quiet,
    Some,
    Loud,
}

impl RoomNoise {
    /// Dart `roomNoiseFor`.
    #[must_use]
    pub fn of(floor_db: f64) -> Self {
        if floor_db > -45.0 {
            Self::Loud
        } else if floor_db > -55.0 {
            Self::Some
        } else {
            Self::Quiet
        }
    }

    /// Dart `enum.name`.
    #[must_use]
    pub fn name(self) -> &'static str {
        match self {
            Self::Quiet => "quiet",
            Self::Some => "some",
            Self::Loud => "loud",
        }
    }
}

/// Canlı mikrofon şeridi.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum MicStripState {
    Silent,
    Hearing,
    Unclear,
}

impl MicStripState {
    /// Dart `enum.name`.
    #[must_use]
    pub fn name(self) -> &'static str {
        match self {
            Self::Silent => "silent",
            Self::Hearing => "hearing",
            Self::Unclear => "unclear",
        }
    }
}

/// Duyulmayan bir nota, ipucunun gördüğü hâliyle.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct HearingObservation {
    pub reason: HearingReason,
    /// Nota şimdiki tempoda kısa ya da komşusuna çok yakın.
    pub short: bool,
}

/// Dart `isShortNote`: süre ya da önceki/sonraki olaya boşluk 150 ms'nin altında. Tempo sıfır ya da
/// altıysa "kısa değil".
#[must_use]
pub fn is_short_note(event: &PracticeEvent, events: &[PracticeEvent], bpm: f64) -> bool {
    if bpm <= 0.0 {
        return false;
    }
    let ms = |beats: f64| beats * 60_000.0 / bpm;
    let i = event.index;
    let prev = i.checked_sub(1).and_then(|i| events.get(i));
    let next = i.checked_add(1).and_then(|i| events.get(i));
    let mut shortest = ms(event.duration_beats);
    for gap in [
        prev.map(|p| event.start_beat - p.start_beat),
        next.map(|n| n.start_beat - event.start_beat),
    ]
    .into_iter()
    .flatten()
    {
        // Dart `a < b ? a : b`.
        shortest = if shortest < ms(gap) {
            shortest
        } else {
            ms(gap)
        };
    }
    shortest < SHORT_NOTE_MS
}

/// Mikrofon şeridi ve kurulum kartının durumu (Dart `HearingMonitor`).
#[derive(Debug, Clone)]
pub struct HearingMonitor {
    unclear_hold_us: i64,
    setup_card_snooze_us: i64,
    pub room_floor_db: Option<f64>,
    level_db: f64,
    peak_level_db: Option<f64>,
    unclear_at_us: Option<i64>,
    snoozed_until_us: Option<i64>,
    consecutive_unheard: u64,
    /// Son net sonuçtan beri belirsizler; sessizlik ne sayılır ne sayımı sıfırlar.
    unclear_since_clear: u64,
    judged: u64,
    unheard: u64,
    card_due: bool,
    recent: VecDeque<HearingObservation>,
}

impl Default for HearingMonitor {
    fn default() -> Self {
        Self::new(1_500_000, 300_000_000)
    }
}

impl HearingMonitor {
    #[must_use]
    pub fn new(unclear_hold_us: i64, setup_card_snooze_us: i64) -> Self {
        Self {
            unclear_hold_us,
            setup_card_snooze_us,
            room_floor_db: None,
            level_db: -160.0,
            peak_level_db: None,
            unclear_at_us: None,
            snoozed_until_us: None,
            consecutive_unheard: 0,
            unclear_since_clear: 0,
            judged: 0,
            unheard: 0,
            card_due: false,
            recent: VecDeque::new(),
        }
    }

    #[must_use]
    pub fn setup_card_due(&self) -> bool {
        self.card_due
    }

    #[must_use]
    pub fn consecutive_unheard(&self) -> u64 {
        self.consecutive_unheard
    }

    /// Oda düzeyi bilindikten sonraki en yüksek düzey.
    #[must_use]
    pub fn peak_level_db(&self) -> Option<f64> {
        self.peak_level_db
    }

    /// Son [`HINT_WINDOW`] duyulmayan nota, eskiden yeniye (atlananlar yok).
    #[must_use]
    pub fn recent_unheard(&self) -> Vec<HearingObservation> {
        self.recent.iter().copied().collect()
    }

    /// Süzülmüş girişin düzeyi (dBFS).
    pub fn observe_level(&mut self, db: f64) {
        self.level_db = db;
        if self.room_floor_db.is_some() && self.peak_level_db.is_none_or(|peak| db > peak) {
            self.peak_level_db = Some(db);
        }
    }

    #[must_use]
    pub fn state(&self, now_us: i64) -> MicStripState {
        if self.level_db < self.room_floor_db.unwrap_or(-60.0) + DEAF_MARGIN_DB {
            return MicStripState::Silent;
        }
        match self.unclear_at_us {
            Some(at) if now_us.wrapping_sub(at) <= self.unclear_hold_us => MicStripState::Unclear,
            _ => MicStripState::Hearing,
        }
    }

    /// Şeridin yüksekliği, 0..=1 (−80 … −20 dBFS). Sayı olmayan düzeyde 1 (Dart `clamp` NaN'ı en
    /// büyük sayar).
    #[must_use]
    pub fn meter(&self) -> f64 {
        let v = (self.level_db + 80.0) / 60.0;
        if v.is_nan() {
            1.0
        } else {
            v.clamp(0.0, 1.0)
        }
    }

    /// Bir yargıyı işler. `short` yalnız ipucunu besler, kartı açmaz.
    pub fn observe(&mut self, j: &NoteJudgement, now_us: i64, short: bool) {
        match j.mark {
            PracticeMark::Pending => return,
            PracticeMark::CouldNotHear => {
                if matches!(
                    j.reason,
                    Some(HearingReason::Unclear | HearingReason::TooLoud)
                ) {
                    self.unclear_at_us = Some(now_us);
                }
                let reason = j.reason.unwrap_or(HearingReason::Unclear);
                if reason == HearingReason::Skipped {
                    return;
                }
                self.recent.push_back(HearingObservation { reason, short });
                if self.recent.len() > HINT_WINDOW {
                    self.recent.pop_front();
                }
                self.consecutive_unheard += 1;
                if reason != HearingReason::NoAttack {
                    self.unclear_since_clear += 1;
                }
                self.unheard += 1;
            }
            PracticeMark::Correct | PracticeMark::DifferentNote => {
                self.consecutive_unheard = 0;
                self.unclear_since_clear = 0;
            }
        }
        self.judged += 1;
        let snoozed = self.snoozed_until_us.is_some_and(|until| now_us < until);
        let often = self.judged >= 8 && self.unheard as f64 / self.judged as f64 > 0.25;
        if !snoozed
            && (self.unclear_since_clear >= UNCLEAR_FOR_ANOTHER_WAY
                || self.consecutive_unheard >= SILENT_FOR_SETUP_CARD
                || often)
        {
            self.card_due = true;
        }
    }

    pub fn dismiss_setup_card(&mut self, now_us: i64) {
        self.card_due = false;
        self.recent.clear();
        self.consecutive_unheard = 0;
        self.unclear_since_clear = 0;
        self.snoozed_until_us = Some(now_us.wrapping_add(self.setup_card_snooze_us));
    }
}

/// Duyulmayan notaların tek ipucu (Dart `HearingHint`).
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum HearingHint {
    Permission,
    MicMode,
    HeadsetMic,
    MicSilent,
    TooClose,
    AppSound,
    NoisyRoom,
    ShortNotes,
    TooFar,
    General,
}

/// İpucunun düğmesi (Dart `HearingHintAction`).
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum HearingHintAction {
    None,
    OpenSettings,
    OpenSetup,
}

/// İpucunun okuduğu her şey (Dart `HearingHintInput`).
#[derive(Debug, Clone, Default)]
pub struct HearingHintInput {
    pub permission_denied: bool,
    pub recent: Vec<HearingObservation>,
    /// Ön sayımdaki oda düzeyi ve ondan sonraki en yüksek düzey (dBFS).
    pub floor_db: Option<f64>,
    pub peak_level_db: Option<f64>,
    /// Ölçünün şimdiye kadarki en yüksek düzeyi (dBFS); ölçülmediyse `None`.
    pub loudest_in_line_db: Option<f64>,
    /// Oda: `None` bilinmiyor, `Some(true)` gürültülü. Uygulama [`RoomNoise::Some`]'ı da gürültülü
    /// sayar; yalnız [`RoomNoise::Quiet`] `Some(false)` olur.
    pub noisy: Option<bool>,
    pub headset_input: bool,
    /// iOS Ses Yalıtımı açık.
    pub voice_isolation: bool,
}

impl HearingHint {
    /// Dart `selectHearingHint`: ilk uyan kazanır.
    #[must_use]
    pub fn select(input: &HearingHintInput) -> Self {
        use HearingReason as Why;
        let recent = &input.recent;
        let dominant = |has: &dyn Fn(&HearingObservation) -> bool| {
            recent.len() >= MIN_NOTES
                && recent.iter().filter(|o| has(o)).count() as f64
                    >= recent.len() as f64 * DOMINANT_SHARE
        };
        let mic_silent = input.loudest_in_line_db.is_some_and(|db| db < SILENCE_DB);
        // Yalnız oda duyuldu: uygulama sesi ya da kısa nota adı verilmez.
        let only_room = matches!((input.floor_db, input.peak_level_db),
            (Some(floor), Some(peak)) if floor < SILENCE_DB || peak < floor + DEAF_MARGIN_DB);
        if input.permission_denied {
            Self::Permission
        } else if input.voice_isolation
            && dominant(&|o| matches!(o.reason, Why::NoAttack | Why::TooQuiet | Why::Unclear))
        {
            Self::MicMode
        } else if input.headset_input {
            Self::HeadsetMic
        } else if mic_silent {
            Self::MicSilent
        } else if dominant(&|o| o.reason == Why::TooLoud) {
            Self::TooClose
        } else if !only_room && dominant(&|o| o.reason == Why::AppPlayback) {
            Self::AppSound
        } else if input.noisy == Some(true) && dominant(&|o| o.reason == Why::Unclear) {
            Self::NoisyRoom
        } else if !only_room && dominant(&|o| o.short) {
            Self::ShortNotes
        } else if input.noisy == Some(false)
            && dominant(&|o| matches!(o.reason, Why::NoAttack | Why::TooQuiet))
        {
            Self::TooFar
        } else {
            Self::General
        }
    }

    /// Dart `hearingHintAction`.
    #[must_use]
    pub fn action(self) -> HearingHintAction {
        match self {
            Self::Permission => HearingHintAction::OpenSettings,
            Self::MicSilent | Self::NoisyRoom => HearingHintAction::OpenSetup,
            _ => HearingHintAction::None,
        }
    }

    /// Dart `enum.name`.
    #[must_use]
    pub fn name(self) -> &'static str {
        match self {
            Self::Permission => "permission",
            Self::MicMode => "micMode",
            Self::HeadsetMic => "headsetMic",
            Self::MicSilent => "micSilent",
            Self::TooClose => "tooClose",
            Self::AppSound => "appSound",
            Self::NoisyRoom => "noisyRoom",
            Self::ShortNotes => "shortNotes",
            Self::TooFar => "tooFar",
            Self::General => "general",
        }
    }
}
