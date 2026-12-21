import 'package:bracu_student_booking/student_booking.dart';
import 'package:bracu_student_booking/widgets/saved_route.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class SavedApi extends StudentBookingApi {
  Json? saved, ready;
  final calls = <String>[];
  @override
  Future<dynamic> request(
    String path, {
    Json? body,
    String namespace = '/api/student',
    String? method,
  }) async {
    calls.add('${method ?? "GET"} $namespace$path');
    if (path == '/saved-route/ready')
      return {'savedRoute': saved, 'booking': ready};
    if (method == 'PUT') return saved = {...body!, 'name': 'Campus'};
    if (method == 'DELETE') {
      saved = null;
      return {'removed': true};
    }
    if (path.startsWith('/trips?'))
      return [
        {'id': 'schedule:4', 'variantId': '2'},
      ];
    if (path == '/bookings') return [];
    if (path.startsWith('/trips/schedule%3A4/seats'))
      return {
        'trip': {'id': 'schedule:4'},
      };
    throw StateError(path);
  }
}

void main() {
  testWidgets(
    'save, replace, check live window, open without booking, remove',
    (tester) async {
      final api = SavedApi();
      final state = BookingState(api)
        ..selectedRoute = RoutePattern({'variant_id': '1'});
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ListenableBuilder(
              listenable: state,
              builder: (_, _) => SavedRoutePanel(state: state),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      Future<void> tap(String label) async {
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
      }

      await tap('Save route');
      expect(api.saved?['variantId'], '1');
      await state.selectRoute(RoutePattern({'variant_id': '2'}));
      await tester.pumpAndSettle();
      await tap('Replace saved route');
      expect(api.saved?['variantId'], '2');
      await tap('Campus');
      expect(find.textContaining('No unbooked departure'), findsOneWidget);
      api.ready = {'tripId': 'schedule:4', 'travelDate': '2030-01-02'};
      await tap('Campus');
      expect(state.date, '2030-01-02');
      expect(state.availability?.trip.id, 'schedule:4');
      await tester.tap(find.byTooltip('Remove saved route'));
      await tester.pumpAndSettle();
      expect(api.saved, isNull);
      expect(api.calls.last, 'DELETE /api/student/saved-route');
      expect(api.calls.where((c) => c.startsWith('POST')), isEmpty);
    },
  );
}
