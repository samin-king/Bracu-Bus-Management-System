import 'package:flutter/material.dart';

import '../models/booking.dart';
import '../services/student_api.dart';
import '../state/booking_state.dart';

/// The server decides which departure is bookable, including tomorrow's trips.
class SavedRoutePanel extends StatefulWidget {
  const SavedRoutePanel({super.key, required this.state});
  final BookingState state;
  @override
  State<SavedRoutePanel> createState() => _SavedRoutePanelState();
}

class _SavedRoutePanelState extends State<SavedRoutePanel> {
  Json? saved;
  bool working = false;
  String? error;
  String? notice;

  @override
  void initState() {
    super.initState();
    if (widget.state.api is StudentBookingApi) run();
  }

  Future<void> run({
    String? save,
    bool remove = false,
    bool open = false,
  }) async {
    if (working) return;
    final state = widget.state;
    final api = state.api as StudentBookingApi;
    setState(() {
      working = true;
      error = notice = null;
    });
    try {
      if (save != null) {
        saved = await api.request(
          '/saved-route',
          method: 'PUT',
          body: {'variantId': save},
        ) as Json;
      } else if (remove) {
        await api.request('/saved-route', method: 'DELETE');
        saved = null;
      } else {
        final result = await api.request('/saved-route/ready') as Json;
        if (!mounted) return;
        saved = result['savedRoute'] as Json?;
        if (!open) return;
        final booking = result['booking'] as Json?;
        if (booking == null) {
          notice = 'No unbooked departure is open for this route right now.';
          return;
        }
        if (state.busy || state.loading || state.hasSelection) return;
        final date = booking['travelDate'] as String;
        state.selectedRoute = null;
        await state.changeDate(date);
        if (!mounted ||
            state.date != date ||
            state.error != null ||
            state.loading ||
            state.selectedRoute != null ||
            state.availability != null)
          return;
        final trip = state.trips
            .where(
              (t) =>
                  t.id == booking['tripId'] &&
                  t.json['variantId'].toString() == saved?['variantId'],
            )
            .firstOrNull;
        if (trip == null) {
          notice = 'The departure changed. Check again.';
        } else {
          await state.selectTrip(trip);
        }
      }
    } catch (_) {
      error = 'Could not update the saved route. Check your connection.';
    } finally {
      if (mounted) setState(() => working = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    if (state.api is! StudentBookingApi) return const SizedBox.shrink();
    final selected = state.selectedRoute;
    final disabled = working || state.busy || state.loading;
    if (working) return const LinearProgressIndicator();
    return Column(
      children: [
        if (error != null)
          ListTile(
            title: Text(error!),
            trailing: TextButton(
              onPressed: () => run(),
              child: const Text('Reload'),
            ),
          ),
        if (saved != null)
          ListTile(
            leading: const Icon(Icons.bookmark),
            title: Text(saved!['name'] as String),
            subtitle: Text(
              state.hasSelection
                  ? 'Finish your current selection first'
                  : 'Check for an open departure',
            ),
            onTap: disabled || state.hasSelection
                ? null
                : () => run(open: true),
            trailing: IconButton(
              tooltip: 'Remove saved route',
              icon: const Icon(Icons.bookmark_remove_outlined),
              onPressed: disabled ? null : () => run(remove: true),
            ),
          ),
        if (notice != null) Text(notice!),
        if (selected != null &&
            selected.variantId != saved?['variantId'] &&
            error == null)
          TextButton.icon(
            onPressed: disabled ? null : () => run(save: selected.variantId),
            icon: const Icon(Icons.bookmark_add_outlined),
            label: Text(saved == null ? 'Save route' : 'Replace saved route'),
          ),
      ],
    );
  }
}
