// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../models/booking.dart';
import '../../models/transport.dart';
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
    final unique = <String, RoutePattern>{};
    for (final route in routes) {
      unique.putIfAbsent(route.variantId, () => route);
    }
    return page('Saved Route / One-tap Booking', [
      const Text(
        'Save one route. Saving another replaces it. When its server booking window opens, the dashboard takes you to booking while the app is open. You still choose your stoppage and seat and confirm the ticket.',
      ),
      sectionTitle(
        context,
        saved == null ? 'No route saved' : 'Saved: ${saved!['name']}',
      ),
      if (saved != null)
        OutlinedButton(
          onPressed: busy || loading || uncertain ? null : () => save(null),
          child: const Text('Remove saved route'),
        ),
      if (!loading && unique.isEmpty)
        const Text('No published routes available.'),
      for (final route in unique.values)
        Card(
          child: ListTile(
            title: Text('${route.code} · ${route.name}'),
            subtitle: Text(
              route.verified
                  ? 'Published route'
                  : 'Requires source verification',
            ),
            trailing: TextButton(
              onPressed:
                  busy ||
                      loading ||
                      uncertain ||
                      saved?['variantId'] == route.variantId
                  ? null
                  : () => save(route),
              child: Text(
                saved?['variantId'] == route.variantId
                    ? 'Saved'
                    : saved == null
                    ? 'Save'
                    : 'Replace',
              ),
            ),
          ),
        ),
    ], reload: reload);
  }
}
