/// Pure-Dart domain models matching the Tasks sync protocol.
class Reminder {
  const Reminder({
    required this.id,
    required this.title,
    this.notes = '',
    this.dueDate,
    this.remindTime,
    this.completedAt,
    this.someday = false,
    this.deleted = false,
    required this.updatedAt,
    this.rev = 0,
    this.dirty = false,
  });

  final String id;
  final String title;
  final String notes;
  final String? dueDate;
  final String? remindTime;
  final int? completedAt;
  final bool someday;
  final bool deleted;
  final int updatedAt;
  final int rev;
  final bool dirty;

  Reminder copyWith({
    String? title,
    String? notes,
    String? dueDate,
    bool clearDueDate = false,
    String? remindTime,
    bool clearRemindTime = false,
    int? completedAt,
    bool clearCompletedAt = false,
    bool? someday,
    bool? deleted,
    int? updatedAt,
    int? rev,
    bool? dirty,
  }) {
    return Reminder(
      id: id,
      title: title ?? this.title,
      notes: notes ?? this.notes,
      dueDate: clearDueDate ? null : (dueDate ?? this.dueDate),
      remindTime: clearRemindTime ? null : (remindTime ?? this.remindTime),
      completedAt: clearCompletedAt ? null : (completedAt ?? this.completedAt),
      someday: someday ?? this.someday,
      deleted: deleted ?? this.deleted,
      updatedAt: updatedAt ?? this.updatedAt,
      rev: rev ?? this.rev,
      dirty: dirty ?? this.dirty,
    );
  }

  Map<String, dynamic> toSyncJson() => {
    'id': id,
    'title': title,
    'notes': notes,
    'due_date': dueDate,
    'remind_time': remindTime,
    'completed_at': completedAt,
    'someday': someday,
    'deleted': deleted,
    'updated_at': updatedAt,
  };

  factory Reminder.fromSyncJson(Map<String, dynamic> json) {
    return Reminder(
      id: json['id'] as String,
      title: json['title'] as String,
      notes: (json['notes'] as String?) ?? '',
      dueDate: json['due_date'] as String?,
      remindTime: json['remind_time'] as String?,
      completedAt: (json['completed_at'] as num?)?.toInt(),
      someday: (json['someday'] as bool?) ?? false,
      deleted: (json['deleted'] as bool?) ?? false,
      updatedAt: (json['updated_at'] as num).toInt(),
      rev: (json['rev'] as num?)?.toInt() ?? 0,
      dirty: false,
    );
  }
}

/// Habit definition owned by the vault client.
class Habit {
  const Habit({
    required this.id,
    required this.name,
    required this.kind,
    required this.position,
    this.skipWeekdays = const [],
    this.active = true,
    this.shortLabel,
    required this.updatedAt,
    this.rev = 0,
  });

  final String id;
  final String name;
  final String kind; // 'check' | 'number'
  final int position;
  final List<String> skipWeekdays;
  final bool active;
  final String? shortLabel;
  final int updatedAt;
  final int rev;

  String get effectiveShortLabel {
    if (shortLabel != null && shortLabel!.trim().isNotEmpty) {
      return shortLabel!.trim();
    }
    return defaultHabitShortLabel(name);
  }

