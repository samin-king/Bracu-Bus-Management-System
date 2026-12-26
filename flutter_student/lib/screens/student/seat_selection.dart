// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/booking.dart';
import '../../state/booking_state.dart';
import '../../theme/student_theme.dart';
import '../../widgets/booking_summary.dart';
import '../../widgets/seat_map.dart';
import '../../widgets/student_design.dart';
import '../../widgets/booking_closed_notice.dart';
import 'student_booking.dart';
import 'booking_stops.dart';

/// A dedicated route/trip seat step; review and booking use the existing state.
class SeatSelectionScreen extends StatefulWidget {
  const SeatSelectionScreen({
    super.key,
    required this.state,
    this.ticketBuilder,
  });
  final BookingState state;
  final ConfirmedTicketBuilder? ticketBuilder;
  @override
  State<SeatSelectionScreen> createState() => _SeatSelectionScreenState();
}

class _SeatSelectionScreenState extends State<SeatSelectionScreen> {
  BookingState get state => widget.state;
  bool reviewing = false, confirming = false;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => selectOnlyTrip());
  }

  Future<void> selectOnlyTrip() async {
    if (!mounted || state.busy || state.loading || state.availability != null)
      return;
    if (state.visibleTrips.length == 1)
      await state.selectTrip(state.visibleTrips.single);
  }

  Future<void> reload() async {
    await state.load();
    await selectOnlyTrip();
  }

  Future<void> chooseDate() async {
    if (state.busy || state.loading) return;
    final today = DateTime.parse(dhakaDate());
    final date = await showDatePicker(
      context: context,
      initialDate: DateTime.parse(state.date),
      firstDate: today,
      lastDate: today.add(const Duration(days: 365)),
    );
    if (date == null || !mounted) return;
    await state.changeDate(date.toIso8601String().substring(0, 10));
    await selectOnlyTrip();
  }

  Future<void> chooseStops({bool showMap = false}) async {
    if (state.busy ||
        state.loading ||
        state.availability?.open != true ||
        !state.directionBookingAllowed)
      return;
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => BookingStopsScreen(state: state, showMapFirst: showMap),
      ),
    );
  }

  Future<void> confirmSelection() async {
    if (confirming ||
        reviewing ||
        state.busy ||
        state.loading ||
        state.uncertain ||
        state.availability?.open != true ||
        !state.directionBookingAllowed)
      return;
    confirming = true;
    try {
      if (!state.validStops) {
        try {
          await HapticFeedback.vibrate();
        } catch (_) {
          // Keep validation available even when a device has no haptic support.
        }
        if (!mounted) return;
        final trip = state.availability!.trip;
        final message = state.pickupStopId == null
            ? (trip.dropoffSupported
                  ? 'Choose your pickup and destination before continuing.'
                  : 'Choose your pickup before continuing.')
            : 'Choose your destination after the pickup before continuing.';
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(message)));
        await chooseStops();
        return;
      }
      await review();
    } finally {
      confirming = false;
    }
  }

  Future<void> review() async {
    if (reviewing ||
        state.busy ||
        state.loading ||
        state.availability?.open != true ||
        !state.directionBookingAllowed ||
        !state.hasSelection ||
        !state.validStops)
      return;
    reviewing = true;
    try {
      final result = await Navigator.push<Booking>(
        context,
        MaterialPageRoute(
          builder: (_) => BookingReviewScreen(
            state: state,
            ticketBuilder: widget.ticketBuilder,
          ),
        ),
      );
      if (result != null && mounted) Navigator.pop(context, result);
    } finally {
      reviewing = false;
    }
  }

  @override
  Widget build(BuildContext context) => BookingAvailabilityWatch(
    state: state,
    child: ListenableBuilder(
      listenable: state,
      builder: (context, _) {
        final data = state.availability;
        final selected = data?.trip.id;
        final trips = state.visibleTrips;
        return PopScope(
          canPop: !state.busy,
          child: Scaffold(
            appBar: AppBar(
              title: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Select seats'),
                  Text(
                    state.selectedRoute?.name ??
                        data?.trip.route ??
                        'Choose your trip',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      color: StudentColors.muted,
                    ),
                  ),
                ],
              ),
              actions: [
                IconButton(
                  tooltip: 'Change date',
                  onPressed: state.busy || state.loading ? null : chooseDate,
                  icon: const Icon(Icons.calendar_month_outlined),
                ),
                IconButton(
                  tooltip: 'Refresh seats',
                  onPressed: state.busy || state.loading ? null : reload,
                  icon: const Icon(Icons.refresh_rounded),
                ),
              ],
            ),
            body: SafeArea(
              top: false,
              child: SingleChildScrollView(
                key: const Key('seat-selection-scroll'),
                padding: const EdgeInsets.only(bottom: 16),
                child: Column(
                  children: [
                    if (state.loading) const LinearProgressIndicator(),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (trips.length > 1)
                            DropdownButtonFormField<String>(
                              key: ValueKey(
                                'seat-trip-$selected-${state.date}',
                              ),
                              initialValue: trips.any((t) => t.id == selected)
                                  ? selected
                                  : null,
                              isExpanded: true,
                              decoration: const InputDecoration(
                                labelText: 'Trip / departure',
                                isDense: true,
                                prefixIcon: Icon(Icons.directions_bus_outlined),
                              ),
                              items: trips
                                  .map(
                                    (t) => DropdownMenuItem(
                                      value: t.id,
                                      child: Text(
                                        '${t.time} · ${t.bus}',
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  )
                                  .toList(),
                              onChanged: state.busy || state.loading
                                  ? null
                                  : (id) {
                                      if (id != null && id != selected)
                                        state.selectTrip(
                                          trips.firstWhere((t) => t.id == id),
                                        );
                                    },
                            )
                          else if (data != null)
                            Row(
                              children: [
                                const Icon(
                                  Icons.directions_bus_outlined,
                                  size: 18,
                                  color: StudentColors.blue,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    '${data.trip.bus} · ${data.trip.time}',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      color: StudentColors.ink,
                                    ),
                                  ),
                                ),
                                Text(
                                  state.date,
                                  style: const TextStyle(fontSize: 12),
                                ),
                              ],
                            ),
                          if (data?.open == true &&
                              state.directionBookingAllowed &&
                              !state.loading &&
                              data!.trip.requiresStops) ...[
                            const SizedBox(height: 8),
                            BookingStopsSummary(
                              state: state,
                              onEdit: () => chooseStops(),
                            ),
                            if (state.validStops && state.dropoffStopId != null)
                              Align(
                                alignment: Alignment.centerLeft,
                                child: TextButton.icon(
                                  onPressed: () => chooseStops(showMap: true),
                                  icon: const Icon(
                                    Icons.map_outlined,
                                    size: 18,
                                  ),
                                  label: const Text(
                                    'View selected route on map',
                                  ),
                                ),
                              ),
                          ],
                          if (state.directionBookingMessage != null)
                            StudentNotice(
                              state.directionBookingMessage!,
                              error: true,
                            ),
                          if (state.error != null &&
                              state.error != state.directionBookingMessage)
                            Semantics(
                              liveRegion: true,
                              child: StudentNotice(state.error!, error: true),
                            ),
                        ],
                      ),
                    ),
                    data != null && !data.open
                        ? BookingClosedNotice(state: state)
                        : data != null && !state.loading
                        ? Padding(
                            padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                            child: SeatMap(
                              state: state,
                              compact: true,
                              inline: true,
                              showStanding: false,
                            ),
                          )
                        : Center(
                            child: Padding(
                              padding: const EdgeInsets.all(24),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (state.loading)
                                    const CircularProgressIndicator()
                                  else ...[
                                    const Icon(
                                      Icons.event_seat_outlined,
                                      size: 48,
                                      color: StudentColors.blue,
                                    ),
                                    const SizedBox(height: 16),
                                    Text(
                                      trips.isEmpty
                                          ? 'No assigned, active trips available for this route/date.'
                                          : 'Choose a departure above to see its seats.',
                                      textAlign: TextAlign.center,
                                    ),
                                    if (trips.isEmpty)
                                      TextButton(
                                        onPressed: chooseDate,
                                        child: const Text(
                                          'Choose another date',
                                        ),
                                      ),
                                    if (state.error != null)
                                      TextButton(
                                        onPressed: reload,
                                        child: const Text('Retry'),
                                      ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                  ],
                ),
              ),
            ),
            bottomNavigationBar: data?.open != true || state.loading
                ? null
                : SafeArea(
                    top: false,
                    child: Container(
                      padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
                      decoration: const BoxDecoration(
                        color: Colors.white,
                        border: Border(
                          top: BorderSide(color: StudentColors.border),
                        ),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (data != null && data.standing > 0)
                            Align(
                              alignment: Alignment.centerLeft,
                              child: ChoiceChip(
                                avatar: const Icon(
                                  Icons.accessibility_new_rounded,
                                  size: 18,
                                ),
                                label: Text(
                                  'Standing · ${data.standing} available',
                                ),
                                selected: state.standing,
                                onSelected: state.busy
                                    ? null
                                    : (_) => state.selectStanding(),
                              ),
                            ),
                          Text(
                            !state.directionBookingAllowed
                                ? 'Booking unavailable for this direction'
                                : state.hasSelection
                                ? (state.standing
                                      ? 'Standing selected'
                                      : 'Seat ${state.seat} selected')
                                : 'Select a seat or standing ticket',
                            style: const TextStyle(
                              color: StudentColors.ink,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          if (state.directionBookingAllowed &&
                              data?.trip.requiresStops == true &&
                              !state.validStops)
                            Text(
                              data!.trip.dropoffSupported
                                  ? 'Required: choose pickup & destination above.'
                                  : 'Required: choose your pickup above.',
                              style: TextStyle(fontSize: 12),
                            ),
                          if (state.uncertain)
                            const Text(
                              'Booking outcome is unknown. Check history before retrying.',
                              style: TextStyle(fontSize: 12),
                            ),
                          const SizedBox(height: 10),
                          FilledButton(
                            onPressed:
                                !state.busy &&
                                    data != null &&
                                    state.directionBookingAllowed &&
                                    (state.hasSelection || !state.validStops) &&
                                    !state.uncertain
                                ? confirmSelection
                                : null,
                            child: const Text('Confirm Booking'),
                          ),
                        ],
                      ),
                    ),
                  ),
          ),
        );
      },
    ),
  );
}
