import 'dart:async';
import 'dart:convert';
import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:bracu_student_booking/screens/student/transport_map.dart';
import 'package:bracu_student_booking/screens/student/student_booking.dart';
import 'package:bracu_student_booking/models/booking.dart';
import 'package:bracu_student_booking/models/transport.dart';
import 'package:bracu_student_booking/models/transport_location.dart';
import 'package:bracu_student_booking/services/student_api.dart';
import 'package:bracu_student_booking/services/student_features_api.dart';
import 'package:bracu_student_booking/services/transport_api.dart';
import 'package:bracu_student_booking/services/road_routing.dart';
import 'package:bracu_student_booking/state/booking_state.dart';
import 'package:bracu_student_booking/state/saved_route_state.dart';
import 'package:bracu_student_booking/screens/student/student_profile.dart';
import 'package:bracu_student_booking/screens/student/saved_routes.dart';
import 'package:bracu_student_booking/screens/student/complaints.dart';
import 'package:bracu_student_booking/screens/student/feedback.dart';
import 'package:bracu_student_booking/screens/student/notifications.dart';

class RealHttpOverrides extends HttpOverrides {}

HttpClient realHttpClient() =>
    HttpOverrides.runWithHttpOverrides(() => HttpClient(), RealHttpOverrides());

final route = RoutePattern({
  'pattern_id': '3',
  'variant_id': '2',
  'variant_code': 'R2',
  'variant_name': 'Uttara',
  'direction': 'inbound',
  'verified': true,
});
final bookingReady = <String, dynamic>{
  'tripId': 'trip1',
  'scheduleId': '4',
  'variantId': '2',
  'direction': 'inbound',
  'travelDate': '2026-12-24',
};

class BlankTiles extends TileProvider {
  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) =>
      MemoryImage(
        base64Decode(
          'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAAC0lEQVR4nGP4DwQACfsD/fteaysAAAAASUVORK5CYII=',
        ),
      );
}

class MapTransport extends FakeTransport {
  @override
  Future<Json> pattern(String id) async => {
    'stops': [
      {'stop_id': '1', 'label': 'House Building (Labaid Diagnostic)'},
      {'stop_id': '2', 'label': 'BRAC University (Merul Badda)'},
      {'stop_id': '3', 'label': 'Unmapped test stop'},
      {'stop_id': '4', 'label': 'Abdullahpur'},
      {'stop_id': '5', 'label': 'Agargaon'},
    ],
  };
}

