import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'native_main.dart';

/// USB testing only. The regular app entry point never adds a trust anchor.
void main() {
  const origin = 'https://127.0.0.1:9443';
  const certificate = String.fromEnvironment('DEVICE_TEST_CERT');
  if (!kDebugMode ||
      const String.fromEnvironment('AUTH_API_ORIGIN') != origin ||
      const String.fromEnvironment('AUTH_FRONTEND_ORIGIN') != origin ||
      certificate.isEmpty) {
    throw StateError('Use the USB debug build configuration.');
  }
  SecurityContext.defaultContext.setTrustedCertificatesBytes(
    base64Decode(certificate),
  );
  runNativeApp();
}
