import 'dart:async';

// Retain compatibility with Flutter 3.47 hosts during the Material package transition.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../models/booking.dart';
import '../../state/booking_state.dart';
import '../../widgets/booking_summary.dart';
import '../../widgets/seat_map.dart';
import '../../widgets/trip_stops.dart';
import '../../models/transport.dart';
import 'bus_routes.dart';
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
  });
  final StudentFeaturesApi? featuresApi;
  final BookingState state;
  final ConfirmedTicketBuilder? ticketBuilder;
  @override
  State<StudentBookingScreen> createState() => _StudentBookingScreenState();
}

class _StudentBookingScreenState extends State<StudentBookingScreen>
    with WidgetsBindingObserver {
  int tab = 0;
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
    } catch (_) {
      /* Background errors never interrupt the current screen. */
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

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: state,
    builder: (context, _) => Scaffold(
      appBar: AppBar(
        title: const Text('BRACU Student Transport'),
        actions: [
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
      body: RefreshIndicator(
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
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            if (state.uncertain)
              const Text(
                'Booking outcome is unknown. Check history before making another booking. Reopen this module only after verifying the outcome.',
              ),
            if (tab == 0) ...[
              if (widget.featuresApi != null) ...[
                OutlinedButton.icon(
                  onPressed: () => openFeature(
                    StudentProfileScreen(api: widget.featuresApi!),
                    refreshBooking: true,
                  ),
                  icon: const Icon(Icons.person_outline),
                  label: const Text('Student Profile'),
                ),
                if (state.transportApi != null) ...[
                  OutlinedButton.icon(
                    onPressed: () => openFeature(
                      TransportMapScreen(api: state.transportApi!),
                    ),
                    icon: const Icon(Icons.map_outlined),
                    label: const Text('Live Tracking / Campus Map'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => openFeature(
                      SavedRoutesScreen(
                        api: widget.featuresApi!,
                        transport: state.transportApi!,
                      ),
                    ),
                    icon: const Icon(Icons.bookmark_border),
                    label: const Text('Saved Route / One-tap Booking'),
                  ),
                ],
                OutlinedButton.icon(
                  onPressed: () => openFeature(
                    ComplaintsScreen(api: widget.featuresApi!, booking: state),
                  ),
                  icon: const Icon(Icons.report_outlined),
                  label: const Text('Complaints'),
                ),
                OutlinedButton.icon(
                  onPressed: () =>
                      openFeature(FeedbackScreen(api: widget.featuresApi!)),
                  icon: const Icon(Icons.star_outline),
                  label: const Text('Feedback / Rating'),
                ),
                OutlinedButton.icon(
                  onPressed: () => openFeature(
                    NotificationsScreen(
                      api: widget.featuresApi!,
                      booking: state,
                    ),
                  ),
                  icon: const Icon(Icons.notifications_outlined),
                  label: const Text('Notifications'),
                ),
              ],
              if (state.transportApi != null) ...[
                OutlinedButton(
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (_) => BusRoutesScreen(api: state.transportApi!),
                    ),
                  ),
                  child: const Text('Bus Routes & Stoppages'),
                ),
                TransportAdminEntry(api: state.transportApi!),
              ],
              Text(
                'Plan your journey',
                style: Theme.of(context).textTheme.headlineMedium,
              ),
              const Text(
                'All travel times use Asia/Dhaka. Booking eligibility and windows are controlled by the server.',
              ),
              FilledButton(
                onPressed: () => setState(() => tab = 1),
                child: const Text('Book Bus'),
              ),
              OutlinedButton(
                onPressed: () => setState(() => tab = 2),
                child: const Text('Booking History'),
              ),
            ],
            if (tab == 1) ...[
              if (state.transportApi != null) ...[
                OutlinedButton(
                  onPressed: state.busy
                      ? null
                      : () async {
                          final route = await Navigator.push<RoutePattern>(
                            context,
                            MaterialPageRoute(
                              builder: (_) => BusRoutesScreen(
                                api: state.transportApi!,
                                selectForBooking: true,
                              ),
                            ),
                          );
                          if (route != null) await state.selectRoute(route);
                        },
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
                    child: const Text('View route stoppages & scheduled times'),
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
                    title: Text('${trip.bus} · ${trip.route}'),
                    subtitle: Text(
                      '${trip.json['label'] ?? 'Trip'} · ${trip.time} · ${trip.json['bookingOpen'] == true ? 'Booking open' : 'Booking closed'}\nWindow: ${trip.json['opensAt']} – ${trip.json['closesAt']}',
                    ),
                    onTap: state.busy ? null : () => state.selectTrip(trip),
                  ),
                ),
              if (state.availability != null) ...[
                TripStopsSelection(state: state),
                SeatMap(state: state),
                FilledButton(
                  onPressed:
                      !state.busy && state.hasSelection && state.validStops
                      ? () async {
                          final result = await Navigator.of(context)
                              .push<Booking>(
                                MaterialPageRoute(
                                  builder: (_) => BookingReviewScreen(
                                    state: state,
                                    ticketBuilder: widget.ticketBuilder,
                                  ),
                                ),
                              );
                          if (result != null && mounted)
                            await openDetails(result);
                        }
                      : null,
                  child: const Text('Confirm Booking'),
                ),
              ],
            ],
            if (tab == 2) ...[
              Text(
                'Booking History',
                style: Theme.of(context).textTheme.headlineMedium,
              ),
              for (final section in ['Upcoming', 'Past', 'Cancelled']) ...[
                Text(section, style: Theme.of(context).textTheme.titleLarge),
                if (!state.history.any((b) => b.section == section))
                  const Text('No bookings.'),
                for (final b in state.history.where(
                  (b) => b.section == section,
                ))
                  Card(
                    child: ListTile(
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
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: state,
    builder: (context, _) {
      final data = state.availability!;
      if (state.confirmed != null) {
        return PopScope(
          canPop: !state.busy,
          child: Scaffold(
            appBar: AppBar(title: const Text('Booking confirmed')),
            body: ListView(
              padding: const EdgeInsets.all(24),
              children: [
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
      return PopScope(
        canPop: !state.busy,
        child: Scaffold(
          appBar: AppBar(title: const Text('Review booking')),
          body: ListView(
            padding: const EdgeInsets.all(24),
            children: [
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
              const Text(
                'Fare: unavailable from current server response. No fare is submitted by this app.',
              ),
              const Text(
                'Selection does not reserve capacity. Availability is confirmed by the server.',
              ),
              if (!data.open) const Text('Booking is closed for this trip.'),
              if (state.error != null)
                Semantics(liveRegion: true, child: Text(state.error!)),
              FilledButton(
                onPressed: state.canSubmit
                    ? () async {
                        final booking = await state.submit();
                        if (booking != null && context.mounted)
                          Navigator.of(context).pop(booking);
                      }
                    : null,
                child: Text(state.busy ? 'Booking…' : 'Confirm & Book'),
              ),
            ],
          ),
        ),
      );
    },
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
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          if (loading) const LinearProgressIndicator(),
          if (widget.state.error != null) Text(widget.state.error!),
          if (!loading && booking == null)
            TextButton(onPressed: reload, child: const Text('Retry')),
          if (booking != null) ...[
            if (booking!.status == 'confirmed')
              const Text(
                'Booking confirmed',
                semanticsLabel: 'Booking confirmed successfully',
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
            TextButton(
              onPressed: widget.state.busy
                  ? null
                  : () => Navigator.pop(context),
              child: const Text('Back to Booking History'),
            ),
          ],
        ],
      ),
    ),
  );
}
