// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:bracu_student_booking/student_booking.dart';
import 'package:bracu_student_booking/screens/student/booking_times.dart';
import 'package:bracu_student_booking/models/booking_times_filter.dart';

import 'booking_test.dart' show FakeApi;
import 'seat_navigation_test.dart' show phone;

class TimesApi extends FakeApi {
  int calls = 0;
  bool failed = false, empty = false, open = true;
  final dates = <String>[];
  @override
  Future<List<Trip>> trips(String date) async {
    calls++;
    dates.add(date);
    if (failed) throw ApiFailure('network');
    return empty
        ? []
        : [
            Trip({
              'id': 'schedule:1',
              'route': 'Abdullahpur-A',
              'routeName': 'Abdullahpur',
              'routeId': '7',
              'variantId': '101',
              'direction': 'inbound',
              'bus': 'Assigned Bus',
              'departureTime': '06:20',
              'bookingOpen': open,
              'opensAt': '2026-12-25T14:00:00.000Z',
              'closesAt': '2026-12-26T00:20:00.000Z',
            }),
          ];
  }
}

Future<void> tapTimes(WidgetTester tester, Finder target) async {
  await tester.scrollUntilVisible(
    target,
    150,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.pumpAndSettle();
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> chooseTimes(
  WidgetTester tester, {
  String direction = 'To campus',
  String route = 'Abdullahpur',
  String variant = 'Abdullahpur-A',
  String time = '06:20',
}) async {
  await tapTimes(tester, find.text(direction));
  await tapTimes(tester, find.text(route));
  await tapTimes(tester, find.byType(DropdownButton<String>).first);
  await tester.tap(find.text(variant).last);
  await tester.pumpAndSettle();
  await tapTimes(tester, find.byType(DropdownButton<String>).last);
  await tester.tap(find.text('$time · $direction').last);
  await tester.pumpAndSettle();
  await tester.scrollUntilVisible(
    find.text('Booking opens'),
    150,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'travel date change reloads the API and clears route and departure',
    (tester) async {
      final api = DirectionTimesApi();
      await phone(tester, BookingTimesScreen(api: api));
      await chooseTimes(
        tester,
        route: 'Mohammadpur',
        variant: 'Mohammadpur-A',
        time: '09:30',
      );
      await tester.dragFrom(const Offset(8, 300), const Offset(0, 1800));
      await tester.pumpAndSettle();
      await tapTimes(tester, find.text('Travel date: ${dhakaDate()}'));
      await tester.tap(find.byTooltip('Next month'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('15').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      final today = DateTime.parse(dhakaDate());
      final next = DateTime(
        today.year,
        today.month + 1,
        15,
      ).toIso8601String().substring(0, 10);
      expect(api.dates.last, next);
      expect(find.byType(DropdownButton<String>), findsNothing);
      expect(find.text('Booking opens'), findsNothing);
      expect(api.posts, 0);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
    },
  );
  testWidgets('missing outbound trips never fall back to inbound windows', (
    tester,
  ) async {
    final api = TimesApi();
    await phone(tester, BookingTimesScreen(api: api));
    await tapTimes(tester, find.text('From campus'));
    expect(find.text('No From campus trips for this date.'), findsOneWidget);
    expect(find.text('Booking opens'), findsNothing);
    expect(find.text('Abdullahpur-A'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
  });

  test('groups official parent/variant IDs and excludes unknown or opposite directions', () {
    final trips = [
      Trip({
        'id': '1',
        'routeId': '6',
        'routeName': 'Mohammadpur',
        'variantId': 'a',
        'route': 'Mohammadpur-A',
        'direction': 'inbound',
        'bus': 'A',
        'departureTime': '06:40',
      }),
      Trip({
        'id': '2',
        'routeId': '6',
        'routeName': 'Mohammadpur',
        'variantId': 'b',
        'route': 'Mohammadpur-B',
        'direction': 'outbound',
        'bus': 'B',
        'departureTime': '17:15',
      }),
      Trip({
        'id': '3',
        'route': 'Unknown',
        'bus': 'X',
        'departureTime': '06:30',
      }),
    ];
    final incoming = bookingTimeRoutes(trips, [], 'inbound');
    expect(incoming.single.name, 'Mohammadpur');
    expect(incoming.single.variants.single.id, 'a');
    final outgoing = bookingTimeRoutes(trips, [], 'outbound');
    expect(outgoing.single.variants.single.id, 'b');
    expect(outgoing.single.variants.single.departures, ['17:15']);
  });
  testWidgets(
    'search narrows routes, variants and time; switching direction clears prior choices',
    (tester) async {
      final api = DirectionTimesApi();
      await phone(tester, BookingTimesScreen(api: api));
      await tapTimes(tester, find.text('To campus'));
      final search = find.byKey(const Key('booking-times-route-search'));
      await tester.ensureVisible(search);
      await tester.pumpAndSettle();
      await tester.enterText(search, 'MOHAM');
      await tester.pumpAndSettle();
      await tapTimes(tester, find.text('Mohammadpur'));
      await tapTimes(tester, find.byType(DropdownButton<String>).first);
      expect(find.text('Mohammadpur-A'), findsOneWidget);
      expect(find.text('Mohammadpur-B'), findsOneWidget);
      await tester.tap(find.text('Mohammadpur-A'));
      await tester.pumpAndSettle();
      await tapTimes(tester, find.byType(DropdownButton<String>).last);
      expect(find.text('06:40 · To campus'), findsOneWidget);
      expect(find.text('09:30 · To campus'), findsOneWidget);
      expect(find.text('17:15 · From campus'), findsNothing);
      await tester.tap(find.text('09:30 · To campus'));
      await tester.pumpAndSettle();
      await tapTimes(tester, find.text('From campus'));
      expect(find.byType(DropdownButton<String>), findsNothing);
      expect(find.text('To campus · Mohammadpur-A'), findsNothing);
      await tapTimes(tester, find.text('Mohammadpur'));
      await tapTimes(tester, find.byType(DropdownButton<String>).first);
      await tester.tap(find.text('Mohammadpur-B'));
      await tester.pumpAndSettle();
      await tapTimes(tester, find.byType(DropdownButton<String>).last);
      expect(find.text('14:10 · From campus'), findsOneWidget);
      expect(find.text('17:15 · From campus'), findsOneWidget);
      expect(find.text('09:30 · To campus'), findsNothing);
      await tester.tap(find.text('17:15 · From campus'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Booking opens'),
        150,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(find.text('From campus · Mohammadpur-B'), findsOneWidget);
      expect(find.text('Closed at last check'), findsOneWidget);
      expect(api.posts, 0);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
    },
  );
  testWidgets('refresh clears a departure removed by the server', (
    tester,
  ) async {
    final api = DirectionTimesApi();
    await phone(tester, BookingTimesScreen(api: api));
    await chooseTimes(
      tester,
      route: 'Mohammadpur',
      variant: 'Mohammadpur-A',
      time: '09:30',
    );
    api.removeSelected = true;
    await tester.pump(const Duration(seconds: 31));
    await tester.pumpAndSettle();
    expect(find.text('Booking opens'), findsNothing);
    expect(api.posts, 0);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
  });

  test(
    'server window timestamps retain their dates and display Bangladesh time',
    () {
      expect(
        bookingTimeLabel('2026-12-25T14:00:00.000Z'),
        '2026-12-25 · 8:00 PM',
      );
      expect(bookingTimeLabel('2026-12-26T00:20:00Z'), '2026-12-26 · 6:20 AM');
      expect(
        bookingTimeLabel('2026-12-26T06:20:00+06:00'),
        '2026-12-26 · 6:20 AM',
      );
      expect(bookingTimeLabel(null), 'Not provided by server');
      expect(bookingTimeLabel('invalid'), 'Not provided by server');
      expect(bookingTimeLabel('2026-12-26T06:20:00'), 'Not provided by server');
    },
  );
  testWidgets(
    'shows server windows and status; refreshes without booking or local window rules',
    (tester) async {
      final api = TimesApi();
      await phone(
        tester,
        BookingTimesScreen(api: api, initialDate: '2026-12-26'),
      );
      await chooseTimes(tester);
      expect(find.text('To campus · Abdullahpur-A'), findsOneWidget);
      expect(find.text('2026-12-25 · 8:00 PM'), findsOneWidget);
      expect(find.text('2026-12-26 · 6:20 AM'), findsOneWidget);
      expect(find.text('Open at last check'), findsOneWidget);
      expect(api.dates.single, '2026-12-26');
      api.open = false;
      await tester.pump(const Duration(seconds: 31));
      await tester.pumpAndSettle();
      expect(api.calls, 2);
      expect(find.text('Closed at last check'), findsOneWidget);
      expect(api.posts, 0);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
    },
  );
  testWidgets('failed times request offers retry and recovers', (tester) async {
    final api = TimesApi()..failed = true;
    await phone(tester, BookingTimesScreen(api: api));
    expect(find.text('Retry'), findsOneWidget);
    api.failed = false;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    await chooseTimes(tester);
    expect(find.text('To campus · Abdullahpur-A'), findsOneWidget);
    expect(api.posts, 0);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
  });
  testWidgets('no trip dates do not invent a booking schedule', (tester) async {
    final api = TimesApi()..empty = true;
    await phone(tester, BookingTimesScreen(api: api));
    expect(find.text('No trips for this date'), findsOneWidget);
    expect(find.text('Booking opens'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
  });
  testWidgets('dashboard booking-times feature opens existing trip API', (
    tester,
  ) async {
    final api = TimesApi();
    final state = BookingState(api);
    addTearDown(state.dispose);
    await phone(tester, StudentBookingScreen(state: state));
    await tester.scrollUntilVisible(
      find.text('Booking Times'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Booking Times'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Booking Times'));
    await tester.pumpAndSettle();
    expect(find.byType(BookingTimesScreen), findsOneWidget);
    await chooseTimes(tester);
    expect(find.text('Booking opens'), findsOneWidget);
    expect(api.posts, 0);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
  });
}

class DirectionTimesApi extends TimesApi {
  bool removeSelected = false;
  @override
  Future<List<Trip>> trips(String date) async {
    calls++;
    dates.add(date);
    return [
      for (final dir in ['inbound', 'outbound'])
        for (final variant in ['A', 'B'])
          for (final time
              in dir == 'inbound' ? ['06:40', '09:30'] : ['14:10', '17:15'])
            if (!(removeSelected &&
                dir == 'inbound' &&
                variant == 'A' &&
                time == '09:30'))
              Trip({
                'id': '$dir-$variant-$time',
                'routeId': '6',
                'routeName': 'Mohammadpur',
                'variantId': variant,
                'route': 'Mohammadpur-$variant',
                'direction': dir,
                'bus': 'Bus $variant',
                'departureTime': time,
                'bookingOpen': dir == 'inbound',
                'opensAt': '2026-12-25T14:00:00Z',
                'closesAt': '2026-12-26T00:40:00Z',
              }),
      Trip({
        'id': 'unknown',
        'route': 'Unknown direction',
        'bus': 'Legacy',
        'departureTime': '06:30',
      }),
    ];
  }
}
