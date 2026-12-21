import 'package:flutter/material.dart';

import '../../design/transport_theme.dart';
import '../../services/api_client.dart';
import '../../services/driver_service.dart';
import '../../widgets/async_body.dart';
import '../../widgets/role_gate.dart';

class PassengerListScreen extends StatelessWidget {
  const PassengerListScreen({super.key, required this.api, this.tripId});
  final ApiClient api;
  final int? tripId;
  @override
  Widget build(BuildContext context) => RoleGate(
    api: api,
    role: TransportRole.driver,
    builder: (_) => _Manifest(api, tripId),
  );
}

class _Manifest extends StatefulWidget {
  const _Manifest(this.api, this.tripId);
  final ApiClient api;
  final int? tripId;
  @override
  State<_Manifest> createState() => _ManifestState();
}

class _ManifestState extends State<_Manifest> {
  late var data = DriverService(widget.api).passengers(widget.tripId);
  void refresh() => setState(() {
    data = DriverService(widget.api).passengers(widget.tripId);
  });

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Passenger List'),
      actions: [
        IconButton(
          onPressed: refresh,
          icon: const Icon(Icons.refresh),
          tooltip: 'Refresh',
        ),
      ],
    ),
    body: AsyncBody(
      future: data,
      retry: refresh,
      builder: (groups) => groups.isEmpty
          ? const PolishedState(
              title: 'No confirmed passengers',
              message:
                  'Confirmed bookings for your assigned trips will appear here.',
              icon: Icons.groups_outlined,
            )
          : ListView(
              padding: const EdgeInsets.all(12),
              children: [
                for (final group in groups)
                  Card(
                    child: Column(
                      children: [
                        ListTile(
                          title: Text(group['route'] as String),
                          subtitle: Text(
                            "${group['date']} · ${group['time']} Dhaka",
                          ),
                          trailing: Text(
                            '${(group["passengers"] as List).length} booked',
                          ),
                        ),
                        if ((group['passengers'] as List).isEmpty)
                          const ListTile(
                            title: Text('No confirmed passengers'),
                          ),
                        for (final person in group['passengers'] as List)
                          ListTile(
                            leading: const Icon(Icons.person_outline),
                            title: Text(person['name'] as String),
                            trailing: Text(
                              person['standing'] == true
                                  ? 'Standing'
                                  : "Seat ${person['seat']}",
                            ),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
    ),
  );
}
