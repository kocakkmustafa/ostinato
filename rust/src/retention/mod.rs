//! Tutma: haftalık hedef saf mantığı (OST-068 R6 dilim 1).
//!
//! Dart `lib/app/retention/weekly_goal.dart` portu. Saf Rust, bağımlılıksız;
//! saat YOK (yerel takvim günü girdidir). Dart'a açılmaz (`api` dışında).

mod weekly_goal;

pub use weekly_goal::{
    evaluate_weekly_goal, goal_for_week, practice_session_qualifies, GoalChange, LocalDay,
    PracticeCourse, PracticeEntry, PracticeEntryKind, WeekOutcome, WeekSummary, WeeklyGoalError,
    WeeklyGoalRules, WeeklyGoalStatus, MIN_HEARD_PRACTICE_EVENTS, MIN_MEASURED_PRACTICE_MS,
};
