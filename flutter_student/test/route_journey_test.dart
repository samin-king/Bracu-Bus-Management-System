import 'dart:convert';
import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:bracu_student_booking/student_booking.dart';
import 'package:bracu_student_booking/models/transport_location.dart';
import 'package:bracu_student_booking/services/road_routing.dart';
import 'package:bracu_student_booking/widgets/booking_journey_map.dart';

import 'student_features_test.dart'
    show FakeTransport, FakeFeatures, BlankTiles, realHttpClient, show;
import 'seat_navigation_test.dart' show SeatFlowApi;

RoutePattern variant(String id, String suffix, String direction) =>
    RoutePattern({
      'route_id': '7',
      'route_name': 'Abdullahpur',
      'route_code': '01',
      'variant_id': id,
      'variant_name': 'Abdullahpur $suffix',
      'variant_code': '01-$suffix',
      'pattern_id': '$id-$direction',
      'direction': direction,
      'verified': true,
    });

class GroupTransport extends FakeTransport {
  @override
  Future<List<RoutePattern>> routes() async => [
    variant('101', 'A', 'inbound'),
    variant('101', 'A', 'outbound'),
    variant('102', 'B', 'inbound'),
    variant('102', 'B', 'outbound'),
  ];
}

class GroupBookings extends SeatFlowApi {
  @override
  Future<List<Trip>> trips(String date) async => [
    for (final id in ['101', '102'])
      Trip({
        'id': 'trip-$id',
        'variantId': id,
        'direction': 'inbound',
        'route': 'Abdullahpur ${id == '101' ? 'A' : 'B'}',
        'bus': 'Bus $id',
        'departureTime': '08:00',
      }),
  ];
  @override
  Future<Availability> seats(String id, String date) async => Availability({
    'trip': (await trips(date)).firstWhere((t) => t.id == id).json,
    'bookingOpen': false,
    'genderKnown': true,
    'standingAvailable': 0,
    'seats': [
      {'number': 19, 'state': 'Available', 'selectable': true},
    ],
  });
}

final journeyTrip = Trip({
  'id': 'map-trip',
  'patternId': 'pattern',
  'route': 'Test route',
  'bus': 'Bus',
  'departureTime': '08:00',
  'stops': [
    {
      'id': 'drop',
      'stopId': '3',
      'name': 'Test destination',
      'sequence': 3,
      'pickupAllowed': false,
      'dropoffAllowed': true,
    },
    {
      'id': 'pickup',
      'stopId': '1',
      'name': 'Test pickup',
      'sequence': 1,
      'pickupAllowed': true,
      'dropoffAllowed': false,
    },
    {
      'id': 'middle',
      'stopId': '2',
      'name': 'Test intermediate',
      'sequence': 2,
      'pickupAllowed': true,
      'dropoffAllowed': true,
    },
  ],
});

class Coordinates extends FakeTransport {
  bool missing = false;
  @override
  Future<Json> pattern(String id) async => {
    'stops': [
      {'stop_id': '1', 'latitude': 23.8, 'longitude': 90.4},
      if (!missing) {'stop_id': '2', 'latitude': 23.79, 'longitude': 90.41},
      {'stop_id': '3', 'latitude': 23.77, 'longitude': 90.42},
    ],
  };
}

class FakeRoad extends RoadRouting {
  int calls = 0;
  List<GeoPoint>? received;
  bool fail = false;
  @override
  Future<RoadRoute> via(List<GeoPoint> points) async {
    calls++;
    received = points;
    if (fail) throw const FormatException('offline');
    return RoadRoute(12.3, points);
  }
}

