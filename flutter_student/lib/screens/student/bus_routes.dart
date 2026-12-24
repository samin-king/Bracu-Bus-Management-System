// Retain compatibility with Flutter 3.47 hosts during the Material package transition.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../widgets/student_design.dart';
import '../../theme/student_theme.dart';

import '../../models/booking.dart';
import '../../models/transport.dart';
import '../../services/transport_api.dart';

String routeDirectionLabel(RoutePattern route) => switch (route.direction) {
  'inbound' => 'To campus (inbound)',
  'outbound' => 'From campus (outbound)',
  _ => route.direction,
};
Future<RoutePattern?> chooseRouteDirection(
  BuildContext context,
  List<RoutePattern> patterns,
) async {
  if (patterns.length == 1) return patterns.single;
  return showModalBottomSheet<RoutePattern>(
    context: context,
    showDragHandle: true,
    builder: (sheet) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Choose travel direction',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 12),
            for (final route in patterns)
              Card(
                child: ListTile(
                  leading: Icon(
                    route.direction == 'inbound'
                        ? Icons.school_outlined
                        : Icons.home_outlined,
                    color: StudentColors.blue,
                  ),
                  title: Text(routeDirectionLabel(route)),
                  subtitle: Text(route.name),
                  onTap: () => Navigator.pop(sheet, route),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

class BusRoutesScreen extends StatefulWidget {
  const BusRoutesScreen({
    super.key,
    required this.api,
    this.selectForBooking = false,
    this.variantOnly = false,
    this.embedded = false,
    this.onSelected,
  });
  final TransportApi api;
  final bool selectForBooking, variantOnly;
  final bool embedded;
  final Future<void> Function(RoutePattern)? onSelected;
  @override
  State<BusRoutesScreen> createState() => _BusRoutesScreenState();
}

class _BusRoutesScreenState extends State<BusRoutesScreen> {
  late Future<List<RoutePattern>> routes = widget.api.routes();
  bool choosing = false;
  void reload() {
    final pending = widget.api.routes();
    setState(() {
      routes = pending;
    });
  }

  Future<void> openFamily(RouteFamily family) async {
    if (choosing) return;
    choosing = true;
    try {
      RoutePattern? selected;
      if (family.variants.length > 1) {
        selected = await Navigator.push<RoutePattern>(
          context,
          MaterialPageRoute(
            builder: (_) => RouteVariantsScreen(
              api: widget.api,
              family: family,
              selectForBooking: widget.selectForBooking,
              variantOnly: widget.variantOnly,
            ),
          ),
        );
      } else {
        final patterns = family.variants.values.single;
        selected = widget.variantOnly
            ? patterns.first
            : await chooseRouteDirection(context, patterns);
        if (selected != null && !widget.selectForBooking && mounted) {
          await Navigator.push(
            context,
            MaterialPageRoute<void>(
              builder: (_) =>
                  BusStoppagesScreen(api: widget.api, route: selected!),
            ),
          );
          selected = null;
        }
      }
      if (selected != null && mounted && widget.selectForBooking) {
        if (widget.onSelected != null) {
          await widget.onSelected!(selected);
        } else {
          Navigator.pop(context, selected);
        }
      }
    } finally {
      choosing = false;
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: widget.embedded
        ? null
        : AppBar(
            title: const Text('Bus Routes'),
            actions: [
              IconButton(
                tooltip: 'Refresh',
                onPressed: reload,
                icon: const Icon(Icons.refresh),
              ),
            ],
          ),
    body: FutureBuilder<List<RoutePattern>>(
      future: routes,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done)
          return const Center(child: CircularProgressIndicator());
        if (snapshot.hasError)
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('${snapshot.error}'),
                TextButton(onPressed: reload, child: const Text('Retry')),
              ],
            ),
          );
        final families = groupRouteFamilies(snapshot.data!);
        if (families.isEmpty)
          return const Center(child: Text('No routes have been imported.'));
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const FeatureIntro(
              icon: Icons.route_outlined,
              title: 'Choose your route',
              caption:
                  'Choose an area first, then its A/B variant where available.',
            ),
            for (final family in families)
              Card(
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: const Color(0xffeaf0ff),
                    child: Text(
                      family.code,
                      style: const TextStyle(
                        color: StudentColors.blue,
                        fontWeight: FontWeight.w700,
                        fontSize: 12,
                      ),
                    ),
                  ),
                  title: Text(family.name),
                  subtitle: Text(
                    family.variants.length > 1
                        ? '${family.variants.length} route variants'
                        : 'University transport route',
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => openFamily(family),
                ),
              ),
          ],
        );
      },
    ),
  );
}

