import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/sync/models.dart';

/// Displays a single reminder row with checkbox, title, and due/time badge.
class ReminderTile extends StatelessWidget {
  const ReminderTile({
    required this.reminder,
    required this.todayStr,
    required this.onToggleComplete,
    required this.onTap,
    super.key,
    this.showDueDate = true,
  });

  final Reminder reminder;
  final String todayStr;
  final VoidCallback onToggleComplete;
  final VoidCallback onTap;

  /// False where a date header above already names the due date.
  final bool showDueDate;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDone = reminder.completedAt != null;
    final isOverdue =
        !isDone &&
        reminder.dueDate != null &&
        reminder.dueDate!.compareTo(todayStr) < 0;

    final badgeText = _formatBadge(isOverdue);
    final hasTime = !isOverdue && reminder.remindTime != null;
    final Color badgeBg;
    final Color badgeFg;
    if (isOverdue) {
      badgeBg = scheme.errorContainer;
      badgeFg = scheme.onErrorContainer;
    } else if (hasTime) {
      badgeBg = scheme.tertiaryContainer;
      badgeFg = scheme.onTertiaryContainer;
    } else {
      badgeBg = scheme.surfaceContainerHigh;
      badgeFg = scheme.onSurfaceVariant;
    }

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 56),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(4, 6, 14, 6),
          child: Row(
            children: [
              Semantics(
                label: isDone
                    ? 'Mark ${reminder.title} incomplete'
                    : 'Mark ${reminder.title} done',
                child: Checkbox(
                  value: isDone,
                  onChanged: (_) => onToggleComplete(),
                ),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  reminder.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    color: isDone ? scheme.onSurfaceVariant : scheme.onSurface,
                    decoration: isDone ? TextDecoration.lineThrough : null,
                  ),
                ),
              ),
              if (badgeText != null) ...[
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: badgeBg,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (hasTime) ...[
                        Icon(Icons.schedule_rounded, size: 13, color: badgeFg),
                        const SizedBox(width: 4),
                      ],
                      Text(
                        badgeText,
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: badgeFg,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  String? _formatBadge(bool isOverdue) {
    if (isOverdue) return 'Overdue';
    if (reminder.remindTime != null) return reminder.remindTime;
    if (reminder.dueDate == todayStr) return 'Today';
    if (!showDueDate || reminder.dueDate == null) return null;
    final parsed = DateTime.tryParse(reminder.dueDate!);
    return parsed == null
        ? reminder.dueDate
        : DateFormat('d MMM').format(parsed);
  }
}

/// Card holding reminder rows separated by inset dividers.
class ReminderCard extends StatelessWidget {
  const ReminderCard({required this.children, super.key});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Column(
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) const Divider(indent: 56),
            children[i],
          ],
        ],
      ),
    );
  }
}
