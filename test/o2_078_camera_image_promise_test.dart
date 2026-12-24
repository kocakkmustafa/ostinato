import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/app_translation_catalog.dart';
import 'package:ostinato/app/screens/settings_copy.dart';
import 'package:ostinato/app/session_store.dart';

import 'support/l10n_union.dart';

/// O2-078: "Ostinato never saves the image and never sends it." The sentence
/// stands in 14 languages; this file fails when a store or send path for the
/// camera image appears in our code, so the sentence cannot outlive its truth.
///
/// What it reads: our Dart code (app and own packages), the native code of
/// `motion_camera` at the version this build resolves, and both permission
/// files. It does not read the closed pose library and it is no network
/// capture; `docs/support/FAQ.md` says so.

/// Turns a camera or screen image into bytes, a file or a video. The preview
/// itself is a texture: Dart gets its number, never its pixels.
final RegExp _imageCapture = RegExp(
  r'\b(takePicture|startVideoRecording|startImageStream|onLatestImageAvailable|'
  r'supportsImageStreaming|buildPreviewCapture|XFile|toImageSync|toImage|'
  r'toByteData|RenderRepaintBoundary|OffsetLayer|decodeImageFromPixels)\b',
);

/// A file, a store or a network inside a file that holds the camera.
final RegExp _storeOrSend = RegExp(
  r"dart:io|package:(http|supabase|supabase_flutter|path_provider|share_plus|"
  r"shared_preferences|dio)/|\b(HttpClient|MultipartRequest|WebSocket|"
  r"writeAsBytes|writeAsBytesSync|writeAsString|openWrite|uploadBinary)\b",
);

/// The same for the native half (Kotlin and Swift).
final RegExp _nativeStoreOrSend = RegExp(
  r'\b(FileOutputStream|OutputStream|openFileOutput|writeBytes|ImageCapture|'
  r'VideoCapture|MediaRecorder|MediaStore|MediaMuxer|compress|'
  r'HttpURLConnection|HttpsURLConnection|OkHttpClient|Socket|URLSession|'
  r'URLRequest|NWConnection|FileManager|FileHandle|UIImageWriteToSavedPhotosAlbum|'
  r'UISaveVideoAtPathToSavedPhotosAlbum|PHPhotoLibrary|AVCapturePhotoOutput|'
  r'AVCaptureMovieFileOutput|AVAssetWriter|jpegData|pngData|'
  r'CGImageDestinationCreateWithURL|heicData|writeJPEGRepresentation|'
  r'writePNGRepresentation|RandomAccessFile|outputStream|'
  // Pixels on their way to Dart, where any file could take them.
  r'toByteArray|copyPixelsToBuffer|CVPixelBufferGetBaseAddress)\b|'
  // Body points go to Dart as float32; raw bytes would be something else.
  r'FlutterStandardTypedData\(\s*bytes|\.write\(',
);

/// Our own Kotlin and Swift holds no camera and photographs no screen. Audio
/// code there may write files, so only these names are looked for.
final RegExp _nativeImage = RegExp(
  r'\b(PixelCopy|ImageCapture|VideoCapture|ImageReader|MediaProjection|'
  r'CameraManager|CameraX|ProcessCameraProvider|ACTION_IMAGE_CAPTURE|'
  r'AVCaptureSession|AVCapturePhotoOutput|AVCaptureVideoDataOutput|'
  r'UIImagePickerController|PHPickerViewController|drawHierarchy|'
  r'UIGraphicsImageRenderer|RPScreenRecorder)\b',
);

/// Packages that take pictures by themselves; none is in this app.
final RegExp _imagePackage = RegExp(
  r'^  (\w*(image_picker|screenshot|screen_recorder|document_scanner|'
  r'barcode_scan|mobile_scanner|photo_manager|image_gallery|gal)\w*):$',
  multiLine: true,
);

/// The only files that may hold a camera. A new one is read by a person
/// first, then named here.
const Set<String> _cameraFiles = {
  'lib/app/camera_pose_source.dart',
  'lib/app/camera_session.dart',
  'lib/app/practice/camera/mirror_camera.dart',
};

final RegExp _cameraImport = RegExp(
  r"""^\s*(import|export)\s+['"]package:(motion_camera|camera|camera_\w+)/""",
  multiLine: true,
);

/// Comments do not run.
String _code(String source) => source
    .replaceAll(RegExp(r'/\*.*?\*/', dotAll: true), '')
    .replaceAll(RegExp(r'(?<!:)//[^\n]*'), '');

