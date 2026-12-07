import 'dart:convert';

import 'package:bracu_student_booking/student_booking.dart' as student;
import 'package:http/http.dart' as http;

import 'api_client.dart';

/// Keeps Member 2 on the host session, including server-side booking rules.
class SessionStudentApi extends student.StudentBookingApi {
  SessionStudentApi(this.api);
  final ApiClient api;

  @override
  Future<dynamic> request(
    String path, {
    student.Json? body,
    String namespace = '/api/student',
    String? method,
  }) async {
    if (!const {
          '/api/student',
          '/api/student/transport',
          '/api/transport-admin',
        }.contains(namespace) ||
        !path.startsWith('/')) {
      throw student.ApiFailure('invalid_destination');
    }
    try {
      return await api.request(
        '${namespace.substring(5)}$path',
        method: method ?? (body == null ? 'GET' : 'POST'),
        body: body,
      );
    } on ApiException catch (error) {
      throw student.ApiFailure(
        error.statusCode == 401
            ? 'unauthenticated'
            : error.statusCode == null
            ? 'network'
            : error.message,
      );
    }
  }
}

/// Gives the Member 4 package the same authenticated request path.
class SessionModuleClient extends http.BaseClient {
  SessionModuleClient(this.api);
  final ApiClient api;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final base = Uri.parse('${api.baseUrl}/');
    final uri = request.url;
    if (uri.origin != base.origin ||
        !uri.path.startsWith(base.path) ||
        uri.userInfo.isNotEmpty ||
        uri.hasFragment) {
      throw http.ClientException('Invalid API destination');
    }
    final relative = uri.toString().substring(base.toString().length);
    final bytes = await request.finalize().toBytes();

    http.StreamedResponse response(int status, Object? value) =>
        http.StreamedResponse(
          Stream.value(utf8.encode(jsonEncode(value))),
          status,
          headers: {'content-type': 'application/json'},
        );

    try {
      final result = await api.request(
        relative,
        method: request.method,
        body: bytes.isEmpty
            ? null
            : Map<String, dynamic>.from(jsonDecode(utf8.decode(bytes)) as Map),
      );
      return response(result == null ? 204 : 200, result);
    } on ApiException catch (error) {
      if (error.statusCode == null) throw http.ClientException(error.message);
      return response(error.statusCode!, {'error': error.message});
    }
  }
}
