import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'auth/authenticated_host.dart';
import 'demo/local_demo_app.dart';
import 'native_main_stub.dart' if (dart.library.io) 'native_main.dart';

export 'app.dart' show TransportApp;

void main() {
  if (const bool.fromEnvironment('LOCAL_DEMO')) {
    runApp(const LocalDemoApp());
  } else if (kIsWeb) {
    const configured = String.fromEnvironment('API_BASE_URL');
    final origin = Uri.base;
    final localFlutter = origin.host == '127.0.0.1' && origin.port == 8191;
    runApp(
      AuthenticatedTransportHost(
        baseUrl: configured.isNotEmpty
            ? configured
            : localFlutter
            ? 'http://127.0.0.1:3000/api'
            : '${origin.origin}/api',
      ),
    );
  } else {
    runNativeApp();
  }
}
