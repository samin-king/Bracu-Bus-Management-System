import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';

import 'auth/authenticated_host.dart';
import 'demo/local_demo_app.dart';

export 'screens/transport_app.dart';

void main() => runApp(
  const bool.fromEnvironment('LOCAL_DEMO')
      ? const LocalDemoApp()
      : const AuthenticatedTransportHost(
          baseUrl: String.fromEnvironment(
            'API_BASE_URL',
            defaultValue: kIsWeb
                ? 'http://127.0.0.1:3000/api'
                : 'http://10.0.2.2:3000/api',
          ),
        ),
);
