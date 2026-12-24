import 'dart:io';
import 'dart:ui' as ui;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:bracu_student_booking/student_booking.dart';
import 'package:bracu_student_booking/widgets/student_design.dart';
import 'package:bracu_student_booking/widgets/seat_map.dart';
import 'package:bracu_student_booking/screens/student/student_profile.dart';
import 'package:bracu_student_booking/screens/student/saved_routes.dart';
import 'package:bracu_student_booking/screens/student/complaints.dart';
import 'package:bracu_student_booking/screens/student/feedback.dart';
import 'package:bracu_student_booking/screens/student/notifications.dart';

import 'route_journey_test.dart' show GroupTransport;


import 'student_features_test.dart'
    show FakeFeatures, FakeTransport, FakeStudent;

class DesignApi extends FakeStudent {
  @override
  Future<Availability> seats(String trip, String date) async => Availability({
    'trip': {
      'id': 'trip1',
      'route': 'Uttara to BRACU',
      'bus': 'Campus Shuttle',
      'departureTime': '08:00',
    },
    'bookingOpen': true,
    'genderKnown': true,
    'standingAvailable': 2,
    'seats': [
      for (var n = 1; n <= 40; n++)
        {
          'number': n,
          'state': n == 20 || n == 24 || n == 30
              ? 'Booked'
              : n <= 18
              ? 'Reserved'
              : 'Available',
          'selectable': n > 18 && n != 20 && n != 24 && n != 30,
        },
    ],
  });
}

Future<void> capture(GlobalKey key, String name) async {
  final boundary =
      key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final image = await boundary.toImage(pixelRatio: 2);
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  final file = File('../.local/artifacts/$name.png');
  await file.parent.create(recursive: true);
  await file.writeAsBytes(bytes!.buffer.asUint8List());
  image.dispose();
}

