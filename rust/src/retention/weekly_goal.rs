//! Haftalık hedef ve haftalık seri (Dart `weekly_goal.dart` birebir portu).
//!
//! Kurallar (Dart belgesiyle aynı):
//! - Oturum = en az bir geçerli girdisi olan yerel takvim günü; aynı gündeki
//!   birden çok girdi bir sayılır. Varsayılan hedef haftada 3 oturum.
//! - Seri, hedefi tutturan ardışık haftaları sayar; ilk tutan haftada başlar.
//! - Aktif seri 2 dondurmayla başlar; hedefin altında biten hafta otomatik bir
//!   dondurma harcar (seri sürer ama büyümez); dondurma kalmazsa seri biter.
//!   Seride her 5. tutan hafta bir dondurma ekler.
//! - Ses kursu: dinlenme günü seriyi bozmaz; pratik günü olmayan her dinlenme
//!   günü haftanın hedefine `hedef - 1`e kadar sayılır.
//! - Süren hafta erken tutturulabilir ama bitmeden kaçırılmış sayılmaz.
//!
//! Saf: G/Ç yok, saat yok; çağıran yerel günü verir.

use std::collections::{BTreeMap, BTreeSet};

/// Dart `LocalDay`: saat dilimsiz takvim günü (epoch günü olarak tutulur).
#[derive(Debug, Clone, Copy, PartialEq, Eq, PartialOrd, Ord, Hash)]
pub struct LocalDay(i64);

/// Ayrıştırma hataları (Dart `FormatException`).
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum WeeklyGoalError {
    InvalidDay,
    UnknownCourse,
    UnknownKind,
    RestDayNotVoice,
}

/// Gregoryen (y, m, d) → epoch günü (Hinnant `days_from_civil`).
fn days_from_civil(y: i64, m: i64, d: i64) -> i64 {
    let y = if m <= 2 { y - 1 } else { y };
    let era = y.div_euclid(400);
    let yoe = y.rem_euclid(400);
    let mp = (m + 9) % 12;
    let doy = (153 * mp + 2) / 5 + d - 1;
    let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy;
    era * 146_097 + doe - 719_468
}

/// Epoch günü → Gregoryen (y, m, d) (Hinnant `civil_from_days`).
fn civil_from_days(z: i64) -> (i64, i64, i64) {
    let z = z + 719_468;
    let era = z.div_euclid(146_097);
    let doe = z.rem_euclid(146_097);
    let yoe = (doe - doe / 1460 + doe / 36_524 - doe / 146_096) / 365;
    let doy = doe - (365 * yoe + yoe / 4 - yoe / 100);
    let mp = (5 * doy + 2) / 153;
    let d = doy - (153 * mp + 2) / 5 + 1;
    let m = if mp < 10 { mp + 3 } else { mp - 9 };
    let y = yoe + era * 400 + i64::from(m <= 2);
    (y, m, d)
}

impl LocalDay {
    pub fn from_epoch_day(epoch_day: i64) -> Self {
        Self(epoch_day)
    }

    /// Sıkı `YYYY-MM-DD` (4+2+2 ASCII rakam, geçerli takvim günü).
    pub fn parse(value: &str) -> Result<Self, WeeklyGoalError> {
        let mut parts = value.split('-');
        let (Some(y), Some(m), Some(d), None) =
            (parts.next(), parts.next(), parts.next(), parts.next())
        else {
            return Err(WeeklyGoalError::InvalidDay);
        };
        let digits = |s: &str, len: usize| s.len() == len && s.bytes().all(|b| b.is_ascii_digit());
        if !digits(y, 4) || !digits(m, 2) || !digits(d, 2) {
            return Err(WeeklyGoalError::InvalidDay);
        }
        let num = |s: &str| s.parse::<i64>().map_err(|_| WeeklyGoalError::InvalidDay);
        let (y, m, d) = (num(y)?, num(m)?, num(d)?);
        let epoch = days_from_civil(y, m, d);
        // Dart: ayrıştırılan gün geri yazılınca aynı değilse (31 Şubat vb.) reddedilir.
        if civil_from_days(epoch) != (y, m, d) {
            return Err(WeeklyGoalError::InvalidDay);
        }
        Ok(Self(epoch))
    }

    pub fn epoch_day(self) -> i64 {
        self.0
    }

    /// ISO haftaiçi: Pazartesi = 1 … Pazar = 7 (epoch günü 0 = Perşembe).
    pub fn weekday(self) -> i64 {
        (self.0 + 3).rem_euclid(7) + 1
    }

    pub fn add_days(self, days: i64) -> Self {
        Self(self.0 + days)
    }

