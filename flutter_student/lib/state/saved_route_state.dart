import '../models/booking.dart';
import '../models/transport.dart';
import '../services/student_features_api.dart';
import '../services/transport_api.dart';

class ReadySavedRoute {
  ReadySavedRoute(this.booking, this.route);
  final Json booking;
  final RoutePattern route;
  String get key => '${booking['tripId']}:${booking['travelDate']}';
}

/// Session-local de-duplication; backend is the only booking-window clock.
class SavedRouteState {
  SavedRouteState(this.api, this.transport);
  final StudentFeaturesApi api;
  final TransportApi transport;
  final Set<String> _seen = {};
  bool _checking = false;
  bool _disposed = false;
  Future<ReadySavedRoute?> check() async {
    if (_checking || _disposed) return null;
    _checking = true;
    try {
      final result = await api.ready();
      final booking = result['booking'];
      if (_disposed ||
          booking is! Json ||
          _seen.contains('${booking['tripId']}:${booking['travelDate']}'))
        return null;
      final routes = await transport.routes();
      if (_disposed) return null;
      final route = routes
          .where(
            (r) =>
                r.variantId == booking['variantId'].toString() &&
                r.direction == booking['direction'],
          )
          .firstOrNull;
      return route == null ? null : ReadySavedRoute(booking, route);
    } finally {
      _checking = false;
    }
  }

  void opened(ReadySavedRoute value) => _seen.add(value.key);
  void dispose() {
    _disposed = true;
    _seen.clear();
  }
}
