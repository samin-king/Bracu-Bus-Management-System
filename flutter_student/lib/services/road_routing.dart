import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../models/transport_location.dart';

class RoadRoute {
  const RoadRoute(this.distance, this.points);
  final double distance;
  final List<GeoPoint> points;
}

/// Public routing uses a separate client: never forwards session credentials.
class RoadRouting {
  RoadRouting({HttpClient? client, Uri? base})
    : _client = client ?? HttpClient(),
      base =
          base ??
          Uri.parse(
            const String.fromEnvironment(
              'MAP_ROUTER_URL',
              defaultValue: 'https://router.project-osrm.org',
            ),
          );
  final HttpClient _client;
  final Uri base;
  final Map<String, Future<RoadRoute>> _cache = {};
  Future<void> _queue = Future.value();
  DateTime? _last;
  bool _closed = false;
  Future<RoadRoute> route(GeoPoint from, GeoPoint to) => via([from, to]);
  Future<RoadRoute> via(List<GeoPoint> waypoints) {
    final key = waypoints.map((p) => '${p.longitude},${p.latitude}').join(';');
    if (_cache.containsKey(key)) return _cache[key]!;
    final pending = _queue.then((_) async {
      if (_closed) throw const FormatException('Routing was closed.');
      if (waypoints.length < 2 ||
          waypoints.any((p) => !validCoordinates(p.latitude, p.longitude))) {
        throw const FormatException('Location coordinates are unavailable.');
      }
      final delay = _last == null
          ? 0
          : 1100 - DateTime.now().difference(_last!).inMilliseconds;
      if (delay > 0) await Future<void>.delayed(Duration(milliseconds: delay));
      if (_closed) throw const FormatException('Routing was closed.');
      _last = DateTime.now();
      final request = await _client
          .getUrl(
            base.resolve(
              '/route/v1/driving/$key?overview=full&geometries=geojson&steps=false',
            ),
          )
          .timeout(const Duration(seconds: 15));
      request.followRedirects = false;
      final response = await request.close().timeout(
        const Duration(seconds: 15),
      );
      if (response.statusCode != 200)
        throw const FormatException(
          'Road directions are temporarily unavailable.',
        );
      final data = jsonDecode(
        await utf8.decoder
            .bind(response)
            .join()
            .timeout(const Duration(seconds: 15)),
      );
      final routes = data['routes'];
      if (data['code'] != 'Ok' || routes is! List || routes.isEmpty)
        throw const FormatException('No road route was found.');
      final row = routes.first;
      final distance = row['distance'];
      final geometry = row['geometry'];
      final coordinates = geometry?['coordinates'];
      if (distance is! num ||
          !distance.isFinite ||
          distance < 0 ||
          geometry?['type'] != 'LineString' ||
          coordinates is! List ||
          coordinates.length < 2) {
        throw const FormatException('Invalid road route response.');
      }
      final points = <GeoPoint>[];
      for (final p in coordinates) {
        if (p is! List || p.length < 2 || !validCoordinates(p[1], p[0]))
          throw const FormatException('Invalid road route coordinates.');
        points.add(
          GeoPoint((p[1] as num).toDouble(), (p[0] as num).toDouble()),
        );
      }
      return RoadRoute(distance.toDouble() / 1000, points);
    });
    _cache[key] = pending;
    _queue = pending.then<void>(
      (_) {},
      onError: (Object e) {
        _cache.remove(key);
      },
    );
    return pending;
  }

  void close() {
    _closed = true;
    _client.close(force: true);
  }
}
