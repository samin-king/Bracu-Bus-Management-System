// Retain compatibility with Flutter 3.47 hosts during the Material package transition.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import 'auth/debug_app.dart';
export 'transport_app.dart';

void main() => runApp(const DebugBookingApp());
