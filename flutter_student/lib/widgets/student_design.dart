// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../theme/student_theme.dart';

class StudentSurface extends StatelessWidget {
  const StudentSurface({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(20),
  });
  final Widget child;
  final EdgeInsetsGeometry padding;
  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.symmetric(vertical: 8),
    padding: padding,
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(22),
      border: Border.all(color: StudentColors.border),
    ),
    child: child,
  );
}

class StudentSection extends StatelessWidget {
  const StudentSection(this.title, {super.key, this.caption});
  final String title;
  final String? caption;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 24, bottom: 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: Theme.of(context).textTheme.titleLarge),
        if (caption != null) ...[const SizedBox(height: 4), Text(caption!)],
      ],
    ),
  );
}

class StudentNotice extends StatelessWidget {
  const StudentNotice(
    this.message, {
    super.key,
    this.error = false,
    this.icon = Icons.info_outline,
  });
  final String message;
  final bool error;
  final IconData icon;
  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.symmetric(vertical: 8),
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: error ? const Color(0xffffeeee) : const Color(0xffeaf0ff),
      borderRadius: BorderRadius.circular(14),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          icon,
          size: 20,
          color: error
              ? Theme.of(context).colorScheme.error
              : StudentColors.blue,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            message,
            style: TextStyle(
              color: error
                  ? Theme.of(context).colorScheme.error
                  : StudentColors.navy,
              height: 1.5,
            ),
          ),
        ),
      ],
    ),
  );
}

class StudentShortcut extends StatelessWidget {
  const StudentShortcut({
    super.key,
    required this.title,
    required this.icon,
    required this.onTap,
    this.caption,
    this.accent = StudentColors.blue,
  });
  final String title;
  final String? caption;
  final IconData icon;
  final VoidCallback onTap;
  final Color accent;
  @override
  Widget build(BuildContext context) => Material(
    color: Colors.white,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(18),
      side: const BorderSide(color: StudentColors.border),
    ),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: accent.withValues(alpha: .09),
                borderRadius: BorderRadius.circular(13),
              ),
              child: Icon(icon, color: accent, size: 24),
            ),
            const SizedBox(height: 14),
            Text(
              title,
              style: Theme.of(context).textTheme.titleMedium
                  ?.copyWith(fontSize: 14),
            ),
            if (caption != null) ...[
              const SizedBox(height: 4),
              Text(caption!, style: const TextStyle(fontSize: 12)),
            ],
          ],
        ),
      ),
    ),
  );
}

class ShortcutGrid extends StatelessWidget {
  const ShortcutGrid({super.key, required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (_, constraints) {
      final columns = constraints.maxWidth >= 600 ? 3 : 2;
      final width = (constraints.maxWidth - (columns - 1) * 12) / columns;
      return Wrap(
        spacing: 12,
        runSpacing: 12,
        children: [
          for (final child in children) SizedBox(width: width, child: child),
        ],
      );
    },
  );
}

class JourneySteps extends StatelessWidget {
  const JourneySteps({super.key, required this.current});
  final int current;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 16),
    child: Row(
      children: [
        for (int index = 0; index < 3; index++) ...[
          if (index > 0)
            const Expanded(child: Divider(indent: 8, endIndent: 8)),
          Flexible(
            flex: 2,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircleAvatar(
                  radius: 12,
                  backgroundColor: index <= current
                      ? StudentColors.blue
                      : StudentColors.border,
                  child: Text(
                    '${index + 1}',
                    style: TextStyle(
                      fontSize: 11,
                      color: index <= current
                          ? Colors.white
                          : StudentColors.muted,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    ['Trip', 'Seat', 'Review'][index],
                    style: TextStyle(
                      fontSize: 12,
                      color: index <= current
                          ? StudentColors.ink
                          : StudentColors.muted,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    ),
  );
}

class FeatureIntro extends StatelessWidget {
  const FeatureIntro({
    super.key,
    required this.icon,
    required this.title,
    required this.caption,
    this.accent = StudentColors.blue,
  });
  final IconData icon;
  final String title, caption;
  final Color accent;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 8, bottom: 12),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: accent.withValues(alpha: .09),
            borderRadius: BorderRadius.circular(18),
          ),
          child: Icon(icon, size: 28, color: accent),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 5),
              Text(caption),
            ],
          ),
        ),
      ],
    ),
  );
}

class StudentFormCard extends StatelessWidget {
  const StudentFormCard({super.key, required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => StudentSurface(
    padding: const EdgeInsets.all(18),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (int i = 0; i < children.length; i++) ...[
          if (i > 0) const SizedBox(height: 14),
          children[i],
        ],
      ],
    ),
  );
}

class StudentStatus extends StatelessWidget {
  const StudentStatus(this.label, {super.key});
  final String label;
  @override
  Widget build(BuildContext context) {
    final status = label.toLowerCase().replaceAll('_', ' ');
    final color = switch (status) {
      'verified' ||
      'resolved' ||
      'published route' ||
      'saved' => StudentColors.teal,
      'pending' ||
      'profile incomplete' ||
      'requires verification' => const Color(0xff936117),
      'rejected' || 'cancelled' => const Color(0xffb3415c),
      'read' => StudentColors.muted,
      _ => StudentColors.blue,
    };
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: color.withValues(alpha: .09),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: color,
            fontSize: 12,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}

class StudentEmptyState extends StatelessWidget {
  const StudentEmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.caption,
  });
  final IconData icon;
  final String title, caption;
  @override
  Widget build(BuildContext context) => StudentSurface(
    child: Column(
      children: [
        Container(
          padding: const EdgeInsets.all(15),
          decoration: BoxDecoration(
            color: StudentColors.background,
            borderRadius: BorderRadius.circular(18),
          ),
          child: Icon(icon, size: 32, color: StudentColors.muted),
        ),
        const SizedBox(height: 14),
        Text(
          title,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 6),
        Text(caption, textAlign: TextAlign.center),
      ],
    ),
  );
}
