import 'package:flutter/material.dart';

import '../models/transport_record.dart';
import '../services/api_client.dart';
import '../widgets/async_body.dart';

class StudentProfile extends StatefulWidget {
  const StudentProfile({super.key, required this.api, required this.account});

  final ApiClient api;
  final Map<String, String> account;

  @override
  State<StudentProfile> createState() => _StudentProfileState();
}

class _StudentProfileState extends State<StudentProfile> {
  late Future<Json> profile = load();
  String? selection;
  String? notice;
  bool saving = false;

  Future<Json> load() async {
    widget.api.requireRole(TransportRole.student);
    return Json.from(await widget.api.request('student/profile') as Map);
  }

  Future<void> save(String gender) async {
    setState(() {
      saving = true;
      notice = null;
    });
    try {
      widget.api.requireRole(TransportRole.student);
      final saved = Json.from(
        await widget.api.request(
              'student/profile',
              method: 'PATCH',
              body: {'gender': gender},
            )
            as Map,
      );
      if (mounted) {
        setState(() {
          profile = Future.value(saved);
          selection = null;
          notice = 'Profile saved.';
        });
      }
    } on ApiException catch (error) {
      if (mounted) setState(() => notice = error.message);
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Student Profile')),
    body: AsyncBody<Json>(
      future: profile,
      retry: () => setState(() => profile = load()),
      builder: (data) => ListView(
        padding: const EdgeInsets.all(12),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(data['name'] as String? ?? widget.account['name'] ?? ''),
                  Text(
                    data['email'] as String? ?? widget.account['email'] ?? '',
                  ),
                  const SizedBox(height: 16),
                  DropdownButtonFormField<String>(
                    key: ValueKey(data['gender']),
                    initialValue: switch (data['gender']) {
                      'male' => 'male',
                      'female' => 'female',
                      _ => null,
                    },
                    decoration: const InputDecoration(
                      labelText: 'Booking profile gender',
                    ),
                    items: const [
                      DropdownMenuItem(value: 'female', child: Text('Female')),
                      DropdownMenuItem(value: 'male', child: Text('Male')),
                    ],
                    onChanged: saving
                        ? null
                        : (value) => setState(() => selection = value),
                  ),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: saving || selection == null
                        ? null
                        : () => save(selection!),
                    child: Text(saving ? 'Saving...' : 'Save profile'),
                  ),
                  if (notice != null) Text(notice!),
                ],
              ),
            ),
          ),
        ],
      ),
    ),
  );
}
