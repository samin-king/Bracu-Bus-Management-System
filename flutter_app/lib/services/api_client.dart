import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/auth_session.dart';
import '../models/transport_record.dart';
import 'session_http_client.dart';
export '../models/auth_session.dart';
export 'session_http_client.dart' show ApiException;

/// Browser transport rechecks the server-verified session before each request.
class TransportSession {
  const TransportSession({required this.role, required this.headers});
  final TransportRole role;
  final Future<Map<String, String>> Function() headers;
}

class ApiClient {
  ApiClient({
    required SessionHttpClient client,
    required AuthSession? Function() session,
  }) : _native = client,
       _session = session,
       _browser = null,
       _browserSession = null,
       baseUrl = '${client.config.api.origin}/api';

  ApiClient.browser({
    required String baseUrl,
    required TransportSession? session,
    required http.Client client,
  }) : _native = null,
       _session = null,
       _browser = client,
       _browserSession = session,
       baseUrl = baseUrl.replaceFirst(RegExp(r'/+$'), '');

  final SessionHttpClient? _native;
  final AuthSession? Function()? _session;
  final http.Client? _browser;
  final TransportSession? _browserSession;
  final String baseUrl;
  http.Client get client => _browser!;

  AuthSession? get session => _session?.call();
  bool hasRole(TransportRole role) =>
      (session?.role ?? _browserSession?.role)?.allows(role) ?? false;

  void requireRole(TransportRole role) {
    if (!hasRole(role)) {
      throw const ApiException(
        'You do not have permission to open this feature.',
        403,
      );
    }
  }

  Future<dynamic> request(
    String path, {
    String method = 'GET',
    Json? body,
  }) async {
    if (session == null && _browserSession == null) {
      throw const ApiException('Sign in through the main application.', 401);
    }
    if (path.startsWith('/') || path.contains('://')) {
      throw const ApiException('Invalid API destination.');
    }

    final native = _native;
    if (native != null) {
      final response = await native.request(
        path,
        method: method,
        data: body,
        protected: true,
      );
      return _decode(response.statusCode!, response.data);
    }
    try {
      final base = Uri.parse('$baseUrl/');
      final uri = base.resolve(path);
      if (uri.origin != base.origin ||
          !uri.path.startsWith(base.path) ||
          uri.hasFragment ||
          uri.userInfo.isNotEmpty) {
        throw const ApiException('Invalid API destination.');
      }
      final headers = await _browserSession!.headers();
      final request = http.Request(method, uri)
        ..followRedirects = false
        ..headers.addAll(headers)
        ..headers['Accept'] = 'application/json';
      if (body != null) {
        request.headers['Content-Type'] = 'application/json';
        request.body = jsonEncode(body);
      }
      final response = await (() async => http.Response.fromStream(
        await _browser!.send(request),
      ))().timeout(const Duration(seconds: 20));
      if (response.statusCode == 204) return null;
      return _decode(response.statusCode, jsonDecode(response.body));
    } on FormatException {
      throw const ApiException('Unexpected API response.');
    } on TimeoutException {
      throw const ApiException('Request timed out. Please retry.');
    } on http.ClientException {
      throw const ApiException(
        'Cannot reach the server. Check your connection and retry.',
      );
    }
  }

  dynamic _decode(int status, dynamic data) {
    if (status < 200 || status >= 300) {
      throw ApiException(
        data is Map && data['error'] is String
            ? data['error'] as String
            : 'Request failed ($status).',
        status,
      );
    }
    if (status == 204) return null;
    if (data is! Map && data is! List) {
      throw const ApiException('Unexpected API response.');
    }
    return data;
  }
}
