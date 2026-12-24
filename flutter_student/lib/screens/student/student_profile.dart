// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../widgets/student_design.dart';
import '../../theme/student_theme.dart';

import '../../models/booking.dart';
import '../../services/student_features_api.dart';
import '../../widgets/student_feature_page.dart';

class StudentProfileScreen extends StatefulWidget {
  const StudentProfileScreen({super.key, required this.api});
  final StudentFeaturesApi api;
  @override
  State<StudentProfileScreen> createState() => _StudentProfileScreenState();
}

class _StudentProfileScreenState
    extends StudentFeatureState<StudentProfileScreen> {
  Json? profile;
  String? gender;
  @override
  void initState() {
    super.initState();
    reload();
  }

  Future<void> reload() => read(() async {
    final result = await widget.api.profile();
    if (mounted) {
      profile = result;
      gender = result['gender'] as String?;
    }
  });
  Future<void> save() async {
    if (!['male', 'female'].contains(gender)) {
      setState(() => error = 'Select Male or Female.');
      return;
    }
    await write(() async {
      final result = await widget.api.saveProfile(gender!);
      if (mounted) {
        profile = result;
        notice = 'Profile saved. Gender eligibility is verified by the server.';
      }
    });
  }

  @override
  Widget build(BuildContext context) => page('Student Profile', [
    if (profile != null) ...[
      StudentSurface(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CircleAvatar(
              radius: 30,
              backgroundColor: const Color(0xffe9eeff),
              child: Text(
                ('${profile!['name']}'.trim().isEmpty
                        ? 'S'
                        : '${profile!['name']}'.trim()[0])
                    .toUpperCase(),
                style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  color: StudentColors.blue,
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              '${profile!['name']}',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 5),
            Text('${profile!['email']}'),
            const SizedBox(height: 16),
            StudentStatus(
              profile!['gender_verified'] == true
                  ? 'Profile verified'
                  : 'Profile incomplete',
            ),
          ],
        ),
      ),
      StudentFormCard(
        children: [
          Text(
            'Travel eligibility',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          DropdownButtonFormField<String>(
            initialValue: gender,
            decoration: const InputDecoration(labelText: 'Gender'),
            items: const [
              DropdownMenuItem(value: 'male', child: Text('Male')),
              DropdownMenuItem(value: 'female', child: Text('Female')),
            ],
            onChanged: busy || loading
                ? null
                : (v) => setState(() => gender = v),
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Text(
              'Your university name and email are read-only. Seat and standing eligibility remain controlled by the server.',
            ),
          ),
          FilledButton(
            onPressed: busy || loading || uncertain ? null : save,
            child: const Text('Save Profile'),
          ),
        ],
      ),
    ],
  ], reload: reload);
}
