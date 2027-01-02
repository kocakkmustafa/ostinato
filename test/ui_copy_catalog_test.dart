import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/account_removal/account_removal_copy.dart';
import 'package:ostinato/app/app_message_ids.dart';
import 'package:ostinato/app/app_translation_catalog.dart';
import 'package:ostinato/app/correction/correction_copy.dart';
import 'package:ostinato/app/stage/stage_metronome.dart';
import 'package:ostinato/app/sync/progress_sync_copy.dart';
import 'package:ostinato/app/course/ear_weak_points_copy.dart';
import 'package:ostinato/app/crash_report/crash_report_copy.dart';
import 'package:ostinato/app/piano/piano_copy.dart';
import 'package:ostinato/app/practice/loop/ear_review_due.dart';
import 'package:ostinato/app/device_accuracy_copy.dart';
import 'package:ostinato/app/drill/drill_copy.dart';
import 'package:ostinato/app/first_minutes/first_minutes_copy.dart';
import 'package:ostinato/app/test_flow/test_flow_copy.dart';
import 'package:ostinato/app/membership_copy.dart';
import 'package:ostinato/app/family/family_plan_copy.dart';
import 'package:ostinato/app/parental_consent/parental_consent_copy.dart';
import 'package:ostinato/app/practice/camera/camera_lesson_copy.dart';
import 'package:ostinato/app/practice/display/practice_display_copy.dart';
import 'package:ostinato/app/practice/loop/hearing_hint_copy.dart';
import 'package:ostinato/app/midi/midi_keyboard_copy.dart';
import 'package:ostinato/app/practice/setup/mic_health_copy.dart';
import 'package:ostinato/app/practice/loop/practice_pause_copy.dart';
import 'package:ostinato/app/practice/loop/practice_rhythm_copy.dart';
import 'package:ostinato/app/practice/loop/reference_copy.dart';
import 'package:ostinato/app/practice/loop/v1_course_copy.dart';
import 'package:ostinato/app/practice/loop/v1_paywall_copy.dart';
import 'package:ostinato/app/practice/loop/tempo_ladder_copy.dart';
import 'package:ostinato/app/practice/own_recording/own_recording_copy.dart';
import 'package:ostinato/app/retention/retention_copy.dart';
import 'package:ostinato/app/screens/settings_copy.dart';
import 'package:ostinato/app/screens/v1_home_copy.dart';
import 'package:ostinato/app/tuner/tuner_copy.dart';
import 'package:ostinato/app/ui_copy.dart';
import 'package:ostinato/app/usage_events/usage_event_copy.dart';
import 'package:ostinato/app/voice/voice_copy.dart';
import 'package:ostinato/app/voice/voice_drill_copy.dart';
import 'package:ostinato/app/voice/voice_parts_copy.dart';
import 'support/l10n_union.dart';

