import 'package:flutter/material.dart';

import '../core/categories.dart';

void showSnack(BuildContext context, String message) {
  final m = ScaffoldMessenger.of(context);
  m.hideCurrentSnackBar();
  m.showSnackBar(SnackBar(content: Text(message)));
}

Color positiveColor(BuildContext c) => Theme.of(c).brightness == Brightness.dark
    ? Colors.greenAccent.shade200
    : Colors.green.shade700;

Color negativeColor(BuildContext c) => Theme.of(c).colorScheme.error;

String initials(String name) {
  final parts = name
      .trim()
      .split(RegExp(r'\s+'))
      .where((p) => p.isNotEmpty)
      .toList();
  if (parts.isEmpty) return '?';
  if (parts.length == 1) return parts.first.substring(0, 1).toUpperCase();
  return (parts.first.substring(0, 1) + parts.last.substring(0, 1))
      .toUpperCase();
}

class CategoryAvatar extends StatelessWidget {
  const CategoryAvatar(this.categoryId, {super.key, this.dimmed = false});
  final String categoryId;
  final bool dimmed;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return CircleAvatar(
      backgroundColor: dimmed
          ? cs.surfaceContainerHighest
          : cs.secondaryContainer,
      child: Icon(
        Categories.byId(categoryId).icon,
        color: dimmed ? cs.outline : cs.onSecondaryContainer,
      ),
    );
  }
}

/// Small cloud icon: this item is saved on the device but not yet synced.
class PendingBadge extends StatelessWidget {
  const PendingBadge({super.key});

  @override
  Widget build(BuildContext context) => Tooltip(
    message: 'Saved on this device, syncing when online',
    child: Icon(
      Icons.cloud_upload_outlined,
      size: 16,
      color: Theme.of(context).colorScheme.outline,
    ),
  );
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(text, style: Theme.of(context).textTheme.titleMedium),
  );
}

class EmptyNote extends StatelessWidget {
  const EmptyNote(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 24),
    child: Center(
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: TextStyle(color: Theme.of(context).colorScheme.outline),
      ),
    ),
  );
}
