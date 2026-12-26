import 'package:flutter/material.dart';

import 'design/large_text.dart';
import 'design/ostinato_theme.dart'
    show InstrumentHue, InstrumentHues, OstinatoColors;
import 'design/ostinato_tokens.dart';

/// Presentation colors only. Measurement ranges, score values, note identity,
/// ownership epochs, progress revisions and content bytes do not belong here.
@immutable
final class OstinatoPalette extends ThemeExtension<OstinatoPalette> {
  const OstinatoPalette({
    required this.ink,
    required this.inkSoft,
    required this.textBody,
    required this.textMuted,
    required this.textFaint,
    required this.textMono,
    required this.shell,
    required this.surface,
    required this.warnInk,
    required this.error,
    required this.onError,
    required this.success,
    required this.primary,
    required this.onPrimary,
    required this.focus,
    required this.outline,
    required this.divider,
    required this.glassStart,
    required this.glassEnd,
    required this.glassBorder,
    required this.glassShadow,
    required this.controlSurface,
    required this.controlBorder,
    required this.disabledBackground,
    required this.disabledForeground,
    required this.selection,
    required this.notationPaper,
    required this.notationInk,
    required this.guitar,
    required this.voice,
    required this.piano,
  });

  final Color ink;
  final Color inkSoft;
  final Color textBody;
  final Color textMuted;
  final Color textFaint;
  final Color textMono;
  final Color shell;
  final Color surface;
  final Color warnInk;
  final Color error;
  final Color onError;
  final Color success;
  final Color primary;
  final Color onPrimary;
  final Color focus;
  final Color outline;
  final Color divider;
  final Color glassStart;
  final Color glassEnd;
  final Color glassBorder;
  final Color glassShadow;
  final Color controlSurface;
  final Color controlBorder;
  final Color disabledBackground;
  final Color disabledForeground;
  final Color selection;
  final Color notationPaper;
  final Color notationInk;
  final InstrumentHue guitar;
  final InstrumentHue voice;
  final InstrumentHue piano;

  static OstinatoPalette of(BuildContext context) {
    final theme = Theme.of(context);
    return theme.extension<OstinatoPalette>() ??
        (theme.brightness == Brightness.dark ? dark : light);
  }

  InstrumentHue instrument(String id) => switch (id) {
    'voice' => voice,
    'piano' => piano,
    _ => guitar,
  };

  @override
  OstinatoPalette copyWith({
    Color? ink,
    Color? inkSoft,
    Color? textBody,
    Color? textMuted,
    Color? textFaint,
    Color? textMono,
    Color? shell,
    Color? surface,
    Color? warnInk,
    Color? error,
    Color? onError,
    Color? success,
    Color? primary,
    Color? onPrimary,
    Color? focus,
    Color? outline,
    Color? divider,
    Color? glassStart,
    Color? glassEnd,
    Color? glassBorder,
    Color? glassShadow,
    Color? controlSurface,
    Color? controlBorder,
    Color? disabledBackground,
    Color? disabledForeground,
    Color? selection,
    Color? notationPaper,
    Color? notationInk,
    InstrumentHue? guitar,
    InstrumentHue? voice,
    InstrumentHue? piano,
  }) => OstinatoPalette(
    ink: ink ?? this.ink,
    inkSoft: inkSoft ?? this.inkSoft,
    textBody: textBody ?? this.textBody,
    textMuted: textMuted ?? this.textMuted,
    textFaint: textFaint ?? this.textFaint,
    textMono: textMono ?? this.textMono,
    shell: shell ?? this.shell,
    surface: surface ?? this.surface,
    warnInk: warnInk ?? this.warnInk,
    error: error ?? this.error,
    onError: onError ?? this.onError,
    success: success ?? this.success,
    primary: primary ?? this.primary,
    onPrimary: onPrimary ?? this.onPrimary,
    focus: focus ?? this.focus,
    outline: outline ?? this.outline,
    divider: divider ?? this.divider,
    glassStart: glassStart ?? this.glassStart,
    glassEnd: glassEnd ?? this.glassEnd,
    glassBorder: glassBorder ?? this.glassBorder,
    glassShadow: glassShadow ?? this.glassShadow,
    controlSurface: controlSurface ?? this.controlSurface,
    controlBorder: controlBorder ?? this.controlBorder,
    disabledBackground: disabledBackground ?? this.disabledBackground,
    disabledForeground: disabledForeground ?? this.disabledForeground,
    selection: selection ?? this.selection,
    notationPaper: notationPaper ?? this.notationPaper,
    notationInk: notationInk ?? this.notationInk,
    guitar: guitar ?? this.guitar,
    voice: voice ?? this.voice,
    piano: piano ?? this.piano,
  );

