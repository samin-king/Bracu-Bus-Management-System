import 'booking.dart';
import 'transport.dart';

class BookingTimeVariant {
  BookingTimeVariant(this.id, this.name);
  final String id, name;
  final List<Trip> trips = [];
  List<String> get departures =>
      trips.map((t) => t.time).toSet().toList()..sort();
}

class BookingTimeRoute {
  BookingTimeRoute(this.id, this.name);
  final String id, name;
  final List<BookingTimeVariant> variants = [];
}

/// Use actual parent/variant IDs; never infer direction or strip A/B from names.
List<BookingTimeRoute> bookingTimeRoutes(
  List<Trip> trips,
  List<RoutePattern> patterns,
  String direction,
) {
  final routes = <String, BookingTimeRoute>{};
  for (final trip in trips.where((t) => t.direction == direction)) {
    final variantId = trip.json['variantId']?.toString();
    final metadata = patterns
        .where((p) => p.variantId == variantId && p.direction == direction)
        .firstOrNull;
    final parentId =
        metadata?.routeId ??
        trip.json['routeId']?.toString() ??
        'route:${trip.route}';
    final parentName =
        metadata?.routeName ?? trip.json['routeName']?.toString() ?? trip.route;
    final variantKey = variantId ?? 'route:${trip.route}';
    final parent = routes.putIfAbsent(
      parentId,
      () => BookingTimeRoute(parentId, parentName),
    );
    var variant = parent.variants.where((v) => v.id == variantKey).firstOrNull;
    if (variant == null) {
      variant = BookingTimeVariant(variantKey, metadata?.name ?? trip.route);
      parent.variants.add(variant);
    }
    variant.trips.add(trip);
  }
  final result = routes.values.toList()
    ..sort((a, b) => a.name.compareTo(b.name));
  for (final route in result) {
    route.variants.sort((a, b) => a.name.compareTo(b.name));
  }
  return result;
}
