import 'dart:async';

// Retain compatibility with Flutter 3.47 hosts during the Material package transition.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:bracu_student_booking/student_booking.dart';

final trip = Trip({
  'id': 'trip-a',
  'bus': 'Bus A',
  'route': 'Campus → City',
  'departureTime': '14:00',
});
Booking receipt({String status = 'confirmed'}) => Booking({
  'id': '42',
  'trip_id': trip.id,
  'trip_snapshot': trip.json,
  'travel_date': dhakaDate(),
  'standing': false,
  'seat_number': 19,
  'status': status,
  'section': status == 'cancelled' ? 'Cancelled' : 'Upcoming',
});

class FakeApi implements StudentApi {
  bool open = true;
  bool cancelled = false;
  bool historyFails = false, refreshFails = false, tripsFail = false;
  int posts = 0, reads = 0;
  Json? input;
  ApiFailure? failure;
  Completer<Booking>? pending;
  @override
  Future<List<Trip>> trips(String date) async {
    if (tripsFail) throw ApiFailure('network');
    return [trip];
  }

  @override
  Future<Availability> seats(String id, String date) async {
    reads++;
    if (refreshFails && posts > 0) throw ApiFailure('network');
    return Availability({
      'trip': trip.json,
      'bookingOpen': open,
      'genderKnown': true,
      'standingAvailable': 2,
      'seats': [
        {'number': 1, 'state': 'Reserved', 'selectable': false},
        {'number': 19, 'state': 'Available', 'selectable': true},
        {'number': 20, 'state': 'Booked', 'selectable': false},
      ],
    });
  }

  @override
  Future<Booking> book(Json input) async {
    posts++;
    this.input = input;
    if (failure != null) throw failure!;
    return pending == null ? receipt() : pending!.future;
  }

  @override
  Future<List<Booking>> bookings() async {
    if (historyFails && posts > 0) throw ApiFailure('network');
    return posts > 0
        ? [receipt(status: cancelled ? 'cancelled' : 'confirmed')]
        : [];
  }

  @override
  Future<Booking> booking(String id) async =>
      receipt(status: cancelled ? 'cancelled' : 'confirmed');
  @override
  Future<Booking> cancel(String id) async {
    cancelled = true;
    return receipt(status: 'cancelled');
  }
}

Future<BookingState> ready(FakeApi api) async {
  final state = BookingState(api);
  await state.load();
  await state.selectTrip(trip);
  return state;
}

Widget receiptApp(Booking booking, [ConfirmedTicketBuilder? ticket]) =>
    MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: BookingSummary(booking: booking, ticketBuilder: ticket),
        ),
      ),
    );

class QuotaApi extends FakeApi {
  @override
  Future<Availability> seats(String id, String date) async {
    final result = await super.seats(id, date);
    return Availability({
      ...result.json,
      'directionBookingAllowed': false,
      'directionBookingError': 'to_campus_daily_limit',
      'standingAvailable': 0,
      'seats': [
        for (final seat in result.seats)
          {
            ...seat,
            'state': seat['number'] == 19 ? 'Booked' : seat['state'],
            'selectable': false,
          },
      ],
    });
  }
}