class FakeTransport implements TransportApi {
  @override
  Future<bool> adminAccess() async => false;
  @override
  Future<List<RoutePattern>> routes() async => [route];
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeStudent implements StudentApi {
  int writes = 0;
  @override
  Future<List<Booking>> bookings() async => [];
  @override
  Future<List<Trip>> trips(String date) async => [
    Trip({
      'id': 'trip1',
      'variantId': '2',
      'direction': 'inbound',
      'route': 'Uttara',
      'bus': 'Bus 1',
      'departureTime': '08:00',
    }),
  ];
  @override
  Future<Availability> seats(String trip, String date) async => Availability({
    'trip': {
      'id': 'trip1',
      'route': 'Uttara',
      'bus': 'Bus 1',
      'departureTime': '08:00',
    },
    'bookingOpen': false,
    'standingAvailable': 0,
    'seats': [],
  });
  @override
  Future<Booking> book(Json input) async {
    writes++;
    throw StateError('must not automatically book');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeFeatures extends StudentFeaturesApi {
  FakeFeatures()
    : super(
        HttpStudentApi(
          baseUrl: Uri.parse('http://localhost'),
          frontendOrigin: 'http://localhost',
          sessionCookie: () async => '',
        ),
      );
  Json user = {
    'id': 1,
    'name': 'Student',
    'email': 'test@g.bracu.ac.bd',
    'gender': 'male',
    'gender_verified': true,
  };
  Json? saved;
  Json? lastComplaint, lastFeedback;
  List<Json> complaintItems = [], feedbackItems = [], notificationItems = [];
  int profileWrites = 0,
      routeWrites = 0,
      complaintWrites = 0,
      feedbackWrites = 0,
      readyCalls = 0;
  int unreadCount = 0;
  bool failRead = false, failWrite = false;
  Completer<void>? pending;
  Json? readyBooking;
  @override
  Future<Json> profile() async {
    if (failRead) throw ApiFailure('network');
    return user;
  }

  @override
  Future<Json> saveProfile(String gender) async {
    profileWrites++;
    if (pending != null) await pending!.future;
    user = {...user, 'gender': gender};
    return user;
  }

  @override
  Future<Json?> savedRoute() async => saved;
  @override
  Future<Json> saveRoute(String id) async {
    routeWrites++;
    return saved = {'variantId': id, 'name': 'Uttara'};
  }

  @override
  Future<void> removeRoute() async {
    saved = null;
  }

  @override
  Future<Json> ready() async {
    readyCalls++;
    if (pending != null) await pending!.future;
    return {'savedRoute': saved, 'booking': readyBooking};
  }

  @override
  Future<List<Json>> complaints() async {
    if (failRead) throw ApiFailure('network');
    return complaintItems;
  }

  @override
  Future<Json> complaint(String id) async =>
      complaintItems.firstWhere((c) => '${c['id']}' == id);
  @override
  Future<Json> submitComplaint(Json body) async {
    complaintWrites++;
    lastComplaint = body;
    if (pending != null) await pending!.future;
    if (failWrite) throw ApiFailure('network');
    final item = {
      'id': '8',
      ...body,
      'status': 'Pending',
      'response': 'We are reviewing it.',
    };
    complaintItems = [item];
    return item;
  }

  @override
  Future<List<Json>> feedback(int page) async => page == 0 ? feedbackItems : [];
  @override
  Future<Json> submitFeedback(Json body) async {
    feedbackWrites++;
    lastFeedback = body;
    if (pending != null) await pending!.future;
    if (failWrite) throw ApiFailure('network');
    final item = {'id': '7', ...body};
    feedbackItems = [item];
    return item;
  }

  @override
  Future<List<Json>> notifications(int page) async => notificationItems;
  @override
  Future<int> unread() async => unreadCount;
  @override
  Future<void> markRead(String? id) async {
    for (final item in notificationItems) {
      if (id == null || '${item['id']}' == id)
        item['read_at'] = '2026-12-23T00:00:00Z';
    }
    unreadCount = notificationItems.where((c) => c['read_at'] == null).length;
  }
}

Future<void> edgeScroll(WidgetTester tester, Finder finder, double step) async {
  for (var i = 0; i < 20 && finder.hitTestable().evaluate().isEmpty; i++) {
    await tester.dragFrom(const Offset(8, 400), Offset(0, -step));
    await tester.pumpAndSettle();
  }
  expect(finder, findsWidgets);
}

Future<void> show(WidgetTester tester, Widget screen) async {
  tester.view.physicalSize = const Size(800, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(MaterialApp(home: screen));
  await tester.pumpAndSettle();
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox());
  });
}

void main() {
  test('feature adapters reuse exact namespaces, verbs, payloads, session and origin', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final seen = <Json>[];
    server.listen((request) async {
      final body = await utf8.decoder.bind(request).join();
      seen.add({
        'path': request.uri.path,
        'query': request.uri.query,
        'method': request.method,
        'body': body.isEmpty ? null : jsonDecode(body),
        'cookie': request.headers.value('cookie'),
        'origin': request.headers.value('origin'),
      });
      dynamic result = <String, dynamic>{};
      if (request.uri.path == '/api/student/saved-route')
        result = request.method == 'GET' ? null : {'variantId': '2'};
      if (request.uri.path == '/api/student/complaints' &&
              request.method == 'GET' ||
          request.uri.path == '/api/feedback' && request.method == 'GET' ||
          request.uri.path == '/api/notifications')
        result = [];
      if (request.uri.path.endsWith('unread-count')) result = {'count': 3};
      request.response.headers.contentType = ContentType.json;
      request.response.write(jsonEncode(result));
      await request.response.close();
    });
    addTearDown(() => server.close(force: true));
    final http = HttpStudentApi(
      baseUrl: Uri.parse('http://127.0.0.1:${server.port}'),
      client: realHttpClient(),
      frontendOrigin: 'http://frontend.local',
      sessionCookie: () async => 'bracu.sid=actual-session',
    );
    addTearDown(http.close);
    final api = StudentFeaturesApi(http);
    await api.profile();
    await api.saveProfile('female');
    expect(await api.savedRoute(), isNull);
    await api.saveRoute('2');
    await api.removeRoute();
    await api.ready();
    await api.complaints();
    await api.complaint('8');
    await api.submitComplaint({
      'category': 'Other',
      'subject': 'Example',
      'description': 'Details',
    });
    await api.feedback(2);
    await api.submitFeedback({
      'target': 'service',
      'rating': 4,
      'comment': 'Nice',
    });
    await api.notifications(1);
    expect(await api.unread(), 3);
    await api.markRead('9');
    await api.markRead(null);
    expect(seen.map((r) => '${r['method']} ${r['path']}').toList(), [
      'GET /api/student/profile',
      'PATCH /api/student/profile',
      'GET /api/student/saved-route',
      'PUT /api/student/saved-route',
      'DELETE /api/student/saved-route',
      'GET /api/student/saved-route/ready',
      'GET /api/student/complaints',
      'GET /api/student/complaints/8',
      'POST /api/student/complaints',
      'GET /api/feedback',
      'POST /api/feedback',
      'GET /api/notifications',
      'GET /api/notifications/unread-count',
      'PATCH /api/notifications/9/read',
      'PATCH /api/notifications/read-all',
    ]);
    expect(seen[1]['body'], {'gender': 'female'});
    expect(seen[3]['body'], {'variantId': '2'});
    expect(seen[9]['query'], 'limit=50&offset=100');
    expect(seen[11]['query'], 'limit=50&offset=50');
    expect(
      seen.every(
        (r) =>
            r['cookie'] == 'bracu.sid=actual-session' &&
            r['origin'] == 'http://frontend.local',
      ),
      isTrue,
    );
  });
  test('map reuses catalog, prioritizes admin coordinates, and leaves unknown stops unmapped', () {
    final locations = TransportLocations(
      jsonDecode(File('assets/transport-locations.json').readAsStringSync())
          as Json,
    );
    final campus = locations.locate({'label': 'BRAC University (Merul Badda)'});
    expect(campus.accuracy, 'campus');
    expect(distanceKm(locations.campus, campus.point!), closeTo(0, 1e-10));
    final area = locations.locate({
      'label': 'House Building (Labaid Diagnostic)',
    });
    expect(area.accuracy, 'area');
    expect(distanceKm(locations.campus, area.point!), greaterThan(10));
    final admin = locations.locate({
      'label': 'Unknown stop',
      'latitude': 23.8,
      'longitude': 90.4,
    });
    expect(admin.accuracy, 'admin');
    expect(
      locations.locate({
        'label': 'Unknown stop',
        'latitude': 999,
        'longitude': 90,
      }).point,
      isNull,
    );
    expect(formatDistance(null), 'Unavailable');
    expect(formatDistance(0.25), '250 m');
    expect(formatDistance(2.345), '2.3 km');
    expect(validCoordinates(double.nan, 90), isFalse);
  });
  test('road routing validates geometry, caches requests, never sends session credentials', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    int calls = 0;
    server.listen((request) async {
      calls++;
      expect(request.headers.value('cookie'), isNull);
      expect(request.headers.value('origin'), isNull);
      request.response.write(
        jsonEncode({
          'code': 'Ok',
          'routes': [
            {
              'distance': 1234,
              'geometry': {
                'type': 'LineString',
                'coordinates': [
                  [90.4, 23.7],
                  [90.5, 23.8],
                ],
              },
            },
          ],
        }),
      );
      await request.response.close();
    });
    final routing = RoadRouting(
      client: realHttpClient(),
      base: Uri.parse('http://127.0.0.1:${server.port}'),
    );
    addTearDown(routing.close);
    final values = await Future.wait([
      routing.route(const GeoPoint(23.7, 90.4), const GeoPoint(23.8, 90.5)),
      routing.route(const GeoPoint(23.7, 90.4), const GeoPoint(23.8, 90.5)),
    ]);
    expect(calls, 1);
    expect(values.first.distance, 1.234);
    expect(values.first.points.last.longitude, 90.5);
    await expectLater(
      routing.route(const GeoPoint(999, 90.4), const GeoPoint(23.8, 90.5)),
      throwsFormatException,
    );
  });
  test(
    'saved-route readiness is server-controlled, deduplicated only once opened',
    () async {
      final api = FakeFeatures();
      addTearDown(api.http.close);
      final state = SavedRouteState(api, FakeTransport());
      addTearDown(state.dispose);
      expect(await state.check(), isNull);
      api.readyBooking = bookingReady;
      final ready = await state.check();
      expect(ready?.route.variantId, '2');
      expect(await state.check(), isNotNull);
      state.opened(ready!);
      expect(await state.check(), isNull);
    },
  );
  test(
    'saved-route overlapping checks and disposed results are ignored',
    () async {
      final api = FakeFeatures()
        ..pending = Completer<void>()
        ..readyBooking = bookingReady;
      addTearDown(api.http.close);
      final state = SavedRouteState(api, FakeTransport());
      final first = state.check();
      expect(await state.check(), isNull);
      expect(api.readyCalls, 1);
      state.dispose();
      api.pending!.complete();
      expect(await first, isNull);
    },
  );
  test(
    'one-tap prefills trip without booking or bypassing a closed server window',
    () async {
      final api = FakeStudent();
      final state = BookingState(api, transportApi: FakeTransport());
      addTearDown(state.dispose);
      await state.openSavedRoute(bookingReady, route);
      expect(state.date, '2026-12-24');
      expect(state.availability?.trip.id, 'trip1');
      expect(state.canSubmit, isFalse);
      expect(api.writes, 0);
      state.seat = 20;
      await state.openSavedRoute({
        ...bookingReady,
        'travelDate': '2026-12-25',
      }, route);
      expect(state.date, '2026-12-24');
      expect(state.seat, 20);
    },
  );
  testWidgets('profile saves gender via backend and guards double submit', (
    tester,
  ) async {
    final api = FakeFeatures();
    addTearDown(api.http.close);
    await show(tester, StudentProfileScreen(api: api));
    expect(find.text('test@g.bracu.ac.bd'), findsOneWidget);
    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Female').last);
    await tester.pumpAndSettle();
    api.pending = Completer<void>();
    await tester.tap(find.text('Save Profile'));
    await tester.pump();
    await tester.tap(find.text('Save Profile'));
    expect(api.profileWrites, 1);
    api.pending!.complete();
    await tester.pumpAndSettle();
    expect(api.user['gender'], 'female');
    expect(find.textContaining('Profile saved.'), findsOneWidget);
  });
  testWidgets('profile load failure recovers with refresh', (tester) async {
    final api = FakeFeatures()..failRead = true;
    addTearDown(api.http.close);
    await show(tester, StudentProfileScreen(api: api));
    expect(find.textContaining('Connection failed'), findsOneWidget);
    api.failRead = false;
    await tester.tap(find.byTooltip('Refresh'));
    await tester.pumpAndSettle();
    expect(find.text('test@g.bracu.ac.bd'), findsOneWidget);
  });
  testWidgets(
    'saved route can be saved, replaced, persisted on reopening and removed',
    (tester) async {
      final api = FakeFeatures()
        ..saved = {'variantId': '99', 'name': 'Old route'};
      addTearDown(api.http.close);
      await show(
        tester,
        SavedRoutesScreen(api: api, transport: FakeTransport()),
      );
      await tester.tap(find.text('Change saved route'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Uttara'));
      await tester.pumpAndSettle();
      expect(api.saved?['variantId'], '2');
      expect(api.routeWrites, 1);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      await tester.pumpWidget(
        MaterialApp(
          home: SavedRoutesScreen(api: api, transport: FakeTransport()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Saved: Uttara'), findsOneWidget);
      await tester.tap(find.text('Remove saved route'));
      await tester.pumpAndSettle();
      expect(api.saved, isNull);
    },
  );
  testWidgets(
    'complaint submits existing category/payload once and opens response details',
    (tester) async {
      final api = FakeFeatures();
      addTearDown(api.http.close);
      final booking = BookingState(FakeStudent());
      addTearDown(booking.dispose);
      await show(tester, ComplaintsScreen(api: api, booking: booking));
      api.pending = Completer<void>();
      await tester.tap(find.text('Submit complaint'));
      await tester.pump();
      await tester.tap(find.text('Submit complaint'));
      expect(api.complaintWrites, 1);
      api.pending!.complete();
      await tester.pumpAndSettle();
      expect(api.lastComplaint, {
        'category': 'Driver behaviour',
        'subject': 'Speeding',
        'description': '[Speeding]',
        'bookingId': '',
      });
      await tester.tap(find.text('#8 Speeding'));
      await tester.pumpAndSettle();
      expect(
        find.text('Authority response: We are reviewing it.'),
        findsOneWidget,
      );
    },
  );
  testWidgets(
    'failed complaint retains draft and blocks blind retry of uncertain POST',
    (tester) async {
      final api = FakeFeatures()..failWrite = true;
      addTearDown(api.http.close);
      final booking = BookingState(FakeStudent());
      addTearDown(booking.dispose);
      await show(tester, ComplaintsScreen(api: api, booking: booking));
      await tester.enterText(
        find.widgetWithText(TextField, 'Description (optional)'),
        'My details',
      );
      tester.testTextInput.hide();
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Submit complaint'));
      await tester.pumpAndSettle();
      expect(find.text('My details'), findsOneWidget);
      expect(find.textContaining('outcome is unknown'), findsOneWidget);
      await tester.tap(find.text('Submit complaint'));
      expect(api.complaintWrites, 1);
    },
  );
  testWidgets(
    'feedback validates target reference and sends selected rating once',
    (tester) async {
      final api = FakeFeatures();
      addTearDown(api.http.close);
      await show(tester, FeedbackScreen(api: api));
      await tester.tap(find.byTooltip('3 stars'));
      await tester.pump();
      api.pending = Completer<void>();
      await tester.tap(find.text('Submit feedback'));
      await tester.pump();
      await tester.tap(find.text('Submit feedback'));
      expect(api.feedbackWrites, 1);
      api.pending!.complete();
      await tester.pumpAndSettle();
      expect(api.lastFeedback, {
        'target': 'service',
        'rating': 3,
        'comment': '',
      });
      expect(find.text('service · 3/5'), findsOneWidget);
      await tester.tap(find.byType(DropdownButtonFormField<String>).last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('bus').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Submit feedback'));
      await tester.pumpAndSettle();
      expect(find.text('Enter a valid bus ID.'), findsOneWidget);
      expect(api.feedbackWrites, 1);
    },
  );
  testWidgets(
    'notifications show unread count and mark single/all read with persisted state',
    (tester) async {
      final api = FakeFeatures()
        ..notificationItems = [
          {
            'id': '1',
            'title': 'Response',
            'message': 'Updated',
            'read_at': null,
          },
          {
            'id': '2',
            'title': 'Update',
            'message': 'Schedule',
            'read_at': null,
          },
        ]
        ..unreadCount = 2;
      addTearDown(api.http.close);
      final booking = BookingState(FakeStudent());
      addTearDown(booking.dispose);
      await show(tester, NotificationsScreen(api: api, booking: booking));
      expect(find.text('Unread: 2'), findsOneWidget);
      await tester.tap(find.text('Mark as read').first);
      await tester.pumpAndSettle();
      expect(find.text('Unread: 1'), findsOneWidget);
      await tester.tap(find.text('Mark all as read'));
      await tester.pumpAndSettle();
      expect(find.text('Unread: 0'), findsOneWidget);
      expect(find.text('Mark as read'), findsNothing);
    },
  );
  testWidgets(
    'map renders real geographic layers, stoppage selection, distances and search on a phone',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          home: TransportMapScreen(
            api: MapTransport(),
            tileProvider: BlankTiles(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('GPS not connected'), findsOneWidget);
      await edgeScroll(tester, find.byType(FlutterMap), 250);
      expect(find.byType(FlutterMap), findsOneWidget);
      expect(find.textContaining('OpenStreetMap contributors'), findsOneWidget);
      await edgeScroll(
        tester,
        find.byKey(const Key('map-stoppage-list')),
        -250,
      );
      await tester.scrollUntilVisible(
        find.text('House Building (Labaid Diagnostic)'),
        100,
        scrollable: find.descendant(
          of: find.byKey(const Key('map-stoppage-list')),
          matching: find.byType(Scrollable),
        ),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.text('House Building (Labaid Diagnostic)'),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('House Building (Labaid Diagnostic)'));
      await tester.pumpAndSettle();
      await edgeScroll(
        tester,
        find.textContaining('Approximate straight-line'),
        200,
      );
      expect(find.textContaining('Approximate straight-line'), findsOneWidget);
      await edgeScroll(
        tester,
        find.widgetWithText(TextField, 'Find a stoppage'),
        -250,
      );
      final suggestions = find.byKey(const Key('stoppage-suggestions'));
      await tester.enterText(
        find.widgetWithText(TextField, 'Find a stoppage'),
        ' A ',
      );
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: suggestions, matching: find.text('Abdullahpur')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: suggestions, matching: find.text('Agargaon')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: suggestions,
          matching: find.text('House Building (Labaid Diagnostic)'),
        ),
        findsNothing,
      );

      await tester.enterText(
        find.widgetWithText(TextField, 'Find a stoppage'),
        'h',
      );
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: suggestions,
          matching: find.text('House Building (Labaid Diagnostic)'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: suggestions,
          matching: find.text('BRAC University (Merul Badda)'),
        ),
        findsNothing,
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Find a stoppage'),
        'HO',
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: suggestions,
          matching: find.text('House Building (Labaid Diagnostic)'),
        ),
      );
      await tester.pumpAndSettle();
      expect(suggestions, findsNothing);
      expect(
        tester
            .widget<TextField>(
              find.widgetWithText(TextField, 'Find a stoppage'),
            )
            .controller!
            .text,
        'House Building (Labaid Diagnostic)',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Find a stoppage'),
        'no such place',
      );
      tester.testTextInput.hide();
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      await edgeScroll(tester, find.text('No matching stoppages.'), 250);
      expect(find.text('No matching stoppages.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'dashboard exposes six features and server readiness opens booking without submitting',
    (tester) async {
      final api = FakeFeatures()..readyBooking = bookingReady;
      addTearDown(api.http.close);
      final backend = FakeStudent();
      final booking = BookingState(backend, transportApi: FakeTransport());
      addTearDown(booking.dispose);
      await show(
        tester,
        StudentBookingScreen(state: booking, featuresApi: api),
      );
      expect(booking.availability?.trip.id, 'trip1');
      expect(backend.writes, 0);
      expect(booking.canSubmit, isFalse);
      expect(find.text('Select seats'), findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
    },
  );
  testWidgets(
    'background saved-route poll does not discard a complaint draft',
    (tester) async {
      final api = FakeFeatures();
      addTearDown(api.http.close);
      final booking = BookingState(
        FakeStudent(),
        transportApi: FakeTransport(),
      );
      addTearDown(booking.dispose);
      await show(
        tester,
        StudentBookingScreen(state: booking, featuresApi: api),
      );
      for (final label in [
        'Student Profile',
        'Live Tracking / Campus Map',
        'Saved Route / One-tap Booking',
        'Complaints',
        'Feedback / Rating',
        'Notifications',
      ]) {
        expect(find.text(label), findsOneWidget);
      }
      await tester.tap(find.text('Complaints'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Description (optional)'),
        'Do not lose my draft',
      );
      final checks = api.readyCalls;
      api.readyBooking = bookingReady;
      await tester.pump(const Duration(seconds: 31));
      await tester.pumpAndSettle();
      expect(api.readyCalls, checks);
      expect(find.text('Do not lose my draft'), findsOneWidget);
      expect(booking.availability, isNull);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
    },
  );
}
