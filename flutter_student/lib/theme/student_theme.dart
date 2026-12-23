// Retain compatibility with Flutter 3.47 hosts during the Material package transition.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

ThemeData studentTheme() => ThemeData(
  useMaterial3: true,
  colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xff006b68)),
  scaffoldBackgroundColor: const Color(0xfff5f8fa),
);
