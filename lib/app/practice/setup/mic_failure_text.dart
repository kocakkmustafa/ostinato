import 'package:flutter/widgets.dart';

import '../../app_locale.dart';

/// Why practice or the setup cannot listen, for a failure code of the audio
/// layer that is not a refused permission. Only what is known (O2-096): the
/// input changed, or the microphone is not open. The code can come from this
/// app itself, so no other app is named.
String micFailureText(BuildContext context, String? code) =>
    code == 'input_changed'
    ? localized(
        context,
        'The microphone sound was interrupted, or the sound input changed. Start again.',
        'Mikrofon sesi kesildi ya da ses girişi değişti. Yeniden başlat.',
      )
    : localized(
        context,
        'The microphone could not be opened, or it stopped. Try again.',
        'Mikrofon açılamadı ya da durdu. Tekrar dene.',
      );
