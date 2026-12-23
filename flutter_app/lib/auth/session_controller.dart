import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

class SessionFailure implements Exception {
  const SessionFailure(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Server cookies are kept in memory only. No password, cookie or role is bundled.
class SessionController extends ChangeNotifier {
  SessionController({http.Client? client}) : _client = client ?? http.Client();
  final http.Client _client;
  Uri? server;
  String? origin;
  Map<String, dynamic>? user;
  String _cookie = '';
  bool busy = false;
  int revision = 0;
  int _generation = 0;
  bool _disposed = false;
  String get cookie => _cookie;

  static Uri parseServer(String value, {bool allowLocalHttp = kDebugMode}) {
    final uri = Uri.tryParse(value.trim());
    if (uri == null ||
        !uri.hasAuthority ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment ||
        !['http', 'https'].contains(uri.scheme) ||
        (uri.path.isNotEmpty && uri.path != '/')) {
      throw const SessionFailure(
        'Enter the server origin only, for example http://192.168.0.103:5173.',
      );
    }
    if (uri.scheme == 'http' && !(allowLocalHttp && isLocalHost(uri.host))) {
      throw const SessionFailure(
        'HTTP is allowed only for a local debug server. Use HTTPS for a hosted server.',
      );
    }
    return uri.replace(path: '/');
  }

  static bool isLocalHost(String host) {
    if (['localhost', '127.0.0.1', '::1', '[::1]'].contains(host)) return true;
    final parts = host.split('.').map(int.tryParse).toList();
    if (parts.length != 4 || parts.any((p) => p == null || p < 0 || p > 255)) {
      return false;
    }
    return parts[0] == 10 ||
        (parts[0] == 192 && parts[1] == 168) ||
        (parts[0] == 172 && parts[1]! >= 16 && parts[1]! <= 31);
  }

  Future<dynamic> _request(String path, {Map<String, dynamic>? body}) async {
    final generation = _generation;
    final base = server;
    if (base == null || origin == null) {
      throw const SessionFailure('Configure the server first.');
    }
    final request = http.Request(
      body == null ? 'GET' : 'POST',
      base.resolve('/api/auth$path'),
    );
    request.followRedirects = false;
    request.headers.addAll({
      'Accept': 'application/json',
      'Origin': origin!,
      'Cache-Control': 'no-store',
    });
    if (_cookie.isNotEmpty) request.headers['Cookie'] = _cookie;
    if (body != null) {
      request.headers['Content-Type'] = 'application/json';
      request.body = jsonEncode(body);
    }
    try {
      final response = await http.Response.fromStream(
        await _client.send(request),
      ).timeout(const Duration(seconds: 20));
      if (generation != _generation) {
        throw const SessionFailure('Session changed. Please sign in again.');
      }
      if (response.statusCode == 204) return null;
      final dynamic decoded;
      try {
        decoded = jsonDecode(response.body);
      } on FormatException {
        throw const SessionFailure(
          'The server returned an unexpected response. Check the server address and backend.',
        );
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        final code = decoded is Map ? decoded['error'] : null;
        if (response.statusCode == 401) {
          user = null;
          _cookie = '';
        }
        throw SessionFailure(
          const {
                'invalid_demo_credentials':
                    'Email or local demo password is incorrect.',
                'invalid_origin': 'Frontend origin does not match the backend FRONTEND_URL setting.',
                'email_not_configured': 'Email delivery is not configured. Use the local debug password on your Mac server.',
                'email_delivery_failed':
                    'The sign-in email could not be delivered.',
                'invalid_email_token':
                    'The email token has expired or was already used.',
                'too_many_attempts': 'Too many attempts. Try again later.',
                'not_found': 'This login mode is not enabled on the server.',
              }[code] ??
              'Sign-in failed (${response.statusCode}).',
        );
      }
      final setCookie = response.headers['set-cookie'];
      if (setCookie != null) {
        final pair = setCookie.split(';').first;
        if (pair.startsWith('bracu.sid=') ||
            pair.startsWith('__Host-bracu.sid=')) {
          _cookie = pair;
        }
      }
      return decoded;
    } on TimeoutException {
      throw const SessionFailure(
        'Server timed out. Check the Mac backend and Wi-Fi.',
      );
    } on http.ClientException {
      throw const SessionFailure(
        'Cannot reach the server. Check its address and your Wi-Fi.',
      );
    }
  }

  void configure(String address, String frontend) {
    if (user != null) {
      throw const SessionFailure('Log out before changing servers.');
    }
    server = parseServer(address);
    origin = parseServer(frontend).origin;
    _cookie = '';
    _generation++;
  }

  Future<void> login(
    String email,
    String password, {
    required bool localDemo,
  }) async {
    if (busy) return;
    if (localDemo &&
        (!kDebugMode || server == null || !isLocalHost(server!.host))) {
      throw const SessionFailure(
        'Demo password login is available only for local debug servers.',
      );
    }
    busy = true;
    notifyListeners();
    try {
      await _request(
        localDemo ? '/development/password-login' : '/email',
        body: {
          'email': email.trim().toLowerCase(),
          if (localDemo) 'password': password,
        },
      );
      if (localDemo) await _loadIdentity();
    } finally {
      busy = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> verifyEmail(String token) async {
    if (busy) return;
    busy = true;
    notifyListeners();
    try {
      await _request('/email/verify', body: {'token': token.trim()});
      await _loadIdentity();
    } finally {
      busy = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> _loadIdentity() async {
    final generation = _generation;
    final identity = await _request('/me');
    if (generation != _generation) return;
    if (identity is! Map<String, dynamic> ||
        ![
          'student',
          'driver',
          'authority',
          'admin',
        ].contains(identity['role']) ||
        _cookie.isEmpty) {
      _cookie = '';
      throw const SessionFailure(
        'The server did not establish an authenticated session.',
      );
    }
    if (user?['id'] != identity['id'] || user?['role'] != identity['role']) {
      revision++;
    }
    user = identity;
  }

  Future<void> refresh() async {
    if (user == null) return;
    try {
      await _loadIdentity();
    } finally {
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> logout() async {
    _generation++;
    try {
      await _request('/logout', body: {});
    } finally {
      user = null;
      _cookie = '';
      revision++;
      if (!_disposed) notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _client.close();
    super.dispose();
  }
}