List<String> _hits(RegExp what, String source) => [
  for (final m in what.allMatches(_code(source))) m.group(0)!,
];

Iterable<File> _files(Directory dir, List<String> endings) => dir
    .listSync(recursive: true)
    .whereType<File>()
    .where((f) => endings.any(f.path.endsWith));

Iterable<File> _ourDart() sync* {
  yield* _files(Directory('lib'), ['.dart']);
  for (final package in Directory('packages').listSync()) {
    final lib = Directory('${package.path}/lib');
    if (lib.existsSync()) yield* _files(lib, ['.dart']);
  }
}

Directory _motionCamera() {
  final config =
      jsonDecode(File('.dart_tool/package_config.json').readAsStringSync())
          as Map<String, Object?>;
  final entry = (config['packages']! as List<Object?>)
      .cast<Map<String, Object?>>()
      .singleWhere((p) => p['name'] == 'motion_camera');
  final root = Directory(
    '.dart_tool',
  ).absolute.uri.resolve(entry['rootUri']! as String);
  return Directory.fromUri(root);
}

void main() {
  group('the scan sees what it must see', () {
    test('a store or send path is found, a comment is not', () {
      expect(_hits(_imageCapture, 'await c.takePicture();'), isNotEmpty);
      expect(_hits(_imageCapture, 'c.startImageStream(send);'), isNotEmpty);
      expect(_hits(_imageCapture, '// takePicture'), isEmpty);
      expect(_hits(_storeOrSend, "import 'dart:io';"), isNotEmpty);
      expect(
        _hits(_storeOrSend, "import 'package:http/http.dart';"),
        isNotEmpty,
      );
      expect(
        _hits(_nativeStoreOrSend, 'val o = FileOutputStream(f)'),
        isNotEmpty,
      );
      expect(
        _hits(_nativeStoreOrSend, 'URLSession.shared.upload('),
        isNotEmpty,
      );
      expect(
        _cameraImport.hasMatch("import 'package:camera/camera.dart';"),
        isTrue,
      );
    });
  });

  group('no path stores or sends the camera image', () {
    test('no code of ours turns an image into bytes, a file or a video', () {
      final found = {
        for (final f in _ourDart())
          if (_hits(_imageCapture, f.readAsStringSync()) case final h
              when h.isNotEmpty)
            f.path: h,
      };
      expect(found, isEmpty);
    });

    test('only the three known files hold a camera', () {
      final holders = {
        for (final f in _ourDart())
          if (_cameraImport.hasMatch(f.readAsStringSync())) f.path,
      };
      expect(holders, _cameraFiles);
    });

    test('the files that hold a camera reach no file and no network', () {
      for (final path in _cameraFiles) {
        final source = File(path).readAsStringSync();
        expect(_hits(_storeOrSend, source), isEmpty, reason: path);
      }
    });

    test('the native camera code of this build writes and sends nothing', () {
      final root = _motionCamera();
      final sources = [
        ..._files(Directory('${root.path}/android/src/main'), ['.kt', '.java']),
        ..._files(Directory('${root.path}/ios/Classes'), [
          '.swift',
          '.m',
          '.mm',
        ]),
      ];
      expect(
        sources.map((f) => f.uri.pathSegments.last),
        containsAll(['MotionCameraPlugin.kt', 'MotionCameraPlugin.swift']),
      );
      for (final f in sources) {
        expect(
          _hits(_nativeStoreOrSend, f.readAsStringSync()),
          isEmpty,
          reason: f.path,
        );
      }
      for (final f in _files(Directory('${root.path}/lib'), ['.dart'])) {
        final source = f.readAsStringSync();
        expect(_hits(_imageCapture, source), isEmpty, reason: f.path);
        expect(_hits(_storeOrSend, source), isEmpty, reason: f.path);
        // The preview is a texture number, a reading is numbers: no bytes.
        expect(source, isNot(contains('Uint8List')), reason: f.path);
      }
    });

    test('our own native code and the packages take no picture', () {
      final sources = [
        ..._files(Directory('android/app/src/main'), ['.kt', '.java']),
        ..._files(Directory('ios/Runner'), ['.swift']),
      ];
      expect(sources, isNotEmpty);
      for (final f in sources) {
        expect(
          _hits(_nativeImage, f.readAsStringSync()),
          isEmpty,
          reason: f.path,
        );
      }
      final lock = File('pubspec.lock').readAsStringSync();
      expect(_imagePackage.allMatches(lock).map((m) => m[1]), isEmpty);
      expect(_imagePackage.hasMatch('  image_picker_ios:\n'), isTrue);
    });

    test('the mirror is covered in the app switcher, and only there', () {
      final preview = {
        for (final f in _ourDart())
          if (_code(f.readAsStringSync()).contains(RegExp(r'\.preview\(\)')))
            f.path,
      };
      const mirror = 'lib/app/practice/camera/mirror_hold_screen.dart';
      expect(preview, {mirror});
      expect(
        File(mirror).readAsStringSync(),
        contains('return SensitiveScreenGuard('),
      );
    });

    test('neither system may store: no storage and no photo permission', () {
      final manifest = File(
        'android/app/src/main/AndroidManifest.xml',
      ).readAsStringSync();
      for (final name in ['WRITE_EXTERNAL_STORAGE', 'READ_EXTERNAL_STORAGE']) {
        expect(
          manifest,
          matches(
            RegExp('android\\.permission\\.$name"\\s+tools:node="remove"'),
          ),
        );
      }
      final plist = File('ios/Runner/Info.plist').readAsStringSync();
      expect(plist, isNot(contains('NSPhotoLibrary')));
    });

    test('the summary keeps seven fields, none of them an image', () {
      final saved = PersistedSession(
        schemaVersion: 1,
        disciplineId: 'guitar',
        lessonId: 'gtr-s1-m01-02',
        completedAt: DateTime.utc(2026),
        elapsedSeconds: 60,
        sampleCount: 100,
        outCount: 3,
      ).toJson();
      expect(saved.keys, [
        'v',
        'disciplineId',
        'lessonId',
        'completedAt',
        'elapsedSeconds',
        'sampleCount',
        'outCount',
      ]);
      expect(saved.values, everyElement(anyOf(isA<int>(), isA<String>())));
    });
  });

  group('the sentence stands in 14 languages', () {
    // In Settings and on the page of the sitting lesson. Japanese and Korean
    // repeat the noun; the Korean lesson speaks in the friendlier form.
    const sentence = <String, List<String>>{
      'en': ['Ostinato never saves it and never sends it.'],
      'tr': ['Ostinato onu asla kaydetmez, asla göndermez.'],
      'de': ['Ostinato speichert es nie und sendet es nie.'],
      'fr': [
        'Ostinato ne l’enregistre jamais et ne l’envoie jamais.',
        "Ostinato ne l'enregistre jamais et ne l'envoie jamais.",
      ],
      'es-419': ['Ostinato nunca la guarda ni la envía.'],
      'pt-BR': ['o Ostinato nunca a salva nem a envia.'],
      'it': ['Ostinato non la salva mai e non la invia mai.'],
      'pl': ['Ostinato nigdy go nie zapisuje ani nie wysyła.'],
      'id': ['Ostinato tidak pernah menyimpan atau mengirimnya.'],
      'ja': ['Ostinatoが映像を保存したり送信したりすることは決してありません。'],
      'ko': [
        'Ostinato는 영상을 절대 저장하거나 전송하지 않습니다.',
        'Ostinato는 영상을 절대 저장하거나 전송하지 않아요.',
      ],
      'zh-Hans': ['Ostinato 绝不会保存或发送画面。', 'Ostinato 绝不会保存或发送图像。'],
      'ar': ['ولا يحفظها Ostinato أبدًا ولا يرسلها أبدًا.'],
      'hi': ['Ostinato उसे कभी नहीं सहेजता और कभी नहीं भेजता।'],
    };

    test('every language is covered', () {
      expect(sentence.keys.toSet(), supportedLanguageTags.toSet());
    });

    for (final tag in supportedLanguageTags) {
      test(tag, () {
        final messages = l10nMessages(tag);
        for (final id in ['13a566af9050260e', '09fa6854b9ec5092']) {
          final text = messages[id];
          expect(text, isA<String>(), reason: id);
          expect(
            sentence[tag]!.where((text! as String).contains),
            hasLength(1),
            reason: '$id: $text',
          );
        }
      });
    }

    test('the FAQ says it in both of its languages', () {
      final faq = File('docs/support/FAQ.md').readAsStringSync();
      expect(faq, contains(sentence['en']!.single));
      expect(faq, contains(sentence['tr']!.single));
    });

    test('the lesson and Settings show it', () {
      expect(SettingsCopy.cameraBody.$1, contains(sentence['en']!.single));
      expect(SettingsCopy.cameraBody.$2, contains(sentence['tr']!.single));
      final lesson = File(
        'content/v1/gtr/gtr-s1-m01-02.json',
      ).readAsStringSync();
      expect(lesson, contains(sentence['en']!.single));
      expect(lesson, contains(sentence['tr']!.single));
    });
  });
}
