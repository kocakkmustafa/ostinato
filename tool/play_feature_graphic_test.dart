// Draws the Google Play feature graphic (1024 x 500, 24-bit PNG, no alpha)
// from this repository only: app colours, the library mark, the bundled fonts
// and the real tab strip widget with a lesson of the guitar course. No image
// file goes in and no image model is used.
//
//   flutter test tool/play_feature_graphic_test.dart
//       compares the checked-in picture with a fresh drawing, byte for byte
//   OSTINATO_WRITE_PLAY_GRAPHIC=1 flutter test tool/play_feature_graphic_test.dart
//       writes the picture
//
// Sources and versions: docs/store/feature-graphics/README.md
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/app_locale.dart';
import 'package:ostinato/app/app_theme.dart';
import 'package:ostinato/app/design/ostinato_theme.dart';
import 'package:ostinato/app/practice/display/practice_display_copy.dart';
import 'package:ostinato/app/practice/loop/practice_marks.dart';
import 'package:ostinato/app/practice/loop/practice_score.dart';
import 'package:ostinato/app/practice/loop/practice_tab_strip.dart';
import 'package:ostinato/app/practice/loop/practice_visual_theme.dart';

const _picture = 'docs/store/feature-graphics/ostinato-play-feature-2.0.png';
const _lesson = 'content/v1/gtr/gtr-s2-m09-11.json';
const _size = Size(1024, 500);

/// Example marks for the first notes of the line; they are not a measurement.
const _marks = <int, StripMark>{
  2: StripMark(PracticeMark.correct),
  3: StripMark(PracticeMark.differentNote, observedMidi: 47),
  4: StripMark(PracticeMark.couldNotHear),
  5: StripMark(PracticeMark.correct),
};

Future<void> _loadFonts() async {
  const families = {
    'Hanken Grotesk': [
      'assets/fonts/HankenGrotesk-Regular.ttf',
      'assets/fonts/HankenGrotesk-Medium.ttf',
      'assets/fonts/HankenGrotesk-SemiBold.ttf',
    ],
    'IBM Plex Mono': ['assets/fonts/IBMPlexMono-Medium.ttf'],
  };
  for (final MapEntry(:key, :value) in families.entries) {
    final loader = FontLoader(key);
    for (final path in value) {
      loader.addFont(
        Future.value(ByteData.sublistView(File(path).readAsBytesSync())),
      );
    }
    await loader.load();
  }
}

/// PNG, colour type 2 (RGB, 8 bit). Play takes no alpha channel.
Uint8List _rgbPng(Uint8List rgba, int width, int height) {
  final raw = BytesBuilder();
  for (var y = 0; y < height; y++) {
    raw.addByte(0);
    for (var x = 0; x < width; x++) {
      final i = (y * width + x) * 4;
      if (rgba[i + 3] != 255) throw StateError('Transparent pixel at $x,$y');
      raw.add([rgba[i], rgba[i + 1], rgba[i + 2]]);
    }
  }
  final out = BytesBuilder()
    ..add([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]);
  void chunk(String type, List<int> data) {
    final body = [...ascii.encode(type), ...data];
    out
      ..add(_u32(data.length))
      ..add(body)
      ..add(_u32(_crc32(body)));
  }

  chunk('IHDR', [..._u32(width), ..._u32(height), 8, 2, 0, 0, 0]);
  chunk('sRGB', [0]);
  chunk('IDAT', ZLibEncoder(level: 9).convert(raw.takeBytes()));
  chunk('IEND', const []);
  return out.takeBytes();
}

List<int> _u32(int v) => [v >> 24 & 255, v >> 16 & 255, v >> 8 & 255, v & 255];

int _crc32(List<int> bytes) {
  var crc = 0xFFFFFFFF;
  for (final b in bytes) {
    crc ^= b;
    for (var k = 0; k < 8; k++) {
      crc = crc & 1 == 1 ? crc >> 1 ^ 0xEDB88320 : crc >> 1;
    }
  }
  return crc ^ 0xFFFFFFFF;
}

