import '../reminders/reminder_groups.dart';
import '../sync/models.dart';

enum ClaudePace { slow, onTrack, fast }

/// One plan limit: percent used and when it resets (null when unused).
class ClaudeLimit {
  const ClaudeLimit(this.used, this.resetsAt, this.window);

  final int used;
  final DateTime? resetsAt;

  /// Time from one reset to the next.
  final Duration window;

  /// Part of the window still to come at [t], 0 to 1.
  double timeLeftAt(DateTime t) => resetsAt == null
      ? 1
      : (resetsAt!.difference(t).inSeconds / window.inSeconds).clamp(0, 1);

  /// Percent used at the reset if use goes on as until [checkedAt]; null in
  /// the first tenth of the window, when it is too early to tell.
  double? projectedUse(DateTime checkedAt) {
    final passed = 1 - timeLeftAt(checkedAt);
    return passed < 0.1 ? null : used / passed;
  }

  /// Percent left at [now]. After the reset the last known use is gone.
  int leftAt(DateTime now) => isResetBy(now) ? 100 : (100 - used).clamp(0, 100);

  bool isResetBy(DateTime now) => resetsAt != null && !now.isBefore(resetsAt!);
}

/// Claude plan limits as last read by the laptop tool.
class ClaudeUsage {
  const ClaudeUsage({
    required this.session,
    required this.week,
    required this.checkedAt,
  });

  /// Inactive habit whose name carries the numbers (`cmd/tasks-vault/claude.go`).
  static const habitId = 'claude-usage';

  /// Holiday offer: use counts half until 3 January 2027, 4 pm US Pacific.
  static final doubledUntil = DateTime.utc(2027, 1, 4);

  static ClaudeUsage? fromHabits(Iterable<Habit> habits) {
    final habit = habits.where((h) => h.id == habitId).firstOrNull;
    final n = [...?habit?.name.split(' ').map(int.tryParse)].nonNulls.toList();
    if (habit == null || n.length != 4) return null;
    ClaudeLimit limit(int used, int reset, Duration window) => ClaudeLimit(
      used,
      reset == 0 ? null : DateTime.fromMillisecondsSinceEpoch(reset * 1000),
      window,
    );
    return ClaudeUsage(
      session: limit(n[0], n[1], const Duration(hours: 5)),
      week: limit(n[2], n[3], const Duration(days: 7)),
      checkedAt: DateTime.fromMillisecondsSinceEpoch(habit.updatedAt),
    );
  }

  /// 5-hour limit.
  final ClaudeLimit session;
  final ClaudeLimit week;
  final DateTime checkedAt;

  String title(DateTime now) =>
      'Claude: 5 h ${session.leftAt(now)}% left · '
      'week ${week.leftAt(now)}% left';

  String resets(DateTime now) =>
      '5 h ${resetText(session, now)} · week ${resetText(week, now)}';

  /// Null when it is too early to tell or the limit was reset since.
  ClaudePace? pace(ClaudeLimit limit, DateTime now) {
    final projected = limit.projectedUse(checkedAt);
    if (projected == null || limit.isResetBy(now)) return null;
    if (projected < 90) return ClaudePace.slow;
    return projected > 105 ? ClaudePace.fast : ClaudePace.onTrack;
  }

  /// A few words for the closed notification.
  String shortPace(ClaudeLimit limit, DateTime now) =>
      switch (pace(limit, now)) {
        ClaudePace.slow => '~${_leftOver(limit)}% may go unused',
        ClaudePace.onTrack => 'on track',
        ClaudePace.fast => _runsOut(limit, now),
        null => resetText(limit, now),
      };

  /// What the pace means and what would use the limit up.
  String? paceText(ClaudeLimit limit, DateTime now) {
    switch (pace(limit, now)) {
      case ClaudePace.slow:
        final left = limit.resetsAt!.difference(now);
        final perDay = left > const Duration(days: 1);
        final units = left.inMinutes / (perDay ? 24 * 60 : 60);
        final todo = units < 1
            ? 'Use ${limit.leftAt(now)}% before the reset'
            : 'Use ${(limit.leftAt(now) / units).round()}% '
                  '${perDay ? 'a day' : 'an hour'}';
        return 'Too slow: about ${_leftOver(limit)}% may go unused. '
            '$todo to finish it.';
      case ClaudePace.onTrack:
        return 'On track to use it all.';
      case ClaudePace.fast:
        final text = _runsOut(limit, now);
        return 'Fast: ${text == 'used up' ? text : '$text at this pace'}.';
      case null:
        return null;
    }
  }

