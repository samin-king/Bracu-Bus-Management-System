// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:bracu_student_booking/student_booking.dart';
import 'package:bracu_student_booking/models/transport_location.dart';
import 'package:bracu_student_booking/widgets/trip_stops.dart';

import 'booking_test.dart' show FakeApi;

final returnTrip = Trip({
  'id': 'schedule:90',
  'route': 'Abdullahpur-A',
  'variantCode': '01-A',
  'bus': 'Assigned bus',
  'direction': 'outbound',
  'departureTime': '17:10',
  'requiresStops': true,
  'dropoffSupported': true,
  'returnDestinationsFromRoute': true,
  'stopSequenceVerified': false,
  'stops': [
    {
      'id': '900',
      'stopId': '100',
      'name': 'BRAC University',
      'sequence': 1,
      'pickupAllowed': true,
      'dropoffAllowed': false,
      'pickupTime': '17:10',
      'latitude': 23.77,
      'longitude': 90.42,
    },
    for (var n = 1; n <= 3; n++)
      {
        'id': '$n',
        'stopId': '$n',
        'name': 'Return destination $n',
        'sequence': 2,
        'pickupAllowed': false,
        'dropoffAllowed': true,
        'pickupTime': null,
        'arrivalTime': null,
        'latitude': 23.8 + n / 1000,
        'longitude': 90.4,
      },
  ],
});

class ReturnApi extends FakeApi {
  Booking? saved;
  @override
  Future<List<Trip>> trips(String date) async => [returnTrip];
  @override
  Future<Availability> seats(String id, String date) async => Availability({
    'trip': returnTrip.json,
    'bookingOpen': open,
    'genderKnown': true,
    'standingAvailable': 2,
    'seats': [
      {'number': 19, 'state': 'Available', 'selectable': true},
    ],
  });
  @override
  Future<Booking> book(Json body) async {
    posts++;
    input = body;
    return saved = Booking({
      'id': '42',
      'trip_id': returnTrip.id,
      'travel_date': body['travelDate'],
      'standing': false,
      'seat_number': 19,
      'status': 'confirmed',
      'section': 'Upcoming',
      'trip_snapshot': {
        ...returnTrip.json,
        'pickup': returnTrip.stops.first,
        'dropoff': returnTrip.stops.firstWhere(
          (s) => s['id'] == body['dropoffStopId'],
        ),
      },
    });
  }

  @override
  Future<List<Booking>> bookings() async => saved == null ? [] : [saved!];
}

void main() {
  testWidgets(
    'campus pickup exposes every same-route destination and submits the selected association',
    (tester) async {
      final api = ReturnApi();
      final state = BookingState(api);
      addTearDown(state.dispose);
      await state.load();
      await state.selectTrip(returnTrip);
      state.selectSeat(19);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ListenableBuilder(
              listenable: state,
              builder: (context, _) => TripStopsSelection(state: state),
            ),
          ),
        ),
      );
      await tester.tap(find.byType(DropdownButton<String>).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('BRAC University · 17:10').last);
      await tester.pumpAndSettle();
      await tester.tap(find.byType(DropdownButton<String>).last);
      await tester.pumpAndSettle();
      for (var n = 1; n <= 3; n++)
        expect(find.text('Return destination $n'), findsOneWidget);
      await tester.tap(find.text('Return destination 2'));
      await tester.pumpAndSettle();
      expect(state.validStops, true);
      expect(state.pickupStopId, '900');
      expect(state.dropoffStopId, '2');
      state.chooseDropoff('other-route-stop');
      expect(state.dropoffStopId, '2');
      final booked = await state.submit();
      expect(api.input?['pickupStopId'], '900');
      expect(api.input?['dropoffStopId'], '2');
      expect(
        booked?.json['trip_snapshot']['dropoff']['name'],
        'Return destination 2',
      );
      expect(state.history.single.id, '42');
      expect(api.posts, 1);
      expect(await state.submit(), isNull);
    },
  );
  test('return map draws only the chosen endpoints and excludes alternative destinations', () {
    final locations = TransportLocations({
      'campus': {'latitude': 23.77, 'longitude': 90.42},
      'locations': [],
    });
    final selected = locateSelectedJourney(returnTrip, '900', '2', locations);
    expect(selected.map((s) => s.label), [
      'BRAC University',
      'Return destination 2',
    ]);
    expect(selected.every((s) => s.point != null), true);
    expect(returnTrip.json['stopSequenceVerified'], false);
    expect(returnTrip.stops.where((s) => s['arrivalTime'] != null), isEmpty);
  });
}
