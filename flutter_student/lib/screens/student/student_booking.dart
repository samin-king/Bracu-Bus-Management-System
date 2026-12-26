import 'dart:async';

// Retain compatibility with Flutter 3.47 hosts during the Material package transition.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../models/booking.dart';
import '../../widgets/student_design.dart';
import '../../widgets/booking_closed_notice.dart';
import '../../theme/student_theme.dart';
import '../../state/booking_state.dart';
import '../../widgets/booking_summary.dart';
import '../../models/transport.dart';
import 'bus_routes.dart';
import 'seat_selection.dart';
import 'booking_times.dart';
import '../admin/transport_admin.dart';
import '../../services/student_features_api.dart';
import '../../state/saved_route_state.dart';
import 'student_profile.dart';
import 'saved_routes.dart';
import 'complaints.dart';
import 'feedback.dart';
import 'notifications.dart';
import 'transport_map.dart';

class StudentBookingScreen extends StatefulWidget {
  const StudentBookingScreen({
    super.key,
    required this.state,
    this.ticketBuilder,
    this.featuresApi,
    this.displayName,
    this.onLogout,
  });
  final StudentFeaturesApi? featuresApi;
  final String? displayName;
  final VoidCallback? onLogout;
  final BookingState state;
  final ConfirmedTicketBuilder? ticketBuilder;
  @override
  State<StudentBookingScreen> createState() => _StudentBookingScreenState();
}

