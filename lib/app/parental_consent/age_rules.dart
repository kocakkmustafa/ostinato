import 'package:motion_account/motion_account.dart';

/// Age rules as Ostinato uses them (O2-044). The ages themselves are not here:
/// they are one table in Core, `MotionAgePolicy.rules`, with
/// `MotionAgePolicy.defaultRule` for an unknown country. A changed answer
/// changes that table and its server copy; here only the Core pin and
/// [ageRulesConfirmedVersion] move.

/// The `MotionAgePolicy.version` a lawyer has confirmed. Null: the present
/// country ages are engineering defaults that NO lawyer has confirmed. Core
/// raises the version by hand with each change of the table; whoever writes a
/// confirmation here also pins the confirmed ages in
/// `test/o2_044_age_gate_test.dart`. That test keeps
/// `ostinatoParentalConsentEnabled` false until [ageRulesConfirmed] is true.
const String? ageRulesConfirmedVersion = null;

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
/// running, and not an adult's. A child who has turned 13 since the path was
/// started, however long ago, still has only this way on the device; the
/// server applies the rule of the declared age.
bool fitsParentRequest(int year, int month, DateTime today) =>
    !DateTime(year, month).isAfter(today) &&
    MotionAgePolicy.ageOn(year, month, today) < MotionAgePolicy.adultAge;

/// Birth years offered on the parent path, newest first. The birth month
/// counts as not reached, so somebody of 17 can be born 18 calendar years ago.
List<int> parentRequestBirthYears(DateTime today) => [
  for (var y = today.year; y >= today.year - MotionAgePolicy.adultAge; y--) y,
];
