// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../widgets/student_design.dart';
import '../../theme/student_theme.dart';

import '../../models/booking.dart';
import '../../services/student_features_api.dart';
import '../../state/booking_state.dart';
import '../../widgets/student_feature_page.dart';
import 'student_booking.dart';

const complaintCategories = <String, String>{
  'Speeding': 'Driver behaviour',
  'Rash / Reckless Driving': 'Driver behaviour',
  'Bad Behaviour': 'Driver behaviour',
  'Harassment': 'Driver behaviour',
  'Misconduct': 'Driver behaviour',
  'Driver Behaviour': 'Driver behaviour',
  'Bus Cleanliness': 'Bus condition',
  'Overcrowding': 'Overcrowding',
  'Seat Issue': 'Seat/booking issue',
  'Standing Issue': 'Seat/booking issue',
  'Route Issue': 'Route problem',
  'Bus Delay': 'Late bus',
  'Bus Not Available': 'Other',
  'Other': 'Other',
};

class ComplaintsScreen extends StatefulWidget {
  const ComplaintsScreen({super.key, required this.api, required this.booking});
  final StudentFeaturesApi api;
  final BookingState booking;
  @override
  State<ComplaintsScreen> createState() => _ComplaintsScreenState();
}

class _ComplaintsScreenState extends StudentFeatureState<ComplaintsScreen> {
  final subject = TextEditingController(),
      description = TextEditingController();
  String category = 'Speeding';
  String? bookingId;
  List<Json> items = [];
  List<Booking> bookings = [];
  @override
  void initState() {
    super.initState();
    reload();
  }

  @override
  void dispose() {
    subject.dispose();
    description.dispose();
    super.dispose();
  }

  Future<void> reload() => read(() async {
    final result = await Future.wait<Object>([
      widget.api.complaints(),
      widget.booking.api.bookings(),
    ]);
    if (mounted) {
      items = result[0] as List<Json>;
      bookings = result[1] as List<Booking>;
    }
  });
  Future<void> submit() => write(() async {
    await widget.api.submitComplaint({
      'category': complaintCategories[category],
      'subject': subject.text.trim().isEmpty ? category : subject.text.trim(),
      'description':
          '[$category]${description.text.trim().isEmpty ? '' : '\n\n${description.text.trim()}'}',
      'bookingId': bookingId ?? '',
    });
    if (!mounted) return;
    subject.clear();
    description.clear();
    bookingId = null;
    notice = 'Complaint submitted successfully.';
    // A failed read after a successful POST must never invite another POST.
    try {
      final value = await widget.api.complaints();
      if (mounted) items = value;
    } catch (e) {
      if (mounted) error = 'Complaint saved; history refresh failed: $e';
    }
  });
  @override
  Widget build(BuildContext context) => page('Complaints', [
    StudentFormCard(
      children: [
        sectionTitle(context, 'Submit a complaint'),
        DropdownButtonFormField<String>(
          initialValue: category,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Complaint category'),
          items: complaintCategories.keys
              .map((c) => DropdownMenuItem(value: c, child: Text(c)))
              .toList(),
          onChanged: busy ? null : (v) => setState(() => category = v!),
        ),
        TextField(
          controller: subject,
          enabled: !busy,
          maxLength: 160,
          decoration: const InputDecoration(labelText: 'Subject (optional)'),
        ),
        TextField(
          controller: description,
          enabled: !busy,
          maxLength: 4800,
          minLines: 2,
          maxLines: 5,
          decoration: const InputDecoration(
            labelText: 'Description (optional)',
          ),
        ),
        DropdownButtonFormField<String>(
          key: ValueKey(bookingId),
          initialValue: bookingId,
          isExpanded: true,
          decoration: const InputDecoration(
            labelText: 'Related booking (optional)',
          ),
          items: [
            const DropdownMenuItem<String>(value: null, child: Text('None')),
            for (final b in bookings)
              DropdownMenuItem(
                value: b.id,
                child: Text(
                  '#${b.id} · ${b.trip.route}',
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
          onChanged: busy || loading
              ? null
              : (v) => setState(() => bookingId = v),
        ),
        FilledButton(
          onPressed: busy || loading || uncertain ? null : submit,
          child: const Text('Submit complaint'),
        ),
      ],
    ),
    sectionTitle(context, 'My Complaints'),
    if (!loading && items.isEmpty)
      const StudentEmptyState(
        icon: Icons.chat_bubble_outline_rounded,
        title: 'No complaints submitted.',
        caption: 'Your requests and responses will appear here.',
      ),
    for (final item in items)
      Card(
        child: ListTile(
          leading: const Icon(
            Icons.chat_bubble_outline_rounded,
            color: StudentColors.blue,
          ),
          trailing: const Icon(Icons.chevron_right_rounded),
          title: Text('#${item['id']} ${item['subject']}'),
          subtitle: Text(
            '${item['category']} · ${item['status']}\n${displayTime(item['created_at'])}',
          ),
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute<void>(
              builder: (_) => ComplaintDetailsScreen(
                api: widget.api,
                booking: widget.booking,
                id: '${item['id']}',
              ),
            ),
          ),
        ),
      ),
  ], reload: reload);
}

class ComplaintDetailsScreen extends StatefulWidget {
  const ComplaintDetailsScreen({
    super.key,
    required this.api,
    required this.booking,
    required this.id,
  });
  final StudentFeaturesApi api;
  final BookingState booking;
  final String id;
  @override
  State<ComplaintDetailsScreen> createState() => _ComplaintDetailsScreenState();
}

class _ComplaintDetailsScreenState
    extends StudentFeatureState<ComplaintDetailsScreen> {
  Json? item;
  @override
  void initState() {
    super.initState();
    reload();
  }

  Future<void> reload() => read(() async {
    final value = await widget.api.complaint(widget.id);
    if (mounted) item = value;
  });
  @override
  Widget build(BuildContext context) => page('Complaint Details', [
    if (item != null) ...[
      StudentFormCard(
        children: [
          StudentStatus('${item!['status']}'),
          sectionTitle(context, '#${item!['id']} ${item!['subject']}'),
          Text('${item!['category']} · ${item!['status']}'),
          Text('${item!['description']}'),
          Text(displayTime(item!['created_at'])),
        ],
      ),
      if (item!['response'] != null)
        StudentSurface(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(
                Icons.support_agent_rounded,
                color: StudentColors.teal,
              ),
              const SizedBox(height: 10),
              Text('Authority response: ${item!['response']}'),
            ],
          ),
        ),
      if (item!['booking_id'] != null)
        OutlinedButton(
          onPressed: () => Navigator.push(
            context,
            MaterialPageRoute<void>(
              builder: (_) => BookingDetailsScreen(
                state: widget.booking,
                id: '${item!['booking_id']}',
              ),
            ),
          ),
          child: const Text('Related booking'),
        ),
    ],
  ], reload: reload);
}
