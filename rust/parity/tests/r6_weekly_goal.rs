//! R6 dilim 1 (OST-068): Dart `weekly_goal.dart` ↔ Rust `retention` eşitliği.
//!
//! TEK paylaşılan vektör dosyası `fixtures/weekly_goal.v1.json`; Dart tarafı
//! `test/weekly_goal_parity_vectors_test.dart` AYNI dosyaya karşı sınanır.
//! `ostinato_native` rlib üretmediği için modül `#[path]` ile BİREBİR dahil edilir.
#![allow(
    clippy::unwrap_used,
    clippy::expect_used,
    clippy::indexing_slicing,
    clippy::panic
)]

#[allow(dead_code, unused_imports)]
#[path = "../../src/retention/mod.rs"]
mod retention;

use std::path::Path;

use retention::{
    evaluate_weekly_goal, goal_for_week, practice_session_qualifies, GoalChange, LocalDay,
    PracticeEntry, WeekOutcome, WeeklyGoalRules,
};
use serde_json::{json, Value};

fn load_cases() -> Vec<Value> {
    let path = Path::new(env!("CARGO_MANIFEST_DIR")).join("fixtures/weekly_goal.v1.json");
    let text = std::fs::read_to_string(path).unwrap();
    let doc: Value = serde_json::from_str(&text).unwrap();
    assert_eq!(doc["version"], 1);
    doc["cases"].as_array().unwrap().clone()
}

fn day(v: &Value) -> LocalDay {
    LocalDay::parse(v.as_str().unwrap()).unwrap()
}

fn rules_of(v: &Value) -> WeeklyGoalRules {
    let mut r = WeeklyGoalRules::default();
    if let Some(n) = v["defaultSessionsPerWeek"].as_i64() {
        r.default_sessions_per_week = n;
    }
    if let Some(n) = v["initialFreezes"].as_i64() {
        r.initial_freezes = n;
    }
    if let Some(n) = v["metWeeksPerEarnedFreeze"].as_i64() {
        r.met_weeks_per_earned_freeze = n;
    }
    if let Some(n) = v["firstDayOfWeek"].as_i64() {
        r.first_day_of_week = n;
    }
    r
}

fn changes_of(v: &Value) -> Vec<GoalChange> {
    v.as_array()
        .map(|a| {
            a.iter()
                .map(|c| GoalChange {
                    from_day: day(&c["from"]),
                    sessions_per_week: c["sessionsPerWeek"].as_i64().unwrap(),
                })
                .collect()
        })
        .unwrap_or_default()
}

fn outcome_name(o: WeekOutcome) -> &'static str {
    match o {
        WeekOutcome::Inactive => "inactive",
        WeekOutcome::Met => "met",
        WeekOutcome::Frozen => "frozen",
        WeekOutcome::StreakEnded => "streakEnded",
        WeekOutcome::InProgress => "inProgress",
    }
}

