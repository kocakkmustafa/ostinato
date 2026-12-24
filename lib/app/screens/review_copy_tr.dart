import 'package:flutter/widgets.dart';

import '../app_locale.dart';

/// Reviewed copy for the Review screen's measured facts and named limits.
/// The English claim remains authoritative. A changed claim, or a new copy
/// identity, stays in English until its Turkish wording is reviewed again.
abstract final class ReviewCopyTr {
  static String text(BuildContext context, String id, String source) {
    final _Reviewed? copy = _copies[id];
    return copy != null && copy.source == source
        ? localized(context, source, copy.turkish)
        : source;
  }

  static String template(
    BuildContext context,
    String id,
    String source,
    Map<String, Object?> values,
  ) {
    final copy = _copies[id];
    return localized(
      context,
      source,
      copy != null && copy.source == source ? copy.turkish : source,
      values: values,
    );
  }

  static const Map<String, _Reviewed> _copies = <String, _Reviewed>{
    'verdict.none': _Reviewed(
      'Nothing we could read.',
      'Okunabilir ölçüm yok.',
    ),
    'body.none': _Reviewed(
      'We could not read a single frame this session, so there is nothing '
          'to summarise — not a zero, and not a verdict. The camera never '
          'gave us a trunk line we trusted enough to measure.',
      'Bu oturumda tek bir okunabilir kare alamadık. Özetlenecek bir ölçüm '
          'veya hüküm yok; bu sıfır puan değildir. Kamera, ölçüme yetecek '
          'güvenilirlikte bir gövde çizgisi sağlayamadı.',
    ),
    'gap.confidence': _Reviewed(
      'Landmark confidence below the bar. Any window like that is not '
          'counted, not scored as zero.',
      'Vücut noktaları yeterince güvenilir okunmadığında o pencere sayılmaz; '
          'sıfır puan olarak da değerlendirilmez.',
    ),
    'gap.scope': _Reviewed(
      'Anything outside what this lesson watches. The camera only looks '
          'for a lean from your first position and judges nothing else.',
      'Bu dersin baktığı şeyin dışında kalan her şey. Kamera yalnız ilk '
          'oturuşuna göre eğilip eğilmediğine bakar; başka hiçbir şeyi '
          'değerlendirmez.',
    ),
    'gap.footer': _Reviewed(
      'This half is not a disclaimer. These are not all the same kind of '
          'gap: some are missing tools, some are missing data, and some are '
          'judgements we do not think are ours to make.',
      'Bu bölüm bir dipnot değildir. Eksiklerin nedenleri aynı değildir: '
          'bazılarında araç, bazılarında veri yoktur; bazı konularda hüküm '
          'vermek bize düşmez.',
    ),
    'next.space': _Reviewed(
      'Next time, leave enough room between you and the phone to keep both '
          'hips in frame throughout.',
      'Bir sonraki çalışmada iki kalçanın da sürekli kadrajda kalacağı kadar telefonla aranda mesafe bırak.',
    ),
    'next.footer': _Reviewed(
      'One suggestion, not a list.',
      'Tek öneri; uzun bir liste değil.',
    ),
    'last.none': _Reviewed(
      '{when} — nothing readable that time either.',
      '{when} — o oturumda da okunabilir ölçüm yoktu.',
    ),
  };
}

final class _Reviewed {
  const _Reviewed(this.source, this.turkish);

  final String source;
  final String turkish;
}