    pub fn to_iso(self) -> String {
        let (y, m, d) = civil_from_days(self.0);
        format!("{y:04}-{m:02}-{d:02}")
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum PracticeCourse {
    Guitar,
    Bass,
    Ukulele,
    Piano,
    Voice,
    Ear,
    Other,
}

impl PracticeCourse {
    pub fn from_id(id: &str) -> Result<Self, WeeklyGoalError> {
        match id {
            "guitar" => Ok(Self::Guitar),
            "bass" => Ok(Self::Bass),
            "ukulele" => Ok(Self::Ukulele),
            "piano" => Ok(Self::Piano),
            "voice" => Ok(Self::Voice),
            "ear" => Ok(Self::Ear),
            "other" => Ok(Self::Other),
            _ => Err(WeeklyGoalError::UnknownCourse),
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum PracticeEntryKind {
    MeasuredSession,
    LessonPractice,
    OffApp,
    VoiceRestDay,
}

impl PracticeEntryKind {
    pub fn from_id(id: &str) -> Result<Self, WeeklyGoalError> {
        match id {
            "measured" => Ok(Self::MeasuredSession),
            "lesson" => Ok(Self::LessonPractice),
            "off_app" => Ok(Self::OffApp),
            "voice_rest" => Ok(Self::VoiceRestDay),
            _ => Err(WeeklyGoalError::UnknownKind),
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct PracticeEntry {
    pub day: LocalDay,
    pub kind: PracticeEntryKind,
    pub course: PracticeCourse,
}

impl PracticeEntry {
    pub fn is_practice(&self) -> bool {
        self.kind != PracticeEntryKind::VoiceRestDay
    }

    /// Dart `PracticeEntry.fromJson` doğrulaması (kimliklerden).
    pub fn from_ids(day: &str, kind: &str, course: &str) -> Result<Self, WeeklyGoalError> {
        let kind = PracticeEntryKind::from_id(kind)?;
        let course = PracticeCourse::from_id(course)?;
        if kind == PracticeEntryKind::VoiceRestDay && course != PracticeCourse::Voice {
            return Err(WeeklyGoalError::RestDayNotVoice);
        }
        Ok(Self {
            day: LocalDay::parse(day)?,
            kind,
            course,
        })
    }
}

/// Hedef, `from_day`ı içeren haftadan itibaren geçerlidir.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct GoalChange {
    pub from_day: LocalDay,
    pub sessions_per_week: i64,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct WeeklyGoalRules {
    pub default_sessions_per_week: i64,
    pub min_sessions_per_week: i64,
    pub max_sessions_per_week: i64,
    pub initial_freezes: i64,
    pub met_weeks_per_earned_freeze: i64,
    /// ISO haftaiçi, 1 = Pazartesi … 7 = Pazar.
    pub first_day_of_week: i64,
}

impl Default for WeeklyGoalRules {
    fn default() -> Self {
        Self {
            default_sessions_per_week: 3,
            min_sessions_per_week: 1,
            max_sessions_per_week: 7,
            initial_freezes: 2,
            met_weeks_per_earned_freeze: 5,
            first_day_of_week: 1,
        }
    }
}

impl WeeklyGoalRules {
    pub fn is_valid_goal(&self, sessions: i64) -> bool {
        sessions >= self.min_sessions_per_week && sessions <= self.max_sessions_per_week
    }

    pub fn week_start_of(&self, day: LocalDay) -> LocalDay {
        day.add_days(-(day.weekday() - self.first_day_of_week).rem_euclid(7))
    }
}

/// Ölçülü pratik oturumu sayılması için en az dinleme süresi (ms).
pub const MIN_MEASURED_PRACTICE_MS: i64 = 60_000;
/// Ve en az bir duyulan olay.
pub const MIN_HEARD_PRACTICE_EVENTS: i64 = 1;

/// Ölçülü pratik oturumu sayılır mı (süre ms olarak verilir).
pub fn practice_session_qualifies(active_ms: i64, heard_events: i64) -> bool {
    active_ms >= MIN_MEASURED_PRACTICE_MS && heard_events >= MIN_HEARD_PRACTICE_EVENTS
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum WeekOutcome {
    /// İlk tutan haftadan önce ya da seri bittikten sonra.
    Inactive,
    Met,
    /// Hedefin altında; dondurma seriyi korudu.
    Frozen,
    /// Hedefin altında, dondurma yok; seri burada bitti.
    StreakEnded,
    /// Süren hafta, henüz tutmadı.
    InProgress,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct WeekSummary {
    pub start: LocalDay,
    pub goal: i64,
    pub practice_days: i64,
    pub rest_days_credited: i64,
    pub outcome: WeekOutcome,
}

impl WeekSummary {
    pub fn credit(&self) -> i64 {
        self.practice_days + self.rest_days_credited
    }
    pub fn met(&self) -> bool {
        self.credit() >= self.goal
    }
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct WeeklyGoalStatus {
    pub today: LocalDay,
    pub week_start: LocalDay,
    pub goal: i64,
    pub practice_days: i64,
    pub rest_days_credited: i64,
    /// Haftabaşından 0–6 sapmalar (artan).
    pub practiced_weekdays: BTreeSet<i64>,
    pub streak_active: bool,
    pub streak_weeks: i64,
    pub freezes_left: i64,
    pub met_weeks_until_next_freeze: i64,
    /// İlk girdili haftadan bu haftaya (eskiden yeniye).
    pub weeks: Vec<WeekSummary>,
}

impl WeeklyGoalStatus {
    pub fn credit(&self) -> i64 {
        self.practice_days + self.rest_days_credited
    }
    pub fn current_week_met(&self) -> bool {
        self.credit() >= self.goal
    }
    pub fn days_left_in_week(&self) -> i64 {
        7 - (self.today.epoch_day() - self.week_start.epoch_day())
    }
    pub fn today_practiced(&self) -> bool {
        self.practiced_weekdays
            .contains(&(self.today.epoch_day() - self.week_start.epoch_day()))
    }
}

pub fn goal_for_week(week_start: LocalDay, changes: &[GoalChange], rules: &WeeklyGoalRules) -> i64 {
    let mut goal = rules.default_sessions_per_week;
    let mut at = -(1_i64 << 40);
    for change in changes {
        let from = rules.week_start_of(change.from_day).epoch_day();
        // Eşitlikte sonraki kayıt kazanır: haftadaki son değişiklik kalır.
        if from <= week_start.epoch_day() && from >= at {
            at = from;
            goal = change.sessions_per_week;
        }
    }
    goal
}

pub fn evaluate_weekly_goal(
    entries: &[PracticeEntry],
    today: LocalDay,
    goal_changes: &[GoalChange],
    rules: &WeeklyGoalRules,
) -> WeeklyGoalStatus {
    let current_week = rules.week_start_of(today);
    let mut practice: BTreeMap<i64, BTreeSet<i64>> = BTreeMap::new();
    let mut rest: BTreeMap<i64, BTreeSet<i64>> = BTreeMap::new();
    let mut first_week: Option<i64> = None;
    for entry in entries {
        // Bugünden sonraki girdiler (saat değişimi) gününü bekler.
        if entry.day.epoch_day() > today.epoch_day() {
            continue;
        }
        let week = rules.week_start_of(entry.day).epoch_day();
        let bucket = if entry.is_practice() {
            &mut practice
        } else {
            &mut rest
        };
        bucket
            .entry(week)
            .or_default()
            .insert(entry.day.epoch_day());
        first_week = Some(first_week.map_or(week, |f| f.min(week)));
    }

    // (hedef, pratik günü, kredili dinlenme günü, tuttu mu)
    let summarize = |week: i64| -> (i64, i64, i64, bool) {
        let goal = goal_for_week(LocalDay::from_epoch_day(week), goal_changes, rules);
        let days = practice.get(&week);
        let practice_count = days.map_or(0, |s| s.len() as i64);
        let rest_only = rest.get(&week).map_or(0, |r| {
            r.iter()
                .filter(|d| !days.is_some_and(|p| p.contains(d)))
                .count() as i64
        });
        let credited = rest_only.clamp(0, if goal > 0 { goal - 1 } else { 0 });
        (
            goal,
            practice_count,
            credited,
            practice_count + credited >= goal,
        )
    };

    let mut active = false;
    let mut streak = 0_i64;
    let mut freezes = rules.initial_freezes;
    let mut weeks: Vec<WeekSummary> = Vec::new();

    if let Some(first) = first_week {
        let mut week = first;
        while week <= current_week.epoch_day() {
            let is_current = week == current_week.epoch_day();
            let (goal, practice_days, rest_days_credited, met) = summarize(week);
            let outcome = if met {
                if !active {
                    active = true;
                    streak = 0;
                    freezes = rules.initial_freezes;
                }
                streak += 1;
                if rules.met_weeks_per_earned_freeze > 0
                    && streak % rules.met_weeks_per_earned_freeze == 0
                {
                    freezes += 1;
                }
                WeekOutcome::Met
            } else if is_current {
                WeekOutcome::InProgress
            } else if !active {
                WeekOutcome::Inactive
            } else if freezes > 0 {
                freezes -= 1;
                WeekOutcome::Frozen
            } else {
                active = false;
                streak = 0;
                WeekOutcome::StreakEnded
            };
            weeks.push(WeekSummary {
                start: LocalDay::from_epoch_day(week),
                goal,
                practice_days,
                rest_days_credited,
                outcome,
            });
            week += 7;
        }
    }

    let (goal, practice_days, rest_days_credited) = match weeks.last() {
        Some(w) if w.start == current_week => (w.goal, w.practice_days, w.rest_days_credited),
        _ => {
            let (g, p, r, _) = summarize(current_week.epoch_day());
            (g, p, r)
        }
    };
    let practiced_weekdays = practice
        .get(&current_week.epoch_day())
        .map(|s| s.iter().map(|d| d - current_week.epoch_day()).collect())
        .unwrap_or_default();
    let every = rules.met_weeks_per_earned_freeze;
    let streak_now = if active { streak } else { 0 };
    WeeklyGoalStatus {
        today,
        week_start: current_week,
        goal,
        practice_days,
        rest_days_credited,
        practiced_weekdays,
        streak_active: active,
        streak_weeks: streak_now,
        freezes_left: if active {
            freezes
        } else {
            rules.initial_freezes
        },
        met_weeks_until_next_freeze: if every <= 0 {
            0
        } else {
            every - streak_now % every
        },
        weeks,
    }
}
