/// What the learner did with a lesson. A record of user actions, never a
/// claim that pitch, technique or health was measured; the progress sync
/// (`lib/app/sync/`) carries it.
enum GuitarProgressAction { viewed, practiced, selfReportedCompleted }
