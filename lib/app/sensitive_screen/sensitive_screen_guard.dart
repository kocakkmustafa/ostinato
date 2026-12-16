import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// OST-203: giriş/kayıt, hesap ve veli izni ekranları görünürken platforma
/// "hassas ekran" bayrağını iletir (Android: son uygulamalar görüntüsü /
/// eski sürümde FLAG_SECURE; iOS: arka planda örtü).
///
/// Bayrak SAYAÇLIDIR: yığılı iki hassas rota (Ayarlar → Hesap → Veli izni)
/// sırayla kapanırken maske erken kalkmaz. Platform yalnızca 0→1 ve 1→0
/// geçişinde bilgilendirilir. Kanal yoksa ya da hata verirse (web, masaüstü,
/// test) sessizce yutulur; ekran çalışmaya devam eder.
abstract final class SensitiveScreen {
  static const MethodChannel channel = MethodChannel(
    'ostinato/sensitive_screen',
  );

  static int _count = 0;

  /// Şu an açık hassas ekran sayısı (test ve tanılama için salt okunur).
  static int get activeCount => _count;

  /// Yalnız testler: bir testin düşmesi sayacı sonraki testlere sızdırmasın.
  @visibleForTesting
  static void debugReset() => _count = 0;

  static void _enter() {
    _count++;
    if (_count == 1) _send(true);
  }

  static void _leave() {
    if (_count == 0) return;
    _count--;
    if (_count == 0) _send(false);
  }

  static void _send(bool active) {
    // Kanal hatası ekranı bozmamalı; Future hatası da yutulur.
    channel
        .invokeMethod<void>('setActive', active)
        .then<void>((_) {}, onError: (Object _, StackTrace _) {});
  }
}

/// Alt ağacı hassas ekran olarak işaretler. Semantik ağaca ve düzene hiçbir
/// şey eklemez: `child` aynen döner.
class SensitiveScreenGuard extends StatefulWidget {
  const SensitiveScreenGuard({super.key, required this.child});

  final Widget child;

  @override
  State<SensitiveScreenGuard> createState() => _SensitiveScreenGuardState();
}

class _SensitiveScreenGuardState extends State<SensitiveScreenGuard> {
  @override
  void initState() {
    super.initState();
    SensitiveScreen._enter();
  }

  @override
  void dispose() {
    SensitiveScreen._leave();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
