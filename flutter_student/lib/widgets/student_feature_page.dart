// Retain compatibility with Flutter 3.47 hosts during the Material package transition.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../services/student_api.dart';
import 'student_design.dart';

/// Shared async lifetime and write guard. Reads never clear a write error.
abstract class StudentFeatureState<T extends StatefulWidget> extends State<T> {
  bool loading = false, busy = false, uncertain = false;
  String? error, notice;
  int _read = 0;
  Future<void> read(Future<void> Function() action) async {
    if (busy || loading) return;
    final generation = ++_read;
    setState(() {
      loading = true;
      error = null;
    });
    try {
      await action();
    } catch (e) {
      if (mounted && generation == _read) error = e.toString();
    } finally {
      if (mounted && generation == _read) setState(() => loading = false);
    }
  }

  Future<void> write(Future<void> Function() action) async {
    if (busy || loading || uncertain) return;
    _read++;
    setState(() {
      busy = true;
      error = null;
      notice = null;
    });
    try {
      await action();
    } catch (e) {
      if (mounted) {
        error = e.toString();
        uncertain = e is ApiFailure && e.code == 'network';
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget page(
    String title,
    List<Widget> children, {
    required Future<void> Function() reload,
  }) => Scaffold(
    appBar: AppBar(
      title: Text(title),
      actions: [
        IconButton(
          tooltip: 'Refresh',
          onPressed: busy || loading ? null : reload,
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: RefreshIndicator(
      onRefresh: () async {
        if (!busy && !loading) await reload();
      },
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          if (loading || busy) const LinearProgressIndicator(),
          _featureIntro(title),
          if (error != null)
            Semantics(
              liveRegion: true,
              child: StudentNotice(error!, error: true),
            ),
          if (notice != null)
            Semantics(
              liveRegion: true,
              child: StudentNotice(notice!, icon: Icons.check_circle_outline),
            ),
          if (uncertain)
            const Text(
              'The request outcome is unknown. Refresh and check the saved data/history before retrying.',
            ),
          if (uncertain)
            TextButton(
              onPressed: loading || busy
                  ? null
                  : () => setState(() => uncertain = false),
              child: const Text('I checked the result; allow another action'),
            ),
          for (final child in children)
            Padding(padding: const EdgeInsets.only(bottom: 12), child: child),
        ],
      ),
    ),
  );
}

Widget sectionTitle(BuildContext context, String text) => Padding(
  padding: const EdgeInsets.symmetric(vertical: 14),
  child: Text(text, style: Theme.of(context).textTheme.titleLarge),
);
String displayTime(dynamic value) {
  final date = DateTime.tryParse(value?.toString() ?? '');
  return date == null
      ? (value?.toString() ?? '')
      : '${date.toUtc().add(const Duration(hours: 6)).toIso8601String().substring(0, 16).replaceFirst('T', ' ')} (Dhaka)';
}

Widget _featureIntro(String title) {
  final (icon, heading, caption) = switch (title) {
    'Student Profile' => (
      Icons.person_outline_rounded,
      'Your campus identity',
      'Keep your details ready for every journey.',
    ),
    'Saved Route / One-tap Booking' => (
      Icons.bookmark_outline_rounded,
      'Your daily route, ready',
      'One preferred route. A quicker start to booking.',
    ),
    'Complaints' => (
      Icons.support_agent_rounded,
      'We are here to help',
      'Tell us what happened and follow the response.',
    ),
    'Complaint Details' => (
      Icons.chat_bubble_outline_rounded,
      'Your support request',
      'The latest details and authority response.',
    ),
    'Feedback / Rating' => (
      Icons.star_border_rounded,
      'Make the next ride better',
      'Share what worked and where we can improve.',
    ),
    'Notifications' => (
      Icons.notifications_none_rounded,
      'Stay in the loop',
      'Your journey updates, all together.',
    ),
    _ => (
      Icons.map_outlined,
      'Campus, connected',
      'Explore stoppages and your distance from BRACU.',
    ),
  };
  return FeatureIntro(icon: icon, title: heading, caption: caption);
}