class _StudentBookingScreenState extends State<StudentBookingScreen>
    with WidgetsBindingObserver {
  int tab = 0;
  bool _openingSeats = false, _choosingRoute = false;
  Timer? _savedTimer;
  SavedRouteState? _saved;
  bool _foreground = true;
  bool get _safeRedirect =>
      mounted &&
      _foreground &&
      tab == 0 &&
      ModalRoute.of(context)?.isCurrent == true &&
      !state.busy &&
      !state.loading &&
      !state.hasSelection &&
      !state.uncertain;
  Future<void> checkSavedRoute() async {
    if (!_safeRedirect || _saved == null) return;
    try {
      final ready = await _saved!.check();
      if (ready == null || !_safeRedirect) return;
      _saved!.opened(ready);
      setState(() => tab = 1);
      await state.openSavedRoute(ready.booking, ready.route);
      if (mounted && state.availability != null) await openSeats();
    } catch (_) {
      /* Background errors never interrupt the current screen. */
    }
  }

  Future<void> selectBookingRoute(RoutePattern route) async {
    if (state.busy || state.loading || _openingSeats) return;
    if (state.selectedRoute?.id != route.id || state.availability == null) {
      await state.selectRoute(route);
    }
    if (mounted) await openSeats();
  }

  Future<void> chooseBookingRoute() async {
    if (_choosingRoute ||
        _openingSeats ||
        state.busy ||
        state.loading ||
        state.transportApi == null)
      return;
    _choosingRoute = true;
    try {
      final route = await Navigator.push<RoutePattern>(
        context,
        MaterialPageRoute(
          builder: (_) =>
              BusRoutesScreen(api: state.transportApi!, selectForBooking: true),
        ),
      );
      if (route == null || !mounted) return;
      await state.selectRoute(route);
      if (mounted) await openSeats();
    } finally {
      _choosingRoute = false;
    }
  }

  Future<void> openSeats({Trip? trip}) async {
    if (_openingSeats || state.busy) return;
    _openingSeats = true;
    try {
      if (trip != null) await state.selectTrip(trip);
      if (!mounted) return;
      final result = await Navigator.push<Booking>(
        context,
        MaterialPageRoute(
          builder: (_) => SeatSelectionScreen(
            state: state,
            ticketBuilder: widget.ticketBuilder,
          ),
        ),
      );
      if (result != null && mounted) await openDetails(result);
    } finally {
      _openingSeats = false;
    }
  }

  Future<void> openSavedRoutes() async {
    if (_choosingRoute ||
        _openingSeats ||
        widget.featuresApi == null ||
        state.transportApi == null)
      return;
    _choosingRoute = true;
    try {
      final route = await Navigator.push<RoutePattern>(
        context,
        MaterialPageRoute(
          builder: (_) => SavedRoutesScreen(
            api: widget.featuresApi!,
            transport: state.transportApi!,
          ),
        ),
      );
      if (!mounted) return;
      if (route != null) {
        setState(() => tab = 1);
        await state.selectRoute(route);
        if (mounted) await openSeats();
      }
    } finally {
      _choosingRoute = false;
    }
  }

  Future<void> openFeature(Widget screen, {bool refreshBooking = false}) async {
    await Navigator.push(
      context,
      MaterialPageRoute<void>(builder: (_) => screen),
    );
    if (!mounted) return;
    if (refreshBooking) await state.load();
    if (mounted) checkSavedRoute();
  }

  BookingState get state => widget.state;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    state.load().then((_) {
      if (mounted) checkSavedRoute();
    });
    if (widget.featuresApi != null && state.transportApi != null) {
      _saved = SavedRouteState(widget.featuresApi!, state.transportApi!);
      _savedTimer = Timer.periodic(
        const Duration(seconds: 30),
        (_) => checkSavedRoute(),
      );
    }
  }

  @override
  void dispose() {
    _savedTimer?.cancel();
    _saved?.dispose();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState value) {
    _foreground = value == AppLifecycleState.resumed;
    if (_foreground)
      state.load().then((_) {
        if (mounted) checkSavedRoute();
      });
  }

  Future<void> openDetails(Booking booking) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => BookingDetailsScreen(
          state: state,
          id: booking.id,
          ticketBuilder: widget.ticketBuilder,
        ),
      ),
    );
    await state.load();
    if (mounted) setState(() => tab = 2);
  }

  List<Widget> dashboard(BuildContext context) {
    final upcoming =
        state.history
            .where((b) => b.section == 'Upcoming' && b.status == 'confirmed')
            .toList()
          ..sort(
            (a, b) => '${a.date} ${a.trip.time}'.compareTo(
              '${b.date} ${b.trip.time}',
            ),
          );
    final name = widget.displayName?.trim().split(RegExp(r'\s+')).firstOrNull;
    return [
      Padding(
        padding: const EdgeInsets.only(top: 8, bottom: 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              name == null || name.isEmpty ? 'Hello, student' : 'Hello, $name',
              style: Theme.of(context).textTheme.titleMedium
                  ?.copyWith(color: StudentColors.muted),
            ),
            const SizedBox(height: 5),
            Text(
              'Your campus. Your journey.',
              style: Theme.of(context).textTheme.headlineMedium,
            ),
          ],
        ),
      ),
      Container(
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [StudentColors.navy, Color(0xff254d7a)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(26),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(
                  Icons.directions_bus_rounded,
                  color: Color(0xffb5d6ff),
                  size: 30,
                ),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'BRACU TRANSPORT',
                    style: TextStyle(
                      color: Color(0xffc2d7ee),
                      fontSize: 11,
                      letterSpacing: 1.8,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            const Text(
              'Plan your journey',
              style: TextStyle(
                color: Colors.white,
                fontSize: 27,
                height: 1.15,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Find your route, choose a seat and get ready for campus.',
              style: TextStyle(color: Color(0xffd0deed), height: 1.5),
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: StudentColors.navy,
              ),
              onPressed: () => setState(() => tab = 1),
              icon: const Icon(Icons.arrow_forward_rounded, size: 20),
              label: const Text('Book Bus'),
            ),
          ],
        ),
      ),
      const SizedBox(height: 16),
      Row(
        children: [
          Expanded(
            child: _metric(
              Icons.confirmation_number_outlined,
              '${upcoming.length}',
              'Upcoming bookings',
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _metric(
              Icons.route_outlined,
              '${state.trips.map((t) => t.route).toSet().length}',
              'Routes for this date',
            ),
          ),
        ],
      ),
      if (upcoming.isNotEmpty) ...[
        const StudentSection('Your next journey'),
        Card(
          child: ListTile(
            leading: const Icon(Icons.directions_bus_outlined),
            title: Text(upcoming.first.trip.route),
            subtitle: Text(
              '${upcoming.first.date} · ${upcoming.first.trip.time}\n${upcoming.first.place}',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => openDetails(upcoming.first),
          ),
        ),
      ],
      const StudentSection('Booking schedule'),
      Card(
        child: ListTile(
          leading: const Icon(
            Icons.schedule_rounded,
            color: StudentColors.blue,
          ),
          title: const Text('Booking Times'),
          subtitle: const Text('See when each bus booking opens and closes'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => openFeature(
            BookingTimesScreen(
              api: state.api,
              initialDate: state.date,
              transportApi: state.transportApi,
            ),
          ),
        ),
      ),
      if (widget.featuresApi != null) ...[
        const StudentSection(
          'Your transport hub',
          caption: 'Everything you need, in one place.',
        ),
        ShortcutGrid(
          children: [
            if (state.transportApi != null) ...[
              StudentShortcut(
                title: 'Live Tracking / Campus Map',
                caption: 'Stoppages & campus distance',
                icon: Icons.map_outlined,
                accent: StudentColors.teal,
                onTap: () =>
                    openFeature(TransportMapScreen(api: state.transportApi!)),
              ),
              StudentShortcut(
                title: 'Saved Route / One-tap Booking',
                caption: 'Your preferred daily route',
                icon: Icons.bookmark_outline_rounded,
                onTap: openSavedRoutes,
              ),
            ],
            StudentShortcut(
              title: 'Student Profile',
              caption: 'Your travel preferences',
              icon: Icons.person_outline_rounded,
              onTap: () => openFeature(
                StudentProfileScreen(api: widget.featuresApi!),
                refreshBooking: true,
              ),
            ),
            StudentShortcut(
              title: 'Notifications',
              caption: 'Your transport updates',
              icon: Icons.notifications_none_rounded,
              accent: const Color(0xff9a6818),
              onTap: () => openFeature(
                NotificationsScreen(api: widget.featuresApi!, booking: state),
              ),
            ),
            StudentShortcut(
              title: 'Complaints',
              caption: 'Get help with a journey',
              icon: Icons.support_agent_rounded,
              accent: const Color(0xffa14d65),
              onTap: () => openFeature(
                ComplaintsScreen(api: widget.featuresApi!, booking: state),
              ),
            ),
            StudentShortcut(
              title: 'Feedback / Rating',
              caption: 'Help make travel better',
              icon: Icons.star_border_rounded,
              accent: const Color(0xff9a6818),
              onTap: () =>
                  openFeature(FeedbackScreen(api: widget.featuresApi!)),
            ),
          ],
        ),
      ],
      const StudentSection('Explore your travel'),
      OutlinedButton.icon(
        onPressed: () => setState(() => tab = 2),
        icon: const Icon(Icons.history_rounded),
        label: const Text('Booking History'),
      ),
      if (state.transportApi != null) ...[
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: () => Navigator.push(
            context,
            MaterialPageRoute<void>(
              builder: (_) => BusRoutesScreen(api: state.transportApi!),
            ),
          ),
          icon: const Icon(Icons.route_outlined),
          label: const Text('Bus Routes & Stoppages'),
        ),
        TransportAdminEntry(api: state.transportApi!),
      ],
      const SizedBox(height: 14),
      const StudentNotice(
        'All travel times use Asia/Dhaka. Booking eligibility and windows are controlled by the server.',
      ),
    ];
  }

  Widget _metric(IconData icon, String value, String label) => StudentSurface(
    padding: const EdgeInsets.all(16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: StudentColors.blue, size: 22),
        const SizedBox(height: 10),
        Text(
          value,
          style: const TextStyle(
            fontSize: 26,
            fontWeight: FontWeight.w800,
            color: StudentColors.ink,
          ),
        ),
        const SizedBox(height: 2),
        Text(label, style: const TextStyle(fontSize: 12)),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: state,
    builder: (context, _) => Scaffold(
      appBar: AppBar(
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'BRACU',
              style: TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w800,
                letterSpacing: 1,
              ),
            ),
            Text(
              'STUDENT TRANSPORT',
              style: TextStyle(
                fontSize: 9,
                fontWeight: FontWeight.w600,
                letterSpacing: 1.6,
                color: StudentColors.muted,
              ),
            ),
          ],
        ),
        leading: Padding(
          padding: const EdgeInsets.only(left: 16),
          child: Center(
            child: Container(
              padding: const EdgeInsets.all(9),
              decoration: BoxDecoration(
                color: StudentColors.navy,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(
                Icons.directions_bus_rounded,
                color: Colors.white,
                size: 22,
              ),
            ),
          ),
        ),
        actions: [
          if (widget.onLogout != null)
            IconButton(
              tooltip: 'Logout',
              onPressed: widget.onLogout,
              icon: const Icon(Icons.logout_rounded, size: 20),
            ),
          IconButton(
            onPressed: state.busy ? null : state.load,
            icon: const Icon(Icons.refresh),
            tooltip: 'Refresh',
          ),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: state.busy
            ? null
            : (value) {
                setState(() => tab = value);
                if (value == 2) state.load();
                if (value == 0) checkSavedRoute();
              },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.dashboard_outlined),
            label: 'Dashboard',
          ),
          NavigationDestination(
            icon: Icon(Icons.directions_bus),
            label: 'Book Bus',
          ),
          NavigationDestination(icon: Icon(Icons.history), label: 'History'),
        ],
      ),
      body: tab == 1 && state.transportApi != null
          ? BusRoutesScreen(
              api: state.transportApi!,
              embedded: true,
              selectForBooking: true,
              onSelected: selectBookingRoute,
            )
          : RefreshIndicator(
              onRefresh: state.load,
              child: ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  if (state.loading) const LinearProgressIndicator(),
                  if (state.error != null)
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        state.error!,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ),
                  if (state.uncertain)
                    const Text(
                      'Booking outcome is unknown. Check history before making another booking. Reopen this module only after verifying the outcome.',
                    ),
                  if (tab == 0) ...dashboard(context),
                  if (tab == 1) ...[
                    const StudentSection(
                      'Where are you heading?',
                      caption: 'Choose your trip, then make it your seat.',
                    ),
                    JourneySteps(current: state.availability == null ? 0 : 1),
                    if (state.transportApi != null) ...[
                      OutlinedButton(
                        onPressed: state.busy || state.loading
                            ? null
                            : chooseBookingRoute,
                        child: Text(
                          state.selectedRoute == null
                              ? 'Select route'
                              : '${state.selectedRoute!.name} · ${state.selectedRoute!.direction}',
                        ),
                      ),
                      if (state.selectedRoute != null)
                        TextButton(
                          onPressed: () => Navigator.push(
                            context,
                            MaterialPageRoute<void>(
                              builder: (_) => BusStoppagesScreen(
                                api: state.transportApi!,
                                route: state.selectedRoute!,
                              ),
                            ),
                          ),
                          child: const Text(
                            'View route stoppages & scheduled times',
                          ),
                        ),
                    ],
                    TextButton.icon(
                      icon: const Icon(Icons.calendar_month),
                      label: Text(state.date),
                      onPressed: state.busy
                          ? null
                          : () async {
                              final today = DateTime.parse(dhakaDate());
                              final chosen = await showDatePicker(
                                context: context,
                                initialDate: DateTime.parse(state.date),
                                firstDate: today,
                                lastDate: today.add(const Duration(days: 365)),
                              );
                              if (chosen != null)
                                await state.changeDate(
                                  chosen.toIso8601String().substring(0, 10),
                                );
                            },
                    ),
                    if (!state.loading && state.visibleTrips.isEmpty)
                      const Text(
                        'No assigned, active trips available for this route/date. View route stoppages for published schedule times.',
                      ),
                    for (final trip in state.visibleTrips)
                      Card(
                        child: ListTile(
                          selected: state.availability?.trip.id == trip.id,
                          selectedTileColor: const Color(0xffedf2ff),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(20),
                          ),
                          leading: Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: const Color(0xffedf2ff),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Icon(Icons.directions_bus_outlined),
                          ),
                          trailing: Icon(
                            state.availability?.trip.id == trip.id
                                ? Icons.check_circle_rounded
                                : Icons.chevron_right,
                            color: StudentColors.blue,
                          ),
                          title: Text('${trip.bus} · ${trip.route}'),
                          subtitle: Text(
                            '${trip.json['label'] ?? 'Trip'} · ${trip.time} · ${trip.json['bookingOpen'] == true ? 'Booking open' : 'Booking closed'}\nWindow: ${trip.json['opensAt']} – ${trip.json['closesAt']}',
                          ),
                          onTap: state.busy || state.loading
                              ? null
                              : () => openSeats(trip: trip),
                        ),
                      ),
                    if (state.availability != null)
                      FilledButton.icon(
                        onPressed: state.busy || state.loading
                            ? null
                            : () => openSeats(),
                        icon: const Icon(Icons.event_seat_outlined),
                        label: const Text('Continue seat selection'),
                      ),
                  ],
                  if (tab == 2) ...[
                    const StudentSection(
                      'Booking History',
                      caption:
                          'Your upcoming journeys and past trips, together.',
                    ),
                    for (final section in [
                      'Upcoming',
                      'Past',
                      'Cancelled',
                    ]) ...[
                      StudentSection(section),
                      if (!state.history.any((b) => b.section == section))
                        const StudentSurface(
                          child: Row(
                            children: [
                              Icon(
                                Icons.confirmation_number_outlined,
                                color: StudentColors.muted,
                              ),
                              SizedBox(width: 12),
                              Expanded(child: Text('No bookings.')),
                            ],
                          ),
                        ),
                      for (final b in state.history.where(
                        (b) => b.section == section,
                      ))
                        Card(
                          child: ListTile(
                            leading: const Icon(
                              Icons.confirmation_number_outlined,
                            ),
                            trailing: const Icon(Icons.chevron_right),
                            title: Text('${b.trip.route} · #${b.id}'),
                            subtitle: Text(
                              '${b.date} ${b.trip.time} · ${b.place} · ${b.status}',
                            ),
                            onTap: () => openDetails(b),
                          ),
                        ),
                    ],
                  ],
                ],
              ),
            ),
    ),
  );
}

