/// The port to the voice of the phone. The real adapter speaks on the device;
/// it sends no text or sound anywhere.
abstract interface class SpeechOutput {
  /// Whether the device has a voice for [languageTag] (`tr`, `pt-BR`).
  Future<bool> isAvailable(String languageTag);

  Future<void> speak(String text, {required String languageTag});

  Future<void> stop();
}

/// Made-up implementation, until the real adapter exists and for tests: it
/// keeps what it was asked to say and makes no sound.
final class SilentSpeechOutput implements SpeechOutput {
  SilentSpeechOutput({this.languages});

  /// The languages it claims a voice for; null = every language.
  final Set<String>? languages;

  final List<({String text, String languageTag})> spoken = [];
  int stops = 0;

  @override
  Future<bool> isAvailable(String languageTag) async =>
      languages?.contains(languageTag) ?? true;

  @override
  Future<void> speak(String text, {required String languageTag}) async {
    spoken.add((text: text, languageTag: languageTag));
  }

  @override
  Future<void> stop() async {
    stops++;
  }
}
