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
  });

  final Reminder reminder;
  final String todayStr;
  final VoidCallback onToggleComplete;
  final VoidCallback onTap;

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

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 52),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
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
                    color: isOverdue
                        ? scheme.errorContainer
                        : scheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    badgeText,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: isOverdue
                          ? scheme.onErrorContainer
                          : scheme.onSurfaceVariant,
                    ),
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
    return reminder.dueDate;
  }
}
