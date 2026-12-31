import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/ostinato_release_policy.dart';
import 'package:ostinato/app/practice/loop/v1_lesson_reader_screen.dart';
import 'package:ostinato/app/practice/loop/v1_practice_list_screen.dart';
import 'package:ostinato/app/stage/stage_home_screen.dart';
import 'package:ostinato/app/voice/voice_task_screen.dart';

import '../support/journey.dart';

/// The singing course from its entry to the first sung lesson, signed out, with
/// everything as shipped. Nobody sings here: what the app hears of a real voice
/// is for a person with a real phone.
const _lesson = 'voc-s1-m01-06';

Finder _key(String key) => find.byKey(Key(key));

/// "Another practice", the course, the lesson, its singing page.
Future<void> _openSinging(Journey j, {bool pictures = false}) async {
  await j.start(welcomed: true);
  await j.until(find.byType(StageHomeScreen), 'the stage opens');
  await j.tap(_key('stage-handle-other'), 'another practice');
  await j.until(_key('stage-instr-voc'), 'the singing course has its entry');
  if (pictures) await j.picture('singing-1-entry');
  await j.tap(_key('stage-instr-voc'), 'the singing course');
  final course = find.byType(V1PracticeListScreen);
  await j.until(course, 'the course opens');
  await j.scrollTo(_key('v1-practice-$_lesson'), course);
  if (pictures) await j.picture('singing-2-course');
  await j.tap(_key('v1-practice-$_lesson'), 'a lesson of the free level');
  final reader = find.byType(V1LessonReaderScreen);
  await j.until(reader, 'the lesson opens');
  await j.scrollTo(_key('v1-reader-measures-some'), reader);
  if (pictures) await j.picture('singing-3-lesson');
  await j.scrollTo(_key('v1-reader-voice'), reader);
  await j.tap(_key('v1-reader-voice'), 'sing');
  await j.until(find.byType(VoiceTaskScreen), 'the singing page opens');
  await j.until(_key('voice-yes'), 'first the question for the age');
  expect(_key('voice-start'), findsNothing);
  if (pictures) await j.picture('singing-4-age');
}

void singingEntryJourneys() {
  journey('singing: entry, lesson, age question, safety text', (j) async {
    expect(ostinatoVoiceAvailable, isTrue);
    await _openSinging(j, pictures: true);
    final page = find.byType(VoiceTaskScreen);
    await j.tap(_key('voice-yes'), 'eighteen or older');
    await j.until(_key('voice-intro'), 'then the safety text');
    expect(_key('voice-start'), findsNothing);
    await j.picture('singing-5-safety');
    await j.scrollTo(_key('voice-intro-read'), page);
    await j.tap(_key('voice-intro-read'), 'read');
    await j.until(_key('voice-yes'), 'then the question for today');
    await j.tap(_key('voice-yes'), 'the voice is easy today');
    // The lesson on the warning signs was not done: it comes first.
    await j.until(_key('voice-first'), 'the first lesson comes first');
    expect(_key('voice-start'), findsNothing);
    await j.picture('singing-6-first-lesson-first');
  });

  journey('singing: under 18 no sung task opens', (j) async {
    await _openSinging(j);
    await j.tap(_key('voice-no'), 'younger than eighteen');
    await j.until(_key('voice-under-age'), 'singing stays closed');
    expect(_key('voice-start'), findsNothing);
    expect(_key('voice-no-mic-start'), findsNothing);
    await j.picture('singing-7-under-18');
  });
}
