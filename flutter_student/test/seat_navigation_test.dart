import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:bracu_student_booking/student_booking.dart';
import 'package:bracu_student_booking/screens/student/booking_stops.dart';

import 'student_features_test.dart' show FakeTransport;
import 'transport_test.dart' show ScheduleFixtureApi, officialTrip;

class SeatFlowApi implements StudentApi {
  bool open = true, multiple = false;
  int posts = 0;
  Json? input;
  Completer<Booking>? pending;
  final first = Trip({
    'id': 'one',
    'variantId': '2',
    'direction': 'inbound',
    'route': 'Uttara',
    'bus': 'Bus 1',
    'departureTime': '08:00',
  });
  final second = Trip({
    'id': 'two',
    'variantId': '2',
    'direction': 'inbound',
    'route': 'Uttara',
    'bus': 'Bus 2',
    'departureTime': '09:00',
  });
  Booking get receipt => Booking({
    'id': '42',
    'trip_id': first.id,
    'trip_snapshot': first.json,
    'travel_date': dhakaDate(),
    'seat_number': 19,
    'standing': false,
    'status': 'confirmed',
    'section': 'Upcoming',
  });
  @override
  Future<List<Trip>> trips(String date) async => [first, if (multiple) second];
  @override
  Future<Availability> seats(String trip, String date) async => Availability({
    'trip': trip == second.id ? second.json : first.json,
    'bookingOpen': open,
    'genderKnown': true,
    'standingAvailable': 2,
    'seats': [
      {'number': 1, 'state': 'Reserved', 'selectable': false},
      {'number': 19, 'state': 'Available', 'selectable': true},
      {'number': 20, 'state': 'Booked', 'selectable': false},
    ],
  });
  @override
  Future<List<Booking>> bookings() async => posts == 0 ? [] : [receipt];
  @override
  Future<Booking> booking(String id) async => receipt;
  @override
  Future<Booking> book(Json body) async {
    posts++;
    input = body;
    return pending == null ? receipt : await pending!.future;
  }

  @override
  Future<Booking> cancel(String id) async =>
      Booking({...receipt.json, 'status': 'cancelled', 'section': 'Cancelled'});
}

Future<void> phone(WidgetTester tester, Widget child) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(MaterialApp(theme: studentTheme(), home: child));
  await tester.pumpAndSettle();
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox());
  });
}

