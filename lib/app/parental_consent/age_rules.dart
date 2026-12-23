import 'package:motion_account/motion_account.dart';

/// Age rules as Ostinato uses them (O2-044). The ages themselves are not here:
/// they are one table in Core, `MotionAgePolicy.rules`, with
/// `MotionAgePolicy.defaultRule` for an unknown country. A changed answer
/// changes that table and its server copy; here only the Core pin and
/// [ageRulesConfirmedVersion] move.

/// The `MotionAgePolicy.version` whose ages are decided: legal answer accepted,
/// founder's word 2026-12-22, O1 to O3. Core raises the version by hand with
/// each change of the table; whoever writes a new version here also pins its
/// ages in `test/o2_044_age_gate_test.dart`. That test keeps
/// `ostinatoParentalConsentEnabled` false while the two versions differ.
const String ageRulesConfirmedVersion = '2026-12-22.1';

bool get ageRulesConfirmed =>
    ageRulesConfirmedVersion == MotionAgePolicy.version;

/// No device can really run this code before this month.
final DateTime _earliestToday = DateTime(2026, 12);

/// Today, for age decisions. A clock that was reset would make an adult a
/// child, and that result is stored for good. A day before [_earliestToday] is
/// therefore read as that day: whoever was 13 by then is not blocked, and
/// nobody gets older than they are. A clock set forward is the server's part:
/// it decides with its own date.
DateTime ageToday({DateTime Function() now = DateTime.now}) {
  final today = now();
  return today.isBefore(_earliestToday) ? _earliestToday : today;
}

/// Whether a birth month can be declared on the parent path: already past or
/// running, and under 13 in [answeredOn], the month "under 13" was the answer
/// on this device. A child who has turned 13 since then goes on with the real
/// month. A birth month of 13 or more then is refused (O2-057): such an
/// account would not be the one the parent approved, and taking the approval
/// back would not reach it. Without a known month it counts from [today]. The
/// server decides by its own record of the request.
bool fitsParentRequest(
  int year,
  int month,
  DateTime today, {
  DateTime? answeredOn,
}) =>
    !DateTime(year, month).isAfter(today) &&
    MotionAgePolicy.ageOn(year, month, answeredOn ?? today) <
        MotionAgePolicy.minimumAge;

/// Whether a birth month agrees with an under-13 answer of [answeredOn] and is
/// 13 or more by [today]. The way back for a child who grew up while nobody
/// approved, or after the account was deleted: the ordinary sign-up with its own
/// country rule. In the month of the answer no birth month passes. Later the
/// months that have turned 13 since then pass, one more each month: a child who
/// gives one of them instead of the real one is not found out, because no birth
/// month is kept to compare with. Accepted (ADR-008 7b).
bool turnedThirteenSince(
  int year,
  int month,
  DateTime today, {
  required DateTime? answeredOn,
}) =>
    answeredOn != null &&
    MotionAgePolicy.ageOn(year, month, answeredOn) <
        MotionAgePolicy.minimumAge &&
    MotionAgePolicy.ageOn(year, month, today) >= MotionAgePolicy.minimumAge;

/// Birth years offered on the parent path, newest first: every minor's, so
/// that a wrong answer gets a sentence ([fitsParentRequest]) and the list does
/// not say where the limit is. The birth month counts as not reached, so
/// somebody of 17 can be born 18 calendar years ago.
List<int> parentRequestBirthYears(DateTime today) => [
  for (var y = today.year; y >= today.year - MotionAgePolicy.adultAge; y--) y,
];
