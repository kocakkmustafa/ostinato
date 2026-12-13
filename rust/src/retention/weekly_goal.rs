//! Haftalık hedef ve haftalık seri (Dart `weekly_goal.dart` birebir portu).
//!
//! KIRMIZI ISKELET: işlevler `todo!()`; yeşil commit'te doldurulur.
#![allow(clippy::todo, unused_variables)]

use std::collections::BTreeSet;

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

impl LocalDay {
    pub fn from_epoch_day(epoch_day: i64) -> Self {
        Self(epoch_day)
    }
    /// Sıkı `YYYY-MM-DD`.
    pub fn parse(value: &str) -> Result<Self, WeeklyGoalError> {
        todo!()
    }
    pub fn epoch_day(self) -> i64 {
        self.0
    }
    /// ISO haftaiçi: Pazartesi = 1 … Pazar = 7.
    pub fn weekday(self) -> i64 {
        todo!()
    }
    pub fn add_days(self, days: i64) -> Self {
        Self(self.0 + days)
    }
    pub fn to_iso(self) -> String {
        todo!()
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
        todo!()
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
        todo!()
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
        todo!()
    }
}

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
        todo!()
    }
    pub fn week_start_of(&self, day: LocalDay) -> LocalDay {
        todo!()
    }
}

pub const MIN_MEASURED_PRACTICE_MS: i64 = 60_000;
pub const MIN_HEARD_PRACTICE_EVENTS: i64 = 1;

/// Ölçülü pratik oturumu sayılır mı (süre ms olarak verilir).
pub fn practice_session_qualifies(active_ms: i64, heard_events: i64) -> bool {
    todo!()
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum WeekOutcome {
    Inactive,
    Met,
    Frozen,
    StreakEnded,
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
    todo!()
}

pub fn evaluate_weekly_goal(
    entries: &[PracticeEntry],
    today: LocalDay,
    goal_changes: &[GoalChange],
    rules: &WeeklyGoalRules,
) -> WeeklyGoalStatus {
    todo!()
}