void main() {
  test('a fresh seat map preserves an actual confirmed booking while a stale availability response says available', () async {
    final api = FakeApi();
    final state = await ready(api);
    addTearDown(state.dispose);
    state.selectSeat(19);
    await state.submit();
    final restored = BookingState(api);
    addTearDown(restored.dispose);
    await restored.load();
    await restored.selectTrip(trip);
    expect(
      restored.availability!.seats.firstWhere(
        (s) => s['number'] == 19,
      )['state'],
      'Booked',
    );
    expect(restored.availability!.selectable(19), false);
    await restored.cancel('42');
    expect(
      restored.availability!.seats.firstWhere(
        (s) => s['number'] == 19,
      )['state'],
      'Available',
    );
  });
  testWidgets(
    'daily direction limit keeps booked seats visible and disables another confirmation',
    (tester) async {
      final api = QuotaApi();
      final state = await ready(api);
      addTearDown(state.dispose);
      state.selectSeat(19);
      state.selectStanding();
      expect(state.hasSelection, false);
      await tester.pumpWidget(
        MaterialApp(home: SeatSelectionScreen(state: state)),
      );
      await tester.pumpAndSettle();
      expect(find.text('19\nBooked'), findsOneWidget);
      expect(
        find.text(
          'You already have a confirmed To campus ticket for this date.',
        ),
        findsOneWidget,
      );
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Confirm Booking'),
            )
            .onPressed,
        isNull,
      );
      expect(api.posts, 0);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
    },
  );

  test(
    'fresh state restores server history even when trip listing fails',
    () async {
      final api = FakeApi()
        ..posts = 1
        ..tripsFail = true;
      final restored = BookingState(api);
      addTearDown(restored.dispose);
      await restored.load();
      expect(restored.history.single.id, '42');
      expect(restored.history.single.status, 'confirmed');
      expect(restored.error, isNotNull);
      expect(restored.loading, isFalse);
    },
  );

  test(
    'confirmed receipt remains in history when post-booking refresh fails',
    () async {
      final api = FakeApi()
        ..historyFails = true
        ..refreshFails = true;
      final state = await ready(api);
      addTearDown(state.dispose);
      state.selectSeat(19);
      final result = await state.submit();
      expect(result?.id, '42');
      expect(state.confirmed?.id, '42');
      expect(state.history.single.id, '42');
      expect(
        state.availability!.seats.firstWhere((s) => s['number'] == 19)['state'],
        'Booked',
      );
      expect(state.availability!.selectable(19), false);
      expect(state.busy, isFalse);
      expect(api.posts, 1);
      expect(await state.submit(), isNull);
    },
  );

  test('seat and standing selections respect server eligibility and replace each other', () async {
    final state = await ready(FakeApi());
    state.selectSeat(1);
    expect(state.hasSelection, false);
    state.selectSeat(19);
    expect(state.seat, 19);
    state.selectStanding();
    expect(state.standing, true);
    expect(state.seat, null);
    state.selectSeat(20);
    expect(state.standing, true);
    state.selectSeat(19);
    expect(state.standing, false);
  });
  test(
    'closed window blocks seat and standing selection and submission',
    () async {
      final api = FakeApi()..open = false;
      final state = await ready(api);
      state.selectSeat(19);
      state.selectStanding();
      expect(state.hasSelection, false);
      expect(state.canSubmit, false);
      expect(await state.submit(), null);
      expect(api.posts, 0);
    },
  );
  test('window closing after review is caught by server recheck', () async {
    final api = FakeApi();
    final state = await ready(api);
    state.selectSeat(19);
    api.open = false;
    expect(await state.submit(), null);
    expect(api.posts, 0);
    expect(state.error, contains('closed'));
  });
  test('successful booking refreshes availability/history and prevents duplicate submit', () async {
    final api = FakeApi()..pending = Completer<Booking>();
    final state = await ready(api);
    state.selectSeat(19);
    final first = state.submit();
    final second = await state.submit();
    expect(second, null);
    api.pending!.complete(receipt());
    expect((await first)!.id, '42');
    expect(api.posts, 1);
    expect(state.confirmed!.id, '42');
    expect(state.history.single.id, '42');
    expect(
      state.availability!.seats.firstWhere((s) => s['number'] == 19)['state'],
      'Booked',
    );
    expect(state.availability!.selectable(19), false);
    expect(api.reads, 3);
    expect(await state.submit(), null);
  });
  test(
    'standing submission sends only the existing booking contract',
    () async {
      final api = FakeApi();
      final state = await ready(api);
      state.selectStanding();
      await state.submit();
      expect(api.input, {
        'tripId': 'trip-a',
        'travelDate': state.date,
        'seatNumber': null,
        'standing': true,
      });
    },
  );
  test('backend rejection is shown without false confirmation', () async {
    final api = FakeApi()..failure = ApiFailure('booking_window_closed');
    final state = await ready(api);
    state.selectStanding();
    expect(await state.submit(), null);
    expect(state.confirmed, null);
    expect(state.error, contains('closed'));
    expect(state.busy, false);
  });
  test('uncertain network failure blocks retries', () async {
    final api = FakeApi()..failure = ApiFailure('network');
    final state = await ready(api);
    state.selectSeat(19);
    await state.submit();
    expect(state.uncertain, true);
    await state.submit();
    expect(api.posts, 1);
  });
  test(
    'history/details survive a fresh frontend state and cancellation',
    () async {
      final api = FakeApi();
      final state = await ready(api);
      state.selectSeat(19);
      await state.submit();
      final restored = await ready(api);
      expect(restored.history.single.id, '42');
      expect((await restored.details('42'))!.id, '42');
      await state.cancel('42');
      expect(state.confirmed!.status, 'cancelled');
      expect(state.history.single.section, 'Cancelled');
      await restored.load();
      expect(restored.history.single.status, 'cancelled');
    },
  );
  testWidgets('selected seat and standing visual state', (tester) async {
    final state = await ready(FakeApi());
    await tester.pumpWidget(
      MaterialApp(home: StudentBookingScreen(state: state)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Book Bus').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continue seat selection'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('19\nAvailable'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('19\nAvailable'));
    await tester.pump();
    expect(find.text('19\nSelected'), findsOneWidget);
    await tester.ensureVisible(find.text('Standing · 2 available'));
    await tester.tap(find.text('Standing · 2 available'));
    await tester.pump();
    expect(state.standing, true);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
  });
  testWidgets('closed-window review hides payment and selected seat details', (
    tester,
  ) async {
    final state = await ready(FakeApi()..open = false);
    state.selectSeat(19);
    await tester.pumpWidget(
      MaterialApp(home: BookingReviewScreen(state: state)),
    );
    await tester.pumpAndSettle();
    expect(find.text('Booking closed'), findsOneWidget);
    expect(find.textContaining('Seat 19'), findsNothing);
    expect(find.text('Demo payment'), findsNothing);
    expect(find.text('Pay ৳120 & Book'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    state.dispose();
  });
  testWidgets(
    'only confirmed bookings render an injected real ticket; cancellation removes it',
    (tester) async {
      Widget ticket(BuildContext context, Booking booking) =>
          Text('Existing server ticket #${booking.id}');
      await tester.pumpWidget(receiptApp(receipt(), ticket));
      expect(find.text('Existing server ticket #42'), findsOneWidget);
      await tester.pumpWidget(receiptApp(receipt(status: 'cancelled'), ticket));
      expect(find.text('Existing server ticket #42'), findsNothing);
    },
  );
  testWidgets(
    'details cancellation removes the active ticket and shows cancelled status',
    (tester) async {
      final api = FakeApi()..posts = 1;
      final state = await ready(api);
      await tester.pumpWidget(
        MaterialApp(
          home: BookingDetailsScreen(
            state: state,
            id: '42',
            ticketBuilder: (_, booking) => Text('Server ticket #${booking.id}'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Server ticket #42'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Cancel booking'),
        150,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel booking'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel booking').last);
      await tester.pumpAndSettle();
      expect(find.text('Server ticket #42'), findsNothing);
      expect(find.text('Status: cancelled'), findsOneWidget);
    },
  );
  testWidgets('absent server QR never generates a fake QR', (tester) async {
    await tester.pumpWidget(receiptApp(receipt()));
    expect(find.textContaining('QR ticket unavailable'), findsOneWidget);
    expect(find.text('Fare: Unavailable from server'), findsOneWidget);
  });
}
