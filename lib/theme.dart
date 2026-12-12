import 'package:flutter/material.dart';

/// Brand colours, matching the PWRlens website and logo.
class PwrColors {
  static const navy = Color(0xFF0D1B2A);
  static const navy2 = Color(0xFF1B2B3E);
  static const orange = Color(0xFFFE6B01);
  static const orangeSoft = Color(0xFFFFF1E8);
  static const orangeInk = Color(0xFFA63000);
  static const ink = Color(0xFF0D1B2A);
  static const ink2 = Color(0xFF2B3D52);
  static const muted = Color(0xFF4A5868);
  static const line = Color(0xFFDDE3EA);
  static const line2 = Color(0xFFE6EBF0);
  static const bg = Color(0xFFF4F6F9);
  static const onNavyMuted = Color(0xFFC9D3DF);

  static const red = Color(0xFFD93A1A);
  static const redBg = Color(0xFFFDECEA);
  static const redInk = Color(0xFFA12A10);
  static const redDesc = Color(0xFF7A1F0C);

  static const amber = Color(0xFFF2B33D);
  static const amberEdge = Color(0xFFE0A21B);
  static const amberBg = Color(0xFFFFF6E0);
  static const amberInk = Color(0xFF6B4A00);
  static const amberDesc = Color(0xFF5C4100);

  static const green = Color(0xFF1F7A45);
}

/// PWRfleet's font. Falls back to the platform font until the
/// .ttf files are added (see pubspec.yaml).
const String kFontFamily = 'NunitoSans';

ThemeData buildTheme() {
  final base = ThemeData(
    useMaterial3: true,
    fontFamily: kFontFamily,
    colorScheme: ColorScheme.fromSeed(
      seedColor: PwrColors.orange,
      primary: PwrColors.orange,
      onPrimary: PwrColors.navy,
      surface: Colors.white,
    ),
    scaffoldBackgroundColor: PwrColors.bg,
  );
  return base.copyWith(
    textTheme: base.textTheme.apply(
      bodyColor: PwrColors.ink,
      displayColor: PwrColors.ink,
      fontFamily: kFontFamily,
    ),
  );
}

/// Shared card decoration (white, light border, rounded).
BoxDecoration cardDecoration({double radius = 16}) => BoxDecoration(
      color: Colors.white,
      border: Border.all(color: PwrColors.line),
      borderRadius: BorderRadius.circular(radius),
    );

const TextStyle kH1 = TextStyle(fontSize: 46, height: 1.08, fontWeight: FontWeight.w800, letterSpacing: -0.5);
const TextStyle kH2 = TextStyle(fontSize: 20, fontWeight: FontWeight.w800);
const TextStyle kH3 = TextStyle(fontSize: 17, fontWeight: FontWeight.w800);