class BookingReviewScreen extends StatelessWidget {
  const BookingReviewScreen({
    super.key,
    required this.state,
    this.ticketBuilder,
  });
  final BookingState state;
  final ConfirmedTicketBuilder? ticketBuilder;
  @override
  Widget build(BuildContext context) => BookingAvailabilityWatch(
    state: state,
    child: ListenableBuilder(
      listenable: state,
      builder: (context, _) {
        final data = state.availability;
        if (state.confirmed != null) {
          return PopScope(
            canPop: !state.busy,
            child: Scaffold(
              appBar: AppBar(title: const Text('Booking completed')),
              body: ListView(
                padding: const EdgeInsets.all(24),
                children: [
                  const StudentNotice(
                    'Booking completed',
                    icon: Icons.check_circle_rounded,
                  ),
                  BookingSummary(
                    booking: state.confirmed!,
                    ticketBuilder: ticketBuilder,
                  ),
                  if (state.busy)
                    const Text('Refreshing availability and history…'),
                ],
              ),
            ),
          );
        }
        if (data == null || !data.open || state.loading) {
          return Scaffold(
            appBar: AppBar(title: const Text('Review booking')),
            body: SingleChildScrollView(
              child: BookingClosedNotice(state: state),
            ),
          );
        }
        return PopScope(
          canPop: !state.busy,
          child: Scaffold(
            appBar: AppBar(title: const Text('Review booking')),
            bottomNavigationBar: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: FilledButton(
                  onPressed: state.canSubmit
                      ? () async {
                          final booking = await state.submit();
                          if (booking != null && context.mounted)
                            Navigator.of(context).pop(booking);
                        }
                      : null,
                  child: Text(
                    state.busy ? 'Confirming booking…' : 'Pay ৳120 & Book',
                  ),
                ),
              ),
            ),
            body: ListView(
              padding: const EdgeInsets.all(24),
              children: [
                if (state.directionBookingMessage != null)
                  StudentNotice(state.directionBookingMessage!, error: true),
                const JourneySteps(current: 2),
                const StudentNotice(
                  'Review your journey before confirming your booking.',
                  icon: Icons.fact_check_outlined,
                ),
                const SizedBox(height: 16),
                Text(
                  data.trip.route,
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
                Text(
                  'Trip: ${data.trip.id}\nBus: ${data.trip.bus}\nDeparture: ${state.date} ${data.trip.time} (Asia/Dhaka)\n${state.standing ? 'Standing' : 'Seat ${state.seat}'}',
                ),
                if (data.trip.requiresStops)
                  Text(
                    'Pickup: ${data.trip.stops.where((s) => s['id'] == state.pickupStopId).firstOrNull?['name']}\nDrop-off: ${data.trip.stops.where((s) => s['id'] == state.dropoffStopId).firstOrNull?['name'] ?? 'Not specified by source'}',
                  ),
                StudentFormCard(
                  children: [
                    Text(
                      'Demo payment',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    Text(
                      '৳120',
                      style: Theme.of(context).textTheme.headlineMedium
                          ?.copyWith(
                            fontWeight: FontWeight.w800,
                            color: StudentColors.blue,
                          ),
                    ),
                    const Text(
                      'Demo only · No money will be charged. Booking is confirmed only after server approval.',
                    ),
                  ],
                ),
                const StudentNotice(
                  'Selection does not reserve capacity. Availability is confirmed by the server.',
                ),
                if (!data.open)
                  const StudentNotice(
                    'Booking is closed for this trip. Choose a trip/date within its booking window. Demo payment cannot open the booking window.',
                    error: true,
                  ),
                if (state.error != null)
                  Semantics(liveRegion: true, child: Text(state.error!)),
              ],
            ),
          ),
        );
      },
    ),
  );
}

