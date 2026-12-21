import 'dart:convert';

import 'package:bracu_transport/auth/authenticated_host.dart';
import 'package:bracu_transport/design/premium_dashboard.dart';
import 'package:bracu_transport/design/premium_record_table.dart';
import 'package:bracu_transport/models/bus.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'transport_test.dart' show Fixture;

class _TestApi {
  _TestApi(this.role);

  String role;
  bool signedIn = true;
  final transport = Fixture();
  final requests = <String>[];
  late final client = MockClient((request) async {
    final path = request.url.path;
    requests.add('${request.method} $path');
    if (path == '/api/auth/logout') {
      signedIn = false;
      return http.Response('', 204);
    }
    if (path == '/api/auth/me') {
      return signedIn
          ? http.Response(
              jsonEncode({
                'id': 42,
                'role': role,
                'name': 'Verified BRACU User',
                'email': 'verified@example.test',
              }),
              200,
            )
          : http.Response('{"error":"unauthenticated"}', 401);
    }
    final fixtures = <String, Object>{
      '/api/student/profile': {
        'name': 'Verified BRACU User',
        'email': 'verified@example.test',
        'gender': 'female',
        'gender_verified': true,
      },
      '/api/student/trips': [],
      '/api/student/saved-route/ready': {'savedRoute': null, 'booking': null},
      '/api/student/bookings': [],
      '/api/student/transport/access': {'transportAdmin': false},
      '/api/complaints': [],
      '/api/feedback': [],
      '/api/notifications': [],
      '/api/notifications/unread-count': {'count': 0},
      '/api/authority/complaints': [],
    };
    if (fixtures.containsKey(path)) {
      return http.Response(jsonEncode(fixtures[path]), 200);
    }
    final transportRequest = http.Request(request.method, request.url)
      ..headers.addAll(request.headers)
      ..bodyBytes = request.bodyBytes;
    return http.Response.fromStream(
      await transport.client.send(transportRequest),
    );
  });

  AuthenticatedTransportHost get host => AuthenticatedTransportHost(
    baseUrl: 'https://api.test/api',
    client: client,
  );
}

