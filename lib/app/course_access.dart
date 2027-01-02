import 'package:flutter/material.dart';

import 'account_connection.dart';
import 'app_locale.dart';
import 'ostinato_release_policy.dart';

/// v1 paywall (founder decision 2026-11-02): every lesson of the listed
/// stages is free, for each v1 course (`gtr`, `ear`); later stages need a
/// membership. Guitar S1 = modules 1–4 plus `gtr-s1-test` (40 catalogue
/// entries, the level test included; not the course's "N lessons and M level
/// tests" count of decision H-19); ear S1 = 25 catalogue entries. This map is
/// the single place the free scope lives: add or remove a stage id here and
/// the gate, the list marks and the tests follow.
/// A course missing from the map has no free lessons (closed by default).
const Map<String, Set<String>> ostinatoV1FreeStages = {
  'gtr': {'s1'},
  'ear': {'s1'},
  // "Level 1 of each course is free" (V1HomeCopy.welcomeNote).
  if (ostinatoVoiceAvailable) 'voc': {'s1'},
  if (ostinatoPianoAvailable) 'pno': {'s1'},
  if (ostinatoUkuleleAvailable) 'uke': {'s1'},
  if (ostinatoBassAvailable) 'bas': {'s1'},
  if (ostinatoViolinAvailable) 'vln': {'s1'},
  if (ostinatoFluteAvailable) 'flt': {'s1'},
  if (ostinatoRhythmAvailable) 'rhy': {'s1'},
  if (ostinatoReadingTheoryAvailable) 'rth': {'s1'},
};

final RegExp _v1LessonId = RegExp(r'^([a-z]+)-(s\d+)-');

/// Whether a v1 lesson (`gtr-s1-m01-03`, `gtr-s1-test`, `ear-s2-m05-01`)
/// opens without a membership. An id that is not a v1 lesson id is paid.
/// With sales closed nothing is gated.
bool isFreeV1Lesson(
  String lessonId, {
  bool paidFeaturesAvailable = ostinatoPaidFeaturesAvailable,
  Map<String, Set<String>> freeStages = ostinatoV1FreeStages,
}) {
  if (!paidFeaturesAvailable) return true;
  final m = _v1LessonId.firstMatch(lessonId);
  if (m == null) return false;
  return freeStages[m.group(1)]?.contains(m.group(2)) ?? false;
}

/// The single free level number shown in the v1 free-scope notice (`s1` → 1),
/// or null when the course's free scope is not exactly one stage.
int? v1FreeLevel(String course) {
  final stages = ostinatoV1FreeStages[course];
  if (stages == null || stages.length != 1) return null;
  return int.tryParse(stages.single.substring(1));
}

/// The one free level number EVERY course agrees on (OST-077: the free-scope
/// line on the membership page, which belongs to no single course). Null when
/// sales are closed, there is no course, a course's free scope is not exactly
/// one stage, or the courses differ: then the line is not shown.
int? v1CommonFreeLevel({
  bool paidFeaturesAvailable = ostinatoPaidFeaturesAvailable,
  Map<String, Set<String>> freeStages = ostinatoV1FreeStages,
}) {
  if (!paidFeaturesAvailable || freeStages.isEmpty) return null;
  int? common;
  for (final stages in freeStages.values) {
    if (stages.length != 1) return null;
    final id = stages.single;
    final level = id.startsWith('s') ? int.tryParse(id.substring(1)) : null;
    if (level == null || (common != null && common != level)) return null;
    common = level;
  }
  return common;
}

/// Whether the page of [context] is what the person sees. An answer that comes
/// when they have gone on opens nothing over the page they are on now (O2-065).
bool isTopPage(BuildContext context) =>
    context.mounted && (ModalRoute.of(context)?.isCurrent ?? true);

/// Admits opening a v1 lesson: free lessons open at once (no account
/// needed); a paid one goes through the account's paid-access guard (Core:
/// sign-in, server membership check, then the membership page). Independent
/// of the course's module gate, which the caller checks as before. [context] is
/// the page that asks; a yes that comes after it was left admits nothing.
Future<bool> admitV1Lesson(
  BuildContext context,
  String lessonId, {
  bool paidFeaturesAvailable = ostinatoPaidFeaturesAvailable,
}) async {
  if (isFreeV1Lesson(lessonId, paidFeaturesAvailable: paidFeaturesAvailable)) {
    return true;
  }
  return await _requirePaidAccess(context) &&
      context.mounted &&
      isTopPage(context);
}

Future<bool> _requirePaidAccess(BuildContext context) async {
  final guard = AccountScope.maybeOf(context)?.connection?.requirePaidAccess;
  if (guard == null) {
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(
        content: Text(
          localized(
            context,
            'This lesson needs a subscription, and the account service is unavailable right now. Try again in a moment.',
            'Bu ders abonelik gerektirir; hesap hizmeti şu anda kullanılamıyor. Birazdan tekrar dene.',
          ),
        ),
      ),
    );
    return false;
  }
  return guard(context);
}