  @override
  OstinatoPalette lerp(covariant OstinatoPalette? other, double t) {
    if (other == null) return this;
    return OstinatoPalette(
      ink: Color.lerp(ink, other.ink, t)!,
      inkSoft: Color.lerp(inkSoft, other.inkSoft, t)!,
      textBody: Color.lerp(textBody, other.textBody, t)!,
      textMuted: Color.lerp(textMuted, other.textMuted, t)!,
      textFaint: Color.lerp(textFaint, other.textFaint, t)!,
      textMono: Color.lerp(textMono, other.textMono, t)!,
      shell: Color.lerp(shell, other.shell, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      warnInk: Color.lerp(warnInk, other.warnInk, t)!,
      error: Color.lerp(error, other.error, t)!,
      onError: Color.lerp(onError, other.onError, t)!,
      success: Color.lerp(success, other.success, t)!,
      primary: Color.lerp(primary, other.primary, t)!,
      onPrimary: Color.lerp(onPrimary, other.onPrimary, t)!,
      focus: Color.lerp(focus, other.focus, t)!,
      outline: Color.lerp(outline, other.outline, t)!,
      divider: Color.lerp(divider, other.divider, t)!,
      glassStart: Color.lerp(glassStart, other.glassStart, t)!,
      glassEnd: Color.lerp(glassEnd, other.glassEnd, t)!,
      glassBorder: Color.lerp(glassBorder, other.glassBorder, t)!,
      glassShadow: Color.lerp(glassShadow, other.glassShadow, t)!,
      controlSurface: Color.lerp(controlSurface, other.controlSurface, t)!,
      controlBorder: Color.lerp(controlBorder, other.controlBorder, t)!,
      disabledBackground: Color.lerp(
        disabledBackground,
        other.disabledBackground,
        t,
      )!,
      disabledForeground: Color.lerp(
        disabledForeground,
        other.disabledForeground,
        t,
      )!,
      selection: Color.lerp(selection, other.selection, t)!,
      notationPaper: Color.lerp(notationPaper, other.notationPaper, t)!,
      notationInk: Color.lerp(notationInk, other.notationInk, t)!,
      guitar: _lerpHue(guitar, other.guitar, t),
      voice: _lerpHue(voice, other.voice, t),
      piano: _lerpHue(piano, other.piano, t),
    );
  }

  // OST-023: the light neutral roles, glass fill and instrument hues are read
  // from the token classes of `design/ostinato_theme.dart` (one source).
  static const light = OstinatoPalette(
    ink: OstinatoColors.ink,
    inkSoft: OstinatoColors.inkSoft,
    textBody: OstinatoColors.textBody,
    textMuted: OstinatoColors.textMuted,
    textFaint: OstinatoColors.textFaint,
    textMono: OstinatoColors.textMono,
    shell: OstinatoColors.shell,
    surface: OstinatoColors.surface,
    warnInk: OstinatoColors.warnInk,
    error: Color(0xFF9B2420),
    onError: Color(0xFFFFFFFF),
    success: Color(0xFF28664A),
    primary: Color(0xFF5F4CA0),
    onPrimary: Color(0xFFFFFFFF),
    focus: Color(0xFF5F4CA0),
    outline: Color(0xFF82748E),
    divider: Color(0xFFB8ADBF),
    glassStart: OstinatoColors.glassStart,
    glassEnd: OstinatoColors.glassEnd,
    glassBorder: Color(0xD9FFFFFF),
    glassShadow: Color(0x2940305A),
    controlSurface: Color(0xFFEAE4F0),
    controlBorder: Color(0xFF82748E),
    disabledBackground: Color(0xFFDDD7E4),
    disabledForeground: Color(0xFF645C70),
    selection: Color(0xFFE1D5F5),
    notationPaper: Color(0xFFFFFDF8),
    notationInk: Color(0xFF2A2533),
    guitar: InstrumentHues.guitar,
    voice: InstrumentHues.voice,
    piano: InstrumentHues.piano,
  );

  static const dark = OstinatoPalette(
    ink: Color(0xFFF0EBF6),
    inkSoft: Color(0xFFE3DCEB),
    textBody: Color(0xFFD6CFDF),
    textMuted: Color(0xFFBEB4CE),
    textFaint: Color(0xFFBEB4CE),
    textMono: Color(0xFFBCB2CD),
    shell: Color(0xFF1A1721),
    surface: Color(0xFF24202E),
    warnInk: Color(0xFFFFC3A1),
    error: Color(0xFFFFB4AB),
    onError: Color(0xFF4C1712),
    success: Color(0xFF9BDBB5),
    primary: Color(0xFFD9C6FF),
    onPrimary: Color(0xFF342055),
    focus: Color(0xFFD9C6FF),
    outline: Color(0xFF9B8DAA),
    divider: Color(0xFF65596F),
    glassStart: Color(0xEB302B3E),
    glassEnd: Color(0xE6231F2B),
    glassBorder: Color(0xFF65596F),
    glassShadow: Color(0x66000000),
    controlSurface: Color(0xFF362E43),
    controlBorder: Color(0xFF9B8DAA),
    disabledBackground: Color(0xFF39313F),
    disabledForeground: Color(0xFFBBB1C6),
    selection: Color(0xFF4A3B62),
    notationPaper: Color(0xFF1E1B27),
    notationInk: Color(0xFFEAE2F3),
    guitar: InstrumentHue(
      grad: <Color>[Color(0xFF442F2D), Color(0xFF3B2939)],
      gradAlt: <Color>[Color(0xFF3B2939), Color(0xFF463129)],
      soft: <Color>[Color(0xFF39282A), Color(0xFF30242F)],
      chip: Color(0xFF503632),
      band: Color(0x66896052),
      ink: Color(0xFFF5C7B1),
    ),
    voice: InstrumentHue(
      grad: <Color>[Color(0xFF342B4A), Color(0xFF27394C)],
      gradAlt: <Color>[Color(0xFF27394C), Color(0xFF3C2E4D)],
      soft: <Color>[Color(0xFF30283E), Color(0xFF243140)],
      chip: Color(0xFF42344F),
      band: Color(0x66A58ECC),
      ink: Color(0xFFD8C8FF),
    ),
    piano: InstrumentHue(
      grad: <Color>[Color(0xFF253D35), Color(0xFF293D4A)],
      gradAlt: <Color>[Color(0xFF293D4A), Color(0xFF2C4238)],
      soft: <Color>[Color(0xFF21342E), Color(0xFF253540)],
      chip: Color(0xFF2E4B40),
      band: Color(0x6680C8AF),
      ink: Color(0xFFB0E3CF),
    ),
  );

  /// OST-105: system "high contrast" palettes (WCAG AAA, every text role
  /// >= 7:1 on every ground). Opaque glass, flat neutral instrument grounds.
  static const highContrastLight = OstinatoPalette(
    ink: Color(0xFF000000),
    inkSoft: Color(0xFF111111),
    textBody: Color(0xFF111111),
    textMuted: Color(0xFF1F1F1F),
    textFaint: Color(0xFF1F1F1F),
    textMono: Color(0xFF1F1F1F),
    shell: Color(0xFFFFFFFF),
    surface: Color(0xFFFFFFFF),
    warnInk: Color(0xFF5A1F00),
    error: Color(0xFF8A0000),
    onError: Color(0xFFFFFFFF),
    success: Color(0xFF004D1F),
    primary: Color(0xFF2E1A7A),
    onPrimary: Color(0xFFFFFFFF),
    focus: Color(0xFF2E1A7A),
    outline: Color(0xFF404040),
    divider: Color(0xFF595959),
    glassStart: Color(0xFFFFFFFF),
    glassEnd: Color(0xFFFFFFFF),
    glassBorder: Color(0xFF000000),
    glassShadow: Color(0x40000000),
    controlSurface: Color(0xFFFFFFFF),
    controlBorder: Color(0xFF000000),
    disabledBackground: Color(0xFFE6E6E6),
    disabledForeground: Color(0xFF404040),
    selection: Color(0xFFE6E0FA),
    notationPaper: Color(0xFFFFFFFF),
    notationInk: Color(0xFF000000),
    guitar: InstrumentHue(
      grad: <Color>[Color(0xFFFFFFFF), Color(0xFFFFFFFF)],
      gradAlt: <Color>[Color(0xFFFFFFFF), Color(0xFFFFFFFF)],
      soft: <Color>[Color(0xFFFFFFFF), Color(0xFFFFFFFF)],
      chip: Color(0xFFF0F0F0),
      band: Color(0x66000000),
      ink: Color(0xFF5C1F10),
    ),
    voice: InstrumentHue(
      grad: <Color>[Color(0xFFFFFFFF), Color(0xFFFFFFFF)],
      gradAlt: <Color>[Color(0xFFFFFFFF), Color(0xFFFFFFFF)],
      soft: <Color>[Color(0xFFFFFFFF), Color(0xFFFFFFFF)],
      chip: Color(0xFFF0F0F0),
      band: Color(0x66000000),
      ink: Color(0xFF2E1A7A),
    ),
    piano: InstrumentHue(
      grad: <Color>[Color(0xFFFFFFFF), Color(0xFFFFFFFF)],
      gradAlt: <Color>[Color(0xFFFFFFFF), Color(0xFFFFFFFF)],
      soft: <Color>[Color(0xFFFFFFFF), Color(0xFFFFFFFF)],
      chip: Color(0xFFF0F0F0),
      band: Color(0x66000000),
      ink: Color(0xFF0B4A3A),
    ),
  );

  static const highContrastDark = OstinatoPalette(
    ink: Color(0xFFFFFFFF),
    inkSoft: Color(0xFFF2F2F2),
    textBody: Color(0xFFF2F2F2),
    textMuted: Color(0xFFE6E6E6),
    textFaint: Color(0xFFE6E6E6),
    textMono: Color(0xFFE6E6E6),
    shell: Color(0xFF000000),
    surface: Color(0xFF0D0D0D),
    warnInk: Color(0xFFFFD0B0),
    error: Color(0xFFFF9E94),
    onError: Color(0xFF000000),
    success: Color(0xFFA8F0C4),
    primary: Color(0xFFE0D0FF),
    onPrimary: Color(0xFF1A0A3A),
    focus: Color(0xFFE0D0FF),
    outline: Color(0xFFBFBFBF),
    divider: Color(0xFF8C8C8C),
    glassStart: Color(0xFF141414),
    glassEnd: Color(0xFF141414),
    glassBorder: Color(0xFFFFFFFF),
    glassShadow: Color(0x66000000),
    controlSurface: Color(0xFF1F1F1F),
    controlBorder: Color(0xFFFFFFFF),
    disabledBackground: Color(0xFF262626),
    disabledForeground: Color(0xFFBFBFBF),
    selection: Color(0xFF2A1D55),
    notationPaper: Color(0xFF000000),
    notationInk: Color(0xFFFFFFFF),
    guitar: InstrumentHue(
      grad: <Color>[Color(0xFF0F0F0F), Color(0xFF0F0F0F)],
      gradAlt: <Color>[Color(0xFF0F0F0F), Color(0xFF0F0F0F)],
      soft: <Color>[Color(0xFF0F0F0F), Color(0xFF0F0F0F)],
      chip: Color(0xFF262626),
      band: Color(0x66FFFFFF),
      ink: Color(0xFFFFD2BE),
    ),
    voice: InstrumentHue(
      grad: <Color>[Color(0xFF0F0F0F), Color(0xFF0F0F0F)],
      gradAlt: <Color>[Color(0xFF0F0F0F), Color(0xFF0F0F0F)],
      soft: <Color>[Color(0xFF0F0F0F), Color(0xFF0F0F0F)],
      chip: Color(0xFF262626),
      band: Color(0x66FFFFFF),
      ink: Color(0xFFE4D8FF),
    ),
    piano: InstrumentHue(
      grad: <Color>[Color(0xFF0F0F0F), Color(0xFF0F0F0F)],
      gradAlt: <Color>[Color(0xFF0F0F0F), Color(0xFF0F0F0F)],
      soft: <Color>[Color(0xFF0F0F0F), Color(0xFF0F0F0F)],
      chip: Color(0xFF262626),
      band: Color(0x66FFFFFF),
      ink: Color(0xFFC0F0DC),
    ),
  );
}

InstrumentHue _lerpHue(InstrumentHue a, InstrumentHue b, double t) {
  List<Color> colors(List<Color> first, List<Color> second) =>
      List<Color>.unmodifiable(
        List<Color>.generate(
          first.length,
          (i) => Color.lerp(first[i], second[i], t)!,
        ),
      );
  return InstrumentHue(
    grad: colors(a.grad, b.grad),
    gradAlt: colors(a.gradAlt, b.gradAlt),
    soft: colors(a.soft, b.soft),
    chip: Color.lerp(a.chip, b.chip, t)!,
    band: Color.lerp(a.band, b.band, t)!,
    ink: Color.lerp(a.ink, b.ink, t)!,
  );
}

abstract final class OstinatoThemes {
  static final ThemeData light = _build(
    Brightness.light,
    OstinatoPalette.light,
  );
  static final ThemeData dark = _build(Brightness.dark, OstinatoPalette.dark);