/// New UI copy lives in Dart (`*_copy.dart`) and in a JSON source under
/// `content/ui/` that `tool/build_message_ids.py --pending content/ui`
/// reads. Both must list the same pairs; no copy may say "wrong".
void main() {
  final catalogs = <String, List<UiCopy>>{
    'content/ui/retention.json': RetentionCopy.all,
    'content/ui/correction.json': CorrectionCopy.all,
    'content/ui/tuner.json': TunerCopy.all,
    'content/ui/voice.json': VoiceCopy.all,
    'content/ui/voice-drill.json': VoiceDrillCopy.all,
    'content/ui/voice-parts.json': VoicePartsCopy.all,
    'content/ui/v1-home.json': V1HomeCopy.all,
    'content/ui/own-recording.json': OwnRecordingCopy.all,
    'content/ui/piano-tuning.json': PianoTuningCopy.all,
    'content/ui/v1-course.json': V1CourseCopy.all,
    'content/ui/v1-paywall.json': V1PaywallCopy.all,
    'content/ui/practice-display.json': PracticeDisplayCopy.all,
    'content/ui/tempo-ladder.json': TempoLadderCopy.all,
    'content/ui/practice-rhythm.json': RhythmCopy.all,
    'content/ui/practice-staff.json': PracticeStaffCopy.all,
    'content/ui/membership.json': MembershipCopy.all,
    'content/ui/family-plan.json': FamilyPlanCopy.all,
    'content/ui/cancel-help.json': CancelHelpCopy.all,
    'content/ui/settings.json': SettingsCopy.all,
    'content/ui/device-accuracy.json': DeviceAccuracyCopy.all,
    'content/ui/reference.json': ReferenceCopy.all,
    'content/ui/stage-metronome.json': StageMetronomeCopy.all,
    'content/ui/drill.json': DrillCopy.all,
    'content/ui/test-flow.json': TestFlowCopy.all,
    'content/ui/camera-lesson.json': CameraLessonCopy.all,
    'content/ui/parental-consent.json': ParentalConsentCopy.all,
    'content/ui/hearing-hints.json': HearingHintCopy.all,
    'content/ui/mic-health.json': MicHealthCopy.all,
    'content/ui/practice-pause.json': PracticePauseCopy.all,
    'content/ui/stage-intro.json': StageIntroCopy.all,
    'content/ui/ear-weak-points.json': EarWeakPointsCopy.all,
    'content/ui/ear-review-due.json': EarReviewDueCopy.all,
    'content/ui/crash-report.json': CrashReportCopy.all,
    'content/ui/usage-events.json': UsageEventCopy.all,
    'content/ui/progress-sync.json': ProgressSyncCopy.all,
    'content/ui/account-removal.json': AccountRemovalCopy.all,
    'content/ui/midi-keyboard.json': MidiKeyboardCopy.all,
    'content/ui/piano-task.json': PianoCopy.all,
  };

  for (final entry in catalogs.entries) {
    test('${entry.key} matches its Dart copy', () {
      final json =
          jsonDecode(File(entry.key).readAsStringSync())
              as Map<String, dynamic>;
      final pairs = [
        for (final m in json['messages'] as List<dynamic>)
          ((m as Map)['en'] as String, m['tr'] as String),
      ];
      expect(pairs.toSet(), entry.value.toSet());
      expect(pairs, hasLength(entry.value.length));
    });

    test('${entry.key} never says wrong', () {
      final banned = RegExp(r'\bwrong\b|yanlış', caseSensitive: false);
      for (final (en, tr) in entry.value) {
        expect(banned.hasMatch(en), isFalse, reason: en);
        expect(banned.hasMatch(tr), isFalse, reason: tr);
      }
    });

    test('${entry.key} keeps the same placeholders in EN and TR', () {
      final placeholder = RegExp(r'\{(v\d+)\}');
      Set<String> names(String s) =>
          placeholder.allMatches(s).map((m) => m[1]!).toSet();
      for (final (en, tr) in entry.value) {
        expect(names(tr), names(en), reason: en);
      }
    });
  }

  test('v1 home, FK2, course, FK4 and FK6 copy are in all 14 catalogs', () {
    for (final tag in supportedLanguageTags) {
      final messages = l10nMessages(tag);
      for (final pair in [
        ...V1HomeCopy.all,
        ...OwnRecordingCopy.all,
        ...PianoTuningCopy.all,
        ...V1CourseCopy.all,
        ...V1PaywallCopy.all,
        ...PracticeDisplayCopy.all,
        ...TempoLadderCopy.all,
        ...RhythmCopy.all,
        ...MembershipCopy.all,
        ...SettingsCopy.all,
        ...DeviceAccuracyCopy.all,
        ...TunerCopy.all,
        ...ReferenceCopy.all,
        ...DrillCopy.all,
        ...TestFlowCopy.all,
        ...CameraLessonCopy.all,
        ...ParentalConsentCopy.all,
        ...PracticePauseCopy.all,
        ...StageIntroCopy.all,
      ]) {
        final id = appMessageIds[pair];
        expect(id, isNotNull, reason: pair.$1);
        expect(messages[id], isA<String>(), reason: '$tag ${pair.$1}');
        final placeholders = RegExp(r'\{v\d+\}');
        expect(
          placeholders.allMatches(messages[id] as String).length,
          placeholders.allMatches(pair.$1).length,
          reason: '$tag ${pair.$1}',
        );
      }
    }
  });

  group('translation coverage (backlog closed 2026-11-01)', () {
    Map<String, dynamic> catalog(String tag) => l10nMessages(tag);

    List<UiCopy> sourcePairs() {
      final pairs = <UiCopy>{};
      void walk(Object? v) {
        if (v is Map) {
          if (v['en'] is String && v['tr'] is String) {
            pairs.add((v['en'] as String, v['tr'] as String));
          }
          v.values.forEach(walk);
        } else if (v is List) {
          v.forEach(walk);
        }
      }

      for (final root in ['content/v1', 'content/ui', 'docs/practice/copy']) {
        for (final f in Directory(root).listSync(recursive: true)) {
          if (f is File && f.path.endsWith('.json')) {
            walk(jsonDecode(f.readAsStringSync()));
          }
        }
      }
      return pairs.toList();
    }

    test('all 14 catalogs have the same keys as the id table', () {
      final ids = appMessageIds.values.toSet();
      for (final tag in supportedLanguageTags) {
        final keys = catalog(tag).keys.toSet();
        expect(ids.difference(keys), isEmpty, reason: '$tag lacks ids');
        expect(keys.difference(ids), isEmpty, reason: '$tag has stray keys');
      }
    });

    test('every lesson and UI source pair is translated in 14 languages, '
        'with the same placeholders', () {
      final pairs = sourcePairs();
      expect(pairs.length, greaterThan(2000));
      final placeholder = RegExp(r'\{\w+\}');
      List<String> names(String s) =>
          placeholder.allMatches(s).map((m) => m[0]!).toList()..sort();
      final catalogs = {
        for (final tag in supportedLanguageTags) tag: catalog(tag),
      };
      for (final pair in pairs) {
        final id = appMessageIds[pair];
        expect(id, isNotNull, reason: 'no id: ${pair.$1}');
        for (final MapEntry(key: tag, value: messages) in catalogs.entries) {
          final text = messages[id];
          expect(text, isA<String>(), reason: '$tag $id');
          expect(
            names(text as String),
            names(pair.$1),
            reason: '$tag $id placeholders',
          );
        }
      }
    });
  });
}
