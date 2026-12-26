import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../state/booking_state.dart';
import '../screens/student/booking_times.dart';
import 'student_design.dart';

/// Refresh only the active booking page. Availability always comes from the API.
class BookingAvailabilityWatch extends StatefulWidget {
  const BookingAvailabilityWatch({
    super.key,
    required this.state,
    required this.child,
  });
  final BookingState state;
  final Widget child;
  @override
  State<BookingAvailabilityWatch> createState() =>
      _BookingAvailabilityWatchState();
}

class _BookingAvailabilityWatchState extends State<BookingAvailabilityWatch>
    with WidgetsBindingObserver {
  Timer? timer;
  bool foreground = true;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    timer = Timer.periodic(const Duration(seconds: 30), (_) => refresh());
  }

  void refresh() {
    if (!mounted ||
        !foreground ||
        widget.state.busy ||
        widget.state.loading ||
        widget.state.confirmed != null ||
        ModalRoute.of(context)?.isCurrent != true)
      return;
    widget.state.load();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState value) {
    foreground = value == AppLifecycleState.resumed;
    if (foreground) refresh();
  }

  @override
  void dispose() {
    timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class BookingClosedNotice extends StatelessWidget {
  const BookingClosedNotice({super.key, required this.state});
  final BookingState state;
  @override
  Widget build(BuildContext context) {
    final trip = state.availability?.trip;
    final listed = state.trips.where((t) => t.id == trip?.id).firstOrNull;
    return Padding(
      padding: const EdgeInsets.all(16),
      child: StudentFormCard(
        children: [
          const Icon(Icons.lock_clock_outlined, size: 44),
          Text(
            state.loading
                ? 'Checking booking window…'
                : state.availability == null
                ? 'Booking unavailable'
                : 'Booking closed',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const Text(
            'Seats, standing tickets, pickup and destination selection are available only while the server booking window is open.',
          ),
          if (trip != null)
            Text('${trip.route} · ${trip.time} · ${state.date}'),
          if (listed?.json['opensAt'] != null)
            Text('Booking opens: ${bookingTimeLabel(listed!.json['opensAt'])}'),
          if (listed?.json['closesAt'] != null)
            Text(
              'Booking closes: ${bookingTimeLabel(listed!.json['closesAt'])}',
            ),
          if (state.loading) const LinearProgressIndicator(),
          if (state.error != null) StudentNotice(state.error!, error: true),
          FilledButton.icon(
            onPressed: state.loading || state.busy ? null : state.load,
            icon: const Icon(Icons.refresh),
            label: const Text('Refresh booking status'),
          ),
          OutlinedButton.icon(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute<void>(
                builder: (_) => BookingTimesScreen(
                  api: state.api,
                  initialDate: state.date,
                  transportApi: state.transportApi,
                ),
              ),
            ),
            icon: const Icon(Icons.schedule),
            label: const Text('View Booking Times'),
          ),
        ],
      ),
    );
  }
}