void main() {
  testWidgets('Play feature graphic', (tester) async {
    await tester.runAsync(_loadFonts);
    tester.view
      ..physicalSize = _size
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final lesson = jsonDecode(File(_lesson).readAsStringSync()) as Map;
    final score = PracticeScore.parse(lesson['practice']['sequence'] as String);
    final key = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: key,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          locale: const Locale('en'),
          supportedLocales: appSupportedLocales,
          localizationsDelegates: appLocalizationsDelegates,
          theme: ThemeData(
            brightness: Brightness.dark,
            fontFamily: 'Hanken Grotesk',
          ),
          home: _Graphic(score: score, title: lesson['title']['en'] as String),
        ),
      ),
    );
    // The language catalog is read from disk; draw only when the page is up.
    for (var i = 0; i < 100 && !tester.any(find.byType(_Graphic)); i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
    }
    await tester.pumpAndSettle();
    expect(find.byType(_Graphic), findsOneWidget);
    expect(tester.takeException(), isNull);

    final boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final png = await tester.runAsync(() async {
      final image = await boundary.toImage();
      final data = await image.toByteData();
      expect([image.width, image.height], [1024, 500]);
      image.dispose();
      return _rgbPng(data!.buffer.asUint8List(), 1024, 500);
    });

    final file = File(_picture);
    if (Platform.environment['OSTINATO_WRITE_PLAY_GRAPHIC'] == '1') {
      file.writeAsBytesSync(png!);
    }
    expect(file.readAsBytesSync(), png, reason: '$_picture is out of date');
  });
}

class _Graphic extends StatelessWidget {
  const _Graphic({required this.score, required this.title});

  final PracticeScore score;
  final String title;

  @override
  Widget build(BuildContext context) {
    final palette = OstinatoPalette.of(context);
    final theme = PracticeVisualThemeScope.of(context);
    return Scaffold(
      backgroundColor: palette.shell,
      body: Padding(
        padding: const EdgeInsets.fromLTRB(56, 48, 56, 44),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                // The library mark of the app, larger (library_screen.dart).
                Container(
                  width: 76,
                  height: 76,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(26),
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: OstinatoColors.brandSpectrum,
                    ),
                  ),
                ),
                const SizedBox(width: 24),
                Text(
                  'Ostinato',
                  style: hankenText(
                    size: 64,
                    weight: FontWeight.w600,
                    color: palette.ink,
                  ),
                ),
                const Spacer(),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    for (final line in const [
                      'Guitar and ear training.',
                      'It listens as you play.',
                    ])
                      Text(
                        line,
                        style: hankenText(
                          size: 27,
                          weight: FontWeight.w500,
                          color: palette.textBody,
                        ),
                      ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 32),
            Expanded(
              child: Container(
                clipBehavior: Clip.antiAlias,
                foregroundDecoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: palette.glassBorder, width: 1.5),
                ),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(24),
                  color: palette.notationPaper,
                ),
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
                      child: Row(
                        children: [
                          Text(
                            title,
                            style: hankenText(
                              size: 20,
                              weight: FontWeight.w600,
                              color: palette.ink,
                            ),
                          ),
                          const Spacer(),
                          for (final mark in const [
                            PracticeMark.correct,
                            PracticeMark.differentNote,
                            PracticeMark.couldNotHear,
                          ]) ...[
                            const SizedBox(width: 22),
                            _MarkKey(theme.style(mark)),
                            const SizedBox(width: 8),
                            Text(
                              practiceMarkLabel(context, mark),
                              style: hankenText(
                                size: 18,
                                weight: FontWeight.w500,
                                color: theme.style(mark).color,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    Expanded(
                      child: PracticeTabStrip(
                        score: score,
                        displayBeat: 6,
                        marks: _marks,
                        pixelsPerBeat: 104,
                        nowFraction: .49,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The mark's shape and colour beside its name. Drawn, because the bundled
/// fonts have no check mark or diamond.
class _MarkKey extends StatelessWidget {
  const _MarkKey(this.style);

  final MarkStyle style;

  @override
  Widget build(BuildContext context) {
    final diamond = style.shape == MarkShape.diamond;
    final filled = diamond || style.shape == MarkShape.filledCircle;
    return Transform.rotate(
      angle: diamond ? math.pi / 4 : 0,
      child: Container(
        width: diamond ? 11 : 14,
        height: diamond ? 11 : 14,
        decoration: BoxDecoration(
          shape: diamond ? BoxShape.rectangle : BoxShape.circle,
          color: filled ? style.color : null,
          border: filled ? null : Border.all(color: style.color, width: 1.5),
        ),
      ),
    );
  }
}