  static final ThemeData highContrastLight = _build(
    Brightness.light,
    OstinatoPalette.highContrastLight,
  );
  static final ThemeData highContrastDark = _build(
    Brightness.dark,
    OstinatoPalette.highContrastDark,
  );

  static ThemeData forBrightness(Brightness brightness) =>
      brightness == Brightness.dark ? dark : light;

  /// OST-105 / OST-101: the single place the OS accessibility settings reach
  /// the theme. High contrast swaps in the AAA palette; bold text lifts every
  /// text style to at least w600. Text of twice the size or more takes the
  /// room for its words (O2-059, O2-080): buttons get [_largeButtonRoom] and
  /// smaller corners, tiles a smaller gap, dialogs almost the whole width.
  /// Returns [theme] itself when none is on.
  static ThemeData accessible(ThemeData theme, MediaQueryData media) {
    var result = theme;
    if (media.highContrast) {
      result = theme.brightness == Brightness.dark
          ? highContrastDark
          : highContrastLight;
    }
    if (media.boldText) {
      result = result.copyWith(
        textTheme: _boldTextTheme(result.textTheme),
        primaryTextTheme: _boldTextTheme(result.primaryTextTheme),
      );
    }
    if (isHugeText(media.textScaler)) {
      result = result.copyWith(
        filledButtonTheme: FilledButtonThemeData(
          style: _roomy(result.filledButtonTheme.style),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: _roomy(result.outlinedButtonTheme.style),
        ),
        listTileTheme: result.listTileTheme.copyWith(
          horizontalTitleGap: OstinatoSpace.xs,
        ),
        dialogTheme: result.dialogTheme.copyWith(
          insetPadding: const EdgeInsets.symmetric(
            horizontal: OstinatoSpace.sm,
            vertical: OstinatoSpace.xl,
          ),
        ),
      );
    }
    return result;
  }

