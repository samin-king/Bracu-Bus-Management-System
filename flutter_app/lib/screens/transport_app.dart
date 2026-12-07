import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../design/premium_dashboard.dart';
import '../design/premium_transport_shell.dart';
import '../design/transport_theme.dart';
import '../models/bus.dart';
import '../models/driver.dart';
import '../models/route.dart';
import '../models/trip.dart';
import '../services/api_client.dart';
import '../services/bus_service.dart';
import '../services/driver_service.dart';
import '../services/route_service.dart';
import '../services/trip_service.dart';
import '../widgets/async_body.dart';
import '../widgets/record_card.dart';
import 'bus/bus_screen.dart';
import 'driver/driver_assignment_screen.dart';
import 'driver/driver_dashboard.dart';
import 'driver/driver_screen.dart';
import 'driver/passenger_list_screen.dart';
import 'routes/route_screen.dart';
import 'trips/trip_screen.dart';

/// The authentication host supplies the server-verified session and HTTP client.
class TransportApp extends StatefulWidget {
  const TransportApp({
    super.key,
    this.session,
    this.client,
    this.onLogout,
    this.baseUrl = const String.fromEnvironment(
      'API_BASE_URL',
      defaultValue: 'http://10.0.2.2:3000/api',
    ),
    this.account = const {},
  });

  final TransportSession? session;
  final http.Client? client;
  final VoidCallback? onLogout;
  final String baseUrl;
  final Map<String, String> account;

  @override
  State<TransportApp> createState() => _TransportAppState();
}

class _TransportAppState extends State<TransportApp> {
  late final http.Client client = widget.client ?? http.Client();
  String selected = 'Dashboard';
  int navigationVersion = 0;

  void openModule(String module) {
    if (!transportModules(widget.session?.role).contains(module)) return;
    setState(() {
      selected = module;
      navigationVersion++;
    });
  }

  @override
  void didUpdateWidget(TransportApp oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.session != oldWidget.session) {
      selected = 'Dashboard';
      navigationVersion++;
    }
  }

  @override
  void dispose() {
    if (widget.client == null) client.close();
    super.dispose();
  }

  Future<DashboardData> loadDashboard(ApiClient api, TransportRole role) async {
    switch (role) {
      case TransportRole.student:
        return DashboardData(profile: widget.account);
      case TransportRole.driver:
        final service = DriverService(api);
        final results = await Future.wait<Object>([
          service.me(),
          service.assignedTrips(),
        ]);
        final driver = results[0] as Driver;
        final trips = results[1] as List<Trip>;
        return DashboardData(
          tripCount: trips.length,
          departures: trips
              .where((trip) => trip.status == 'SCHEDULED')
              .take(3)
              .toList(),
          profile: {
            'name': driver.title,
            'license_number': driver.details['License number']!,
            'status': driver.status,
          },
        );
      case TransportRole.admin:
      case TransportRole.authority:
        final results = await Future.wait<Object>([
          BusService(api).list(),
          RouteService(api).list(),
          TripService(api).list(),
          DriverService(api).list(),
        ]);
        final buses = results[0] as List<Bus>;
        final routes = results[1] as List<BusRoute>;
        final trips = results[2] as List<Trip>;
        final drivers = results[3] as List<Driver>;
        final departures = trips.where((trip) => trip.status == 'SCHEDULED');
        return DashboardData(
          buses: buses.length,
          routes: routes.length,
          drivers: drivers.length,
          tripCount: departures.length,
          departures: departures.take(3).toList(),
        );
    }
  }

  Widget module(ApiClient api, TransportRole role) {
    final driver = DriverService(api);
    return switch (selected) {
      'Dashboard' => _ApiPanel<DashboardData>(
        title:
            '${role.name[0].toUpperCase()}${role.name.substring(1)} Dashboard',
        load: () => loadDashboard(api, role),
        builder: (data) =>
            PremiumDashboardContent(data: data, role: role, open: openModule),
      ),
      'Bus Management' => BusScreen(api: api, enableTools: true),
      'Route Management' => RouteScreen(api: api, enableTools: true),
      'Trip Management' => TripScreen(api: api, enableTools: true),
      'Driver Management' => DriverScreen(api: api, enableTools: true),
      'Driver Assignment' => DriverAssignmentScreen(api: api),
      'Assigned Trips' => DriverDashboard(api: api),
      'Passenger List' => PassengerListScreen(api: api),
      'Driver Profile' => _ApiPanel<Driver>(
        title: selected,
        load: driver.me,
        builder: (profile) => ListView(
          padding: const EdgeInsets.all(12),
          children: [RecordCard(record: profile)],
        ),
      ),
      'Trip Schedule' => _ApiPanel<List<Trip>>(
        title: selected,
        load: driver.assignedTrips,
        builder: (trips) => trips.isEmpty
            ? const PolishedState(
                title: 'No assigned trips',
                message: 'Your assigned trips will appear here.',
                icon: Icons.calendar_month_outlined,
              )
            : ListView(
                padding: const EdgeInsets.all(12),
                children: [for (final trip in trips) RecordCard(record: trip)],
              ),
      ),
      'Student Profile' => Scaffold(
        appBar: AppBar(title: Text(selected)),
        body: ListView(
          padding: const EdgeInsets.all(12),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (widget.account['name'] case final name?)
                      Text(name, style: Theme.of(context).textTheme.titleLarge),
                    if (widget.account['email'] case final email?) Text(email),
                    const SizedBox(height: 12),
                    const Text('Profile editing is unavailable.'),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
      _ => _UnavailableModule(title: selected),
    };
  }

  @override
  Widget build(BuildContext context) {
    final role = widget.session?.role;
    final api = ApiClient.browser(
      baseUrl: widget.baseUrl,
      session: widget.session,
      client: client,
    );
    return MaterialApp(
      key: ObjectKey(widget.session),
      title: 'BRACU Transport',
      theme: TransportTheme.light,
      home: PremiumTransportShell(
        role: role,
        modules: transportModules(role),
        selected: selected,
        navigationKey: navigationVersion,
        content: (_) => module(api, role!),
        signedOut: const Center(
          child: Text(
            'Sign in through the main application to access transport features.',
          ),
        ),
        logout: widget.onLogout,
        openModule: openModule,
      ),
    );
  }
}

class _ApiPanel<T> extends StatefulWidget {
  const _ApiPanel({this.title, required this.load, required this.builder});

  final String? title;
  final Future<T> Function() load;
  final Widget Function(T) builder;

  @override
  State<_ApiPanel<T>> createState() => _ApiPanelState<T>();
}

class _ApiPanelState<T> extends State<_ApiPanel<T>> {
  late Future<T> data = widget.load();

  void reload() => setState(() => data = widget.load());

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: widget.title == null
        ? null
        : AppBar(
            title: Text(widget.title!),
            actions: [
              IconButton(
                onPressed: reload,
                tooltip: 'Refresh',
                icon: const Icon(Icons.refresh),
              ),
            ],
          ),
    body: AsyncBody<T>(future: data, retry: reload, builder: widget.builder),
  );
}

class _UnavailableModule extends StatelessWidget {
  const _UnavailableModule({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(title)),
    body: PolishedState(
      title: '$title is unavailable',
      message: 'The BRACU Transport backend does not support this feature yet.',
      icon: moduleIcon(title),
    ),
  );
}