  int _leftOver(ClaudeLimit limit) =>
      (100 - limit.projectedUse(checkedAt)!).round();

  String _runsOut(ClaudeLimit limit, DateTime now) {
    if (limit.used >= 100) return 'used up';
    final start = limit.resetsAt!.subtract(limit.window);
    final perPercent = checkedAt.difference(start) ~/ limit.used;
    return 'runs out ~${_when(start.add(perPercent * 100), now)}';
  }

  /// Whether to alert once that much of the week may go unused: in its last
  /// day, unless [alertedReset] was this same reset (read again, it can differ
  /// by a minute).
  bool shouldAlert(DateTime now, DateTime? alertedReset) {
    final reset = week.resetsAt;
    if (reset == null || pace(week, now) != ClaudePace.slow) return false;
    const day = Duration(days: 1);
    return reset.difference(now) <= day &&
        _leftOver(week) > 20 &&
        (alertedReset == null || reset.difference(alertedReset).abs() > day);
  }

  String shortPaces(DateTime now) =>
      '5 h ${shortPace(session, now)} · week ${shortPace(week, now)}';

  /// Everything, for the opened notification.
  String details(DateTime now) => [
    for (final (name, limit) in [('5 h', session), ('Week', week)])
      if (paceText(limit, now) case final text?) '$name: $text',
    resets(now),
    footer(now),
  ].join('\n');

  /// Everything the Android widget shows, ready to draw.
  Map<String, dynamic> widgetJson(DateTime now) => {
    'limits': [
      for (final (name, limit) in [('5 hours', session), ('Week', week)])
        {
          'name': name,
          'left': limit.leftAt(now),
          'pace': pace(limit, now)?.name,
          'reset': resetText(limit, now),
          'hint': pace(limit, now) == null ? null : shortPace(limit, now),
        },
    ],
    'footer': footer(now),
  };

  static String resetText(ClaudeLimit limit, DateTime now) {
    final at = limit.resetsAt;
    if (at == null) return 'not started';
    return '${limit.isResetBy(now) ? 'was reset' : 'resets'} '
        '${_when(at, now)}';
  }

  String footer(DateTime now) => [
    if (now.isBefore(doubledUntil))
      '2x limits until ${_when(doubledUntil.toLocal(), now)}',
    'checked ${_when(checkedAt, now)}',
  ].join(' · ');

  /// `22:30` today, else `Sat 2 Jan 12:30`.
  static String _when(DateTime t, DateTime now) {
    const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    final time =
        '${t.hour.toString().padLeft(2, '0')}:'
        '${t.minute.toString().padLeft(2, '0')}';
    if (formatIsoDate(t) == formatIsoDate(now)) return time;
    return '${days[t.weekday - 1]} ${t.day} ${months[t.month - 1]} $time';
  }
}

/// How much of the weekly limit was used in each finished week.
class ClaudeWeeks {
  const ClaudeWeeks(this.finished);

  /// Entries dated by the day the week was reset, value = percent used
  /// (`cmd/tasks-vault/claude.go`).
  static const habitId = 'claude-week';

  /// The last [max] finished weeks; the running one is in [current].
  factory ClaudeWeeks.from(
    Iterable<HabitEntry> entries,
    ClaudeUsage? current,
    DateTime now, {
    int max = 8,
  }) {
    final today = formatIsoDate(now);
    final reset = current?.week.resetsAt;
    final endsLaterToday =
        reset != null && reset.isAfter(now) && formatIsoDate(reset) == today;
    final weeks = [
      for (final e in entries)
        if (e.habitId == habitId &&
            (e.date.compareTo(today) < 0 || e.date == today && !endsLaterToday))
          if ((DateTime.tryParse(e.date), int.tryParse(e.value)) case (
            final day?,
            final used?,
          ))
            (resetDay: day, used: used.clamp(0, 100)),
    ]..sort((a, b) => b.resetDay.compareTo(a.resetDay));
    return ClaudeWeeks(weeks.take(max).toList());
  }

  /// Newest first.
  final List<({DateTime resetDay, int used})> finished;

  /// Average percent used; null before the first week is over.
  int? get averageUsed => finished.isEmpty
      ? null
      : (finished.fold(0, (sum, w) => sum + w.used) / finished.length).round();
}