class BookingDetailsScreen extends StatefulWidget {
  const BookingDetailsScreen({
    super.key,
    required this.state,
    required this.id,
    this.ticketBuilder,
  });
  final BookingState state;
  final String id;
  final ConfirmedTicketBuilder? ticketBuilder;
  @override
  State<BookingDetailsScreen> createState() => _BookingDetailsScreenState();
}

class _BookingDetailsScreenState extends State<BookingDetailsScreen>
    with WidgetsBindingObserver {
  Booking? booking;
  bool loading = true;
  int version = 0;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    reload();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState value) {
    if (value == AppLifecycleState.resumed) reload();
  }

  Future<void> reload() async {
    final current = ++version;
    setState(() {
      loading = true;
      booking = null;
    });
    final value = await widget.state.details(widget.id);
    if (mounted && version == current)
      setState(() {
        booking = value;
        loading = false;
      });
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.state,
    builder: (context, _) => Scaffold(
      appBar: AppBar(
        title: const Text('Booking details'),
        actions: [
          IconButton(
            onPressed: widget.state.busy ? null : reload,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: FilledButton.icon(
            onPressed: widget.state.busy ? null : () => Navigator.pop(context),
            icon: const Icon(Icons.history_rounded),
            label: const Text('View booking history'),
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          if (loading) const LinearProgressIndicator(),
          if (widget.state.error != null) Text(widget.state.error!),
          if (!loading && booking == null)
            TextButton(onPressed: reload, child: const Text('Retry')),
          if (booking != null) ...[
            if (booking!.status == 'confirmed')
              const StudentNotice(
                'Booking completed',
                icon: Icons.check_circle_rounded,
              ),
            BookingSummary(
              booking:
                  widget.state.history
                      .where(
                        (b) => b.id == widget.id && b.status == 'cancelled',
                      )
                      .firstOrNull ??
                  booking!,
              ticketBuilder: widget.ticketBuilder,
            ),
            if (booking!.section == 'Upcoming' &&
                booking!.status == 'confirmed')
              OutlinedButton(
                onPressed: widget.state.busy
                    ? null
                    : () async {
                        final cancel = await showDialog<bool>(
                          context: context,
                          builder: (context) => AlertDialog(
                            title: const Text('Cancel this booking?'),
                            content: const Text('Your seat will be released.'),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.pop(context, false),
                                child: const Text('Keep booking'),
                              ),
                              FilledButton(
                                onPressed: () => Navigator.pop(context, true),
                                child: const Text('Cancel booking'),
                              ),
                            ],
                          ),
                        );
                        if (cancel == true) {
                          final result = await widget.state.cancel(widget.id);
                          if (mounted && result != null)
                            setState(() => booking = result);
                        }
                      },
                child: Text(
                  widget.state.busy ? 'Cancelling…' : 'Cancel booking',
                ),
              ),
          ],
        ],
      ),
    ),
  );
}