fn run(case: &Value) -> Value {
    let i = &case["input"];
    match case["fn"].as_str().unwrap() {
        "evaluate" => {
            let entries: Vec<PracticeEntry> = i["entries"]
                .as_array()
                .unwrap()
                .iter()
                .map(|e| {
                    PracticeEntry::from_ids(
                        e["day"].as_str().unwrap(),
                        e["kind"].as_str().unwrap(),
                        e["course"].as_str().unwrap(),
                    )
                    .unwrap()
                })
                .collect();
            let s = evaluate_weekly_goal(
                &entries,
                day(&i["today"]),
                &changes_of(&i["goalChanges"]),
                &rules_of(&i["rules"]),
            );
            json!({
                "weekStart": s.week_start.to_iso(),
                "goal": s.goal,
                "practiceDays": s.practice_days,
                "restDaysCredited": s.rest_days_credited,
                "credit": s.credit(),
                "currentWeekMet": s.current_week_met(),
                "practicedWeekdays": s.practiced_weekdays.iter().collect::<Vec<_>>(),
                "todayPracticed": s.today_practiced(),
                "daysLeftInWeek": s.days_left_in_week(),
                "streakActive": s.streak_active,
                "streakWeeks": s.streak_weeks,
                "freezesLeft": s.freezes_left,
                "metWeeksUntilNextFreeze": s.met_weeks_until_next_freeze,
                "weeks": s.weeks.iter().map(|w| json!({
                    "start": w.start.to_iso(),
                    "goal": w.goal,
                    "practiceDays": w.practice_days,
                    "restDaysCredited": w.rest_days_credited,
                    "outcome": outcome_name(w.outcome),
                })).collect::<Vec<_>>(),
            })
        }
        "week_start" => {
            let r = rules_of(&i["rules"]);
            json!({ "weekStart": r.week_start_of(day(&i["day"])).to_iso() })
        }
        "goal_for_week" => json!({
            "goal": goal_for_week(
                day(&i["weekStart"]),
                &changes_of(&i["goalChanges"]),
                &rules_of(&i["rules"]),
            )
        }),
        "qualifies" => json!({
            "qualifies": practice_session_qualifies(
                i["activeMs"].as_i64().unwrap(),
                i["heardEvents"].as_i64().unwrap(),
            )
        }),
        "is_valid_goal" => json!({
            "valid": WeeklyGoalRules::default().is_valid_goal(i["sessions"].as_i64().unwrap())
        }),
        "day_parse" => match LocalDay::parse(i["value"].as_str().unwrap()) {
            Ok(d) => json!({
                "ok": true,
                "iso": d.to_iso(),
                "epochDay": d.epoch_day(),
                "weekday": d.weekday(),
            }),
            Err(_) => json!({ "ok": false }),
        },
        "entry_parse" => {
            match PracticeEntry::from_ids(
                i["day"].as_str().unwrap(),
                i["kind"].as_str().unwrap(),
                i["course"].as_str().unwrap(),
            ) {
                Ok(e) => json!({
                    "ok": true,
                    "isPractice": e.is_practice(),
                    "day": e.day.to_iso(),
                }),
                Err(_) => json!({ "ok": false }),
            }
        }
        other => panic!("unknown fn {other}"),
    }
}

#[test]
fn weekly_goal_vectors_have_exact_case_counts_with_unique_ids() {
    let cases = load_cases();
    assert_eq!(cases.len(), 90, "total cases");
    let mut per_fn = std::collections::BTreeMap::new();
    for c in &cases {
        *per_fn.entry(c["fn"].as_str().unwrap()).or_insert(0usize) += 1;
    }
    let want = std::collections::BTreeMap::from([
        ("day_parse", 26usize),
        ("entry_parse", 19),
        ("evaluate", 25),
        ("goal_for_week", 3),
        ("is_valid_goal", 11),
        ("qualifies", 3),
        ("week_start", 3),
    ]);
    assert_eq!(per_fn, want, "cases per fn");
    let mut ids: Vec<&str> = cases.iter().map(|c| c["id"].as_str().unwrap()).collect();
    ids.sort_unstable();
    ids.dedup();
    assert_eq!(ids.len(), cases.len());
}

#[test]
fn weekly_goal_rust_matches_shared_vectors() {
    let mut failures = Vec::new();
    for case in load_cases() {
        let got = run(&case);
        if got != case["expect"] {
            failures.push(format!(
                "{} ({}): got {got} want {}",
                case["id"], case["name"], case["expect"]
            ));
        }
    }
    assert!(failures.is_empty(), "{}", failures.join("\n"));
}

#[test]
fn week_summary_met_agrees_with_the_outcome_in_every_vector() {
    let mut met = 0usize;
    let mut other = 0usize;
    for case in load_cases().iter().filter(|c| c["fn"] == "evaluate") {
        let i = &case["input"];
        let entries: Vec<PracticeEntry> = i["entries"]
            .as_array()
            .unwrap()
            .iter()
            .map(|e| {
                PracticeEntry::from_ids(
                    e["day"].as_str().unwrap(),
                    e["kind"].as_str().unwrap(),
                    e["course"].as_str().unwrap(),
                )
                .unwrap()
            })
            .collect();
        let status = evaluate_weekly_goal(
            &entries,
            day(&i["today"]),
            &changes_of(&i["goalChanges"]),
            &rules_of(&i["rules"]),
        );
        for w in &status.weeks {
            assert_eq!(w.credit(), w.practice_days + w.rest_days_credited);
            assert_eq!(w.met(), w.outcome == WeekOutcome::Met, "{}", case["id"]);
            if w.met() {
                met += 1;
            } else {
                other += 1;
            }
        }
    }
    assert!(
        met > 0 && other > 0,
        "both sides must occur: {met} / {other}"
    );
}
