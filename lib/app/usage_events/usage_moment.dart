import '../ostinato_release_policy.dart';

/// What the app notices for the four usage events (O2-131). It carries
/// nothing: not which account, lesson or purchase.
enum UsageMoment {
  /// The app was opened or came back to the front.
  appOpened,

  /// A lesson became finished that was not before, by somebody here; lessons
  /// that syncing brings do not count.
  lessonDone,

  /// The person deleted the progress of the account that is signed in.
  progressDeleted,

  /// The server accepted a plan the person chose in this run of the app.
  subscriptionStarted,

  /// The server accepted a purchase in answer to "Restore purchases" from
  /// somebody who was not a member at that moment.
  restored,
}

/// Set once by `startUsageEvents`; null while the events are closed.
void Function(UsageMoment moment)? usageListener;

/// Costs nothing and keeps nothing when nobody listens.
void noteUsage(UsageMoment moment) {
  if (ostinatoUsageEventsInBuild) usageListener?.call(moment);
}
