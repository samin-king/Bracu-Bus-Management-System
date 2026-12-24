// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../widgets/student_design.dart';
import '../../theme/student_theme.dart';

import '../../models/booking.dart';
import '../../models/transport.dart';
import 'bus_routes.dart';
import '../../services/student_features_api.dart';
import '../../services/transport_api.dart';
import '../../widgets/student_feature_page.dart';

class SavedRoutesScreen extends StatefulWidget {
  const SavedRoutesScreen({
    super.key,
    required this.api,
    required this.transport,
  });
  final StudentFeaturesApi api;
  final TransportApi transport;
  @override
  State<SavedRoutesScreen> createState() => _SavedRoutesScreenState();
}

class _SavedRoutesScreenState extends StudentFeatureState<SavedRoutesScreen> {
  Json? saved;
  List<RoutePattern> routes = [];
  bool opening = false;
  Future<void> openSaved() async {
    if (saved == null || loading || busy || opening) return;
    opening = true;
    try {
      final patterns = routes
          .where((r) => r.variantId == saved!['variantId'].toString())
          .toList();
      if (patterns.isEmpty) {
        setState(
          () => error = 'This saved route is no longer available. Refresh routes or choose another.',
        );
        return;
      }
      final route = await chooseRouteDirection(context, patterns);
      if (route != null && mounted) Navigator.pop(context, route);
    } finally {
      opening = false;
    }
  }

  Future<void> choosePreferred() async {
    if (loading || busy || opening) return;
    opening = true;
    try {
      final route = await Navigator.push<RoutePattern>(
        context,
        MaterialPageRoute(
          builder: (_) => BusRoutesScreen(
            api: widget.transport,
            selectForBooking: true,
            variantOnly: true,
          ),
        ),
      );
      if (route != null && mounted) await save(route);
    } finally {
      opening = false;
    }
  }

  @override
  void initState() {
    super.initState();
    reload();
  }

  Future<void> reload() => read(() async {
    final values = await Future.wait<Object?>([
      widget.api.savedRoute(),
      widget.transport.routes(),
    ]);
    if (mounted) {
      saved = values[0] as Json?;
      routes = values[1] as List<RoutePattern>;
    }
  });
  Future<void> save(RoutePattern? route) => write(() async {
    if (route == null) {
      await widget.api.removeRoute();
      if (mounted) saved = null;
    } else {
      final value = await widget.api.saveRoute(route.variantId);
      if (mounted) saved = value;
    }
    if (mounted)
      notice = route == null
          ? 'Saved route removed.'
          : 'This is now your only saved route.';
  });
  @override
  Widget build(BuildContext context) {
    return page('Saved Route / One-tap Booking', [
      const Text(
        'Save one route. Saving another replaces it. When its server booking window opens, the dashboard takes you to booking while the app is open. You still choose your stoppage and seat and confirm the ticket.',
      ),
      Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(22),
          onTap: saved == null ? null : openSaved,
          child: StudentSurface(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.bookmark_rounded,
                      color: StudentColors.blue,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        saved == null
                            ? 'No route saved'
                            : 'Saved: ${saved!['name']}',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  saved == null
                      ? 'Choose a route below to make it your daily shortcut.'
                      : 'Your preferred route is saved to your account.',
                ),
                if (saved != null) ...[
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: loading || busy ? null : openSaved,
                    icon: const Icon(Icons.event_seat_outlined),
                    label: const Text('Open seats'),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: busy || loading || uncertain
                        ? null
                        : () => save(null),
                    icon: const Icon(Icons.bookmark_remove_outlined),
                    label: const Text('Remove saved route'),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
      sectionTitle(context, 'Choose your preferred route'),
      FilledButton.icon(
        onPressed: loading || busy || uncertain ? null : choosePreferred,
        icon: const Icon(Icons.route_outlined),
        label: Text(
          saved == null ? 'Choose a route to save' : 'Change saved route',
        ),
      ),
      if (!loading && routes.isEmpty)
        const StudentEmptyState(
          icon: Icons.route_outlined,
          title: 'No published routes available.',
          caption: 'Published university routes will appear here.',
        ),
    ], reload: reload);
  }
}
