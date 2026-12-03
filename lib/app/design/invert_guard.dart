import 'package:flutter/widgets.dart';

/// OST-193 (DEN-AE-15): renk tersleme (iOS Akıllı Ters Çevirme) açıkken
/// işletim sistemi bütün ekranı çevirir; kamera görüntüsü ve fotoğraf gibi
/// gerçek görüntüler de ters görünür. [InvertGuard] yalnız `invertColors` AÇIKKEN
/// çocuğu aynı matrisle bir kez daha çevirir (çift tersleme = özdeşlik), böylece
/// görüntü doğal görünür. Kapalıyken sarmalayıcı yoktur: çocuk olduğu gibi döner
/// (ekstra katman/maliyet yok).
///
/// 4x5 renk matrisi, 0-255 ölçeğinde: r' = 255 - r, g' = 255 - g, b' = 255 - b;
/// alfa korunur.
const List<double> invertColorMatrix = <double>[
  -1, 0, 0, 0, 255, //
  0, -1, 0, 0, 255, //
  0, 0, -1, 0, 255, //
  0, 0, 0, 1, 0, //
];

class InvertGuard extends StatelessWidget {
  const InvertGuard({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!MediaQuery.invertColorsOf(context)) return child;
    return ColorFiltered(
      colorFilter: const ColorFilter.matrix(invertColorMatrix),
      child: child,
    );
  }
}
