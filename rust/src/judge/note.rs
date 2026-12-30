//! Bir beklenen notanın yargısı ve dinleme penceresi (Dart `judgeNote`, `NoteWindow`, `waitStageOf`;
//! `practice_judge.dart`). Denetimlerin sırası sonucun parçasıdır; kuşku her zaman "duyulamadı"dır.

use crate::dsp::attack_locator::{dart_max, AttackLocator};
use crate::dsp::neural_onset::neural_attacks;
use crate::dsp::note_evaluator::{round_i64, NoteError};
use crate::dsp::note_verifier::{
    NoteVerdict, NoteVerdictReason, NoteVerifier, NoteVerifierConfig, VerifyRequest,
};
use crate::practice::{EventKind, HearingReason, PracticeMark};

/// Sabit inceleme değerleri (Dart `JudgeConfig`). Dart'taki `levelAboveFloorDb` hiçbir yerde
/// okunmaz; burada yoktur (doğrulayıcının kendi 6 dB'i geçerlidir).
#[derive(Debug, Clone, Copy, PartialEq)]
pub struct JudgeConfig {
    /// Beklenen anın çevresinde saldırı aranan aralık.
    pub early_ms: i64,
    pub late_ms: i64,
    /// Aralık, komşu notaya olan boşluğun bu payını geçmez.
    pub max_share_of_gap: f64,
    pub skip_after_onset_ms: i64,
    pub analysis_ms: i64,
    pub min_analysis_ms: i64,
    pub margin_ms: i64,
    pub clip_peak: f64,
}

impl Default for JudgeConfig {
    fn default() -> Self {
        Self {
            early_ms: 160,
            late_ms: 260,
            max_share_of_gap: 0.5,
            skip_after_onset_ms: 80,
            analysis_ms: 320,
            min_analysis_ms: 120,
            margin_ms: 40,
            clip_peak: 0.98,
        }
    }
}

/// Bir yargı işinin girdileri (Dart `NoteJudgeRequest`).
#[derive(Debug, Clone, Copy)]
pub struct NoteJudgeRequest<'a> {
    pub samples: &'a [f64],
    pub sample_rate: i64,
    pub kind: EventKind,
    pub expected_midi: Option<i64>,
    /// Beklenen saldırı ve arama aralığı (örnek).
    pub expected_index: i64,
    pub search_from: i64,
    pub search_to: i64,
    pub analysis_ms: i64,
    pub room_floor_db: Option<f64>,
    /// Uygulamanın sesi duyuluyordu: yargı verilmez.
    pub playback: bool,
    /// Aralığın bir kısmı kaydedilmedi: boşluğun kenarı saldırıya benzer, yargı verilmez.
    pub incomplete: bool,
    pub config: JudgeConfig,
}

/// Dart `NoteJudgement`.
#[derive(Debug, Clone, Copy, PartialEq)]
pub struct NoteJudgement {
    pub mark: PracticeMark,
    pub reason: Option<HearingReason>,
    pub attack_index: Option<i64>,
    pub observed_midi: Option<i64>,
    pub cents_from_expected: Option<f64>,
}

impl NoteJudgement {
    fn unheard(reason: HearingReason, attack_index: Option<i64>) -> Self {
        Self {
            mark: PracticeMark::CouldNotHear,
            reason: Some(reason),
            attack_index,
            observed_midi: None,
            cents_from_expected: None,
        }
    }
}

/// `ms` süresinin örnek sayısı.
fn span(ms: i64, sample_rate: i64) -> Result<i64, NoteError> {
    round_i64(ms.wrapping_mul(sample_rate) as f64 / 1000.0)
}

/// Two detectors this close together mean one and the same start.
const SAME_START_MS: i64 = 50;

/// Dart `noteAttacks`: the trained detector says which pitch notes begin; where
/// the rule of `AttackLocator` hears the same start, its place is kept.
fn note_attacks(samples: &[f64], rate: i64, kind: EventKind) -> Result<Vec<i64>, NoteError> {
    let rule = AttackLocator::default().attacks(samples, rate, None, None)?;
    if kind != EventKind::Pitch {
        return Ok(rule);
    }
    let near = span(SAME_START_MS, rate)?.unsigned_abs();
    let mut found: Vec<i64> = neural_attacks(samples, rate)?
        .into_iter()
        .map(|n| {
            rule.iter()
                .copied()
                .filter(|r| r.abs_diff(n) <= near)
                .min_by_key(|r| r.abs_diff(n))
                .unwrap_or(n)
        })
        .collect();
    found.sort_unstable();
    found.dedup();
    Ok(found)
}

