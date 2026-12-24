// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../widgets/student_design.dart';
import '../../theme/student_theme.dart';

import '../../models/booking.dart';
import '../../services/student_features_api.dart';
import '../../state/booking_state.dart';
import '../../widgets/student_feature_page.dart';
import 'complaints.dart';
import 'student_booking.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({
    super.key,
    required this.api,
    required this.booking,
  });
  final StudentFeaturesApi api;
  final BookingState booking;
  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState
    extends StudentFeatureState<NotificationsScreen> {
  int index = 0, unread = 0;
  List<Json> items = [];
  @override
  void initState() {
    super.initState();
    reload();
  }

  Future<void> fetch() async {
    final value = await Future.wait<Object>([
      widget.api.notifications(index),
      widget.api.unread(),
    ]);
    if (mounted) {
      items = value[0] as List<Json>;
      unread = value[1] as int;
    }
  }

  Future<void> reload() => read(fetch);
  Future<void> mark(String? id) => write(() async {
    await widget.api.markRead(id);
    if (!mounted) return;
    // Hide read controls immediately even if the following refresh fails.
    for (final item in items) {
      if (id == null || '${item['id']}' == id)
        item['read_at'] ??= DateTime.now().toUtc().toIso8601String();
    }
    notice = id == null
        ? 'All notifications marked as read.'
        : 'Notification marked as read.';
    try {
      await fetch();
    } catch (e) {
      if (mounted) error = 'Saved; refresh failed: $e';
    }
  });
  Future<void> openReference(Json item) async {
    final id = item['reference_id']?.toString();
    if (id == null) return;
    final type = item['reference_type'];
    if (type != 'complaint' && type != 'booking') return;
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => type == 'complaint'
            ? ComplaintDetailsScreen(
                api: widget.api,
                booking: widget.booking,
                id: id,
              )
            : BookingDetailsScreen(state: widget.booking, id: id),
      ),
    );
    if (mounted) reload();
  }

  @override
  Widget build(BuildContext context) => page('Notifications', [
    StudentFormCard(
      children: [
        Row(
          children: [
            const Icon(
              Icons.mark_email_unread_outlined,
              color: StudentColors.blue,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'Unread: $unread',
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
          ],
        ),
        FilledButton(
          onPressed: busy || loading || uncertain || unread == 0
              ? null
              : () => mark(null),
          child: const Text('Mark all as read'),
        ),
      ],
    ),
    if (!loading && items.isEmpty)
      const StudentEmptyState(
        icon: Icons.notifications_none_rounded,
        title: 'No notifications found.',
        caption: 'You are all caught up. New updates will appear here.',
      ),
    for (final item in items)
      Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              StudentStatus(item['read_at'] == null ? 'Unread' : 'Read'),
              const SizedBox(height: 12),
              Text(
                '${item['title']}',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              Text('${item['message']}'),
              const SizedBox(height: 8),
              Text(
                '${item['read_at'] == null ? 'Unread' : 'Read'} · ${displayTime(item['created_at'])}',
              ),
              if (item['reference_type'] != null)
                Text(
                  'Related ${item['reference_type']}: ${item['reference_id']}',
                ),
              if (['complaint', 'booking'].contains(item['reference_type']) &&
                  item['reference_id'] != null)
                TextButton(
                  onPressed: () => openReference(item),
                  child: const Text('View details'),
                ),
              if (item['read_at'] == null)
                OutlinedButton(
                  onPressed: busy || loading || uncertain
                      ? null
                      : () => mark('${item['id']}'),
                  child: const Text('Mark as read'),
                ),
            ],
          ),
        ),
      ),
    Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        TextButton(
          onPressed: busy || loading || index == 0
              ? null
              : () {
                  setState(() => index--);
                  reload();
                },
          child: const Text('Previous'),
        ),
        Text('Page ${index + 1}'),
        TextButton(
          onPressed: busy || loading || items.length < 50
              ? null
              : () {
                  setState(() => index++);
                  reload();
                },
          child: const Text('Next'),
        ),
      ],
    ),
  ], reload: reload);
}
