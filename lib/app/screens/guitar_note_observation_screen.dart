import 'dart:async';

import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';

import '../account_connection.dart';
import '../app_locale.dart';
import '../app_theme.dart';
import '../audio/audio_capture_channel.dart';
import '../audio/guitar_note_observation_controller.dart';
import '../audio/mic_permission_gate.dart';
import '../design/large_text.dart';
import '../design/ostinato_theme.dart';
import '../design/ostinato_tokens.dart';
import '../device_accuracy_copy.dart';
import '../design/widgets.dart';
import '../guitar_session_preparation.dart';
import '../tuner/session_tuning_gate.dart';
import '../tuner/tuner_copy.dart';
import '../tuner/tuner_screen.dart';
import '../ui_copy.dart';

/// Optional practice instrument; no target prompt, assessment or progress write.
class GuitarNoteObservationScreen extends StatefulWidget {
  const GuitarNoteObservationScreen({
    super.key,
    this.controller,
    this.preparation,
  });
  final GuitarNoteObservationController? controller;
  final GuitarSessionPreparation? preparation;
  @override
  State<GuitarNoteObservationScreen> createState() =>
      _GuitarNoteObservationScreenState();
}

class _GuitarNoteObservationScreenState
    extends State<GuitarNoteObservationScreen> {
  late final GuitarSessionPreparation _preparation =
      widget.preparation ?? GuitarSessionPreparation();
  GuitarNoteObservationController? _controller;
  bool _loadingFailed = false, _accountInitialized = false;
  String? _accountId;
  @override
  void initState() {
    super.initState();
    _preparation.addListener(_preparationChanged);
    if (widget.controller != null) {
      _attach(widget.controller!);
    } else {
      GuitarObservationConfig.load().then(
        (config) {
          if (mounted) _attach(GuitarNoteObservationController(config: config));
        },
        onError: (Object _) {
          if (mounted) setState(() => _loadingFailed = true);
        },
      );
    }
  }

  void _attach(GuitarNoteObservationController controller) {
    _controller = controller;
    controller.addListener(_changed);
    if (!_preparation.isAcknowledged && controller.isActive) {
      unawaited(controller.stop());
    }
    if (mounted) setState(() {});
  }

  /// O2-065: how often readiness was taken back. A start tapped before that is
  /// over, also when readiness was given again meanwhile.
  int _withdrawn = 0;

  void _preparationChanged() {
    if (!_preparation.isAcknowledged) ++_withdrawn;
    if (!_preparation.isAcknowledged && (_controller?.isActive ?? false)) {
      unawaited(_controller!.stop());
    }
    if (mounted) setState(() {});
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final id = AccountScope.maybeOf(context)?.currentUserId;
    if (_accountInitialized && id != _accountId) {
      unawaited(_controller?.stop());
      _preparation.afterBreak();
    }
    _accountInitialized = true;
    _accountId = id;
  }

  @override
  void dispose() {
    _preparation.removeListener(_preparationChanged);
    if (widget.preparation == null) _preparation.dispose();
    _controller?.removeListener(_changed);
    unawaited(_controller?.stop());
    if (widget.controller == null) _controller?.dispose();
    super.dispose();
  }

  String _message(
    BuildContext context,
    GuitarNoteObservationController controller,
  ) {
    if (!controller.isActive &&
        (controller.captureClosePending ||
            controller.captureClosePhase == AudioCaptureClosePhase.closing ||
            controller.captureClosePhase ==
                AudioCaptureClosePhase.unconfirmedInFlight)) {
      return localized(
        context,
        'The microphone is still closing, or the phone has not confirmed that it is closed. Listening stays off. Refresh the status; this does not start a new recording.',
        'Mikrofon hâlâ kapanıyor ya da telefon, mikrofonun kapandığını doğrulamadı. Dinleme kapalı kalır. Durumu yenile; bu yeni bir kayıt başlatmaz.',
      );
    }
    if (!controller.isActive &&
        controller.captureClosePhase == AudioCaptureClosePhase.running) {
      return controller.canRetryCaptureClose
          ? localized(
              context,
              'A previous microphone attempt still reports running. Request its closure before choosing a new start.',
              'Önceki mikrofon denemesi hâlâ çalışıyor görünüyor. Yeni başlatmayı seçmeden önce kapatılmasını iste.',
            )
          : localized(
              context,
              'Another microphone attempt still reports running. Wait or refresh its status; this screen cannot close that active attempt. If the device microphone indicator remains on, close the app.',
              'Başka bir mikrofon denemesi hâlâ çalışıyor görünüyor. Bekle veya durumunu yenile; bu ekran o etkin denemeyi kapatamaz. Cihazın mikrofon göstergesi açık kalırsa uygulamayı kapat.',
            );
    }
    if (!controller.isActive && controller.canRetryCaptureClose) {
      return localized(
        context,
        'The microphone may still be open. Try closing it again. This only closes it; starting again is a separate choice.',
        'Mikrofon hâlâ açık olabilir. Kapatmayı yeniden dene. Bu yalnız kapatır; yeniden başlatmak ayrı bir seçimdir.',
      );
    }
    if (!controller.isActive && !controller.captureGateReady) {
      return localized(
        context,
        'It is not known whether the microphone is closed. Listening stays off until the phone confirms that it is closed. Refresh the microphone status.',
        'Mikrofonun kapanıp kapanmadığı bilinmiyor. Telefon, mikrofonun kapandığını doğrulayana kadar dinleme kapalı kalır. Mikrofon durumunu yenile.',
      );
    }
    if (controller.captureStopFailed) {
      return localized(
        context,
        'Microphone closure could not be confirmed. Observation cannot restart from this screen. Check the device microphone indicator; if it remains on, close the app. You can continue the course without the microphone.',
        'Mikrofonun kapatıldığı doğrulanamadı. Bu ekranda gözlem yeniden başlatılamaz. Cihazın mikrofon göstergesini denetle; açık kalırsa uygulamayı kapat. Kursa mikrofon olmadan devam edebilirsin.',
      );
    }
    if (controller.isCaptureStopping) {
      return switch (controller.phase) {
        NoteObservationPhase.analysisTimedOut => localized(
          context,
          'Audio analysis did not finish in time. Stopping the microphone; closure has not been confirmed. This is a processing issue, not a playing result. You can continue the course while observation is unavailable.',
          'Ses analizi zamanında tamamlanmadı. Mikrofon durduruluyor; kapatıldığı doğrulanmadı. Bu bir işlem sorunu, çalma sonucu değil. Gözlem kullanılamazken kursa devam edebilirsin.',
        ),
        NoteObservationPhase.analysisSettling => localized(
          context,
          'Stopping the microphone while earlier audio analysis finishes; closure has not been confirmed. No playing result was produced. You can continue the course.',
          'Önceki ses analizi tamamlanırken mikrofon durduruluyor; kapatıldığı doğrulanmadı. Çalma sonucu üretilmedi. Kursa devam edebilirsin.',
        ),
        _ => localized(
          context,
          'Requesting microphone stop; closure has not been confirmed. Observation cannot restart while the stop request is pending. Wait, then refresh the microphone status.',
          'Mikrofonun durdurulması isteniyor; kapatıldığı doğrulanmadı. Durdurma isteği beklerken gözlem yeniden başlatılamaz. Bekle, sonra mikrofon durumunu yenile.',
        ),
      };
    }
    return switch (controller.phase) {
      NoteObservationPhase.idle => localized(
        context,
        'Note observation is stopped. Start only when you want to observe.',
        'Nota gözlemi durdu. Yalnız gözlem yapmak istediğinde başlat.',
      ),
      NoteObservationPhase.starting => localized(
        context,
        'Waiting for microphone permission and input…',
        'Mikrofon izni ve giriş bekleniyor…',
      ),
      NoteObservationPhase.checkingInput => localized(
        context,
        'Checking the microphone input. If the built-in microphone cannot be identified, capture will stop.',
        'Mikrofon girişi denetleniyor. Dahili mikrofon belirlenemezse kayıt duracak.',
      ),
      NoteObservationPhase.calibrating => localized(
        context,
        'Keep the room quiet for two seconds; leave the strings silent.',
        'İki saniye odayı sessiz tut; telleri sessiz bırak.',
      ),
      NoteObservationPhase.listening => localized(
        context,
        'Play one string, let it settle, then damp it before the next note.',
        'Tek tel çal, sesin yerleşmesini bekle ve sonraki notadan önce sustur.',
      ),
      NoteObservationPhase.noResult => localized(
        context,
        'No clear single note. Damp other strings, stop accompaniment and try a steady tone.',
        'Belirgin tek nota yok. Diğer telleri sustur, eşliği kapat ve kararlı bir ses dene.',
      ),
      NoteObservationPhase.analysisTimedOut => localized(
        context,
        'Audio analysis did not finish in time. Note observation stopped and the app’s microphone stop request finished. If the device microphone indicator stays on, close the app. This is a processing issue, not a playing result. You can continue the course and retry when the control enables.',
        'Ses analizi zamanında tamamlanmadı. Nota gözlemi durdu ve uygulamanın mikrofon durdurma isteği tamamlandı. Cihazın mikrofon göstergesi açık kalırsa uygulamayı kapat. Bu bir işlem sorunu, çalma sonucu değil. Kursa devam edebilir, düğme kullanılabilir olduğunda yeniden deneyebilirsin.',
      ),
      NoteObservationPhase.analysisSettling => localized(
        context,
        'Note observation stopped and the app’s microphone stop request finished while earlier analysis settles. If the device microphone indicator stays on, close the app. No playing result was produced; you can continue the course.',
        'Önceki analiz tamamlanırken nota gözlemi durdu ve uygulamanın mikrofon durdurma isteği tamamlandı. Cihazın mikrofon göstergesi açık kalırsa uygulamayı kapat. Çalma sonucu üretilmedi; kursa devam edebilirsin.',
      ),
      NoteObservationPhase.permissionDenied => uiText(
        context,
        TunerCopy.phaseDenied,
      ),
      NoteObservationPhase.permissionDeniedPermanent => localized(
        context,
        "Microphone access is off. You can allow it in the phone's settings, or continue the course without it.",
        'Mikrofon erişimi kapalı. Telefonun ayarlarından izin verebilir ya da kursa mikrofonsuz devam edebilirsin.',
      ),
      NoteObservationPhase.unsupportedInput => localized(
        context,
        'This observation supports the built-in microphone only. Change the input, stop and start again.',
        'Bu gözlem yalnız dahili mikrofonu destekler. Girişi değiştir, durdur ve yeniden başlat.',
      ),
      NoteObservationPhase.unavailable => localized(
        context,
        'Note observation stopped or could not open. Return to the foreground and retry if the control enables.',
        'Nota gözlemi durdu veya açılamadı. Ön plana döndüğünde düğme kullanılabiliyorsa yeniden dene.',
      ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    final tuning = controller?.tuning ?? NoteTuning.unknown;
    // A tuning far from note centres makes the nearest-note label misleading.
    final value = tuning == NoteTuning.tuneFirst
        ? null
        : controller?.observation;
    final tuningCents = controller?.tuningCents;
    final p = OstinatoPalette.of(context);
    final hue = p.guitar;
    const names = [
      'C',
      'C♯',
      'D',
      'D♯',
      'E',
      'F',
      'F♯',
      'G',
      'G♯',
      'A',
      'A♯',
      'B',
    ];
    return Scaffold(
      backgroundColor: OstinatoPalette.of(context).surface,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: textRoom(
            context,
            const EdgeInsets.fromLTRB(
              OstinatoSpace.xlMinus,
              OstinatoSpace.mdPlus,
              OstinatoSpace.xlMinus,
              OstinatoSpace.xxl,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              GlassIconButton(
                icon: '‹',
                semanticLabel: localized(context, 'Back', 'Geri'),
                onTap: () => Navigator.of(context).pop(),
              ),
              const SizedBox(height: OstinatoSpace.xlMinus),
              Text(
                localized(
                  context,
                  'Approximate note observation',
                  'Yaklaşık nota gözlemi',
                ),
                style: hankenText(
                  size: OstinatoType.headingPlus,
                  weight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: OstinatoSpace.md),
              Text(
                uiText(context, DeviceAccuracyCopy.observationNote),
                style: hankenText(size: OstinatoType.small, height: 1.5),
              ),
              const SizedBox(height: OstinatoSpace.lgPlus),
              _sessionPreparationCard(context),
              const SizedBox(height: OstinatoSpace.lgPlus),
              // F4.1 session-start tuning gate, beside (not replacing) the
              // held-note tuning check below.
              SessionTuningGateCard(onTune: (context) => openTuner(context)),
              const SizedBox(height: OstinatoSpace.lgPlus),
              GlassCard(
                gradientColors: hue.grad,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    kicker(
                      localized(
                        context,
                        'OBSERVED · APPROXIMATE',
                        'GÖZLENEN · YAKLAŞIK',
                      ),
                      color: hue.ink,
                    ),
                    const SizedBox(height: OstinatoSpace.md),
                    Text(
                      value == null
                          ? '—'
                          : musicPitch(
                              context,
                              '${names[value.midi % 12]}${value.midi ~/ 12 - 1}',
                            ),
                      key: const Key('observed-note'),
                      style: hankenText(
                        size: OstinatoType.figure,
                        weight: FontWeight.w600,
                      ),
                    ),
                    if (value != null) ...[
                      Text(
                        '${appDecimal(context, value.hz, 1)} Hz',
                        style: monoText(color: hue.ink),
                      ),
                      const SizedBox(height: OstinatoSpace.xsPlus),
                      Text(
                        localized(
                          context,
                          '{v0}{v1} cents from nearest note center (A4 = 440 Hz)',
                          '{v0}{v1} cent: en yakın nota merkezine göre (La4 = 440 Hz)',
                          values: {
                            'v0': value.centsFromCenter >= 0 ? '+' : '',
                            'v1': AppDecimal(value.centsFromCenter, 0),
                          },
                        ),
                        style: hankenText(
                          size: OstinatoType.captionPlus,
                          height: 1.5,
                        ),
                      ),
                    ],
                    if (tuning == NoteTuning.tuneFirst) ...[
                      const SizedBox(height: OstinatoSpace.smPlus),
                      Text(
                        localized(
                          context,
                          'Tune first: held notes sound more than 30 cents from the nearest note, so note names are hidden. Tune with an external tuner, then hold one open string.',
                          'Önce akort et: tutulan notalar en yakın notadan 30 centten fazla uzak duyuluyor; bu yüzden nota adları gizlendi. Harici akort cihazıyla akort et, sonra bir açık teli tınlat.',
                        ),
                        key: const Key('observation-tuning'),
                        style: hankenText(
                          size: OstinatoType.small,
                          height: 1.5,
                        ),
                      ),
                    ] else if (tuning == NoteTuning.check &&
                        tuningCents != null) ...[
                      const SizedBox(height: OstinatoSpace.smPlus),
                      Text(
                        localized(
                          context,
                          'Check tuning: held notes sound about {v0} cents from the nearest note. Use an external tuner.',
                          'Akordu kontrol et: tutulan notalar en yakın notadan yaklaşık {v0} cent uzak duyuluyor. Harici akort cihazı kullan.',
                          values: {'v0': AppDecimal(tuningCents.abs(), 0)},
                        ),
                        key: const Key('observation-tuning'),
                        style: hankenText(
                          size: OstinatoType.small,
                          height: 1.5,
                        ),
                      ),
                    ],
                    const SizedBox(height: OstinatoSpace.mdPlus),
                    Text(
                      _loadingFailed
                          ? localized(
                              context,
                              'Observation could not load. The course is still available. Go back and open this screen again.',
                              'Gözlem yüklenemedi. Kurs kullanılabilir. Geri dönüp bu ekranı yeniden aç.',
                            )
                          : controller == null
                          ? localized(context, 'Loading…', 'Yükleniyor…')
                          : _message(context, controller),
                      key: const Key('observation-status'),
                      style: hankenText(size: OstinatoType.small, height: 1.5),
                    ),
                    const SizedBox(height: OstinatoSpace.lgPlus),
                    if (controller != null)
                      Wrap(
                        spacing: OstinatoSpace.md,
                        runSpacing: OstinatoSpace.sm,
                        children: [
                          FilledButton.icon(
                            key: const Key('observation-start-stop'),
                            onPressed: controller.isActive
                                ? () => unawaited(controller.stop())
                                : !_preparation.isAcknowledged ||
                                      !controller.canStart
                                ? null
                                : () {
                                    if (_preparation.isAcknowledged &&
                                        controller.canStart) {
                                      final withdrawn = _withdrawn;
                                      // Permission first; the action is
                                      // minted for this route afterwards.
                                      unawaited(
                                        MicPermissionGate.startAfterPermission(
                                          context,
                                          (action) => controller.start(
                                            captureAction: action,
                                          ),
                                          wanted: () => withdrawn == _withdrawn,
                                        ),
                                      );
                                    }
                                  },
                            icon: Icon(
                              controller.isActive ? Icons.stop : Icons.mic_none,
                            ),
                            label: Text(
                              controller.isActive
                                  ? localized(
                                      context,
                                      'Stop microphone',
                                      'Mikrofonu durdur',
                                    )
                                  : localized(
                                      context,
                                      'Start with permission',
                                      'İzinle başlat',
                                    ),
                            ),
                          ),
                          if (controller.phase ==
                              NoteObservationPhase.permissionDeniedPermanent)
                            TextButton(
                              onPressed: openAppSettings,
                              child: Text(
                                localized(
                                  context,
                                  'Open phone settings',
                                  'Telefon ayarlarını aç',
                                ),
                              ),
                            ),
                          if (!controller.isActive &&
                              !controller.captureGateReady &&
                              !controller.canRetryCaptureClose)
                            TextButton(
                              key: const Key('observation-close-refresh'),
                              onPressed: () =>
                                  unawaited(controller.refreshCaptureStatus()),
                              child: Text(
                                localized(
                                  context,
                                  'Refresh microphone status',
                                  'Mikrofon durumunu yenile',
                                ),
                              ),
                            ),
                          if (!controller.isActive &&
                              controller.canRetryCaptureClose)
                            TextButton(
                              key: const Key('observation-close-retry'),
                              onPressed: () =>
                                  unawaited(controller.retryCaptureClose()),
                              child: Text(
                                controller.captureClosePhase ==
                                        AudioCaptureClosePhase.running
                                    ? localized(
                                        context,
                                        'Close previous microphone',
                                        'Önceki mikrofonu kapat',
                                      )
                                    : localized(
                                        context,
                                        'Retry microphone close',
                                        'Mikrofonu kapatmayı yeniden dene',
                                      ),
                              ),
                            ),
                        ],
                      ),
                  ],
                ),
              ),
              const SizedBox(height: OstinatoSpace.lgPlus),
              Text(
                localized(
                  context,
                  'Audio stays in temporary memory on this device. It is never recorded or uploaded. Leaving this screen, changing account or losing the foreground stops observation and requests microphone closure; resuming does not restart it. If the device microphone indicator stays on, close the app.',
                  'Ses bu cihazda geçici bellekte kalır; kaydedilmez veya yüklenmez. Ekrandan çıkış, hesap değişimi ve ön plandan ayrılma gözlemi durdurur ve mikrofonun kapatılmasını ister; geri dönüşte kendiliğinden başlamaz. Cihazın mikrofon göstergesi açık kalırsa uygulamayı kapat.',
                ),
                style: hankenText(size: OstinatoType.captionPlus, height: 1.5),
              ),
              const SizedBox(height: OstinatoSpace.md),
              Text(
                localized(
                  context,
                  'No chord, timing, loudness, correctness or mastery score is produced. Overlapping notes can still resemble one harmonic family; do not use this display to judge a chord. The course can be completed without the microphone.',
                  'Akor, zamanlama, ses yüksekliği, doğruluk veya ustalık puanı üretilmez. Üst üste notalar bazen tek armonik aileye benzeyebilir; bu gösterimle akor değerlendirme. Kurs mikrofonsuz tamamlanabilir.',
                ),
                style: hankenText(
                  size: OstinatoType.captionPlus,
                  color: OstinatoPalette.of(context).textMuted,
                  height: 1.5,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _sessionPreparationCard(BuildContext context) => GlassCard(
    key: const Key('note-session-preparation'),
    gradientColors: OstinatoPalette.of(context).guitar.grad,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        kicker(
          localized(context, 'BEFORE PLAYING TODAY', 'BUGÜN ÇALMADAN ÖNCE'),
          color: OstinatoPalette.of(context).guitar.ink,
        ),
        const SizedBox(height: OstinatoSpace.smNudge),
        Text(
          localized(
            context,
            'Support the guitar so both hands can release. If tuning is needed, check string letters and octaves with an external tuner; do not force a peg. Begin with a few easy open-string plucks and full hand release.',
            'Gitarı iki elin de gevşeyebileceği şekilde destekle. Akort gerekiyorsa tel adlarını ve oktavları harici akort cihazıyla denetle; burguyu zorlama. Birkaç kolay açık tel sesi ve tam el gevşetmesiyle başla.',
          ),
          style: hankenText(size: OstinatoType.small, height: 1.5),
        ),
        const SizedBox(height: OstinatoSpace.sm),
        Text(
          localized(
            context,
            'Pause for hand, neck, shoulder or hearing discomfort or tingling. This is your own check, not an app verdict about safety, posture or tuning. You can read this screen without starting the microphone.',
            'El, boyun, omuz veya işitme rahatsızlığı ya da karıncalanmada ara ver. Bu senin denetimin; uygulamanın güvenlik, duruş veya akort hükmü değil. Mikrofonu açmadan bu ekranı okuyabilirsin.',
          ),
          style: hankenText(size: OstinatoType.captionPlus, height: 1.5),
        ),
        const SizedBox(height: OstinatoSpace.smPlus),
        if (!_preparation.isAcknowledged)
          FilledButton(
            key: const Key('note-session-acknowledge'),
            onPressed: _preparation.acknowledge,
            child: Text(
              localized(
                context,
                'I checked this and may practise',
                'Denetledim, çalışabilirim',
              ),
            ),
          )
        else
          TextButton(
            key: const Key('note-session-after-break'),
            onPressed: _preparation.afterBreak,
            child: Text(
              localized(
                context,
                'After a break: prepare again',
                'Aradan sonra: yeniden hazırlan',
              ),
            ),
          ),
      ],
    ),
  );
}
