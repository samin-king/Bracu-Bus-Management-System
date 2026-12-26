// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../state/booking_state.dart';
import '../../theme/student_theme.dart';
import '../../widgets/student_design.dart';
import '../../widgets/trip_stops.dart';
import '../../widgets/booking_journey_map.dart';
import '../../widgets/booking_closed_notice.dart';

class BookingStopsScreen extends StatefulWidget {
  const BookingStopsScreen({
    super.key,
    required this.state,
    this.showMapFirst = false,
  });
  final BookingState state;
  final bool showMapFirst;
  @override
  State<BookingStopsScreen> createState() => _BookingStopsScreenState();
}

class _BookingStopsScreenState extends State<BookingStopsScreen> {
  final mapKey = GlobalKey();
  String? lastPair;
  BookingState get state => widget.state;
  String? get pair =>
      state.validStops &&
          state.pickupStopId != null &&
          state.dropoffStopId != null
      ? '${state.availability?.trip.id}:${state.pickupStopId}:${state.dropoffStopId}'
      : null;
  @override
  void initState() {
    super.initState();
    lastPair = widget.showMapFirst ? null : pair;
    state.addListener(onSelection);
    if (widget.showMapFirst)
      WidgetsBinding.instance.addPostFrameCallback((_) => onSelection());
  }

  @override
  void dispose() {
    state.removeListener(onSelection);
    super.dispose();
  }

  void onSelection() {
    final selected = pair;
    if (selected == null || selected == lastPair) return;
    lastPair = selected;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && mapKey.currentContext != null)
        Scrollable.ensureVisible(
          mapKey.currentContext!,
          duration: const Duration(milliseconds: 250),
          alignment: .05,
        );
    });
  }

  @override
  Widget build(BuildContext context) => BookingAvailabilityWatch(
    state: state,
    child: ListenableBuilder(
      listenable: state,
      builder: (context, _) {
        final trip = state.availability?.trip;
        return Scaffold(
          appBar: AppBar(title: const Text('Pickup & drop-off')),
          body: SafeArea(
            child: state.availability?.open != true || state.loading
                ? SingleChildScrollView(
                    child: BookingClosedNotice(state: state),
                  )
                : SingleChildScrollView(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const FeatureIntro(
                          icon: Icons.alt_route_rounded,
                          title: 'Where will you board?',
                          caption: 'Choose your pickup and destination. Your selected route appears below.',
                        ),
                        if (trip != null)
                          StudentFormCard(
                            children: [
                              Text(
                                trip.route,
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                              TripStopsSelection(state: state),
                            ],
                          ),
                        if (trip != null && pair != null)
                          Container(
                            key: mapKey,
                            child: BookingJourneyMap(
                              key: ValueKey(pair),
                              trip: trip,
                              pickupId: state.pickupStopId!,
                              dropoffId: state.dropoffStopId!,
                              transport: state.transportApi,
                            ),
                          ),
                        if (trip != null && !trip.dropoffSupported)
                          const StudentNotice(
                            'The source schedule does not document a drop-off for this trip. No destination or route line is inferred.',
                          ),
                      ],
                    ),
                  ),
          ),
          bottomNavigationBar: state.availability?.open != true || state.loading
              ? null
              : SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: FilledButton(
                      onPressed: state.validStops
                          ? () => Navigator.pop(context)
                          : null,
                      child: const Text('Use these stops'),
                    ),
                  ),
                ),
        );
      },
    ),
  );
}

class BookingStopsSummary extends StatelessWidget {
  const BookingStopsSummary({
    super.key,
    required this.state,
    required this.onEdit,
  });
  final BookingState state;
  final VoidCallback onEdit;
  @override
  Widget build(BuildContext context) {
    final trip = state.availability!.trip;
    final pickup = trip.stops
        .where((s) => s['id'] == state.pickupStopId)
        .firstOrNull;
    final drop = trip.stops
        .where((s) => s['id'] == state.dropoffStopId)
        .firstOrNull;
    Widget field(String label, String name, IconData icon) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 15, color: StudentColors.blue),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    color: StudentColors.blue,
                    letterSpacing: .7,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          Text(
            name,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontWeight: FontWeight.w700,
              color: StudentColors.ink,
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: state.busy ? null : onEdit,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: state.validStops
                  ? StudentColors.border
                  : StudentColors.blue,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Pickup & destination',
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  color: StudentColors.ink,
                ),
              ),
              Text(
                state.validStops
                    ? 'Tap to change your stops'
                    : trip.dropoffSupported
                    ? 'Required · Tap here to choose your boarding and arrival stops'
                    : 'Required · Tap here to choose your boarding stop',
                style: const TextStyle(fontSize: 12, color: StudentColors.blue),
              ),
              const SizedBox(height: 10),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  field(
                    'PICKUP',
                    pickup?['name']?.toString() ?? 'Choose pickup stoppage',
                    Icons.trip_origin,
                  ),
                  const SizedBox(width: 12),
                  field(
                    'DESTINATION',
                    !trip.dropoffSupported
                        ? 'Not provided by schedule'
                        : drop?['name']?.toString() ??
                              'Choose drop-off stoppage',
                    Icons.flag_outlined,
                  ),
                  const Icon(
                    Icons.edit_outlined,
                    size: 18,
                    color: StudentColors.blue,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