Future<void> _open(WidgetTester tester, String name) async {
  final sidebarItem = find.widgetWithText(ListTile, name);
  if (sidebarItem.evaluate().isNotEmpty) {
    await tester.tap(sidebarItem);
  } else {
    await tester.tap(find.byType(DropdownButtonFormField<String>).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text(name).last);
  }
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('signed out premium login has Google and no demo controls', (
    tester,
  ) async {
    final api = _TestApi('authority')..signedIn = false;
    await tester.pumpWidget(api.host);
    await tester.pumpAndSettle();
    expect(find.text('Sign in with Google'), findsOneWidget);
    expect(find.text('Demo Authority'), findsNothing);
    expect(find.text('Bus Management'), findsNothing);
    expect(api.requests, ['GET /api/auth/me']);
  });

  for (final role in ['student', 'authority', 'driver']) {
    testWidgets('server selects $role workspace and logout disposes it', (
      tester,
    ) async {
      final api = _TestApi(role);
      await tester.pumpWidget(api.host);
      await tester.pumpAndSettle();
      expect(find.byType(PremiumDashboardContent), findsOneWidget);
      expect(find.textContaining('Synthetic data'), findsNothing);
      expect(find.textContaining('DEMO MODE'), findsNothing);
      final label = '${role[0].toUpperCase()}${role.substring(1)}';
      expect(find.text('$label Dashboard'), findsOneWidget);
      await tester.tap(find.text('Sign out'));
      await tester.pumpAndSettle();
      expect(find.text('Sign in with Google'), findsOneWidget);
      expect(api.requests, contains('POST /api/auth/logout'));
      expect(find.byType(PremiumDashboardContent), findsNothing);
    });
  }

  testWidgets('unrecognized server role produces no workspace', (tester) async {
    final api = _TestApi('unknown');
    await tester.pumpWidget(api.host);
    await tester.pumpAndSettle();
    expect(find.textContaining('Cannot verify your session'), findsOneWidget);
    expect(find.text('Sign in with Google'), findsOneWidget);
    expect(api.requests, ['GET /api/auth/me']);
  });

  testWidgets(
    'reconstruction restores verified account and reloads real data',
    (tester) async {
      final api = _TestApi('authority');
      for (var refresh = 0; refresh < 2; refresh++) {
        await tester.pumpWidget(api.host);
        await tester.pumpAndSettle();
        expect(find.text('Authority Dashboard'), findsOneWidget);
        await tester.pumpWidget(const SizedBox());
      }
      for (final endpoint in ['buses', 'routes', 'trips', 'drivers']) {
        expect(
          api.requests.where((r) => r == 'GET /api/$endpoint'),
          hasLength(2),
        );
      }
    },
  );

  for (final size in const [Size(390, 844), Size(768, 1024), Size(1440, 900)]) {
    testWidgets('authority navigation and bus detail at ${size.width} wide', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final api = _TestApi('authority');
      await tester.pumpWidget(api.host);
      await tester.pumpAndSettle();

      expect(find.text('Authority Dashboard'), findsOneWidget);
      await _open(tester, 'Bus Management');
      expect(find.byType(TextField), findsOneWidget);
      expect(
        find.byType(PremiumRecordTable<Bus>),
        size.width >= 1000 ? findsOneWidget : findsNothing,
      );
      await tester.tap(find.text('View details').first);
      await tester.pumpAndSettle();
      expect(api.requests, contains('GET /api/buses/1'));
      if (size.width == 1440) {
        for (final (module, endpoints) in [
          ('Route Management', ['routes']),
          ('Trip Management', ['trips']),
          ('Driver Management', ['drivers']),
          ('Driver Assignment', ['drivers', 'trips']),
        ]) {
          final before = api.requests.length;
          await _open(tester, module);
          expect(
            api.requests.skip(before),
            containsAll(endpoints.map((path) => 'GET /api/$path')),
          );
        }
      }
    });
  }

  testWidgets('student modules use existing booking and support APIs', (
    tester,
  ) async {
    final api = _TestApi('student');
    await tester.pumpWidget(api.host);
    await tester.pumpAndSettle();
    await _open(tester, 'Student Profile');
    expect(find.text('verified@example.test'), findsOneWidget);
    for (final name in [
      'Bus Booking',
      'Booking History',
      'Complaints',
      'Feedback',
      'Notifications',
    ]) {
      await _open(tester, name);
      expect(find.text('$name is unavailable'), findsNothing);
    }
    expect(
      api.requests,
      containsAll([
        'GET /api/student/profile',
        'GET /api/student/trips',
        'GET /api/student/saved-route/ready',
        'GET /api/student/bookings',
        'GET /api/complaints',
        'GET /api/feedback',
        'GET /api/notifications',
        'GET /api/notifications/unread-count',
      ]),
    );
    expect(api.requests, isNot(contains('GET /api/buses')));
  });

  testWidgets('driver uses own profile, schedule and trip controls', (
    tester,
  ) async {
    final api = _TestApi('driver');
    await tester.pumpWidget(api.host);
    await tester.pumpAndSettle();
    await _open(tester, 'Driver Profile');
    expect(find.textContaining('DEV-DL-001'), findsOneWidget);
    await _open(tester, 'Trip Schedule');
    expect(find.textContaining('06:30:00'), findsOneWidget);
    await _open(tester, 'Assigned Trips');
    await tester.ensureVisible(find.text('Start Trip'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Start Trip'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Stop Trip'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Stop Trip'));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView).last, const Offset(0, 750));
    await tester.pumpAndSettle();
    expect(find.text('Trip completed'), findsOneWidget);
    await _open(tester, 'Passenger List');
    expect(find.text('No confirmed passengers'), findsOneWidget);
    expect(api.requests.toSet(), {
      'GET /api/auth/me',
      'GET /api/drivers/me',
      'GET /api/drivers/me/trips',
      'GET /api/drivers/me/passengers',
      'POST /api/trips/1/start',
      'POST /api/trips/1/stop',
    });
  });

  testWidgets('a changed server role removes the previous workspace', (
    tester,
  ) async {
    final api = _TestApi('authority');
    await tester.pumpWidget(api.host);
    await tester.pumpAndSettle();
    api.role = 'student';
    final before = api.requests.length;
    await _open(tester, 'Bus Management');
    expect(find.text('Sign in with Google'), findsOneWidget);
    expect(api.requests.skip(before), ['GET /api/auth/me']);
  });
}
