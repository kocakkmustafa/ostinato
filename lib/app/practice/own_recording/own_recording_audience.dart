/// Age band of the person practising, as the age gate (OST-085) will report it.
enum OwnRecordingAgeBand { under13, teen13to17, adult, unknown }

/// Whether the "listen to my own recording" card is shown, and whether it
/// starts on. Pure rule, not wired to the product yet: OST-085 connects it to
/// the age gate. The safe default is off for every band; under 13 the card is
/// not offered at all. Anyone else keeps today's behaviour (card shown, off).
({bool cardVisible, bool defaultOn}) ownRecordingCardFor(
  OwnRecordingAgeBand band,
) => switch (band) {
  OwnRecordingAgeBand.under13 => (cardVisible: false, defaultOn: false),
  OwnRecordingAgeBand.teen13to17 ||
  OwnRecordingAgeBand.adult ||
  OwnRecordingAgeBand.unknown => (cardVisible: true, defaultOn: false),
};