Future<void> pickRoute(WidgetTester tester) async {
  await tester.tap(find.text('Book Bus').last);
  await tester.pumpAndSettle();
  expect(find.text('Select route'), findsNothing);
  expect(find.text('Bus 1 · Uttara'), findsNothing);
  await tester.tap(find.text('Uttara'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'closed pickup page blocks direct navigation even with a stored selection',
    (tester) async {
      final api = FullBusApi();
      final state = BookingState(api);
      addTearDown(state.dispose);
      await state.load();
      await state.selectTrip(officialTrip);
      state.selectSeat(19);
      state.choosePickup('101');
      state.chooseDropoff('102');
      api.open = false;
      await state.load();
      state.choosePickup('101');
      state.chooseDropoff('102');
      await phone(tester, BookingStopsScreen(state: state));
      expect(find.text('Booking closed'), findsOneWidget);
      expect(find.byType(DropdownButton<String>), findsNothing);
      expect(find.text('Use these stops'), findsNothing);
      expect(find.text('Your selected route'), findsNothing);
      expect(api.submitted, isNull);
    },
  );

  testWidgets(
    'short phone with larger text scrolls safely while footer remains reachable',
    (tester) async {
      tester.view.physicalSize = const Size(360, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox());
      });
      final api = FullBusApi();
      final state = BookingState(api);
      addTearDown(state.dispose);
      await state.load();
      await state.selectTrip(officialTrip);
      await tester.pumpWidget(
        MaterialApp(
          theme: studentTheme(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(1.5)),
            child: child!,
          ),
          home: SeatSelectionScreen(state: state),
        ),
      );
      await tester.pumpAndSettle();
      await tester.dragFrom(const Offset(8, 200), const Offset(0, -420));
      await tester.pumpAndSettle();
      expect(find.text('Confirm Booking').hitTestable(), findsOneWidget);
      expect(find.text('Standing · 2 available').hitTestable(), findsOneWidget);
      expect(state.seat, isNull);
      expect(state.standing, false);
    },
  );

  testWidgets(
    'dragging the pickup header scrolls the whole seat page without selecting a seat',
    (tester) async {
      final api = FullBusApi();
      final state = BookingState(api);
      addTearDown(state.dispose);
      await state.load();
      await state.selectTrip(officialTrip);
      await phone(tester, SeatSelectionScreen(state: state));
      final confirm = find.widgetWithText(FilledButton, 'Confirm Booking');
      final before = tester.getRect(confirm);
      final scrolling = find
          .descendant(
            of: find.byKey(const Key('seat-selection-scroll')),
            matching: find.byType(Scrollable),
          )
          .first;
      expect(tester.state<ScrollableState>(scrolling).position.pixels, 0);
      await tester.drag(
        find.text('Pickup & destination'),
        const Offset(0, -280),
      );
      await tester.pumpAndSettle();
      expect(
        tester.state<ScrollableState>(scrolling).position.pixels,
        greaterThan(0),
      );
      expect(state.seat, isNull);
      expect(state.standing, false);
      expect(find.text('19\nAvailable').hitTestable(), findsOneWidget);
      final offset = tester.state<ScrollableState>(scrolling).position.pixels;
      await tester.tap(find.text('19\nAvailable'));
      await tester.pumpAndSettle();
      expect(state.seat, 19);
      expect(tester.state<ScrollableState>(scrolling).position.pixels, offset);
      expect(tester.getRect(confirm).bottom, before.bottom);
      expect(find.text('Standing · 2 available').hitTestable(), findsOneWidget);
      await tester.dragFrom(const Offset(8, 250), const Offset(0, -180));
      await tester.pumpAndSettle();
      expect(state.seat, 19);
      expect(tester.getRect(confirm).bottom, before.bottom);
      await tester.tap(find.text('Standing · 2 available'));
      await tester.pumpAndSettle();
      expect(state.standing, true);
      expect(api.submitted, isNull);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'route click opens the dedicated seat screen and back preserves selection',
    (tester) async {
      final api = SeatFlowApi();
      final state = BookingState(api, transportApi: FakeTransport());
      addTearDown(state.dispose);
      await phone(tester, StudentBookingScreen(state: state));
      await pickRoute(tester);
      expect(find.text('Select seats'), findsOneWidget);
      expect(find.text('Where are you heading?'), findsNothing);
      expect(find.text('19\nAvailable'), findsOneWidget);
      expect(api.posts, 0);
      await tester.tap(find.text('19\nAvailable'));
      await tester.pump();
      expect(state.seat, 19);
      final confirm = find.widgetWithText(FilledButton, 'Confirm Booking');
      expect(tester.getRect(confirm).bottom, lessThan(844));
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(state.seat, 19);
      await tester.tap(find.text('Uttara'));
      await tester.pumpAndSettle();
      expect(find.text('19\nSelected'), findsOneWidget);
    },
  );
  testWidgets(
    'multiple trips require an explicit departure inside the seat interface',
    (tester) async {
      final api = SeatFlowApi()..multiple = true;
      final state = BookingState(api, transportApi: FakeTransport());
      addTearDown(state.dispose);
      await phone(tester, StudentBookingScreen(state: state));
      await pickRoute(tester);
      expect(find.text('Select seats'), findsOneWidget);
      expect(state.availability, isNull);
      expect(api.posts, 0);
      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('09:00 · Bus 2').last);
      await tester.pumpAndSettle();
      expect(state.availability?.trip.id, 'two');
      expect(find.text('19\nAvailable'), findsOneWidget);
    },
  );
  testWidgets(
    'closed server window hides seats and stops, opens after server refresh and locks an open review',
    (tester) async {
      final api = SeatFlowApi()..open = false;
      final state = BookingState(api, transportApi: FakeTransport());
      addTearDown(state.dispose);
      await phone(tester, StudentBookingScreen(state: state));
      await pickRoute(tester);
      expect(find.text('Booking closed'), findsOneWidget);
      expect(find.text('19\nAvailable'), findsNothing);
      expect(find.text('Pickup & destination'), findsNothing);
      expect(find.byType(ChoiceChip), findsNothing);
      expect(find.text('Confirm Booking'), findsNothing);
      expect(api.posts, 0);
      api.open = true;
      await tester.tap(find.text('Refresh booking status'));
      await tester.pumpAndSettle();
      expect(find.text('19\nAvailable'), findsOneWidget);
      await tester.tap(find.text('19\nAvailable'));
      await tester.pump();
      await tester.tap(find.text('Confirm Booking'));
      await tester.pumpAndSettle();
      expect(find.text('Pay ৳120 & Book'), findsOneWidget);
      api.open = false;
      await tester.pump(const Duration(seconds: 31));
      await tester.pumpAndSettle();
      expect(find.text('Booking closed'), findsOneWidget);
      expect(find.text('Pay ৳120 & Book'), findsNothing);
      expect(api.posts, 0);
    },
  );
  testWidgets(
    'full-screen seats retain review, one POST and actual booking details',
    (tester) async {
      final api = SeatFlowApi()..pending = Completer<Booking>();
      final state = BookingState(api, transportApi: FakeTransport());
      addTearDown(state.dispose);
      await phone(tester, StudentBookingScreen(state: state));
      await pickRoute(tester);
      await tester.tap(find.text('19\nAvailable'));
      await tester.pump();
      await tester.tap(find.text('Confirm Booking'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Pay ৳120 & Book'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pay ৳120 & Book'));
      await tester.pump();
      expect(api.posts, 1);
      expect(state.busy, isTrue);
      api.pending!.complete(api.receipt);
      await tester.pumpAndSettle();
      expect(find.text('Booking details'), findsOneWidget);
      expect(find.text('Booking ID: 42'), findsOneWidget);
      expect(find.text('Booking completed'), findsOneWidget);
      await tester.ensureVisible(find.text('View booking history'));
      await tester.tap(find.text('View booking history'));
      await tester.pumpAndSettle();
      expect(find.text('Booking History'), findsOneWidget);
      expect(state.history.single.id, '42');
      expect(find.textContaining('42'), findsWidgets);
      expect(api.posts, 1);
      expect(api.input?['seatNumber'], 19);
    },
  );
  testWidgets(
    'missing pickup or destination vibrates and opens selection without booking',
    (tester) async {
      final calls = <MethodCall>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          calls.add(call);
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      final api = ScheduleFixtureApi();
      final state = BookingState(api);
      addTearDown(state.dispose);
      await state.load();
      await state.selectTrip(officialTrip);
      await phone(tester, SeatSelectionScreen(state: state));
      await tester.tap(find.text('19\nAvailable'));
      await tester.pump();
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Confirm Booking'),
            )
            .onPressed,
        isNotNull,
      );
      await tester.tap(find.text('Confirm Booking'));
      await tester.pumpAndSettle();
      expect(
        calls.where((c) => c.method == 'HapticFeedback.vibrate').length,
        1,
      );
      expect(api.submitted, isNull);
      expect(find.text('Pickup & drop-off'), findsOneWidget);
      await tester.pumpAndSettle();
      await tester.tap(find.byType(DropdownButton<String>).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Origin landmark · 06:40').last);
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Confirm Booking'));
      await tester.pumpAndSettle();
      expect(
        calls.where((c) => c.method == 'HapticFeedback.vibrate').length,
        2,
      );
      expect(api.submitted, isNull);

      await tester.tap(find.byType(DropdownButton<String>).last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('BRAC University').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Use these stops'));
      await tester.pumpAndSettle();
      expect(state.pickupStopId, '101');
      expect(state.dropoffStopId, '102');
      expect(state.seat, 19);
      expect(api.submitted, isNull);
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Confirm Booking'),
            )
            .onPressed,
        isNotNull,
      );
    },
  );
}

class FullBusApi extends ScheduleFixtureApi {
  bool open = true;
  @override
  Future<Availability> seats(String trip, String date) async => Availability({
    'trip': officialTrip.json,
    'bookingOpen': open,
    'genderKnown': true,
    'standingAvailable': 2,
    'seats': [
      for (var n = 1; n <= 40; n++)
        {
          'number': n,
          'state': n <= 18 ? 'Reserved' : 'Available',
          'selectable': n > 18,
        },
    ],
  });
}
