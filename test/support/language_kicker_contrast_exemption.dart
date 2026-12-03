import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';

/// `textContrastGuideline`ın TEK düğüm muaflı hâli: yalnız anlamsal etiketi tam
/// olarak "DİL" olan düğüm (ayarlar ekranındaki dil bölümü başlığı, tr) atlanır.
/// Ekranın öbür metinleri ve eşik (4,5 / büyük metinde 3,0) AYNEN denetlenir.
///
/// Neden: Flutter'ın piksel örnekleyicisi bu etikette (9,5 dp, 3 harf, gradyan
/// cam zemin) koyu temada 1,12 buldu; gerçek renklerden oran 9,11 (koyu) / 8,44
/// (açık), yani yanlış alarm. Gerçek oran
/// `a11y_dropdown_names_test.dart` içindeki `dil etiketi gerçek renk oranı`
/// testleriyle denetlenir.
///
/// GEÇİCİ: örnekleyici kusuru OST-192'de düzelince bu dosya silinir ve çağıran
/// test düz `textContrastGuideline`a döner. Joker yok: etiket eşitliği tam
/// eşleşmedir, bu sınıf başka etiketle genişletilmez.
final class LanguageKickerExemptContrastGuideline
    extends MinimumTextContrastGuideline {
  const LanguageKickerExemptContrastGuideline();

  /// Muaf tek etiket (tr, `appUpperCase('Dil')`).
  static const String exemptLabel = 'DİL';

  @override
  bool shouldSkipNode(SemanticsData data) =>
      super.shouldSkipNode(data) || data.label == exemptLabel;
}
