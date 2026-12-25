/// O2-155, O2-162, O2-164: a build in which the desk tries what is still
/// closed. Only `tool/course_trial/app.dart` offers a way in; here the app
/// only lends it the keyboard (`MidiKeyboardHost`); that entry file hands the
/// names of the closed courses to `AppTranslationsDelegate`.
///
/// It cannot be on in a store build: `dart.vm.product` is true in every release
/// build, and `test/course_trial_test.dart` compiles this file as one with the
/// define set. Plain Dart, no Flutter import, so that the test can do so.
const bool ostinatoTrialBuild =
    !bool.fromEnvironment('dart.vm.product') &&
    bool.fromEnvironment('OSTINATO_COURSE_TRIAL');