  factory Habit.fromSyncJson(Map<String, dynamic> json) {
    return Habit(
      id: json['id'] as String,
      name: json['name'] as String,
      kind: json['kind'] as String,
      position: (json['position'] as num).toInt(),
      skipWeekdays:
          (json['skip_weekdays'] as List<dynamic>?)
              ?.map((e) => e as String)
              .toList() ??
          const [],
      active: (json['active'] as bool?) ?? true,
      updatedAt: (json['updated_at'] as num).toInt(),
      rev: (json['rev'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Daily value recorded for a habit.
class HabitEntry {
  const HabitEntry({
    required this.date,
    required this.habitId,
    required this.value,
    required this.updatedAt,
    this.rev = 0,
    this.dirty = false,
  });

  final String date;
  final String habitId;
  final String value;
  final int updatedAt;
  final int rev;
  final bool dirty;

  HabitEntry copyWith({String? value, int? updatedAt, int? rev, bool? dirty}) {
    return HabitEntry(
      date: date,
      habitId: habitId,
      value: value ?? this.value,
      updatedAt: updatedAt ?? this.updatedAt,
      rev: rev ?? this.rev,
      dirty: dirty ?? this.dirty,
    );
  }

  Map<String, dynamic> toSyncJson() => {
    'date': date,
    'habit_id': habitId,
    'value': value,
    'updated_at': updatedAt,
  };

  factory HabitEntry.fromSyncJson(Map<String, dynamic> json) {
    return HabitEntry(
      date: json['date'] as String,
      habitId: json['habit_id'] as String,
      value: json['value'] as String,
      updatedAt: (json['updated_at'] as num).toInt(),
      rev: (json['rev'] as num?)?.toInt() ?? 0,
      dirty: false,
    );
  }
}

/// Daily voice/text journal or good-thing entry.
class JournalEntry {
  const JournalEntry({
    required this.id,
    required this.kind,
    required this.date,
    required this.createdAt,
    this.text = '',
    this.audioId,
    this.audioSeconds,
    this.transcriptStatus = 'none',
    this.deleted = false,
    required this.updatedAt,
    this.rev = 0,
    this.dirty = false,
  });

  final String id;
  final String kind; // 'journal' | 'good_thing'
  final String date;
  final int createdAt;
  final String text;
  final String? audioId;
  final int? audioSeconds;
  final String transcriptStatus; // 'none' | 'pending' | 'done' | 'failed'
  final bool deleted;
  final int updatedAt;
  final int rev;
  final bool dirty;

  JournalEntry copyWith({
    String? text,
    String? transcriptStatus,
    bool? deleted,
    int? updatedAt,
    int? rev,
    bool? dirty,
  }) {
    return JournalEntry(
      id: id,
      kind: kind,
      date: date,
      createdAt: createdAt,
      text: text ?? this.text,
      audioId: audioId,
      audioSeconds: audioSeconds,
      transcriptStatus: transcriptStatus ?? this.transcriptStatus,
      deleted: deleted ?? this.deleted,
      updatedAt: updatedAt ?? this.updatedAt,
      rev: rev ?? this.rev,
      dirty: dirty ?? this.dirty,
    );
  }

  Map<String, dynamic> toSyncJson() => {
    'id': id,
    'kind': kind,
    'date': date,
    'created_at': createdAt,
    'text': text,
    'audio_id': audioId,
    'audio_seconds': audioSeconds,
    'transcript_status': transcriptStatus,
    'deleted': deleted,
    'updated_at': updatedAt,
  };

  factory JournalEntry.fromSyncJson(Map<String, dynamic> json) {
    return JournalEntry(
      id: json['id'] as String,
      kind: json['kind'] as String,
      date: json['date'] as String,
      createdAt: (json['created_at'] as num).toInt(),
      text: (json['text'] as String?) ?? '',
      audioId: json['audio_id'] as String?,
      audioSeconds: (json['audio_seconds'] as num?)?.toInt(),
      transcriptStatus: (json['transcript_status'] as String?) ?? 'none',
      deleted: (json['deleted'] as bool?) ?? false,
      updatedAt: (json['updated_at'] as num).toInt(),
      rev: (json['rev'] as num?)?.toInt() ?? 0,
      dirty: false,
    );
  }
}

/// Payload returned by POST /api/v1/sync.
class SyncResponse {
  const SyncResponse({
    required this.cursor,
    this.fullResync = false,
    this.reminders = const [],
    this.habits = const [],
    this.habitEntries = const [],
    this.journalEntries = const [],
  });

  final int cursor;
  final bool fullResync;
  final List<Reminder> reminders;
  final List<Habit> habits;
  final List<HabitEntry> habitEntries;
  final List<JournalEntry> journalEntries;

  factory SyncResponse.fromJson(Map<String, dynamic> json) {
    return SyncResponse(
      cursor: (json['cursor'] as num).toInt(),
      fullResync: (json['full_resync'] as bool?) ?? false,
      reminders:
          (json['reminders'] as List<dynamic>?)
              ?.map((e) => Reminder.fromSyncJson(e as Map<String, dynamic>))
              .toList() ??
          const [],
      habits:
          (json['habits'] as List<dynamic>?)
              ?.map((e) => Habit.fromSyncJson(e as Map<String, dynamic>))
              .toList() ??
          const [],
      habitEntries:
          (json['habit_entries'] as List<dynamic>?)
              ?.map((e) => HabitEntry.fromSyncJson(e as Map<String, dynamic>))
              .toList() ??
          const [],
      journalEntries:
          (json['journal_entries'] as List<dynamic>?)
              ?.map((e) => JournalEntry.fromSyncJson(e as Map<String, dynamic>))
              .toList() ??
          const [],
    );
  }
}

/// Derives a compact 1-2 character widget label from a habit name.
String defaultHabitShortLabel(String name) {
  final tokens = name
      .split(RegExp(r'[\s/]+'))
      .where((t) => t.isNotEmpty && RegExp(r'^[A-Za-z]').hasMatch(t))
      .toList();
  if (tokens.isEmpty) return '?';
  final first = tokens.first;
  if (first.length == 2 && first == first.toUpperCase()) {
    return first;
  }
  final multi = tokens.where((t) => t.length >= 2).toList();
  final chosen = multi.isNotEmpty ? multi : tokens;
  if (chosen.length >= 2) {
    return '${chosen[0][0]}${chosen[1][0]}'.toUpperCase();
  }
  return chosen[0][0].toUpperCase();
}

/// Gives every active habit a widget mark that is unique among them.
///
/// Marks the user set are kept as they are. Default marks that would clash
/// with another mark use more letters of the name instead ("Wa", "Wr").
Map<String, String> assignShortLabels(List<Habit> habits) {
  final active = habits.where((h) => h.active).toList()
    ..sort((a, b) => a.position.compareTo(b.position));
  final out = <String, String>{};
  final used = <String>{};

  bool hasUserMark(Habit h) => h.shortLabel?.trim().isNotEmpty ?? false;

  for (final h in active.where(hasUserMark)) {
    final mark = h.shortLabel!.trim();
    out[h.id] = mark;
    used.add(mark.toUpperCase());
  }

  final defaults = <String, String>{
    for (final h in active.where((h) => !hasUserMark(h)))
      h.id: defaultHabitShortLabel(h.name),
  };
  final defaultCount = <String, int>{};
  for (final mark in defaults.values) {
    defaultCount[mark.toUpperCase()] =
        (defaultCount[mark.toUpperCase()] ?? 0) + 1;
  }

  for (final h in active.where((h) => !hasUserMark(h))) {
    final base = defaults[h.id]!;
    final key = base.toUpperCase();
    if (defaultCount[key] == 1 && !used.contains(key)) {
      out[h.id] = base;
      used.add(key);
      continue;
    }
    String? chosen;
    for (final candidate in _longerMarks(h.name)) {
      if (!used.contains(candidate.toUpperCase())) {
        chosen = candidate;
        break;
      }
    }
    if (chosen == null) {
      var i = 2;
      while (used.contains('$key$i')) {
        i++;
      }
      chosen = '$base$i';
    }
    out[h.id] = chosen;
    used.add(chosen.toUpperCase());
  }
  return out;
}

/// "Walking" -> ["Wa", "Wal", "Walk"].
List<String> _longerMarks(String name) {
  final word = name
      .split(RegExp(r'[\s/]+'))
      .firstWhere((t) => RegExp(r'^[A-Za-z]').hasMatch(t), orElse: () => '');
  return [
    for (var n = 2; n <= 4 && n <= word.length; n++)
      word[0].toUpperCase() + word.substring(1, n).toLowerCase(),
  ];
}

/// Text under a widget habit circle: the name when it is short, else its
/// first word; empty rather than repeating what the circle already shows.
String widgetHabitCaption(String name, String circleText) {
  const maxChars = 7;
  final trimmed = name.trim();
  var caption = '';
  if (trimmed.length <= maxChars) {
    caption = trimmed;
  } else {
    final first = trimmed.split(RegExp(r'[\s/]+')).first;
    if (first.length <= maxChars) caption = first;
  }
  if (caption.toUpperCase() == circleText.trim().toUpperCase()) return '';
  return caption;
}