  /// [style] with the room and the corners for huge text; a theme without a
  /// style of its own for these buttons gets them too.
  static ButtonStyle _roomy(ButtonStyle? style) =>
      (style ?? const ButtonStyle()).copyWith(
        padding: const WidgetStatePropertyAll(_largeButtonRoom),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(
            borderRadius: OstinatoRadius.all(OstinatoRadius.xl),
          ),
        ),
      );

  /// The same room and corners for one button, for large text below twice the
  /// size: Android's largest setting makes 14 only 26, so [isHugeText] is false.
  static final ButtonStyle largeTextButton = _roomy(null);

  /// Flutter takes the room round a button's text away as the text grows; the
  /// first and the last letter then left the button's round ends.
  static const EdgeInsets _largeButtonRoom = EdgeInsets.symmetric(
    horizontal: OstinatoSpace.sm,
    vertical: OstinatoSpace.sm,
  );

  /// Round ends as before up to 80 high; a button with several lines of large
  /// text keeps the same corners instead of ends as round as it is high, which
  /// cut its first and its last line.
  static final OutlinedBorder _buttonShape = RoundedRectangleBorder(
    borderRadius: OstinatoRadius.all(OstinatoRadius.pill),
  );

  static TextStyle? _bold(TextStyle? s) {
    if (s == null) return null;
    final int w = s.fontWeight?.value ?? 400;
    return w >= 600 ? s : s.copyWith(fontWeight: FontWeight.w600);
  }

