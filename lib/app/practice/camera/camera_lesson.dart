import '../../ui_copy.dart';
import 'camera_lesson_copy.dart';

/// What the camera does in a v1 camera lesson (`K` / engine step A7).
///
/// Only the trunk tilt has teacher data behind it
/// (`config/references/guitar-posture-setup.v1.json`, 7 guitar teachers);
/// the arm chain was measured and declared coached-only. So a hint exists
/// only where trunk tilt is what the lesson asks about. Its limits are named
/// trial values ([LeanHintLimits], O2-077); none is invented for hands or
/// wrists: the hand lesson gets a mirror (founder 2026-11-04), the live
/// front-camera image with no hint at all.
enum CameraPart {
  /// One hint from [LeanHintRule] against the learner's own first position;
  /// no score.
  trunkHint,

  /// Live front-camera preview only (`camera` package): no hint, no score,
  /// no frame read by the app.
  mirror,
}

/// A camera lesson's part and how long the position is held.
typedef CameraLesson = ({CameraPart part, int holdSeconds});

/// The course's lesson on a comfortable sitting position: the only one with a
/// camera hint, and where the old posture pages lead (O2-078).
const String kSittingLessonId = 'gtr-s1-m01-02';

/// The camera lessons this build runs, by lesson id. The hold time is the
/// one the lesson's task names.
const Map<String, CameraLesson> v1CameraLessons = {
  // "Sit with the guitar in view of the camera and hold the position for
  // 60 seconds."
  kSittingLessonId: (part: CameraPart.trunkHint, holdSeconds: 60),
  // "Hold the pick and place the fretting hand on the neck in view of the
  // camera for 30 seconds."
  'gtr-s1-m01-03': (part: CameraPart.mirror, holdSeconds: 30),
};

/// What a measured lesson's optional mirror rehearsal asks the learner to
/// watch.
enum MirrorFocus {
  /// The strumming hand: loose, always moving down and up.
  strummingHand,

  /// The fretting hand: unused fingers stay close to the strings.
  frettingHand,

  /// The plucking hand: the thumb is ready on its bass string.
  pluckingHand;

  /// The card's text before the mirror opens.
  UiCopy get intro => switch (this) {
    strummingHand => CameraLessonCopy.rehearsalStrumming,
    frettingHand => CameraLessonCopy.rehearsalFretting,
    pluckingHand => CameraLessonCopy.rehearsalPlucking,
  };

  /// The line under the open mirror.
  UiCopy get liveLine => switch (this) {
    strummingHand => CameraLessonCopy.rehearsalLiveStrumming,
    frettingHand => CameraLessonCopy.rehearsalLiveFretting,
    pluckingHand => CameraLessonCopy.rehearsalLivePlucking,
  };
}

/// A measured (microphone) lesson's mirror rehearsal: how long the mirror
/// stays open and what to watch. Optional, before the practice, never part of
/// the measurement and never saved (founder 2026-12-16). Not part of
/// [v1CameraLessons]: there the lesson's own part is the camera.
typedef MirrorRehearsal = ({int holdSeconds, MirrorFocus focus});

/// The measured lessons that offer the rehearsal, by lesson id.
const Map<String, MirrorRehearsal> v1MirrorRehearsals = {
  'gtr-s1-m03-07': (holdSeconds: 30, focus: MirrorFocus.strummingHand),
  'gtr-s2-m06-01': (holdSeconds: 30, focus: MirrorFocus.strummingHand),
  'gtr-s2-m06-02': (holdSeconds: 30, focus: MirrorFocus.strummingHand),
  'gtr-s2-m08-05': (holdSeconds: 30, focus: MirrorFocus.frettingHand),
  'gtr-s3-m12-01': (holdSeconds: 30, focus: MirrorFocus.pluckingHand),
};
