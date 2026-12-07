import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../screens/transport_app.dart';
import '../design/premium_transport_shell.dart';
import '../services/api_client.dart';
import 'platform_client.dart';
import '../design/transport_theme.dart';

/// The HttpOnly cookie stays in the browser. Roles are read from the server.
class AuthenticatedTransportHost extends StatefulWidget {
  const AuthenticatedTransportHost({
    super.key,
    required this.baseUrl,
    this.client,
  });
  final String baseUrl;
  final http.Client? client;
  @override
  State<AuthenticatedTransportHost> createState() => _HostState();
}

class _HostState extends State<AuthenticatedTransportHost> {
  late final client = widget.client ?? createSessionClient();
  TransportSession? session;
  Map<String, String> account = const {};
  String? error;
  bool loading = true;
  String get base => widget.baseUrl.replaceFirst(RegExp(r'/+$'), '');

  Future<Map<String, dynamic>?> readSession() async {
    final response = await client
        .get(Uri.parse('$base/auth/me'))
        .timeout(const Duration(seconds: 20));
    if (response.statusCode == 401) return null;
    if (response.statusCode != 200) {
      throw const ApiException(
        'Authentication service unavailable. Please retry.',
      );
    }
    final data = jsonDecode(response.body) as Map<String, dynamic>;
    if (data['id'] == null ||
        !['student', 'driver', 'authority'].contains(data['role'])) {
      throw const ApiException('Invalid authenticated session response.');
    }
    return data;
  }

  @override
  void initState() {
    super.initState();
    refresh();
  }

  Future<void> refresh() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final data = await readSession();
      if (!mounted) return;
      final role = data == null
          ? null
          : TransportRole.values.byName(data['role'] as String);
      final accountId = data?['id'];
      account = {
        if (data?['name'] case final String name) 'name': name,
        if (data?['email'] case final String email) 'email': email,
      };
      session = role == null ? null : verifiedSession(role, accountId);
    } catch (_) {
      if (mounted) {
        setState(() {
          session = null;
          account = const {};
          error =
              'Cannot verify your session. Check the authentication server and retry.';
        });
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  TransportSession verifiedSession(TransportRole role, Object? accountId) {
    late final TransportSession verified;
    verified = TransportSession(
      role: role,
      headers: () async {
        final current = await readSession();
        if (!mounted || !identical(session, verified)) {
          throw const ApiException(
            'Your session changed or expired. Sign in again.',
            401,
          );
        }
        if (current == null ||
            current['role'] != role.name ||
            current['id'] != accountId) {
          setState(() {
            session = null;
            account = const {};
            error = 'Your session changed or expired. Sign in again.';
          });
          throw ApiException(error!, 401);
        }
        return {}; // BrowserClient supplies the HttpOnly cookie automatically.
      },
    );
    return verified;
  }

  Future<void> logout() async {
    try {
      final response = await client.post(Uri.parse('$base/auth/logout'));
      if (response.statusCode != 204) throw const ApiException('Logout failed');
      if (mounted) {
        setState(() {
          session = null;
          account = const {};
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          session = null;
          account = const {};
          error =
              'Logout failed. Your server session may still be active. Check session and retry sign out.';
        });
      }
    }
  }

  @override
  void dispose() {
    if (widget.client == null) client.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (session != null) {
      return TransportApp(
        session: session,
        client: client,
        baseUrl: base,
        onLogout: logout,
        account: account,
      );
    }
    return MaterialApp(
      title: 'BRACU Transport',
      theme: TransportTheme.light,
      home: PremiumTransportShell(
        role: null,
        modules: const [],
        selected: '',
        navigationKey: 'signed out',
        content: (_) => const SizedBox.shrink(),
        signedOut: PremiumLogin.authenticated(
          loading: loading,
          message: error ?? _loginError(Uri.base.queryParameters['error']),
          signIn: () {
            if (!openLogin('$base/auth/google')) {
              setState(
                () => error =
                    'Browser login is currently supported on Flutter Web.',
              );
            }
          },
          retry: refresh,
        ),
        logout: null,
        openModule: (_) {},
      ),
    );
  }
}

String? _loginError(String? code) => switch (code) {
  null => null,
  'account_not_authorized' =>
    'This Google account is not authorized. Contact your BRACU administrator.',
  'invalid_institution' =>
    'Use an eligible, verified BRACU institutional Google account.',
  'google_denied' => 'Google sign-in was cancelled. You can try again.',
  'oauth_not_configured' =>
    'Google sign-in is not configured on the server yet.',
  'invalid_callback' =>
    'The sign-in request expired or was invalid. Please try again.',
  _ => 'Google sign-in failed. Please try again or contact your administrator.',
};
