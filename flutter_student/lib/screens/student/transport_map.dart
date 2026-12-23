import 'dart:convert';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../models/booking.dart';
import '../../models/transport.dart';
import '../../models/transport_location.dart';
import '../../services/transport_api.dart';
import '../../services/road_routing.dart';
import '../../widgets/student_feature_page.dart';

class TransportMapScreen extends StatefulWidget {
  const TransportMapScreen({super.key, required this.api, this.tileProvider});
  final TransportApi api;
  final TileProvider? tileProvider;
  @override
  State<TransportMapScreen> createState() => _TransportMapScreenState();
}

class _TransportMapScreenState extends StudentFeatureState<TransportMapScreen> {
  final map = MapController(), routing = RoadRouting();
  final search = TextEditingController();
  TransportLocations? catalog;
  List<RoutePattern> routes = [];
  List<LocatedStop> stops = [];
  String variant = 'all', query = '';
  LocatedStop? chosen;
  RoadRoute? road;
  String? roadError;
  bool findingRoad = false, tileError = false, mapReady = false;
  int roadVersion = 0, failed = 0, tileVersion = 0;
  @override
  void initState() {
    super.initState();
    reload();
  }

  @override
  void dispose() {
    roadVersion++;
    search.dispose();
    routing.close();
    map.dispose();
    super.dispose();
  }

