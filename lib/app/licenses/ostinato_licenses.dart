import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show AssetBundle, rootBundle;

import '../app_locale.dart' show localized;
import '../design/ostinato_tokens.dart';
import 'third_party_notices.g.dart';

/// Üçüncü taraf lisans kaydı (OST-076). Flutter, pub paketlerinin ve motorun
/// metinlerini kendi `LicenseRegistry`sine (NOTICES.Z) koyar; burada onun
/// KARŞILAMADIĞI parçalar eklenir: yerel Maven/Pod bileşenleri ve MediaPipe
/// ikililerine derlenmiş parçalar (`third_party_notices.g.dart`; SBOM'dan ve
/// `tools/notice_texts/inside-mediapipe/` listesinden üretilir), paketlenmiş
/// yazı tipleri (OFL §2: metin dosyayla birlikte dağıtılır), ikon yazı tipi ve
/// poz modeli.
///
/// Hukuki görüş değildir; envanterdir. Poz işaret noktası modeli Google'ın
/// model kartına göre Apache-2.0'dır; `.task` içindeki algılayıcı alt modelin
/// kartı DOĞRULANMADI — metin bunu açıkça söyler.
const String ostinatoLicensesAppName = 'Ostinato';

/// Dile bağlı olmayan telif satırı (marka + yıl).
const String ostinatoLicensesBrandLine = '© 2026 Yula Lab.';

/// Telif satırı: marka + yıl dilden bağımsız, "tüm hakları saklıdır" ifadesi
/// 14 dil kataloğundan çözülür (OST-076).
String ostinatoLicensesLegaleseOf(BuildContext context) =>
    '$ostinatoLicensesBrandLine '
    '${localized(context, 'All rights reserved.', 'Tüm hakları saklıdır.')}';

const List<({String name, String asset})> _fontLicenses = [
  (name: 'Hanken Grotesk (font)', asset: 'assets/fonts/OFL-HankenGrotesk.txt'),
  (name: 'IBM Plex Mono (font)', asset: 'assets/fonts/OFL-IBMPlexMono.txt'),
  (
    name: 'Material Icons (font)',
    asset: 'assets/fonts/LICENSE-MaterialIcons.txt',
  ),
];

const String _modelNotice =
    'Pose model file assets/models/pose_landmarker_full.v1.task '
    '(MediaPipe pose_landmarker_full, float16, version 1).\n'
    'Source: https://storage.googleapis.com/mediapipe-models/pose_landmarker/'
    'pose_landmarker_full/float16/1/pose_landmarker_full.task\n'
    'SHA-256: 5134a3aad27a58b93da0088d431f366da362b44e3ccfbe3462b3827a839011b1\n\n'
    'The pose landmark model is covered by Google\'s model card '
    '"Model Card BlazePose GHUM 3D" (authors: Google, 16 April 2021; covers '
    'lite, full and heavy), which states it is licensed under the Apache '
    'License, Version 2.0.\n'
    'Model card: https://storage.googleapis.com/mediapipe-assets/'
    'Model%20Card%20BlazePose%20GHUM%203D.pdf\n'
    'The Apache License 2.0 text is shown on this page under '
    'com.google.mediapipe:tasks-vision.\n\n'
    'The person detector sub-model bundled inside the .task file has no model '
    'card of its own that we could find. The LiteRT community page '
    'https://huggingface.co/litert-community/MediaPipe-PoseLandmarker-Full '
    'declares the Apache License, Version 2.0 for the whole bundle and lists '
    'both sub-models with the sizes and hash prefixes found in this file. '
    'Limits: its bundle file has a different hash, the page is not marked as '
    'a verified organisation, and the Google model card it refers to does '
    'not name the detector.';

/// The note-beginning model was trained on CC BY 4.0 recordings, which asks
/// for the authors, the licence and what was changed to be named.
const String _onsetModelNotice =
    'The model that finds where guitar notes begin was trained by Yula Lab on '
    'GuitarSet 1.1.0: Qingyang Xi, Rachel M. Bittner, Johan Pauwels, Xuzhou '
    'Ye and Juan P. Bello, "GuitarSet: A Dataset for Guitar Transcription", '
    'ISMIR 2018.\n'
    'Source: https://zenodo.org/records/3371780\n'
    'Licence: Creative Commons Attribution 4.0 International, '
    'https://creativecommons.org/licenses/by/4.0/\n'
    'Changes: the recordings were filtered, turned into band energies and '
    'varied in level and noise for training. No recording is part of the app.';

bool _registered = false;

/// Kayıtları bir kez ekler (idempotent). `LicensePage` açılmadan önce çağrılır.
void registerOstinatoLicenses({AssetBundle? bundle}) {
  if (_registered) return;
  _registered = true;
  final AssetBundle assets = bundle ?? rootBundle;
  for (final ThirdPartyNotice notice in kThirdPartyNotices) {
    LicenseRegistry.addLicense(
      () => Stream<LicenseEntry>.value(
        LicenseEntryWithLineBreaks(notice.packages, notice.text),
      ),
    );
  }
  for (final font in _fontLicenses) {
    LicenseRegistry.addLicense(() async* {
      yield LicenseEntryWithLineBreaks(<String>[
        font.name,
      ], await assets.loadString(font.asset));
    });
  }
  LicenseRegistry.addLicense(
    () => Stream<LicenseEntry>.value(
      LicenseEntryWithLineBreaks(<String>[
        'pose_landmarker_full (model)',
      ], _modelNotice),
    ),
  );
  LicenseRegistry.addLicense(
    () => Stream<LicenseEntry>.value(
      const LicenseEntryWithLineBreaks(<String>[
        'note beginnings (model)',
      ], _onsetModelNotice),
    ),
  );
}

/// Yalnız testte: kayıt bayrağını sıfırlar (`LicenseRegistry.reset()` testte çağrılır).
@visibleForTesting
void resetOstinatoLicensesFlagForTest() {
  _registered = false;
}

/// Ayarlar'daki tek giriş: başlık Flutter'ın yerelleştirilmiş
/// "Licenses" metnidir (yeni kullanıcı cümlesi eklemez).
class OstinatoLicensesEntry extends StatelessWidget {
  const OstinatoLicensesEntry({super.key});

  @override
  Widget build(BuildContext context) {
    final String title = MaterialLocalizations.of(context).licensesPageTitle;
    return Padding(
      padding: const EdgeInsets.only(top: OstinatoSpace.mdPlus),
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: TextButton(
          key: const Key('ostinato-licenses-entry'),
          onPressed: () {
            registerOstinatoLicenses();
            Navigator.of(context).push<void>(
              MaterialPageRoute<void>(
                builder: (_) => LicensePage(
                  applicationName: ostinatoLicensesAppName,
                  applicationLegalese: ostinatoLicensesLegaleseOf(context),
                ),
              ),
            );
          },
          child: Text(title),
        ),
      ),
    );
  }
}
