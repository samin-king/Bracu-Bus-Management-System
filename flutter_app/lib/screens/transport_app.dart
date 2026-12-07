import 'package:flutter/material.dart';
import 'package:bracu_member4/member4.dart' as support;
import 'package:bracu_student_booking/student_booking.dart' as student;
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
import '../services/session_modules.dart';
import 'student_profile.dart';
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
    this.nativeApi,
    this.nativeIdentity,
  });

  final TransportSession? session;
  final http.Client? client;
  final VoidCallback? onLogout;
  final String baseUrl;
  final Map<String, String> account;
  final ApiClient? nativeApi;
  final AuthSession? nativeIdentity;

  @override
  State<TransportApp> createState() => _TransportAppState();
}

class _TransportAppState extends State<TransportApp> {
  late final http.Client client = widget.client ?? http.Client();
  TransportRole? get role =>
      widget.nativeIdentity?.role ?? widget.session?.role;
  Object? get sessionKey => widget.nativeIdentity?.id ?? widget.session;
  List<String> get modules => transportModules(role)
      .map(
        (name) => name == 'Notifications Management' ? 'Notifications' : name,
      )
      .toList();
  Map<String, String> get account => widget.nativeIdentity == null
      ? widget.account
      : {
          'name': widget.nativeIdentity!.name,
          'email': widget.nativeIdentity!.email,
        };
  String selected = 'Dashboard';
  int navigationVersion = 0;

  void openModule(String module) {
    if (!modules.contains(module)) return;
    setState(() {
      selected = module;
      navigationVersion++;
    });
  }

  @override
  void didUpdateWidget(TransportApp oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.session != oldWidget.session ||
        widget.nativeIdentity?.id != oldWidget.nativeIdentity?.id ||
        widget.nativeIdentity?.role != oldWidget.nativeIdentity?.role) {
      selected = 'Dashboard';
      navigationVersion++;
    }
  }

  @override
  void dispose() {
    if (widget.nativeApi == null && widget.client == null) client.close();
    super.dispose();
  }

  Future<DashboardData> loadDashboard(ApiClient api, TransportRole role) async {
    switch (role) {
      case TransportRole.student:
        return DashboardData(profile: account);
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
      'Bus Booking' => _StudentBookingModule(api: api, initialTab: 1),
      'Booking History' => _StudentBookingModule(api: api, initialTab: 2),
      'Complaints' => const support.ComplaintsScreen(),
      'Feedback' => const support.FeedbackScreen(),
      'Notifications' => const support.NotificationsScreen(),
      'Complaints Management' => const support.ComplaintManagementScreen(),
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
      'Student Profile' => StudentProfile(api: api, account: account),
      _ => _UnavailableModule(title: selected),
    };
  }

  @override
  Widget build(BuildContext context) {
    final role = this.role;
    final api =
        widget.nativeApi ??
        ApiClient.browser(
          baseUrl: widget.baseUrl,
          session: widget.session,
          client: client,
        );
    final app = MaterialApp(
      key: ValueKey(sessionKey),
      title: 'BRACU Transport',
      theme: TransportTheme.light,
      home: PremiumTransportShell(
        role: role,
        modules: modules,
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
    if (role == null) return app;
    return support.Member4Session(
      api: support.Member4Api(
        baseUrl: Uri.parse('${api.baseUrl}/'),
        client: SessionModuleClient(api),
      ),
      role: role.name,
      authenticated: true,
      sessionKey: sessionKey!,
      child: app,
    );
  }
}

class _StudentBookingModule extends StatefulWidget {
  const _StudentBookingModule({required this.api, required this.initialTab});
  final ApiClient api;
  final int initialTab;

  @override
  State<_StudentBookingModule> createState() => _StudentBookingModuleState();
}

class _StudentBookingModuleState extends State<_StudentBookingModule> {
  late final state = student.BookingState(SessionStudentApi(widget.api));

  @override
  void dispose() {
    state.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      student.StudentBookingScreen(state: state, initialTab: widget.initialTab);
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
