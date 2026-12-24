// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// Shared tokens keep future colour and spacing changes in one place.
abstract final class StudentColors {
  static const navy = Color(0xff122b49);
  static const blue = Color(0xff355de8);
  static const ink = Color(0xff192c44);
  static const muted = Color(0xff68788d);
  static const background = Color(0xfff3f6fb);
  static const border = Color(0xffe2e8f1);
  static const teal = Color(0xff128278);
}

ThemeData studentTheme() {
  final scheme = ColorScheme.fromSeed(seedColor: StudentColors.blue).copyWith(
    primary: StudentColors.blue,
    onPrimary: Colors.white,
    secondary: StudentColors.teal,
    surface: Colors.white,
    onSurface: StudentColors.ink,
    outlineVariant: StudentColors.border,
  );
  final base = ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    fontFamily: 'Roboto',
  );
  final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(16));
  return base.copyWith(
    scaffoldBackgroundColor: StudentColors.background,
    textTheme: base.textTheme.copyWith(
      headlineMedium: const TextStyle(
        fontFamily: 'Roboto',
        fontSize: 27,
        height: 1.2,
        fontWeight: FontWeight.w800,
        color: StudentColors.ink,
        letterSpacing: -.7,
      ),
      titleLarge: const TextStyle(
        fontFamily: 'Roboto',
        fontSize: 20,
        height: 1.3,
        fontWeight: FontWeight.w700,
        color: StudentColors.ink,
      ),
      titleMedium: const TextStyle(
        fontFamily: 'Roboto',
        fontSize: 16,
        height: 1.35,
        fontWeight: FontWeight.w700,
        color: StudentColors.ink,
      ),
      bodyMedium: const TextStyle(
        fontFamily: 'Roboto',
        fontSize: 14,
        height: 1.55,
        color: StudentColors.muted,
      ),
      bodyLarge: const TextStyle(
        fontFamily: 'Roboto',
        fontSize: 16,
        height: 1.5,
        color: StudentColors.ink,
      ),
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: StudentColors.background,
      foregroundColor: StudentColors.ink,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
        fontFamily: 'Roboto',
        fontSize: 18,
        fontWeight: FontWeight.w700,
        color: StudentColors.ink,
      ),
    ),
    cardTheme: CardThemeData(
      color: Colors.white,
      elevation: 0,
      margin: const EdgeInsets.symmetric(vertical: 6),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: StudentColors.border),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 17),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: StudentColors.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: StudentColors.border),
      ),
      labelStyle: const TextStyle(
        fontFamily: 'Roboto',
        color: StudentColors.muted,
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 52),
        shape: shape,
        textStyle: const TextStyle(
          fontFamily: 'Roboto',
          fontSize: 15,
          fontWeight: FontWeight.w700,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 50),
        shape: shape,
        side: const BorderSide(color: StudentColors.border),
        backgroundColor: Colors.white,
        textStyle: const TextStyle(
          fontFamily: 'Roboto',
          fontWeight: FontWeight.w600,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      indicatorColor: const Color(0xffe9eeff),
      elevation: 0,
      height: 76,
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => TextStyle(
          fontFamily: 'Roboto',
          fontSize: 12,
          fontWeight: states.contains(WidgetState.selected)
              ? FontWeight.w700
              : FontWeight.w500,
          color: states.contains(WidgetState.selected)
              ? StudentColors.blue
              : StudentColors.muted,
        ),
      ),
    ),
    listTileTheme: const ListTileThemeData(
      contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      iconColor: StudentColors.blue,
    ),
    dividerTheme: const DividerThemeData(
      color: StudentColors.border,
      space: 28,
    ),
    chipTheme: base.chipTheme.copyWith(
      side: BorderSide.none,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      backgroundColor: const Color(0xffedf1f8),
    ),
  );
}
