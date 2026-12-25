import '../habits/habit_progress.dart';
import '../reminders/reminder_groups.dart';
import '../sync/models.dart';
import '../wake/wake_rules.dart';

/// Habit item serialized into the home-screen widget snapshot.
class WidgetHabitItem {
  const WidgetHabitItem({
    required this.id,
    required this.name,
    required this.shortLabel,
    required this.caption,
    required this.kind,
    required this.done,
    required this.skipped,
    required this.displayValue,
  });

  final String id;
  final String name;
  final String shortLabel;
  final String caption;
  final String kind;
  final bool done;
  final bool skipped;
  final String displayValue;

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'short': shortLabel,
    'caption': caption,
    'kind': kind,
    'done': done,
    'skipped': skipped,
    'display_value': displayValue,
  };
}

/// Reminder item serialized into the home-screen widget snapshot.
class WidgetReminderItem {
  const WidgetReminderItem({
    required this.id,
    required this.title,
    required this.badge,
    required this.overdue,
  });

  final String id;
  final String title;
  final String badge;
  final bool overdue;

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'badge': badge,
    'overdue': overdue,
  };
}

/// Full widget snapshot read by the Android and iPhone widgets.
class WidgetSnapshot {
  const WidgetSnapshot({
    required this.configured,
    required this.dateLabel,
    required this.habitsDone,
    required this.habitsTotal,
    required this.allHabitsDone,
    required this.leftCount,
    required this.overdueCount,
    required this.summaryLabel,
    this.staleLabel,
    required this.habits,
    required this.reminders,
    this.showWakeButton = false,
    this.voiceNotes = true,
    this.wakeHabitId,
  });

  final bool configured;
  final String dateLabel;
  final int habitsDone;
  final int habitsTotal;
  final bool allHabitsDone;
  final int leftCount;
  final int overdueCount;
  final String summaryLabel;
  final String? staleLabel;
  final List<WidgetHabitItem> habits;
  final List<WidgetReminderItem> reminders;
  final bool showWakeButton;
  final bool voiceNotes;
  final String? wakeHabitId;

  Map<String, dynamic> toJson() => {
    'configured': configured,
    'date_label': dateLabel,
    'habits_done': habitsDone,
    'habits_total': habitsTotal,
    'all_habits_done': allHabitsDone,
    'left_count': leftCount,
    'overdue_count': overdueCount,
    'summary_label': summaryLabel,
    'stale_label': staleLabel,
    'show_wake_button': showWakeButton,
    'voice_notes': voiceNotes,
    'wake_habit_id': wakeHabitId,
    'habits': [for (final h in habits) h.toJson()],
    'reminders': [for (final r in reminders) r.toJson()],
  };
}

const _weekdayNames = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];

const _weekdayShort = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const _weekdayCodes = ['MON', 'TUE', 'WED', 'THU', 'FRI', 'SAT', 'SUN'];

const _monthShort = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// Moments the iPhone widget has to change without the app running: now, the
/// next midnights, and the start and end of each "I'm up" window.
///
/// shortcut: covers [days] days, raise it if the app stays closed for longer.
List<DateTime> widgetTimelineTimes({
  required DateTime now,
  required String Function(DateTime day) goalFor,
  required int graceMinutes,
  int days = 3,
}) {
  final times = <DateTime>{now};
  for (var i = 0; i < days; i++) {
    final day = DateTime(now.year, now.month, now.day + i);
    final (start, end) = widgetWakeWindow(
      day: day,
      goalTime: goalFor(day),
      graceMinutes: graceMinutes,
    );
    times.addAll([day, start, end].where((t) => t.isAfter(now)));
  }
  return times.toList()..sort();
}

