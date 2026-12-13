// OST-068 R6 slice 1: the Dart weekly-goal rules must give the expected output
// on every case of the ONE shared vector file that the Rust port
// (rust/parity/tests/r6_weekly_goal.rs) is also tested against.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/retention/weekly_goal.dart';

const _fixture = 'rust/parity/fixtures/weekly_goal.v1.json';

WeeklyGoalRules _rules(Map<String, dynamic>? m) => m == null
    ? const WeeklyGoalRules()
    : WeeklyGoalRules(
        defaultSessionsPerWeek: m['defaultSessionsPerWeek'] as int? ?? 3,
        initialFreezes: m['initialFreezes'] as int? ?? 2,
        metWeeksPerEarnedFreeze: m['metWeeksPerEarnedFreeze'] as int? ?? 5,
        firstDayOfWeek: m['firstDayOfWeek'] as int? ?? DateTime.monday,
      );

List<GoalChange> _changes(Object? raw) => [
  for (final c in (raw as List? ?? const []))
    GoalChange.fromJson(Map<String, dynamic>.from(c as Map)),
];

Object? _run(String fn, Map<String, dynamic> i) {
  switch (fn) {
    case 'evaluate':
      final s = evaluateWeeklyGoal(
        entries: [
          for (final e in i['entries'] as List)
            PracticeEntry.fromJson(Map<String, dynamic>.from(e as Map)),
        ],
        today: LocalDay.parse(i['today'] as String),
        goalChanges: _changes(i['goalChanges']),
        rules: _rules(i['rules'] as Map<String, dynamic>?),
      );
      return {
        'weekStart': s.weekStart.toIso(),
        'goal': s.goal,
        'practiceDays': s.practiceDays,
        'restDaysCredited': s.restDaysCredited,
        'credit': s.credit,
        'currentWeekMet': s.currentWeekMet,
        'practicedWeekdays': s.practicedWeekdays.toList()..sort(),
        'todayPracticed': s.todayPracticed,
        'daysLeftInWeek': s.daysLeftInWeek,
        'streakActive': s.streakActive,
        'streakWeeks': s.streakWeeks,
        'freezesLeft': s.freezesLeft,
        'metWeeksUntilNextFreeze': s.metWeeksUntilNextFreeze,
        'weeks': [
          for (final w in s.weeks)
            {
              'start': w.start.toIso(),
              'goal': w.goal,
              'practiceDays': w.practiceDays,
              'restDaysCredited': w.restDaysCredited,
              'outcome': w.outcome.name,
            },
        ],
      };
    case 'week_start':
      return {
        'weekStart': _rules(
          i['rules'] as Map<String, dynamic>?,
        ).weekStartOf(LocalDay.parse(i['day'] as String)).toIso(),
      };
    case 'goal_for_week':
      return {
        'goal': goalForWeek(
          LocalDay.parse(i['weekStart'] as String),
          _changes(i['goalChanges']),
          _rules(i['rules'] as Map<String, dynamic>?),
        ),
      };
    case 'qualifies':
      return {
        'qualifies': practiceSessionQualifies(
          MeasuredPracticeSession(
            course: PracticeCourse.guitar,
            activeDuration: Duration(milliseconds: i['activeMs'] as int),
            heardEvents: i['heardEvents'] as int,
          ),
        ),
      };
    case 'is_valid_goal':
      return {
        'valid': const WeeklyGoalRules().isValidGoal(i['sessions'] as int),
      };
    case 'day_parse':
      try {
        final d = LocalDay.parse(i['value'] as String);
        return {
          'ok': true,
          'iso': d.toIso(),
          'epochDay': d.epochDay,
          'weekday': d.weekday,
        };
      } on FormatException {
        return {'ok': false};
      }
    case 'entry_parse':
      try {
        final e = PracticeEntry.fromJson(Map<String, dynamic>.from(i));
        return {'ok': true, 'isPractice': e.isPractice, 'day': e.day.toIso()};
      } on FormatException {
        return {'ok': false};
      }
  }
  throw ArgumentError('unknown fn $fn');
}

void main() {
  final doc =
      jsonDecode(File(_fixture).readAsStringSync()) as Map<String, dynamic>;
  final cases = [
    for (final c in doc['cases'] as List) Map<String, dynamic>.from(c as Map),
  ];

  test('shared weekly-goal vector file has the exact case counts', () {
    expect(doc['version'], 1);
    expect(cases.length, 90);
    final perFn = <String, int>{};
    for (final c in cases) {
      perFn.update(c['fn'] as String, (n) => n + 1, ifAbsent: () => 1);
    }
    expect(perFn, {
      'day_parse': 26,
      'entry_parse': 19,
      'evaluate': 25,
      'goal_for_week': 3,
      'is_valid_goal': 11,
      'qualifies': 3,
      'week_start': 3,
    });
    expect({for (final c in cases) c['id']}.length, cases.length);
  });

  for (final c in cases) {
    test('${c['id']} ${c['fn']}: ${c['name']}', () {
      final got = jsonDecode(
        jsonEncode(_run(c['fn'] as String, c['input'] as Map<String, dynamic>)),
      );
      expect(got, c['expect']);
    });
  }
}
