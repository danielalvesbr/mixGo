import 'package:flutter/material.dart';

class MixGoPalette extends ThemeExtension<MixGoPalette> {
  const MixGoPalette({
    required this.background,
    required this.surface,
    required this.surfaceAlt,
    required this.navigation,
    required this.border,
    required this.text,
    required this.secondaryText,
    required this.mutedText,
    required this.faintText,
    required this.control,
    required this.green,
    required this.cyan,
    required this.purple,
    required this.red,
    required this.accentForeground,
  });

  final Color background;
  final Color surface;
  final Color surfaceAlt;
  final Color navigation;
  final Color border;
  final Color text;
  final Color secondaryText;
  final Color mutedText;
  final Color faintText;
  final Color control;
  final Color green;
  final Color cyan;
  final Color purple;
  final Color red;
  final Color accentForeground;

  static MixGoPalette of(BuildContext context) =>
      Theme.of(context).extension<MixGoPalette>()!;

  static MixGoPalette forBrightness(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    return MixGoPalette(
      background: isDark ? const Color(0xFF020609) : const Color(0xFFF3F6FA),
      surface: isDark ? const Color(0xFF0D1219) : Colors.white,
      surfaceAlt: isDark ? const Color(0xFF111720) : const Color(0xFFE9EFF6),
      navigation: isDark ? const Color(0xFF080C12) : const Color(0xFFE6ECF3),
      border: isDark ? const Color(0xFF202631) : const Color(0xFFCBD5E1),
      text: isDark ? Colors.white : const Color(0xFF17212D),
      secondaryText: isDark ? const Color(0xFF9CA4B1) : const Color(0xFF48576A),
      mutedText: isDark ? const Color(0xFF737B87) : const Color(0xFF63738A),
      faintText: isDark ? const Color(0xFF5E6672) : const Color(0xFF7B899B),
      control: isDark ? const Color(0xFF151B24) : const Color(0xFFDCE4ED),
      green: isDark ? const Color(0xFF00FF68) : const Color(0xFF007A3C),
      cyan: isDark ? const Color(0xFF00D9FF) : const Color(0xFF007D99),
      purple: isDark ? const Color(0xFFC323FF) : const Color(0xFF8C1BB8),
      red: isDark ? const Color(0xFFFF3B30) : const Color(0xFFC62828),
      accentForeground: isDark ? Colors.black : Colors.white,
    );
  }

  @override
  MixGoPalette copyWith({
    Color? background,
    Color? surface,
    Color? surfaceAlt,
    Color? navigation,
    Color? border,
    Color? text,
    Color? secondaryText,
    Color? mutedText,
    Color? faintText,
    Color? control,
    Color? green,
    Color? cyan,
    Color? purple,
    Color? red,
    Color? accentForeground,
  }) {
    return MixGoPalette(
      background: background ?? this.background,
      surface: surface ?? this.surface,
      surfaceAlt: surfaceAlt ?? this.surfaceAlt,
      navigation: navigation ?? this.navigation,
      border: border ?? this.border,
      text: text ?? this.text,
      secondaryText: secondaryText ?? this.secondaryText,
      mutedText: mutedText ?? this.mutedText,
      faintText: faintText ?? this.faintText,
      control: control ?? this.control,
      green: green ?? this.green,
      cyan: cyan ?? this.cyan,
      purple: purple ?? this.purple,
      red: red ?? this.red,
      accentForeground: accentForeground ?? this.accentForeground,
    );
  }

  @override
  MixGoPalette lerp(ThemeExtension<MixGoPalette>? other, double t) {
    if (other is! MixGoPalette) return this;
    return MixGoPalette(
      background: Color.lerp(background, other.background, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceAlt: Color.lerp(surfaceAlt, other.surfaceAlt, t)!,
      navigation: Color.lerp(navigation, other.navigation, t)!,
      border: Color.lerp(border, other.border, t)!,
      text: Color.lerp(text, other.text, t)!,
      secondaryText: Color.lerp(secondaryText, other.secondaryText, t)!,
      mutedText: Color.lerp(mutedText, other.mutedText, t)!,
      faintText: Color.lerp(faintText, other.faintText, t)!,
      control: Color.lerp(control, other.control, t)!,
      green: Color.lerp(green, other.green, t)!,
      cyan: Color.lerp(cyan, other.cyan, t)!,
      purple: Color.lerp(purple, other.purple, t)!,
      red: Color.lerp(red, other.red, t)!,
      accentForeground: Color.lerp(
        accentForeground,
        other.accentForeground,
        t,
      )!,
    );
  }
}

ThemeData mixGoTheme(Brightness brightness) {
  final palette = MixGoPalette.forBrightness(brightness);
  final colorScheme =
      ColorScheme.fromSeed(
        seedColor: palette.green,
        brightness: brightness,
      ).copyWith(
        primary: palette.green,
        secondary: palette.cyan,
        tertiary: palette.purple,
        surface: palette.background,
        onSurface: palette.text,
        outline: palette.border,
      );

  return ThemeData(
    brightness: brightness,
    colorScheme: colorScheme,
    scaffoldBackgroundColor: palette.background,
    fontFamily: 'Arial',
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: palette.surface,
      hintStyle: TextStyle(color: palette.mutedText),
      prefixIconColor: palette.mutedText,
      enabledBorder: OutlineInputBorder(
        borderSide: BorderSide(color: palette.border),
      ),
      border: OutlineInputBorder(borderSide: BorderSide(color: palette.border)),
      focusedBorder: OutlineInputBorder(
        borderSide: BorderSide(color: palette.green),
      ),
    ),
    extensions: <ThemeExtension<dynamic>>[palette],
  );
}