void main() {
  testWidgets(
    'redesigned dashboard shortcuts fit a narrow phone with large text',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final api = FakeFeatures();
      addTearDown(api.http.close);
      final booking = BookingState(
        FakeStudent(),
        transportApi: FakeTransport(),
      );
      addTearDown(booking.dispose);
      await tester.pumpWidget(
        MaterialApp(
          theme: studentTheme(),
          builder: (_, child) => MediaQuery(
            data: const MediaQueryData(
              size: Size(360, 800),
              textScaler: TextScaler.linear(1.4),
            ),
            child: child!,
          ),
          home: StudentBookingScreen(
            state: booking,
            featuresApi: api,
            displayName: 'Tasnim Alam Lisan',
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.scrollUntilVisible(
        find.text('Complaints'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Complaints'));
      await tester.pumpAndSettle();
      expect(find.text('Submit a complaint'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
    },
  );
  testWidgets(
    'new seat palette preserves selection and server-disabled seats on a phone',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final state = BookingState(DesignApi());
      addTearDown(state.dispose);
      await state.load();
      await state.selectTrip(state.trips.first);
      await tester.pumpWidget(
        MaterialApp(
          theme: studentTheme(),
          home: Scaffold(
            body: SingleChildScrollView(child: SeatMap(state: state)),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final reserved = tester.widget<OutlinedButton>(
        find.ancestor(
          of: find.text('1\nReserved'),
          matching: find.byType(OutlinedButton),
        ),
      );
      expect(reserved.onPressed, isNull);
      await tester.scrollUntilVisible(
        find.text('19\nAvailable'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('19\nAvailable'));
      expect(state.seat, 19);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('render design preview artifacts from sample data', (
    tester,
  ) async {
    if (!const bool.fromEnvironment('WRITE_DESIGN_PREVIEWS')) return;
    final fonts = Directory(
      '../.local/android-build/flutter/bin/cache/artifacts/material_fonts',
    );
    final loader = FontLoader('Roboto');
    for (final name in [
      'Roboto-Regular.ttf',
      'Roboto-Bold.ttf',
      'Roboto-Medium.ttf',
    ]) {
      final bytes = File('${fonts.path}/$name').readAsBytesSync();
      loader.addFont(Future.value(ByteData.sublistView(bytes)));
    }
    await loader.load();
    final icons = FontLoader('MaterialIcons')
      ..addFont(
        Future.value(
          ByteData.sublistView(
            File('${fonts.path}/MaterialIcons-Regular.otf').readAsBytesSync(),
          ),
        ),
      );
    await icons.load();
    tester.view.physicalSize = const Size(390, 1450);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final api = FakeFeatures();
    addTearDown(api.http.close);
    final state = BookingState(DesignApi(), transportApi: GroupTransport());
    addTearDown(state.dispose);
    final key = GlobalKey();
    Widget frame(Widget child) => MaterialApp(
      theme: studentTheme().copyWith(
        textTheme: studentTheme().textTheme.apply(fontFamily: 'Roboto'),
      ),
      home: RepaintBoundary(
        key: key,
        child: Column(
          children: [
            const Material(
              color: Color(0xffe9eeff),
              child: SizedBox(
                width: double.infinity,
                child: Padding(
                  padding: EdgeInsets.all(6),
                  child: Text(
                    'DESIGN PREVIEW · SAMPLE DATA',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 10,
                      color: Color(0xff355de8),
                      letterSpacing: 1,
                    ),
                  ),
                ),
              ),
            ),
            Expanded(child: child),
          ],
        ),
      ),
    );
    await tester.pumpWidget(
      frame(
        StudentBookingScreen(
          state: state,
          featuresApi: api,
          displayName: 'Tasnim',
          onLogout: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.runAsync(() => capture(key, 'student-dashboard-preview'));
    tester.view.physicalSize = const Size(390, 844);
    await tester.pump();
    await tester.tap(find.text('Book Bus').last);
    await tester.pumpAndSettle();
    expect(find.text('Select route'), findsNothing);
    expect(find.text('Abdullahpur'), findsOneWidget);
    await tester.runAsync(() => capture(key, 'student-book-routes-preview'));
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    final family = groupRouteFamilies(await GroupTransport().routes()).single;
    await tester.pumpWidget(
      frame(
        RouteVariantsScreen(
          api: GroupTransport(),
          family: family,
          selectForBooking: true,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.runAsync(() => capture(key, 'student-route-variants-preview'));
    tester.view.physicalSize = const Size(390, 1450);

    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    await state.selectTrip(state.trips.first);
    state.selectSeat(19);
    await tester.pumpWidget(
      frame(
        Scaffold(
          appBar: AppBar(title: const Text('Choose your seat')),
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                const JourneySteps(current: 1),
                SeatMap(state: state),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.runAsync(() => capture(key, 'student-seats-preview'));
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpWidget(frame(SeatSelectionScreen(state: state)));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.runAsync(() => capture(key, 'student-seat-screen-preview'));
    api.user = {
      ...api.user,
      'name': 'Tasnim Alam Lisan',
      'email': 'student@g.bracu.ac.bd',
    };
    api.saved = {'variantId': '2', 'name': 'Uttara'};
    api.complaintItems = [
      {
        'id': '8',
        'subject': 'Pickup timing concern',
        'category': 'Late bus',
        'description': 'Please review the pickup timing at our stoppage.',
        'status': 'Pending',
        'response': 'Your concern has been received.',
        'created_at': '2026-12-24T02:00:00Z',
      },
    ];
    api.feedbackItems = [
      {
        'id': '7',
        'target': 'service',
        'rating': 4,
        'comment': 'Clear pickup times made planning easier.',
        'created_at': '2026-12-24T02:00:00Z',
      },
    ];
    api.notificationItems = [
      {
        'id': '1',
        'title': 'Service notice',
        'message': 'Please review the published schedule before your journey.',
        'read_at': null,
        'created_at': '2026-12-24T02:00:00Z',
      },
      {
        'id': '2',
        'title': 'Complaint received',
        'message': 'Your support request has been received.',
        'read_at': null,
        'reference_type': 'complaint',
        'reference_id': '8',
        'created_at': '2026-12-24T01:30:00Z',
      },
    ];
    api.unreadCount = 2;
    final screens = <String, Widget>{
      'student-profile-preview': StudentProfileScreen(api: api),
      'student-saved-route-preview': SavedRoutesScreen(
        api: api,
        transport: FakeTransport(),
      ),
      'student-complaints-preview': ComplaintsScreen(api: api, booking: state),
      'student-feedback-preview': FeedbackScreen(api: api),
      'student-notifications-preview': NotificationsScreen(
        api: api,
        booking: state,
      ),
      'student-routes-preview': BusRoutesScreen(api: FakeTransport()),
    };
    for (final entry in screens.entries) {
      final height = switch (entry.key) {
        'student-profile-preview' => 850.0,
        'student-routes-preview' => 800.0,
        'student-notifications-preview' => 1050.0,
        _ => 1200.0,
      };
      tester.view.physicalSize = Size(390, height);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      await tester.pumpWidget(frame(entry.value));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.runAsync(() => capture(key, entry.key));
    }
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
  });
}
