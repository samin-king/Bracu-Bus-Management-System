import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:bracu_transport/auth/session_controller.dart';

void main() {
  test('debug server validation rejects credentials, paths, public HTTP and malformed addresses', () {
    expect(
      SessionController.parseServer('http://192.168.0.103:5173').origin,
      'http://192.168.0.103:5173',
    );
    for (final url in [
      'http://example.com',
      'http://user:password@192.168.0.1',
      'http://192.168.0.1/api',
      'http://192.168.0.1/?cookie=secret',
      'file:///tmp/data',
      'http://999.1.2.3',
    ]) {
      expect(
        () => SessionController.parseServer(url),
        throwsA(isA<SessionFailure>()),
      );
    }
    expect(
      () => SessionController.parseServer(
        'http://192.168.0.1',
        allowLocalHttp: false,
      ),
      throwsA(isA<SessionFailure>()),
    );
    expect(
      SessionController.parseServer('https://transport.example').origin,
      'https://transport.example',
    );
  });
  test('password login sends exact origin, retains server cookie and loads role from authenticated me', () async {
    final seen = <http.Request>[];
    final session = SessionController(
      client: MockClient((request) async {
        seen.add(request);
        if (request.url.path.endsWith('/password-login')) {
          return http.Response(
            '{"authenticated":true}',
            200,
            headers: {
              'set-cookie': 'bracu.sid=server-cookie; Path=/; HttpOnly',
            },
          );
        }
        if (request.url.path.endsWith('/logout')) return http.Response('', 204);
        return http.Response(
          jsonEncode({'id': 1, 'role': 'student', 'name': 'Student'}),
          200,
        );
      }),
    );
    addTearDown(session.dispose);
    session.configure('http://192.168.0.103:5173', 'http://192.168.0.103:5173');
    await session.login(
      'student.test@g.bracu.ac.bd',
      'private-password',
      localDemo: true,
    );
    expect(session.user?['role'], 'student');
    expect(session.cookie, 'bracu.sid=server-cookie');
    expect(jsonDecode(seen[0].body), {
      'email': 'student.test@g.bracu.ac.bd',
      'password': 'private-password',
    });
    expect(seen[0].headers['Origin'], 'http://192.168.0.103:5173');
    expect(seen[1].headers['Cookie'], 'bracu.sid=server-cookie');
    final revision = session.revision;
    await session.refresh();
    expect(session.revision, revision);
    await session.logout();
    expect(session.user, isNull);
    expect(session.cookie, isEmpty);
  });
  test('failed credentials do not create a user or cookie', () async {
    final session = SessionController(
      client: MockClient(
        (_) async => http.Response('{"error":"invalid_demo_credentials"}', 401),
      ),
    );
    addTearDown(session.dispose);
    session.configure('http://192.168.0.1:5173', 'http://192.168.0.1:5173');
    await expectLater(
      session.login(
        'student.test@g.bracu.ac.bd',
        'wrong-password',
        localDemo: true,
      ),
      throwsA(isA<SessionFailure>()),
    );
    expect(session.user, isNull);
    expect(session.cookie, isEmpty);
    expect(session.busy, false);
  });
  test('expired session clears identity and memory cookie', () async {
    var expired = false;
    final session = SessionController(
      client: MockClient((request) async {
        if (request.url.path.endsWith('/password-login')) {
          return http.Response(
            '{}',
            200,
            headers: {'set-cookie': 'bracu.sid=test; HttpOnly'},
          );
        }
        return expired
            ? http.Response('{"error":"unauthenticated"}', 401)
            : http.Response('{"id":1,"role":"student"}', 200);
      }),
    );
    addTearDown(session.dispose);
    session.configure('http://192.168.0.1:5173', 'http://192.168.0.1:5173');
    await session.login(
      'student.test@g.bracu.ac.bd',
      'private-password',
      localDemo: true,
    );
    expired = true;
    await expectLater(session.refresh(), throwsA(isA<SessionFailure>()));
    expect(session.user, isNull);
    expect(session.cookie, isEmpty);
  });
  test('logout drops local session even if server is unreachable', () async {
    final session = SessionController(
      client: MockClient((request) async {
        if (request.url.path.endsWith('/logout')) {
          throw http.ClientException('offline');
        }
        if (request.url.path.endsWith('/password-login')) {
          return http.Response(
            '{}',
            200,
            headers: {'set-cookie': 'bracu.sid=test'},
          );
        }
        return http.Response('{"id":1,"role":"student"}', 200);
      }),
    );
    addTearDown(session.dispose);
    session.configure('http://192.168.0.1', 'http://192.168.0.1');
    await session.login(
      'student.test@g.bracu.ac.bd',
      'private-password',
      localDemo: true,
    );
    await expectLater(session.logout(), throwsA(isA<SessionFailure>()));
    expect(session.user, isNull);
    expect(session.cookie, isEmpty);
  });
  test('parallel login attempts do not send duplicate writes', () async {
    var posts = 0;
    final session = SessionController(
      client: MockClient((request) async {
        if (request.method == 'POST') {
          posts++;
          await Future<void>.delayed(const Duration(milliseconds: 15));
          return http.Response(
            '{}',
            200,
            headers: {'set-cookie': 'bracu.sid=test'},
          );
        }
        return http.Response('{"id":1,"role":"student"}', 200);
      }),
    );
    addTearDown(session.dispose);
    session.configure('http://192.168.0.1', 'http://192.168.0.1');
    await Future.wait([
      session.login(
        'student.test@g.bracu.ac.bd',
        'private-password',
        localDemo: true,
      ),
      session.login(
        'student.test@g.bracu.ac.bd',
        'private-password',
        localDemo: true,
      ),
    ]);
    expect(posts, 1);
  });
}