class RouteVariantsScreen extends StatefulWidget {
  const RouteVariantsScreen({
    super.key,
    required this.api,
    required this.family,
    required this.selectForBooking,
    this.variantOnly = false,
  });
  final TransportApi api;
  final RouteFamily family;
  final bool selectForBooking, variantOnly;
  @override
  State<RouteVariantsScreen> createState() => _RouteVariantsScreenState();
}

class _RouteVariantsScreenState extends State<RouteVariantsScreen> {
  bool choosing = false;
  TransportApi get api => widget.api;
  RouteFamily get family => widget.family;
  bool get variantOnly => widget.variantOnly;
  bool get selectForBooking => widget.selectForBooking;
  Future<void> choose(BuildContext context, List<RoutePattern> patterns) async {
    if (choosing) return;
    choosing = true;
    try {
      final route = variantOnly
          ? patterns.first
          : await chooseRouteDirection(context, patterns);
      if (route == null || !context.mounted) return;
      if (selectForBooking) {
        Navigator.pop(context, route);
      } else {
        await Navigator.push(
          context,
          MaterialPageRoute<void>(
            builder: (_) => BusStoppagesScreen(api: api, route: route),
          ),
        );
      }
    } finally {
      choosing = false;
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(family.name)),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        FeatureIntro(
          icon: Icons.alt_route_rounded,
          title: 'Choose your variant',
          caption: 'Pick the ${family.name} route that serves your stoppage.',
        ),
        for (final patterns in family.variants.values)
          Card(
            child: ListTile(
              leading: const Icon(
                Icons.directions_bus_outlined,
                color: StudentColors.blue,
              ),
              title: Text(patterns.first.name),
              subtitle: Text(patterns.first.code),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => choose(context, patterns),
            ),
          ),
      ],
    ),
  );
}

class BusStoppagesScreen extends StatefulWidget {
  const BusStoppagesScreen({super.key, required this.api, required this.route});
  final TransportApi api;
  final RoutePattern route;
  @override
  State<BusStoppagesScreen> createState() => _BusStoppagesScreenState();
}

class _BusStoppagesScreenState extends State<BusStoppagesScreen> {
  late Future<Json> pattern = widget.api.pattern(widget.route.id);
  void reload() {
    final pending = widget.api.pattern(widget.route.id);
    setState(() {
      pattern = pending;
    });
  }

  String search = '';
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text('${widget.route.name} · ${widget.route.direction}'),
      actions: [
        IconButton(
          tooltip: 'Refresh',
          onPressed: reload,
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: TextField(
            decoration: const InputDecoration(
              labelText: 'Search stoppages',
              prefixIcon: Icon(Icons.search),
            ),
            onChanged: (value) => setState(() => search = value.toLowerCase()),
          ),
        ),
        Expanded(
          child: FutureBuilder<Json>(
            future: pattern,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done)
                return const Center(child: CircularProgressIndicator());
              if (snapshot.hasError)
                return Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('${snapshot.error}'),
                      TextButton(onPressed: reload, child: const Text('Retry')),
                    ],
                  ),
                );
              final data = snapshot.data!;
              final stops = (data['stops'] as List)
                  .cast<Json>()
                  .where(
                    (s) =>
                        (s['label'] as String).toLowerCase().contains(search),
                  )
                  .toList();
              return ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  FeatureIntro(
                    icon: Icons.alt_route_rounded,
                    title: widget.route.name,
                    caption: '${widget.route.code} · ${widget.route.direction}',
                  ),
                  StudentStatus(
                    widget.route.verified
                        ? 'Published route'
                        : 'Requires verification',
                  ),
                  const SizedBox(height: 12),
                  const StudentNotice(
                    'Timings reflect current transport administration updates.',
                  ),
                  if (data['sequence_verified'] != true)
                    const Text(
                      'Outbound drop-off stops/order are not supplied by this source. Only the documented departure point is shown.',
                    ),
                  if (!widget.route.verified)
                    const Text(
                      'This route entry requires source verification before bookings can be activated.',
                    ),
                  if (stops.isEmpty) const Text('No matching stoppages.'),
                  for (final stop in stops)
                    Card(
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor: const Color(0xffeaf0ff),
                          foregroundColor: StudentColors.blue,
                          child: Text('${stop['sequence']}'),
                        ),
                        title: Text(stop['label'] as String),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            for (final entry
                                in (stop['times'] as List).cast<Json>())
                              Text(
                                '${entry['label']}: ${entry['pickup_time'] ?? entry['arrival_time']} · ${entry['arrival_time'] == null ? 'Pickup' : 'Arrival'}',
                              ),
                          ],
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ],
    ),
  );
}
