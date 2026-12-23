import 'dart:math' as math;

import 'booking.dart';

String normalizeLocation(Object? text) => (text?.toString() ?? '')
    .toLowerCase()
    .replaceAll(RegExp('[–—]'), '-')
    .replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), ' ')
    .trim();
bool validCoordinates(dynamic latitude, dynamic longitude) =>
    latitude is num &&
    latitude.isFinite &&
    latitude >= -90 &&
    latitude <= 90 &&
    longitude is num &&
    longitude.isFinite &&
    longitude >= -180 &&
    longitude <= 180;

class GeoPoint {
  const GeoPoint(this.latitude, this.longitude);
  final double latitude, longitude;
}

double distanceKm(GeoPoint from, GeoPoint to) {
  double radians(double degrees) => degrees * math.pi / 180;
  final a =
      math.pow(math.sin(radians(to.latitude - from.latitude) / 2), 2) +
      math.cos(radians(from.latitude)) *
          math.cos(radians(to.latitude)) *
          math.pow(math.sin(radians(to.longitude - from.longitude) / 2), 2);
  return 6371.0088 *
      2 *
      math.atan2(math.sqrt(a.clamp(0, 1)), math.sqrt((1 - a).clamp(0, 1)));
}

String formatDistance(double? km) => km == null || !km.isFinite || km < 0
    ? 'Unavailable'
    : km < 1
    ? '${(km * 1000).round()} m'
    : '${km.toStringAsFixed(1)} km';

class LocatedStop {
  LocatedStop({
    required this.key,
    required this.label,
    this.point,
    this.accuracy,
    this.mappedName,
    this.sourceUrl,
  });
  final String key, label;
  final GeoPoint? point;
  final String? accuracy, mappedName, sourceUrl;
  final Set<String> variants = {}, routeNames = {}, routeCodes = {};
}

class TransportLocations {
  TransportLocations(Json data) : campusData = data['campus'] as Json {
    for (final row in (data['locations'] as List).cast<Json>()) {
      for (final label in row['labels'] as List) {
        byLabel[normalizeLocation(label)] = row;
      }
    }
  }
  final Json campusData;
  final Map<String, Json> byLabel = {};
  GeoPoint get campus => GeoPoint(
    (campusData['latitude'] as num).toDouble(),
    (campusData['longitude'] as num).toDouble(),
  );
  LocatedStop locate(Json stop) {
    final label = (stop['label'] ?? stop['name'] ?? '').toString();
    final isCampus = normalizeLocation(label).startsWith('brac university');
    Json? location;
    String? accuracy;
    if (isCampus) {
      location = campusData;
      accuracy = 'campus';
    } else if (validCoordinates(stop['latitude'], stop['longitude'])) {
      location = stop;
      accuracy = 'admin';
    } else {
      location = byLabel[normalizeLocation(label)];
      accuracy = location?['accuracy'] as String?;
    }
    return LocatedStop(
      key: isCampus
          ? 'campus'
          : (stop['stop_id'] ?? normalizeLocation(label)).toString(),
      label: label,
      point:
          location == null ||
              !validCoordinates(location['latitude'], location['longitude'])
          ? null
          : GeoPoint(
              (location['latitude'] as num).toDouble(),
              (location['longitude'] as num).toDouble(),
            ),
      accuracy: accuracy,
      mappedName: location?['mappedName'] as String?,
      sourceUrl:
          (location?['sourceUrl'] ?? location?['coordinate_reference'])
              as String?,
    );
  }
}
