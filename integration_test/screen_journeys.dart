import 'package:integration_test/integration_test.dart';

import 'journeys/account_journey.dart';
import 'journeys/age_question_journey.dart';
import 'journeys/correction_journey.dart';
import 'journeys/first_start_journey.dart';
import 'journeys/parent_path_journey.dart';
import 'journeys/piano_entry_journey.dart';
import 'journeys/piece_library_journey.dart';
import 'journeys/readability_journey.dart';
import 'journeys/singing_entry_journey.dart';

/// The screen tests of the critical journeys (OS-01), one app start each. How
/// they run: `.github/workflows/screen-tests.yml`; the harness:
/// `support/journey.dart`. The lesson needs
/// `--dart-define=OSTINATO_FAKE_MIC=clean` (a made-up microphone, debug only):
/// no journey proves that the app hears a real instrument.
///
/// Not named `*_test.dart`, on purpose: that name marks the suites of the
/// real-device evidence run (`tools/h1_integration_run.sh`), which has no
/// made-up microphone and keeps the app's data.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  firstStartJourneys();
  accountJourneys();
  ageQuestionJourneys();
  parentPathJourneys();
  readabilityJourneys();
  singingEntryJourneys();
  pianoEntryJourneys();
  pieceLibraryJourneys();
  correctionJourneys();
}
