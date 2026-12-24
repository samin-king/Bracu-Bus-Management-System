// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../widgets/student_design.dart';

import '../../models/booking.dart';
import '../../services/student_features_api.dart';
import '../../widgets/student_feature_page.dart';

class FeedbackScreen extends StatefulWidget {
  const FeedbackScreen({super.key, required this.api});
  final StudentFeaturesApi api;
  @override
  State<FeedbackScreen> createState() => _FeedbackScreenState();
}

class _FeedbackScreenState extends StudentFeatureState<FeedbackScreen> {
  final comment = TextEditingController(), reference = TextEditingController();
  int rating = 5, index = 0;
  String target = 'service', category = 'General';
  List<Json> items = [];
  @override
  void initState() {
    super.initState();
    reload();
  }

  @override
  void dispose() {
    comment.dispose();
    reference.dispose();
    super.dispose();
  }

  Future<void> reload() => read(() async {
    final value = await widget.api.feedback(index);
    if (mounted) items = value;
  });
  Future<void> submit() async {
    if (target != 'service' &&
        !RegExp(r'^[1-9]\d*$').hasMatch(reference.text.trim())) {
      setState(() => error = 'Enter a valid $target ID.');
      return;
    }
    await write(() async {
      await widget.api.submitFeedback({
        'target': target,
        'rating': rating,
        'comment': category == 'General'
            ? comment.text
            : '[$category]${comment.text.trim().isEmpty ? '' : '\n\n${comment.text.trim()}'}',
        if (target != 'service') '${target}_id': reference.text.trim(),
      });
      if (!mounted) return;
      comment.clear();
      index = 0;
      notice = 'Feedback submitted.';
      try {
        final value = await widget.api.feedback(0);
        if (mounted) items = value;
      } catch (e) {
        if (mounted) error = 'Feedback saved; history refresh failed: $e';
      }
    });
  }

  @override
  Widget build(BuildContext context) => page('Feedback / Rating', [
    StudentFormCard(
      children: [
        sectionTitle(context, 'How was your journey?'),
        Wrap(
          children: [
            for (int n = 1; n <= 5; n++)
              IconButton(
                tooltip: '$n ${n == 1 ? 'star' : 'stars'}',
                isSelected: rating >= n,
                onPressed: busy ? null : () => setState(() => rating = n),
                icon: Icon(
                  rating >= n ? Icons.star : Icons.star_border,
                  color: Colors.amber.shade800,
                ),
              ),
          ],
        ),
        Text('$rating out of 5'),
        DropdownButtonFormField<String>(
          initialValue: category,
          decoration: const InputDecoration(labelText: 'Feedback category'),
          items: [
            'Driver',
            'Bus',
            'Route',
            'Schedule',
            'Booking',
            'Tracking',
            'General',
          ].map((c) => DropdownMenuItem(value: c, child: Text(c))).toList(),
          onChanged: busy ? null : (v) => setState(() => category = v!),
        ),
        DropdownButtonFormField<String>(
          initialValue: target,
          decoration: const InputDecoration(labelText: 'Feedback about'),
          items: [
            'service',
            'bus',
            'trip',
            'route',
          ].map((c) => DropdownMenuItem(value: c, child: Text(c))).toList(),
          onChanged: busy
              ? null
              : (v) => setState(() {
                  target = v!;
                  reference.clear();
                }),
        ),
        if (target != 'service')
          TextField(
            controller: reference,
            enabled: !busy,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(labelText: '$target ID'),
          ),
        TextField(
          controller: comment,
          enabled: !busy,
          maxLength: 4800,
          minLines: 2,
          maxLines: 5,
          decoration: const InputDecoration(labelText: 'Comment (optional)'),
        ),
        FilledButton(
          onPressed: busy || loading || uncertain ? null : submit,
          child: const Text('Submit feedback'),
        ),
      ],
    ),
    sectionTitle(context, 'My feedback'),
    if (!loading && items.isEmpty)
      const StudentEmptyState(
        icon: Icons.star_border_rounded,
        title: 'No feedback found.',
        caption: 'Your shared experiences will appear here.',
      ),
    for (final item in items)
      Card(
        child: ListTile(
          leading: const Icon(Icons.star_rounded, color: Color(0xffb77c1c)),
          title: Text('${item['target']} · ${item['rating']}/5'),
          subtitle: Text(
            '${item['comment'] ?? ''}\n${displayTime(item['created_at'])}',
          ),
        ),
      ),
    StudentSurface(
      padding: const EdgeInsets.all(8),
      child: Row(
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
    ),
  ], reload: reload);
}