void main() {
  test(
    'route families use parent IDs and retain variants and direction patterns',
    () async {
      final families = groupRouteFamilies(await GroupTransport().routes());
      expect(families.length, 1);
      expect(families.single.name, 'Abdullahpur');
      expect(families.single.variants.length, 2);
      expect(families.single.variants['101']!.length, 2);
      final sameName = RoutePattern({
        ...variant('103', 'C', 'inbound').json,
        'route_id': '8',
      });
      expect(
        groupRouteFamilies([...families.single.members, sameName]).length,
        2,
      );
    },
  );
  test('journey geometry slices by schedule order and joins physical stop coordinates', () async {
    final catalog = TransportLocations(
      jsonDecode(File('assets/transport-locations.json').readAsStringSync())
          as Json,
    );
    final geometry = locateSelectedJourney(
      journeyTrip,
      'pickup',
      'drop',
      catalog,
      pattern: await Coordinates().pattern('pattern'),
    );
    expect(geometry.map((s) => s.label), [
      'Test pickup',
      'Test intermediate',
      'Test destination',
    ]);
    expect(geometry.first.point!.latitude, 23.8);
    expect(geometry.every((s) => s.accuracy == 'admin'), isTrue);
    expect(
      locateSelectedJourney(journeyTrip, 'drop', 'pickup', catalog),
      isEmpty,
    );
    expect(
      locateSelectedJourney(journeyTrip, 'absent', 'drop', catalog),
      isEmpty,
    );
    final missing = locateSelectedJourney(
      journeyTrip,
      'pickup',
      'drop',
      catalog,
      pattern: await (Coordinates()..missing = true).pattern('pattern'),
    );
    expect(missing[1].point, isNull);
    expect(journeyTrip.stops.first['id'], 'drop');
  });
  test('road routing submits all waypoints in order without authentication headers', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    String? path;
    server.listen((req) async {
      path = req.uri.path;
      expect(req.headers.value('cookie'), isNull);
      expect(req.headers.value('origin'), isNull);
      req.response.write(
        jsonEncode({
          'code': 'Ok',
          'routes': [
            {
              'distance': 1200,
              'geometry': {
                'type': 'LineString',
                'coordinates': [
                  [90.4, 23.8],
                  [90.41, 23.79],
                  [90.42, 23.77],
                ],
              },
            },
          ],
        }),
      );
      await req.response.close();
    });
    final routing = RoadRouting(
      client: realHttpClient(),
      base: Uri.parse('http://127.0.0.1:${server.port}'),
    );
    addTearDown(routing.close);
    final route = await routing.via([
      const GeoPoint(23.8, 90.4),
      const GeoPoint(23.79, 90.41),
      const GeoPoint(23.77, 90.42),
    ]);
    expect(path, '/route/v1/driving/90.4,23.8;90.41,23.79;90.42,23.77');
    expect(route.distance, 1.2);
  });
  testWidgets('booking picker shows area then A/B then direction then seats', (
    tester,
  ) async {
    final backend = GroupBookings();
    final state = BookingState(backend, transportApi: GroupTransport());
    addTearDown(state.dispose);
    await show(tester, StudentBookingScreen(state: state));
    await tester.tap(find.text('Book Bus').last);
    await tester.pumpAndSettle();
    expect(find.text('Abdullahpur'), findsOneWidget);
    expect(find.text('Abdullahpur A'), findsNothing);
    await tester.tap(find.text('Abdullahpur'));
    await tester.pumpAndSettle();
    expect(find.text('Abdullahpur A'), findsOneWidget);
    expect(find.text('Abdullahpur B'), findsOneWidget);
    await tester.tap(find.text('Abdullahpur B'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('To campus (inbound)'));
    await tester.pumpAndSettle();
    expect(find.text('Select seats'), findsOneWidget);
    expect(state.selectedRoute?.variantId, '102');
    expect(state.availability?.trip.id, 'trip-102');
    expect(backend.posts, 0);
  });
  testWidgets(
    'clicking the saved route opens that variant seats without another route choice',
    (tester) async {
      final api = FakeFeatures()
        ..saved = {'variantId': '101', 'name': 'Abdullahpur A'};
      addTearDown(api.http.close);
      final backend = GroupBookings();
      final state = BookingState(backend, transportApi: GroupTransport());
      addTearDown(state.dispose);
      await show(tester, StudentBookingScreen(state: state, featuresApi: api));
      await tester.tap(find.text('Saved Route / One-tap Booking'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Saved: Abdullahpur A'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('To campus (inbound)'));
      await tester.pumpAndSettle();
      expect(find.text('Select seats'), findsOneWidget);
      expect(state.selectedRoute?.variantId, '101');
      expect(state.availability?.trip.id, 'trip-101');
      expect(api.routeWrites, 0);
      expect(backend.posts, 0);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
    },
  );
  testWidgets(
    'selected pickup/drop-off map renders validated road geometry via intermediate stops',
    (tester) async {
      final road = FakeRoad();
      addTearDown(road.close);
      await show(
        tester,
        Scaffold(
          body: SingleChildScrollView(
            child: BookingJourneyMap(
              trip: journeyTrip,
              pickupId: 'pickup',
              dropoffId: 'drop',
              transport: Coordinates(),
              routing: road,
              tileProvider: BlankTiles(),
              locations: TransportLocations({
                'campus': {'latitude': 23.7, 'longitude': 90.4},
                'locations': [],
              }),
            ),
          ),
        ),
      );
      expect(find.byType(FlutterMap), findsOneWidget);
      expect(find.byType(PolylineLayer), findsOneWidget);
      expect(road.calls, 1);
      expect(road.received!.length, 3);
      expect(find.text('Pickup: Test pickup'), findsOneWidget);
      expect(find.text('Drop-off: Test destination'), findsOneWidget);
      expect(find.textContaining('12.3 km'), findsOneWidget);
    },
  );
  testWidgets(
    'missing intermediate coordinate never draws a fabricated complete route',
    (tester) async {
      final road = FakeRoad();
      addTearDown(road.close);
      await show(
        tester,
        Scaffold(
          body: SingleChildScrollView(
            child: BookingJourneyMap(
              trip: journeyTrip,
              pickupId: 'pickup',
              dropoffId: 'drop',
              transport: Coordinates()..missing = true,
              routing: road,
              tileProvider: BlankTiles(),
              locations: TransportLocations({
                'campus': {'latitude': 23.7, 'longitude': 90.4},
                'locations': [],
              }),
            ),
          ),
        ),
      );
      expect(road.calls, 0);
      expect(find.byType(PolylineLayer), findsNothing);
      expect(
        find.textContaining('complete route line is unavailable'),
        findsOneWidget,
      );
    },
  );
  testWidgets(
    'routing failure keeps selected pins and an honest retry message',
    (tester) async {
      final road = FakeRoad()..fail = true;
      addTearDown(road.close);
      await show(
        tester,
        Scaffold(
          body: SingleChildScrollView(
            child: BookingJourneyMap(
              trip: journeyTrip,
              pickupId: 'pickup',
              dropoffId: 'drop',
              transport: Coordinates(),
              routing: road,
              tileProvider: BlankTiles(),
              locations: TransportLocations({
                'campus': {'latitude': 23.7, 'longitude': 90.4},
                'locations': [],
              }),
            ),
          ),
        ),
      );
      expect(find.byType(PolylineLayer), findsNothing);
      expect(find.textContaining('Road route unavailable'), findsOneWidget);
      expect(
        tester.widget<MarkerLayer>(find.byType(MarkerLayer)).markers.length,
        3,
      );
    },
  );
}