  static TextTheme _boldTextTheme(TextTheme t) => t.copyWith(
    displayLarge: _bold(t.displayLarge),
    displayMedium: _bold(t.displayMedium),
    displaySmall: _bold(t.displaySmall),
    headlineLarge: _bold(t.headlineLarge),
    headlineMedium: _bold(t.headlineMedium),
    headlineSmall: _bold(t.headlineSmall),
    titleLarge: _bold(t.titleLarge),
    titleMedium: _bold(t.titleMedium),
    titleSmall: _bold(t.titleSmall),
    bodyLarge: _bold(t.bodyLarge),
    bodyMedium: _bold(t.bodyMedium),
    bodySmall: _bold(t.bodySmall),
    labelLarge: _bold(t.labelLarge),
    labelMedium: _bold(t.labelMedium),
    labelSmall: _bold(t.labelSmall),
  );

  static ThemeData _build(Brightness brightness, OstinatoPalette p) {
    final scheme =
        ColorScheme.fromSeed(
          seedColor: const Color(0xFF5F4CA0),
          brightness: brightness,
        ).copyWith(
          primary: p.primary,
          onPrimary: p.onPrimary,
          secondary: p.voice.ink,
          onSecondary: p.onPrimary,
          error: p.error,
          onError: p.onError,
          surface: p.surface,
          onSurface: p.ink,
          onSurfaceVariant: p.textBody,
          surfaceContainerLowest: p.shell,
          surfaceContainerLow: p.surface,
          surfaceContainer: p.surface,
          surfaceContainerHigh: p.controlSurface,
          surfaceContainerHighest: p.controlSurface,
          surfaceDim: p.shell,
          surfaceBright: p.surface,
          surfaceTint: Colors.transparent,
          outline: p.outline,
          outlineVariant: p.divider,
        );
    final base = ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: p.shell,
      fontFamily: 'Hanken Grotesk',
      extensions: <ThemeExtension<dynamic>>[p],
    );
    WidgetStateProperty<Color?> stateColor(Color normal, Color disabled) =>
        WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.disabled) ? disabled : normal,
        );
    OutlineInputBorder border(Color color, [double width = 1]) =>
        OutlineInputBorder(
          borderRadius: OstinatoRadius.all(OstinatoRadius.md),
          borderSide: BorderSide(color: color, width: width),
        );
    return base.copyWith(
      pageTransitionsTheme: PageTransitionsTheme(
        builders: {
          for (final entry in base.pageTransitionsTheme.builders.entries)
            entry.key: _ReducedMotionPageTransitionsBuilder(entry.value),
        },
      ),
      textTheme: base.textTheme.apply(bodyColor: p.ink, displayColor: p.ink),
      iconTheme: IconThemeData(color: p.inkSoft),
      dividerColor: p.divider,
      disabledColor: p.disabledForeground,
      focusColor: p.focus.withValues(alpha: .18),
      hoverColor: p.focus.withValues(alpha: .08),
      highlightColor: p.focus.withValues(alpha: .12),
      appBarTheme: AppBarTheme(
        backgroundColor: p.shell,
        foregroundColor: p.ink,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: p.focus,
        selectionColor: p.selection,
        selectionHandleColor: p.focus,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: p.controlSurface,
        labelStyle: TextStyle(color: p.textBody),
        hintStyle: TextStyle(color: p.textMuted),
        errorStyle: TextStyle(color: p.error),
        border: border(p.controlBorder),
        enabledBorder: border(p.controlBorder),
        disabledBorder: border(p.disabledForeground),
        focusedBorder: border(p.focus, 2),
        errorBorder: border(p.error),
        focusedErrorBorder: border(p.error, 2),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: ButtonStyle(
          shape: WidgetStatePropertyAll(_buttonShape),
          foregroundColor: stateColor(p.onPrimary, p.disabledForeground),
          backgroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.disabled)) {
              return p.disabledBackground;
            }
            if (states.contains(WidgetState.focused)) {
              return Color.alphaBlend(
                p.onPrimary.withValues(alpha: .10),
                p.primary,
              );
            }
            return p.primary;
          }),
          side: WidgetStateProperty.resolveWith(
            (states) => BorderSide(
              color: states.contains(WidgetState.focused)
                  ? p.onPrimary
                  : Colors.transparent,
              width: 2,
            ),
          ),
          minimumSize: const WidgetStatePropertyAll(
            Size.square(OstinatoSize.touch),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: ButtonStyle(
          shape: WidgetStatePropertyAll(_buttonShape),
          foregroundColor: stateColor(p.ink, p.disabledForeground),
          backgroundColor: stateColor(p.controlSurface, p.disabledBackground),
          side: WidgetStateProperty.resolveWith(
            (states) => BorderSide(
              color: states.contains(WidgetState.focused)
                  ? p.focus
                  : p.controlBorder,
              width: states.contains(WidgetState.focused) ? 2 : 1,
            ),
          ),
          minimumSize: const WidgetStatePropertyAll(
            Size.square(OstinatoSize.touch),
          ),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: ButtonStyle(
          foregroundColor: stateColor(p.inkSoft, p.disabledForeground),
          overlayColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.focused)
                ? p.focus.withValues(alpha: .18)
                : null,
          ),
          side: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.focused)
                ? BorderSide(color: p.focus, width: 2)
                : BorderSide.none,
          ),
          minimumSize: const WidgetStatePropertyAll(
            Size.square(OstinatoSize.touch),
          ),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: p.ink,
        contentTextStyle: TextStyle(
          fontFamily: 'Hanken Grotesk',
          color: p.surface,
        ),
        actionTextColor: p.surface,
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: p.ink,
          borderRadius: OstinatoRadius.all(OstinatoRadius.sm),
        ),
        textStyle: TextStyle(fontFamily: 'Hanken Grotesk', color: p.surface),
      ),
    );
  }
}

/// Preserve each platform's normal route transition and duration. When the
/// operating system requests reduced motion, present the same route child
/// without a visual transform. This changes no Navigator or route identity.
final class _ReducedMotionPageTransitionsBuilder
    extends PageTransitionsBuilder {
  const _ReducedMotionPageTransitionsBuilder(this.fallback);
  final PageTransitionsBuilder fallback;

  @override
  Duration get transitionDuration => fallback.transitionDuration;

  @override
  Duration get reverseTransitionDuration => fallback.reverseTransitionDuration;

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => MediaQuery.disableAnimationsOf(context)
      ? child
      : fallback.buildTransitions(
          route,
          context,
          animation,
          secondaryAnimation,
          child,
        );

  @override
  DelegatedTransitionBuilder? get delegatedTransition {
    final transition = fallback.delegatedTransition;
    if (transition == null) return null;
    return (context, animation, secondaryAnimation, allowSnapshotting, child) =>
        MediaQuery.disableAnimationsOf(context)
        ? child
        : transition(
            context,
            animation,
            secondaryAnimation,
            allowSnapshotting,
            child,
          );
  }
}
