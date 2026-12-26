// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../models/booking.dart';
import '../models/transport_location.dart';
import '../services/transport_api.dart';
import '../services/transport_location_loader.dart';
import '../services/road_routing.dart';
import '../theme/student_theme.dart';
import 'student_design.dart';

class BookingJourneyMap extends StatefulWidget {
  const BookingJourneyMap({
    super.key,
    required this.trip,
    required this.pickupId,
    required this.dropoffId,
    this.transport,
    this.routing,
    this.tileProvider,
    this.locations,
  });
  final Trip trip;
  final String pickupId, dropoffId;
  final TransportApi? transport;
  final RoadRouting? routing;
  final TileProvider? tileProvider;
  final TransportLocations? locations;
  @override
  State<BookingJourneyMap> createState() => _BookingJourneyMapState();
}

class _BookingJourneyMapState extends State<BookingJourneyMap> {
  final map = MapController();
  late final routing = widget.routing ?? RoadRouting();
  List<LocatedStop> stops = [];
  RoadRoute? road;
  bool loading = true, roadLoading = false, ready = false, tileError = false;
  String? error, warning;
  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    if (widget.routing == null) routing.close();
    map.dispose();
    super.dispose();
  }

  LatLng point(GeoPoint p) => LatLng(p.latitude, p.longitude);
  void fit() {
    if (!ready) return;
    final points =
        road?.points.map(point).toList() ??
        stops
            .where((s) => s.point != null)
            .map((s) => point(s.point!))
            .toList();
    if (points.isEmpty) return;
    if (points.length == 1) {
      map.move(points.single, 14);
      return;
    }
    map.fitCamera(
      CameraFit.bounds(
        bounds: LatLngBounds.fromPoints(points),
        padding: const EdgeInsets.all(42),
        maxZoom: 15,
      ),
    );
  }

  Future<void> load() async {
    try {
      final locations = widget.locations ?? await loadTransportLocations();
      Json? pattern;
      if (widget.transport != null && widget.trip.json['patternId'] != null) {
        try {
          pattern = await widget.transport!.pattern(
            widget.trip.json['patternId'].toString(),
          );
        } catch (_) {
          if (mounted) warning = 'Updated stop coordinates could not load. Catalog reference positions are shown.';
        }
      }
      final resolved = locateSelectedJourney(
        widget.trip,
        widget.pickupId,
        widget.dropoffId,
        locations,
        pattern: pattern,
      );
      if (!mounted) return;
      setState(() {
        stops = resolved;
        loading = false;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) fit();
      });
      if (resolved.length < 2 || resolved.any((s) => s.point == null)) return;
      setState(() {
        roadLoading = true;
      });
      try {
        final path = await routing.via(resolved.map((s) => s.point!).toList());
        if (!mounted) return;
        setState(() => road = path);
        fit();
      } catch (_) {
        if (mounted)
          setState(
            () => error = 'Road route unavailable. Known pickup/drop-off pins remain visible.',
          );
      } finally {
        if (mounted) setState(() => roadLoading = false);
      }
    } catch (_) {
      if (mounted)
        setState(() {
          loading = false;
          error = 'Selected route locations could not load.';
        });
    }
  }

  @override
  Widget build(BuildContext context) {
    final known = stops.where((s) => s.point != null).toList();
    return StudentFormCard(
      children: [
        Row(
          children: [
            const Icon(Icons.map_outlined, color: StudentColors.blue),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Your selected route',
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
          ],
        ),
        if (loading) const LinearProgressIndicator(),
        if (stops.isNotEmpty) ...[
          Text('Pickup: ${stops.first.label}'),
          Text('Drop-off: ${stops.last.label}'),
        ],
        if (known.isNotEmpty)
          ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: SizedBox(
              height: 300,
              child: FlutterMap(
                mapController: map,
                options: MapOptions(
                  initialCenter: point(known.first.point!),
                  initialZoom: 12,
                  onMapReady: () {
                    ready = true;
                    fit();
                  },
                ),
                children: [
                  TileLayer(
                    tileProvider: widget.tileProvider,
                    urlTemplate:
                        'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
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
                      for (final stop in known)
                        Marker(
                          point: point(stop.point!),
                          width: 44,
                          height: 44,
                          child: Tooltip(
                            message: stop.label,
                            child: Container(
                              decoration: BoxDecoration(
                                color: identical(stop, stops.first)
                                    ? StudentColors.teal
                                    : identical(stop, stops.last)
                                    ? StudentColors.blue
                                    : Colors.white,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: Colors.white,
                                  width: 3,
                                ),
                              ),
                              child: Icon(
                                identical(stop, stops.first)
                                    ? Icons.trip_origin
                                    : identical(stop, stops.last)
                                    ? Icons.flag_rounded
                                    : Icons.circle,
                                size:
                                    identical(stop, stops.first) ||
                                        identical(stop, stops.last)
                                    ? 22
                                    : 9,
                                color:
                                    identical(stop, stops.first) ||
                                        identical(stop, stops.last)
                                    ? Colors.white
                                    : StudentColors.blue,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  Align(
                    alignment: Alignment.bottomRight,
                    child: Container(
                      color: Colors.white.withValues(alpha: .94),
                      padding: const EdgeInsets.all(5),
                      child: const Text(
                        '© OpenStreetMap contributors · openstreetmap.org/copyright',
                        style: TextStyle(fontSize: 9),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        if (roadLoading) const LinearProgressIndicator(),
        if (road != null)
          Text(
            '${formatDistance(road!.distance)} · estimated road distance',
            style: const TextStyle(
              fontWeight: FontWeight.w700,
              color: StudentColors.blue,
            ),
          ),
        if (!loading && stops.any((s) => s.point == null))
          const StudentNotice(
            'Some selected stoppages have no mapped coordinate. The complete route line is unavailable.',
          ),
        if (!loading && stops.isEmpty)
          const Text(
            'Choose a valid documented pickup and drop-off to see the map.',
          ),
        if (stops.any((s) => s.accuracy == 'area'))
          const Text(
            'Some pins are approximate area references; exact boarding points need confirmation.',
          ),
        if (tileError)
          const Text(
            'Map tiles could not load. Selected stop names remain available.',
          ),
        if (warning != null) Text(warning!),
        if (error != null) StudentNotice(error!, error: true),
        Text(
          widget.trip.json['returnDestinationsFromRoute'] == true
              ? 'Suggested road path from campus to your selected destination. Return stop order and arrival times are not provided by the schedule. This is not live GPS tracking.'
              : 'Suggested road path via mapped schedule stops; it may differ from the university bus path. This is not live GPS tracking.',
          style: const TextStyle(fontSize: 11),
        ),
      ],
    );
  }
}
