//! `practice_marks.dart`: bir beklenen notanın durumu ve "duyulamadı" nedeni.

/// Ekranda ve sonuçta bir notanın durumu (sözleşme §5).
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum PracticeMark {
    Pending,
    Correct,
    DifferentNote,
    CouldNotHear,
}

impl PracticeMark {
    pub const ALL: [PracticeMark; 4] = [
        PracticeMark::Pending,
        PracticeMark::Correct,
        PracticeMark::DifferentNote,
        PracticeMark::CouldNotHear,
    ];

    /// Dart `enum.name`.
    pub fn name(self) -> &'static str {
        match self {
            PracticeMark::Pending => "pending",
            PracticeMark::Correct => "correct",
            PracticeMark::DifferentNote => "differentNote",
            PracticeMark::CouldNotHear => "couldNotHear",
        }
    }

    pub fn from_name(name: &str) -> Option<PracticeMark> {
        PracticeMark::ALL.into_iter().find(|m| m.name() == name)
    }
}

/// Bir notanın neden "duyulamadı"ya düştüğü.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum HearingReason {
    NoAttack,
    TooQuiet,
    TooLoud,
    Unclear,
    AppPlayback,
    Skipped,
}

impl HearingReason {
    pub const ALL: [HearingReason; 6] = [
        HearingReason::NoAttack,
        HearingReason::TooQuiet,
        HearingReason::TooLoud,
        HearingReason::Unclear,
        HearingReason::AppPlayback,
        HearingReason::Skipped,
    ];

    /// Dart `enum.name`.
    pub fn name(self) -> &'static str {
        match self {
            HearingReason::NoAttack => "noAttack",
            HearingReason::TooQuiet => "tooQuiet",
            HearingReason::TooLoud => "tooLoud",
            HearingReason::Unclear => "unclear",
            HearingReason::AppPlayback => "appPlayback",
            HearingReason::Skipped => "skipped",
        }
    }

    pub fn from_name(name: &str) -> Option<HearingReason> {
        HearingReason::ALL.into_iter().find(|r| r.name() == name)
    }
}
