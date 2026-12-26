import 'dart:convert';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../widgets/student_design.dart';
import '../../theme/student_theme.dart';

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
  bool showSuggestions = false;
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
          padding: const EdgeInsets.all(64),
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
    focusSelected();
  }

  void focusSelected() {
    final stop = chosen;
    if (mapReady && stop?.point != null && catalog != null) {
      map.fitCamera(
        CameraFit.bounds(
          bounds: LatLngBounds.fromPoints([
            point(catalog!.campus),
            point(stop!.point!),
          ]),
          padding: const EdgeInsets.all(64),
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
              padding: const EdgeInsets.all(64),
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

  void zoom(double change) {
    if (!mapReady) return;
    map.move(
      map.camera.center,
      (map.camera.zoom + change).clamp(5, 19).toDouble(),
    );
  }

  Widget mapControl(String tooltip, IconData icon, VoidCallback action) =>
      Material(
        color: Colors.white,
        elevation: 2,
        shadowColor: StudentColors.navy.withValues(alpha: .12),
        borderRadius: BorderRadius.circular(12),
        child: IconButton(
          tooltip: tooltip,
          onPressed: mapReady ? action : null,
          icon: Icon(icon, size: 21, color: StudentColors.navy),
        ),
      );

  Widget mapCanvas(TransportLocations c) => ClipRRect(
    borderRadius: BorderRadius.circular(24),
    child: SizedBox(
      height: (MediaQuery.sizeOf(context).height * .48)
          .clamp(320, 440)
          .toDouble(),
      child: FlutterMap(
        mapController: map,
        options: MapOptions(
          initialCenter: point(c.campus),
          initialZoom: 12,
          minZoom: 5,
          maxZoom: 19,
          onMapReady: () {
            mapReady = true;
            if (chosen == null) {
              fit();
            } else {
              focusSelected();
            }
            if (mounted) setState(() {});
          },
        ),
        children: [
          TileLayer(
            tileProvider: widget.tileProvider,
            key: ValueKey(tileVersion),
            urlTemplate: const String.fromEnvironment(
              'MAP_TILE_URL',
              defaultValue: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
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
                  color: StudentColors.blue,
                  strokeWidth: 5,
                ),
              ],
            ),
          MarkerLayer(
            markers: [
              Marker(
                point: point(c.campus),
                width: 86,
                height:
                    76 * MediaQuery.textScalerOf(context).scale(1).clamp(1, 2),
                child: Tooltip(
                  message: '${c.campusData['name']}',
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(9),
                        decoration: BoxDecoration(
                          color: StudentColors.navy,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 3),
                        ),
                        child: const Icon(
                          Icons.school_rounded,
                          color: Colors.white,
                          size: 20,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(5),
                        ),
                        child: const Text(
                          'BRACU',
                          style: TextStyle(
                            color: StudentColors.navy,
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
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
                  child: Tooltip(
                    message: stop.label,
                    child: Material(
                      color: Colors.transparent,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(22),
                        onTap: () => select(stop),
                        child: Center(
                          child: Container(
                            width: chosen?.key == stop.key ? 32 : 24,
                            height: chosen?.key == stop.key ? 32 : 24,
                            decoration: BoxDecoration(
                              color: chosen?.key == stop.key
                                  ? StudentColors.blue
                                  : Colors.white,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: chosen?.key == stop.key
                                    ? Colors.white
                                    : StudentColors.teal,
                                width: 3,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: StudentColors.navy.withValues(
                                    alpha: .15,
                                  ),
                                  blurRadius: 5,
                                  offset: const Offset(0, 2),
                                ),
                              ],
                            ),
                            child: chosen?.key == stop.key
                                ? const Icon(
                                    Icons.location_on_rounded,
                                    color: Colors.white,
                                    size: 18,
                                  )
                                : const Center(
                                    child: Icon(
                                      Icons.circle,
                                      size: 7,
                                      color: StudentColors.teal,
                                    ),
                                  ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          Align(
            alignment: Alignment.topLeft,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.layers_outlined,
                      size: 17,
                      color: StudentColors.teal,
                    ),
                    const SizedBox(width: 7),
                    Text(
                      '${filtered.where((s) => s.point != null).length} mapped stops',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: StudentColors.ink,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Align(
            alignment: Alignment.topRight,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  mapControl('Fit all stops', Icons.fit_screen_rounded, fit),
                  const SizedBox(height: 7),
                  mapControl(
                    'Center BRACU campus',
                    Icons.school_outlined,
                    () => map.move(point(c.campus), 15),
                  ),
                  const SizedBox(height: 7),
                  mapControl('Zoom in', Icons.add_rounded, () => zoom(1)),
                  const SizedBox(height: 7),
                  mapControl('Zoom out', Icons.remove_rounded, () => zoom(-1)),
                ],
              ),
            ),
          ),
          Align(
            alignment: Alignment.bottomRight,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              color: Colors.white.withValues(alpha: .94),
              child: const Text(
                '© OpenStreetMap contributors · openstreetmap.org/copyright',
                style: TextStyle(fontSize: 10, color: StudentColors.ink),
              ),
            ),
          ),
        ],
      ),
    ),
  );

  Widget mapLegend(String label, Color color) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 9,
        height: 9,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      ),
      const SizedBox(width: 6),
      Text(label, style: const TextStyle(fontSize: 11)),
    ],
  );

  Widget distanceCard(TransportLocations c) {
    final stop = chosen;
    if (stop == null)
      return const StudentSurface(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.touch_app_outlined, color: StudentColors.blue),
            SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Choose a stoppage',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: StudentColors.ink,
                    ),
                  ),
                  SizedBox(height: 4),
                  Text(
                    'Tap a map pin or a place below to see its distance from campus.',
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    return StudentFormCard(
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(Icons.location_on_outlined, color: StudentColors.blue),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                stop.label,
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
          ],
        ),
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: const Color(0xffeaf0ff),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'DISTANCE FROM BRACU',
                style: TextStyle(
                  fontSize: 10,
                  letterSpacing: 1.3,
                  fontWeight: FontWeight.w700,
                  color: StudentColors.blue,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                formatDistance(
                  stop.point == null ? null : distanceKm(c.campus, stop.point!),
                ),
                style: const TextStyle(
                  fontSize: 32,
                  fontWeight: FontWeight.w800,
                  color: StudentColors.navy,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'Straight-line estimate · Merul Badda campus',
                style: TextStyle(fontSize: 12),
              ),
            ],
          ),
        ),
        Text(
          stop.point == null
              ? 'Coordinate pending; pin and distance unavailable.'
              : stop.accuracy == 'area'
              ? 'Approximate straight-line distance to an area reference. Exact boarding point needs confirmation.'
              : 'Straight-line distance from BRAC University. Boarding side needs confirmation.',
        ),
        if (stop.mappedName != null)
          Text('Mapped reference: ${stop.mappedName}'),
        if (stop.point != null && stop.accuracy != 'campus')
          FilledButton.icon(
            onPressed: findingRoad ? null : directions,
            icon: const Icon(Icons.alt_route_rounded, size: 20),
            label: Text(
              findingRoad
                  ? 'Finding road route…'
                  : 'Show road distance & directions',
            ),
          ),
        if (road != null)
          StudentNotice(
            '${formatDistance(road!.distance)} estimated driving distance. Suggested roads may differ from the university bus route; no live traffic or ETA.',
            icon: Icons.route_outlined,
          ),
        if (roadError != null) StudentNotice(roadError!, error: true),
        if (stop.sourceUrl != null)
          SelectableText(
            'Location source: ${stop.sourceUrl}',
            style: const TextStyle(fontSize: 11),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = catalog;
    final visible = filtered
        .where(
          (s) =>
              normalizeLocation(s.label).startsWith(normalizeLocation(query)),
        )
        .toList();
    return page('Live Tracking / Campus Map', [
      Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: StudentColors.border),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(9),
              decoration: BoxDecoration(
                color: const Color(0xfffff4df),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(
                Icons.gps_off_rounded,
                color: Color(0xff936117),
                size: 20,
              ),
            ),
            const SizedBox(width: 12),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'GPS not connected',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: StudentColors.ink,
                    ),
                  ),
                  SizedBox(height: 3),
                  Text(
                    'Stoppage locations and campus distances are available. Live bus positions are unavailable.',
                    style: TextStyle(fontSize: 12),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      if (failed > 0)
        StudentNotice(
          '$failed route location sets could not load. Refresh to retry; loaded routes remain available.',
          error: true,
        ),
      if (c != null) ...[
        TextField(
          controller: search,
          decoration: InputDecoration(
            labelText: 'Find a stoppage',
            prefixIcon: const Icon(Icons.search),
            suffixIcon: query.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Clear search',
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => setState(() {
                      query = '';
                      search.clear();
                    }),
                  ),
          ),
          onTap: () => setState(() => showSuggestions = true),
          onChanged: (v) => setState(() {
            query = v;
            showSuggestions = true;
          }),
        ),
        if (showSuggestions && normalizeLocation(query).isNotEmpty)
          Material(
            key: const Key('stoppage-suggestions'),
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            clipBehavior: Clip.antiAlias,
            child: visible.isEmpty
                ? const Padding(
                    padding: EdgeInsets.all(16),
                    child: Text('No matching stoppages.'),
                  )
                : ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 200),
                    child: ListView.builder(
                      shrinkWrap: true,
                      primary: false,
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      itemCount: visible.length,
                      itemBuilder: (context, index) {
                        final stop = visible[index];
                        return ListTile(
                          leading: const Icon(Icons.location_on_outlined),
                          title: Text(stop.label),
                          onTap: () {
                            FocusScope.of(context).unfocus();
                            setState(() {
                              query = stop.label;
                              search.text = stop.label;
                              showSuggestions = false;
                            });
                            select(stop);
                          },
                        );
                      },
                    ),
                  ),
          )
        else
          const SizedBox.shrink(),
        StudentFormCard(
          children: [
            Text(
              'Find your connection',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            DropdownButtonFormField<String>(
              key: ValueKey(variant),
              initialValue: variant,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Map route',
                prefixIcon: Icon(Icons.route_outlined),
              ),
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
          ],
        ),
        sectionTitle(context, 'Stoppages (${visible.length})'),
        if (!loading &&
            visible.isEmpty &&
            !(showSuggestions && normalizeLocation(query).isNotEmpty))
          const StudentEmptyState(
            icon: Icons.search_off_outlined,
            title: 'No matching stoppages.',
            caption: 'Try another place name or university route.',
          )
        else
          const SizedBox.shrink(),
        if (visible.isNotEmpty)
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 240),
            child: ListView(
              key: const Key('map-stoppage-list'),
              shrinkWrap: true,
              primary: false,
              children: [
                for (final stop in visible)
                  Card(
                    child: ListTile(
                      selected: chosen?.key == stop.key,
                      selectedTileColor: const Color(0xffeaf0ff),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20),
                      ),
                      leading: Container(
                        padding: const EdgeInsets.all(9),
                        decoration: BoxDecoration(
                          color: chosen?.key == stop.key
                              ? StudentColors.blue
                              : const Color(0xffeaf5f3),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(
                          stop.point == null
                              ? Icons.location_off_outlined
                              : Icons.location_on_outlined,
                          size: 21,
                          color: chosen?.key == stop.key
                              ? Colors.white
                              : StudentColors.teal,
                        ),
                      ),
                      title: Text(stop.label),
                      subtitle: Text(
                        '${stop.routeCodes.join(' · ')}\n${stop.accuracy == 'area'
                            ? 'Area reference · approximate'
                            : stop.point == null
                            ? 'Coordinate pending'
                            : 'Mapped location'}',
                      ),
                      trailing: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 78),
                        child: Text(
                          formatDistance(
                            stop.point == null
                                ? null
                                : distanceKm(c.campus, stop.point!),
                          ),
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            color: StudentColors.blue,
                          ),
                          textAlign: TextAlign.end,
                        ),
                      ),
                      onTap: () => select(stop),
                    ),
                  ),
              ],
            ),
          )
        else
          const SizedBox.shrink(),
        _PersistentMap(child: mapCanvas(c)),
        Wrap(
          spacing: 18,
          runSpacing: 8,
          children: [
            mapLegend('Campus', StudentColors.navy),
            mapLegend('Stoppage', StudentColors.teal),
            mapLegend('Selected', StudentColors.blue),
          ],
        ),
        if (tileError)
          StudentNotice(
            'Some map tiles could not load. Coordinates and distances remain available.',
            error: true,
          ),
        if (tileError)
          TextButton.icon(
            onPressed: () => setState(() {
              tileError = false;
              tileVersion++;
            }),
            icon: const Icon(Icons.refresh),
            label: const Text('Reload map tiles'),
          ),
        distanceCard(c),
        StudentSurface(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.school_outlined, color: StudentColors.navy),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  '${c.campusData['name']}\n${c.campusData['address']}',
                ),
              ),
            ],
          ),
        ),
      ],
    ], reload: reload);
  }
}

class _PersistentMap extends StatefulWidget {
  const _PersistentMap({required this.child});
  final Widget child;
  @override
  State<_PersistentMap> createState() => _PersistentMapState();
}

class _PersistentMapState extends State<_PersistentMap>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;
  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}