/// Dart `judgeNote`.
///
/// # Errors
/// Saldırı bulucunun ya da doğrulayıcının reddettiği girdi (geçersiz hız, nota, sonlu olmayan ses).
pub fn judge_note(r: &NoteJudgeRequest) -> Result<NoteJudgement, NoteError> {
    let c = &r.config;
    if r.playback {
        return Ok(NoteJudgement::unheard(HearingReason::AppPlayback, None));
    }
    if r.incomplete {
        // "Saldırı yok" değil: çalınıp çalınmadığı bilinmiyor.
        return Ok(NoteJudgement::unheard(HearingReason::Unclear, None));
    }
    let rate = r.sample_rate;
    let n = r.samples.len() as i64;
    let skip = span(c.skip_after_onset_ms, rate)?;
    let min_analysis_ms = c.min_analysis_ms.min(r.analysis_ms);
    let needed = skip.wrapping_add(span(min_analysis_ms, rate)?);
    let attacks = note_attacks(r.samples, rate, r.kind)?;
    // Beklenen ana en yakın saldırı; eşit uzaklıkta ilki.
    let attack = attacks
        .into_iter()
        .filter(|a| (r.search_from..=r.search_to).contains(a) && n - a >= needed)
        .min_by_key(|a| a.abs_diff(r.expected_index));
    let Some(attack) = attack else {
        return Ok(NoteJudgement::unheard(HearingReason::NoAttack, None));
    };
    if r.kind == EventKind::Onset {
        return Ok(NoteJudgement {
            mark: PracticeMark::Correct,
            reason: None,
            attack_index: Some(attack),
            observed_midi: None,
            cents_from_expected: None,
        });
    }
    let (EventKind::Pitch, Some(expected_midi)) = (r.kind, r.expected_midi) else {
        return Ok(NoteJudgement::unheard(HearingReason::Unclear, Some(attack)));
    };
    let config = NoteVerifierConfig {
        analysis_ms: r.analysis_ms,
        min_analysis_ms,
        ..NoteVerifierConfig::default()
    };
    let v = NoteVerifier::new(config, 440.0).verify(
        r.samples,
        &VerifyRequest {
            sample_rate: rate,
            expected_midi,
            onset_index: Some(attack),
            room_floor_db: r.room_floor_db,
            tuning_offset_cents: 0.0,
            absolute_start_sample: None,
        },
        None,
    )?;
    let mark = match v.verdict {
        NoteVerdict::Correct => PracticeMark::Correct,
        NoteVerdict::DifferentNote => PracticeMark::DifferentNote,
        NoteVerdict::CouldNotHear => {
            let end = attack
                .wrapping_add(skip)
                .wrapping_add(span(r.analysis_ms, rate)?);
            let peak = r
                .samples
                .iter()
                .take(usize::try_from(end.max(0)).unwrap_or(usize::MAX))
                .skip(attack as usize)
                .fold(0.0, |m, v| dart_max(m, v.abs()));
            let reason = if peak >= c.clip_peak {
                HearingReason::TooLoud
            } else if v.reason == NoteVerdictReason::TooQuiet {
                HearingReason::TooQuiet
            } else {
                HearingReason::Unclear
            };
            return Ok(NoteJudgement {
                observed_midi: v.observed_midi,
                ..NoteJudgement::unheard(reason, Some(attack))
            });
        }
    };
    Ok(NoteJudgement {
        mark,
        reason: None,
        attack_index: Some(attack),
        observed_midi: v.observed_midi,
        cents_from_expected: v.cents_from_expected,
    })
}

/// Akış kipinde bir notanın yakalama saatindeki aralıkları (Dart `NoteWindow`).
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct NoteWindow {
    pub expected_us: i64,
    pub search_from_us: i64,
    pub search_to_us: i64,
    pub analysis_ms: i64,
    pub ready_at_us: i64,
}

impl NoteWindow {
    /// `prev_gap_us` / `next_gap_us`: komşu notalara uzaklık.
    ///
    /// # Errors
    /// Boşluk payı sonlu değilse.
    pub fn for_note(
        expected_us: i64,
        duration_us: i64,
        prev_gap_us: Option<i64>,
        next_gap_us: Option<i64>,
        c: &JudgeConfig,
    ) -> Result<Self, NoteError> {
        let capped = |ms: i64, gap: Option<i64>| {
            let us = ms.wrapping_mul(1000);
            Ok::<i64, NoteError>(match gap {
                None => us,
                Some(gap) => us.min(round_i64(gap as f64 * c.max_share_of_gap)?),
            })
        };
        let early = capped(c.early_ms, prev_gap_us)?;
        let late = capped(c.late_ms, next_gap_us)?;
        // İnceleme notanın içinde kalır: süre eksi saldırı atlaması.
        let inside = (duration_us / 1000).wrapping_sub(c.skip_after_onset_ms);
        let analysis_ms = c.min_analysis_ms.max(c.analysis_ms.min(inside));
        let after = c
            .skip_after_onset_ms
            .wrapping_add(analysis_ms)
            .wrapping_add(c.margin_ms);
        let search_to_us = expected_us.wrapping_add(late);
        Ok(Self {
            expected_us,
            search_from_us: expected_us.wrapping_sub(early),
            search_to_us,
            analysis_ms,
            ready_at_us: search_to_us.wrapping_add(after.wrapping_mul(1000)),
        })
    }
}

/// "Beni bekle" basamağı: 4 s sonra ipucu, 8 s sonra Geç/Dinle.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum WaitStage {
    Listening,
    Hint,
    Actions,
}

impl WaitStage {
    #[must_use]
    pub fn of(waited_us: i64) -> Self {
        match waited_us {
            8_000_000.. => Self::Actions,
            4_000_000.. => Self::Hint,
            _ => Self::Listening,
        }
    }

    /// Dart `enum.name`.
    #[must_use]
    pub fn name(self) -> &'static str {
        match self {
            Self::Listening => "listening",
            Self::Hint => "hint",
            Self::Actions => "actions",
        }
    }
}