/// Builds a [WidgetSnapshot] from local reminders, habits, and sync state.
WidgetSnapshot buildWidgetSnapshot({
  required DateTime now,
  required bool configured,
  required List<Reminder> reminders,
  required List<Habit> habits,
  required List<HabitEntry> entries,
  int? lastSyncAtMs,
  bool wakeEnabled = false,
  String? wakeHabitId,
  String wakeGoalTime = '06:30',
  int wakeGraceMinutes = 15,
  bool voiceNotes = true,
}) {
  final today = DateTime(now.year, now.month, now.day);
  final todayStr = formatIsoDate(today);
  final tomorrowStr = formatIsoDate(today.add(const Duration(days: 1)));
  final tomorrowShort =
      _weekdayShort[today.add(const Duration(days: 1)).weekday - 1];
  final todayCode = _weekdayCodes[today.weekday - 1];

  final dateLabel =
      '${_weekdayNames[today.weekday - 1]}, ${today.day} ${_monthShort[today.month - 1]}';

  final entryByHabit = <String, String>{
    for (final e in entries)
      if (e.date == todayStr) e.habitId: e.value,
  };

  final activeHabits = habits.where((h) => h.active).toList()
    ..sort((a, b) => a.position.compareTo(b.position));

  final marks = assignShortLabels(activeHabits);
  final habitItems = <WidgetHabitItem>[];
  final progress = countHabitProgress(
    habits: activeHabits,
    valueByHabit: entryByHabit,
    weekdayCode: todayCode,
  );
  final habitsDone = progress.done;
  final habitsTargetTotal = progress.total;

  for (final h in activeHabits) {
    final val = entryByHabit[h.id] ?? '';
    final skipped = h.skipWeekdays.contains(todayCode);
    final done = isHabitValueDone(h.kind, val);

    final displayValue = h.kind == 'number'
        ? (val.isNotEmpty ? _compactWeight(val) : 'kg')
        : (skipped && !done ? '–' : marks[h.id]!);

    habitItems.add(
      WidgetHabitItem(
        id: h.id,
        name: h.name,
        shortLabel: marks[h.id]!,
        caption: widgetHabitCaption(h.name, marks[h.id]!),
        kind: h.kind,
        done: done,
        skipped: skipped,
        displayValue: displayValue,
      ),
    );
  }

  final allHabitsDone =
      habitsTargetTotal > 0 && habitsDone >= habitsTargetTotal;

  final grouped = groupReminders(reminders, now);
  final widgetReminders = <WidgetReminderItem>[];

  for (final r in grouped.overdue) {
    widgetReminders.add(
      WidgetReminderItem(
        id: r.id,
        title: r.title,
        badge: 'Overdue',
        overdue: true,
      ),
    );
  }
  for (final r in grouped.today) {
    widgetReminders.add(
      WidgetReminderItem(
        id: r.id,
        title: r.title,
        badge: r.remindTime ?? 'Today',
        overdue: false,
      ),
    );
  }
  for (final r in grouped.noDate) {
    widgetReminders.add(
      WidgetReminderItem(
        id: r.id,
        title: r.title,
        badge: 'No date',
        overdue: false,
      ),
    );
  }
  for (final r in grouped.upcoming) {
    if (r.dueDate == tomorrowStr) {
      widgetReminders.add(
        WidgetReminderItem(
          id: r.id,
          title: r.title,
          badge: tomorrowShort,
          overdue: false,
        ),
      );
    }
  }

  final leftCount =
      grouped.overdue.length + grouped.today.length + grouped.noDate.length;
  final overdueCount = grouped.overdue.length;
  final summaryLabel = formatLeftSummary(
    leftCount: leftCount,
    overdueCount: overdueCount,
  );

  String? staleLabel;
  if (lastSyncAtMs != null) {
    final diff = now.millisecondsSinceEpoch - lastSyncAtMs;
    final days = diff ~/ const Duration(days: 1).inMilliseconds;
    if (days >= 1) {
      staleLabel = 'Synced ${formatCount(days, 'day', 'days')} ago';
    }
  }

  final wakeActive = isWakeFeatureActive(
    enabled: wakeEnabled,
    wakeHabitId: wakeHabitId,
    habits: activeHabits,
  );
  final wakeDone = wakeActive && (entryByHabit[wakeHabitId!] ?? '') == 'x';
  final showWakeButton =
      wakeActive &&
      isWidgetWakeWindow(
        now: now,
        goalTime: wakeGoalTime,
        graceMinutes: wakeGraceMinutes,
        wakeDone: wakeDone,
      );

  return WidgetSnapshot(
    configured: configured,
    dateLabel: dateLabel,
    habitsDone: habitsDone,
    habitsTotal: habitsTargetTotal,
    allHabitsDone: allHabitsDone,
    leftCount: leftCount,
    overdueCount: overdueCount,
    summaryLabel: summaryLabel,
    staleLabel: staleLabel,
    habits: habitItems,
    reminders: widgetReminders,
    showWakeButton: showWakeButton,
    voiceNotes: voiceNotes,
    wakeHabitId: wakeActive ? wakeHabitId : null,
  );
}

String _compactWeight(String raw) {
  final v = double.tryParse(raw);
  if (v == null) return raw;
  return v.toStringAsFixed(1);
}