  Future<void> reload() => read(() async {
    String raw;
    try {
      raw = await rootBundle.loadString(
        'packages/bracu_student_booking/assets/transport-locations.json',
      );
    } catch (_) {
      raw = await rootBundle.loadString('assets/transport-locations.json');
    }
    final locations = TransportLocations(jsonDecode(raw) as Json);
    final list = (await widget.api.routes())
        .where((r) => r.direction == 'inbound')
        .toList();
    final merged = <String, LocatedStop>{};
    var failures = 0;
    await Future.wait(
      list.map((r) async {
        try {
          final pattern = await widget.api.pattern(r.id);
          for (final stop in (pattern['stops'] as List).cast<Json>()) {
            final resolved = locations.locate(stop);
            final item = merged.putIfAbsent(resolved.key, () => resolved);
            item.variants.add(r.variantId);
            item.routeNames.add(r.name);
            item.routeCodes.add(r.code);
          }
        } catch (_) {
          failures++;
        }
      }),
    );
    if (!mounted) return;
    roadVersion++;
    catalog = locations;
    routes = list;
    stops = merged.values.toList()..sort((a, b) => a.label.compareTo(b.label));
    chosen = null;
    road = null;
    roadError = null;
    findingRoad = false;
    failed = failures;
    if (!routes.any((r) => r.variantId == variant)) variant = 'all';
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) fit();
    });
  });
  List<LocatedStop> get filtered => stops
      .where((s) => variant == 'all' || s.variants.contains(variant))
      .toList();
  LatLng point(GeoPoint p) => LatLng(p.latitude, p.longitude);
  void fit() {
    if (!mapReady || catalog == null) return;
    final points = [
      point(catalog!.campus),
      ...filtered.where((s) => s.point != null).map((s) => point(s.point!)),
    ];
    if (points.length < 2)
      map.move(points.first, 13);
    else
      map.fitCamera(
        CameraFit.bounds(
          bounds: LatLngBounds.fromPoints(points),
          padding: const EdgeInsets.all(32),
          maxZoom: 14,
        ),
      );
  }

  void select(LocatedStop stop) {
    roadVersion++;
    setState(() {
      chosen = stop;
      road = null;
      roadError = null;
      findingRoad = false;
    });
    if (mapReady && stop.point != null && catalog != null) {
      map.fitCamera(
        CameraFit.bounds(
          bounds: LatLngBounds.fromPoints([
            point(catalog!.campus),
            point(stop.point!),
          ]),
          padding: const EdgeInsets.all(35),
          maxZoom: 15,
        ),
      );
    }
  }

  Future<void> directions() async {
    if (findingRoad || chosen?.point == null || catalog == null) return;
    final generation = ++roadVersion;
    setState(() {
      findingRoad = true;
      roadError = null;
    });
    try {
      final value = await routing.route(catalog!.campus, chosen!.point!);
      if (mounted && generation == roadVersion) {
        setState(() => road = value);
        if (mapReady)
          map.fitCamera(
            CameraFit.bounds(
              bounds: LatLngBounds.fromPoints(value.points.map(point).toList()),
              padding: const EdgeInsets.all(35),
              maxZoom: 15,
            ),
          );
      }
    } catch (_) {
      if (mounted && generation == roadVersion)
        setState(
          () => roadError = 'Road directions unavailable. Straight-line distance is still shown.',
        );
    } finally {
      if (mounted && generation == roadVersion)
        setState(() => findingRoad = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = catalog;
    final visible = filtered
        .where(
          (s) =>
              normalizeLocation('${s.label} ${s.routeNames.join(' ')}')
                  .contains(normalizeLocation(query)),
        )
        .toList();
    return page('Live Tracking / Campus Map', [
      const Text(
        'Real map · GPS not connected. Stoppage pins are mapped references. No simulated bus movement.',
      ),
      const SizedBox(height: 12),
      DropdownButtonFormField<String>(
        key: ValueKey(variant),
        initialValue: variant,
        isExpanded: true,
        decoration: const InputDecoration(labelText: 'Map route'),
        items: [
          const DropdownMenuItem(
            value: 'all',
            child: Text('All university routes'),
          ),
          for (final r in routes)
            DropdownMenuItem(
              value: r.variantId,
              child: Text(
                '${r.code} · ${r.name}',
                overflow: TextOverflow.ellipsis,
              ),
            ),
        ],
        onChanged: loading
            ? null
            : (v) {
                roadVersion++;
                setState(() {
                  variant = v!;
                  query = '';
                  search.clear();
                  chosen = null;
                  road = null;
                  roadError = null;
                  findingRoad = false;
                });
                fit();
              },
      ),
      TextField(
        controller: search,
        decoration: const InputDecoration(
          labelText: 'Find a stoppage',
          prefixIcon: Icon(Icons.search),
        ),
        onChanged: (v) => setState(() => query = v),
      ),
      if (failed > 0)
        Text(
          '$failed route location sets could not load. Refresh to retry; loaded routes remain available.',
        ),
      if (c != null) ...[
        const SizedBox(height: 12),
        SizedBox(
          height: 340,
          child: FlutterMap(
            mapController: map,
            options: MapOptions(
              initialCenter: point(c.campus),
              initialZoom: 12,
              minZoom: 5,
              maxZoom: 19,
              onMapReady: () {
                mapReady = true;
                fit();
              },
            ),
            children: [
              TileLayer(
                tileProvider: widget.tileProvider,
                key: ValueKey(tileVersion),
                urlTemplate: const String.fromEnvironment(
                  'MAP_TILE_URL',
                  defaultValue:
                      'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                ),
                userAgentPackageName: 'edu.bracu.bracu_transport',
                errorTileCallback: (_, _, _) {
                  if (!tileError)
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      if (mounted) setState(() => tileError = true);
                    });
                },
              ),
              if (road != null)
                PolylineLayer(
                  polylines: [
                    Polyline(
                      points: road!.points.map(point).toList(),
                      color: const Color(0xff852641),
                      strokeWidth: 5,
                    ),
                  ],
                ),
              MarkerLayer(
                markers: [
                  Marker(
                    point: point(c.campus),
                    width: 80,
                    height: 45,
                    child: Tooltip(
                      message: '${c.campusData['name']}',
                      child: const Column(
                        children: [
                          Icon(Icons.school, color: Color(0xff123b72)),
                          Text('BRACU'),
                        ],
                      ),
                    ),
                  ),
                  for (final stop in filtered.where(
                    (s) => s.point != null && s.accuracy != 'campus',
                  ))
                    Marker(
                      point: point(stop.point!),
                      width: 44,
                      height: 44,
                      child: IconButton(
                        tooltip: stop.label,
                        onPressed: () => select(stop),
                        icon: Icon(
                          Icons.location_on,
                          color: chosen?.key == stop.key
                              ? Colors.amber.shade900
                              : const Color(0xff852641),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
        const Text(
          '© OpenStreetMap contributors · openstreetmap.org/copyright',
          style: TextStyle(fontSize: 12),
        ),
        if (tileError) ...[
          const Text(
            'Some map tiles could not load. Coordinates and distances remain available.',
          ),
          TextButton(
            onPressed: () => setState(() {
              tileError = false;
              tileVersion++;
            }),
            child: const Text('Reload map tiles'),
          ),
        ],
        Text('${c.campusData['name']}\n${c.campusData['address']}'),
        sectionTitle(context, chosen?.label ?? 'Choose a stoppage'),
        if (chosen != null) ...[
          Text(
            formatDistance(
              chosen!.point == null
                  ? null
                  : distanceKm(c.campus, chosen!.point!),
            ),
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          Text(
            chosen!.point == null
                ? 'Coordinate pending; pin and distance unavailable.'
                : chosen!.accuracy == 'area'
                ? 'Approximate straight-line distance to an area reference. Exact boarding point needs confirmation.'
                : 'Straight-line distance from BRAC University. Boarding side needs confirmation.',
          ),
          if (chosen!.mappedName != null)
            Text('Mapped reference: ${chosen!.mappedName}'),
          if (chosen!.sourceUrl != null)
            SelectableText('Location source: ${chosen!.sourceUrl}'),
          if (chosen!.point != null && chosen!.accuracy != 'campus')
            FilledButton(
              onPressed: findingRoad ? null : directions,
              child: Text(
                findingRoad
                    ? 'Finding road route…'
                    : 'Show road distance & directions',
              ),
            ),
          if (road != null)
            Text(
              '${formatDistance(road!.distance)} estimated driving distance. Suggested roads may differ from the university bus route; no live traffic or ETA.',
            ),
          if (roadError != null) Text(roadError!),
        ],
        sectionTitle(context, 'Stoppages (${visible.length})'),
        if (!loading && visible.isEmpty) const Text('No matching stoppages.'),
        for (final stop in visible)
          Card(
            child: ListTile(
              selected: chosen?.key == stop.key,
              title: Text(stop.label),
              subtitle: Text(
                '${stop.routeCodes.join(' · ')}\n${stop.accuracy == 'area'
                    ? 'Area reference · approximate'
                    : stop.point == null
                    ? 'Coordinate pending'
                    : 'Mapped location'}',
              ),
              trailing: Text(
                formatDistance(
                  stop.point == null ? null : distanceKm(c.campus, stop.point!),
                ),
              ),
              onTap: () => select(stop),
            ),
          ),
      ],
    ], reload: reload);
  }
}
