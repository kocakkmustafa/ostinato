/// Age band of the person practising, as the age gate (OST-085) will report it.
enum OwnRecordingAgeBand { under13, teen13to17, adult, unknown }

/// Whether the "listen to my own recording" card is shown and whether it
/// starts on (stub: shows for everyone).
({bool cardVisible, bool defaultOn}) ownRecordingCardFor(
  OwnRecordingAgeBand band,
) => (cardVisible: true, defaultOn: false);
