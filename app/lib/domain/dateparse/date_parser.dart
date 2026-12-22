/// Result of parsing a natural-language reminder string.
class ParseResult {
  const ParseResult({
    required this.title,
    this.dueDate,
    this.remindTime,
    this.someday = false,
    this.matchStart,
    this.matchEnd,
  });

  final String title;
  final String? dueDate;
  final String? remindTime;
  final bool someday;
  final int? matchStart;
  final int? matchEnd;
}

class _Span {
  const _Span(this.start, this.end);
  final int start;
  final int end;
}

class _DateMatch {
  const _DateMatch(this.date, this.span, {this.impliedTime});
  final DateTime date;
  final _Span span;
  final String? impliedTime;
}

class _TimeMatch {
  const _TimeMatch(this.hour, this.minute, this.span);
  final int hour;
  final int minute;
  final _Span span;
}

const Set<String> _fullWeekdays = {
  'monday',
  'tuesday',
  'wednesday',
  'thursday',
  'friday',
  'saturday',
  'sunday',
};

const Map<String, int> _weekdays = {
  'monday': DateTime.monday,
  'mon': DateTime.monday,
  'tuesday': DateTime.tuesday,
  'tue': DateTime.tuesday,
  'tues': DateTime.tuesday,
  'wednesday': DateTime.wednesday,
  'wed': DateTime.wednesday,
  'thursday': DateTime.thursday,
  'thu': DateTime.thursday,
  'thur': DateTime.thursday,
  'thurs': DateTime.thursday,
  'friday': DateTime.friday,
  'fri': DateTime.friday,
  'saturday': DateTime.saturday,
  'sat': DateTime.saturday,
  'sunday': DateTime.sunday,
  'sun': DateTime.sunday,
};

const Map<String, int> _months = {
  'jan': 1,
  'january': 1,
  'feb': 2,
  'february': 2,
  'mar': 3,
  'march': 3,
  'apr': 4,
  'april': 4,
  'may': 5,
  'jun': 6,
  'june': 6,
  'jul': 7,
  'july': 7,
  'aug': 8,
  'august': 8,
  'sep': 9,
  'sept': 9,
  'september': 9,
  'oct': 10,
  'october': 10,
  'nov': 11,
  'november': 11,
  'dec': 12,
  'december': 12,
};

const Map<String, (int, int)> _timeWords = {
  'morning': (9, 0),
  'afternoon': (14, 0),
  'evening': (18, 0),
  'night': (21, 0),
};

final _reToday = RegExp(r'\btoday\b', caseSensitive: false);
final _reTonight = RegExp(r'\btonight\b', caseSensitive: false);
final _reDayAfter = RegExp(r'\bday\s+after\s+tomorrow\b', caseSensitive: false);
final _reTomorrow = RegExp(r'\b(?:tomorrow|tmrw|tmr)\b', caseSensitive: false);
final _reInTimeSpan = RegExp(
  r'\bin\s+(half\s+an\s+hour|(?:a|an|\d+)\s+(?:minutes?|mins?|hours?|hrs?))\b',
  caseSensitive: false,
);
final _reInRelative = RegExp(
  r'\bin\s+(a|an|\d+)\s+(days?|weeks?|months?|years?)\b',
  caseSensitive: false,
);
final _reNextWeek = RegExp(r'\bnext\s+week\b', caseSensitive: false);
final _reNextMonth = RegExp(r'\bnext\s+month\b', caseSensitive: false);
final _reWeekend = RegExp(r'\b(?:this\s+)?weekend\b', caseSensitive: false);
final _reWeekday = RegExp(
  r'\b(?:(this|next)\s+)?(monday|mon|tuesday|tues|tue|wednesday|wed|thursday|thurs|thur|thu|friday|fri|saturday|sat|sunday|sun)\b',
  caseSensitive: false,
);
final _rePrecededByPrep = RegExp(
  r'(?:^|\s)(?:on|by|until)\s+$',
  caseSensitive: false,
);
final _reFollowedByTime = RegExp(
  r'^\s+(?:at\s+)?(?:\d{1,2}(?::\d{2})?\s*(?:am|pm)|\d{1,2}:\d{2}|morning|afternoon|evening|night)\b',
  caseSensitive: false,
);
final _reIsoDate = RegExp(r'\b(\d{4})-(\d{2})-(\d{2})\b');
final _reSlashDotDate = RegExp(r'\b(\d{1,2})[/.](\d{1,2})(?:[/.](\d{4}))?\b');
final _reDayMonth = RegExp(
  r'\b(\d{1,2})(?:st|nd|rd|th)?\s+(january|jan|february|feb|march|mar|april|apr|may|june|jun|july|jul|august|aug|september|sept|sep|october|oct|november|nov|december|dec)\b',
  caseSensitive: false,
);
final _reMonthDay = RegExp(
  r'\b(january|jan|february|feb|march|mar|april|apr|may|june|jun|july|jul|august|aug|september|sept|sep|october|oct|november|nov|december|dec)\s+(\d{1,2})(?:st|nd|rd|th)?\b',
  caseSensitive: false,
);
final _reOrdinalDay = RegExp(
  r'\b(\d{1,2})(?:st|nd|rd|th)\b',
  caseSensitive: false,
);

final _reTimeColon = RegExp(
  r'\b(?:at\s+)?(\d{1,2}):(\d{2})\s*(am|pm)?\b',
  caseSensitive: false,
);
final _reTimeAmPm = RegExp(
  r'\b(?:at\s+)?(\d{1,2})\s*(am|pm)\b',
  caseSensitive: false,
);
final _reTimeAtBare = RegExp(r'\bat\s+(\d{1,2})\b', caseSensitive: false);
final _reTimeWord = RegExp(
  r'\b(morning|afternoon|evening|night)\b',
  caseSensitive: false,
);
final _reLeadingPrep = RegExp(
  r'(?:^|\s)(?:on|at|by)\s+$',
  caseSensitive: false,
);
final _reSomeday = RegExp(r'\bsomeday\b', caseSensitive: false);

/// Parses a reminder [text] relative to [now] into a cleaned title, optional
/// `YYYY-MM-DD` due date, and optional `HH:MM` remind time.
ParseResult parseDate(String text, DateTime now) {
  final today = DateTime(now.year, now.month, now.day);
  final dateMatch = _matchDate(text, today, now);
  final timeMatch = _matchTime(
    text,
    exclude: dateMatch?.span,
    allowTimeWords: dateMatch != null,
  );

  if (dateMatch == null && timeMatch == null) {
    final somedayMatch = _reSomeday.firstMatch(text);
    if (somedayMatch != null) {
      final before = text.substring(0, somedayMatch.start);
      final after = text.substring(somedayMatch.end);
      return ParseResult(
        title: _normalizeSpaces('$before $after'),
        someday: true,
        matchStart: somedayMatch.start,
        matchEnd: somedayMatch.end,
      );
    }
    return ParseResult(title: _normalizeSpaces(text));
  }

  DateTime? resolvedDate = dateMatch?.date;
  String? resolvedTime = dateMatch?.impliedTime;

  if (timeMatch != null) {
    resolvedTime = _formatTime(timeMatch.hour, timeMatch.minute);
    if (resolvedDate == null) {
      final candidate = DateTime(
        today.year,
        today.month,
        today.day,
        timeMatch.hour,
        timeMatch.minute,
      );
      resolvedDate = candidate.isAfter(now)
          ? today
          : today.add(const Duration(days: 1));
    }
  }

  final spans = <_Span>[];
  if (dateMatch != null) {
    spans.add(_expandPrep(text, dateMatch.span));
  }
  if (timeMatch != null) {
    spans.add(_expandPrep(text, timeMatch.span));
  }
  spans.sort((a, b) => a.start.compareTo(b.start));

  final merged = <_Span>[];
  for (final s in spans) {
    if (merged.isEmpty || s.start > merged.last.end) {
      merged.add(s);
    } else {
      final prev = merged.removeLast();
      merged.add(_Span(prev.start, s.end > prev.end ? s.end : prev.end));
    }
  }

  final buf = StringBuffer();
  var cursor = 0;
  for (final s in merged) {
    if (s.start > cursor) {
      buf.write(text.substring(cursor, s.start));
    }
    cursor = s.end;
  }
  if (cursor < text.length) {
    buf.write(text.substring(cursor));
  }

  return ParseResult(
    title: _normalizeSpaces(buf.toString()),
    dueDate: resolvedDate != null ? _formatDate(resolvedDate) : null,
    remindTime: resolvedTime,
    matchStart: merged.first.start,
    matchEnd: merged.last.end,
  );
}

_Span _expandPrep(String text, _Span span) {
  final prefix = text.substring(0, span.start);
  final m = _reLeadingPrep.firstMatch(prefix);
  if (m == null) return span;
  var start = m.start;
  if (text[start] == ' ') {
    start++;
  }
  return _Span(start, span.end);
}

_DateMatch? _matchDate(String text, DateTime today, DateTime now) {
  final iso = _reIsoDate.firstMatch(text);
  if (iso != null) {
    final y = int.parse(iso.group(1)!);
    final m = int.parse(iso.group(2)!);
    final d = int.parse(iso.group(3)!);
    final dt = _validDate(y, m, d);
    if (dt != null) {
      return _DateMatch(dt, _Span(iso.start, iso.end));
    }
  }

  for (final sd in _reSlashDotDate.allMatches(text)) {
    final dStr = sd.group(1)!;
    final mStr = sd.group(2)!;
    final d = int.parse(dStr);
    final m = int.parse(mStr);
    final yStr = sd.group(3);
    if (yStr != null) {
      final dt = _validDate(int.parse(yStr), m, d);
      if (dt != null) {
        return _DateMatch(dt, _Span(sd.start, sd.end));
      }
    } else {
      final twoDigitBoth = dStr.length == 2 && mStr.length == 2;
      final afterPrep = _rePrecededByPrep.hasMatch(text.substring(0, sd.start));
      if (!twoDigitBoth && !afterPrep) {
        continue;
      }
      final dt = _nextOccurrenceOfMonthDay(today, m, d);
      if (dt != null) {
        return _DateMatch(dt, _Span(sd.start, sd.end));
      }
    }
  }

  final dm = _reDayMonth.firstMatch(text);
  if (dm != null) {
    final d = int.parse(dm.group(1)!);
    final m = _months[dm.group(2)!.toLowerCase()]!;
    final dt = _nextOccurrenceOfMonthDay(today, m, d);
    if (dt != null) {
      return _DateMatch(dt, _Span(dm.start, dm.end));
    }
  }

  final md = _reMonthDay.firstMatch(text);
  if (md != null) {
    final m = _months[md.group(1)!.toLowerCase()]!;
    final d = int.parse(md.group(2)!);
    final dt = _nextOccurrenceOfMonthDay(today, m, d);
    if (dt != null) {
      return _DateMatch(dt, _Span(md.start, md.end));
    }
  }

  final timeSpan = _reInTimeSpan.firstMatch(text);
  if (timeSpan != null) {
    final phrase = timeSpan.group(1)!.toLowerCase();
    int? addMinutes;
    if (phrase.startsWith('half')) {
      addMinutes = 30;
    } else {
      final parts = phrase.split(RegExp(r'\s+'));
      final rawCount = parts[0];
      final n = (rawCount == 'a' || rawCount == 'an') ? 1 : int.parse(rawCount);
      if (n >= 1) {
        final unit = parts[1];
        addMinutes = unit.startsWith('h') ? n * 60 : n;
      }
    }
    if (addMinutes != null) {
      final rawTarget = now.add(Duration(minutes: addMinutes));
      final rem = rawTarget.minute % 5;
      final rounded = rem == 0
          ? rawTarget
          : rawTarget.add(Duration(minutes: 5 - rem));
      return _DateMatch(
        DateTime(rounded.year, rounded.month, rounded.day),
        _Span(timeSpan.start, timeSpan.end),
        impliedTime: _formatTime(rounded.hour, rounded.minute),
      );
    }
  }

  final rel = _reInRelative.firstMatch(text);
  if (rel != null) {
    final rawCount = rel.group(1)!.toLowerCase();
    final n = (rawCount == 'a' || rawCount == 'an') ? 1 : int.parse(rawCount);
    if (n >= 1) {
      final unit = rel.group(2)!.toLowerCase();
      final DateTime dt;
      if (unit.startsWith('day')) {
        dt = today.add(Duration(days: n));
      } else if (unit.startsWith('week')) {
        dt = today.add(Duration(days: n * 7));
      } else if (unit.startsWith('month')) {
        dt = _addMonths(today, n);
      } else {
        dt = _addMonths(today, n * 12);
      }
      return _DateMatch(dt, _Span(rel.start, rel.end));
    }
  }

  final dat = _reDayAfter.firstMatch(text);
  if (dat != null) {
    return _DateMatch(
      today.add(const Duration(days: 2)),
      _Span(dat.start, dat.end),
    );
  }

  final tmr = _reTomorrow.firstMatch(text);
  if (tmr != null) {
    return _DateMatch(
      today.add(const Duration(days: 1)),
      _Span(tmr.start, tmr.end),
    );
  }

  final ton = _reTonight.firstMatch(text);
  if (ton != null) {
    return _DateMatch(today, _Span(ton.start, ton.end), impliedTime: '20:00');
  }

  final tod = _reToday.firstMatch(text);
  if (tod != null) {
    return _DateMatch(today, _Span(tod.start, tod.end));
  }

  final nw = _reNextWeek.firstMatch(text);
  if (nw != null) {
    var delta = (DateTime.monday - today.weekday + 7) % 7;
    if (delta == 0) delta = 7;
    return _DateMatch(
      today.add(Duration(days: delta)),
      _Span(nw.start, nw.end),
    );
  }

  final nm = _reNextMonth.firstMatch(text);
  if (nm != null) {
    final nextMonth = today.month == 12
        ? DateTime(today.year + 1, 1, 1)
        : DateTime(today.year, today.month + 1, 1);
    return _DateMatch(nextMonth, _Span(nm.start, nm.end));
  }

  final wknd = _reWeekend.firstMatch(text);
  if (wknd != null) {
    var delta = (DateTime.saturday - today.weekday + 7) % 7;
    if (delta == 0) delta = 7;
    return _DateMatch(
      today.add(Duration(days: delta)),
      _Span(wknd.start, wknd.end),
    );
  }

  for (final wd in _reWeekday.allMatches(text)) {
    final mod = wd.group(1);
    final word = wd.group(2)!.toLowerCase();
    final isFull = _fullWeekdays.contains(word);
    if (!isFull) {
      final afterMod = mod != null;
      final afterPrep = _rePrecededByPrep.hasMatch(text.substring(0, wd.start));
      final isLastWord = text.substring(wd.end).trim().isEmpty;
      final beforeTime = _reFollowedByTime.hasMatch(text.substring(wd.end));
      if (!afterMod && !afterPrep && !isLastWord && !beforeTime) {
        continue;
      }
    }
    final target = _weekdays[word]!;
    var delta = (target - today.weekday + 7) % 7;
    if (delta == 0) delta = 7;
    return _DateMatch(
      today.add(Duration(days: delta)),
      _Span(wd.start, wd.end),
    );
  }

  final ord = _reOrdinalDay.firstMatch(text);
  if (ord != null) {
    final d = int.parse(ord.group(1)!);
    if (d >= 1 && d <= 31) {
      final dt = _nextOccurrenceOfDay(today, d);
      if (dt != null) {
        return _DateMatch(dt, _Span(ord.start, ord.end));
      }
    }
  }

  return null;
}

_TimeMatch? _matchTime(
  String text, {
  required _Span? exclude,
  required bool allowTimeWords,
}) {
  bool overlaps(int start, int end) {
    if (exclude == null) return false;
    return start < exclude.end && end > exclude.start;
  }

  for (final m in _reTimeColon.allMatches(text)) {
    if (overlaps(m.start, m.end)) continue;
    var hour = int.parse(m.group(1)!);
    final minute = int.parse(m.group(2)!);
    final ampm = m.group(3)?.toLowerCase();
    if (minute < 0 || minute > 59) continue;
    if (ampm != null) {
      if (hour < 1 || hour > 12) continue;
      if (ampm == 'pm' && hour != 12) hour += 12;
      if (ampm == 'am' && hour == 12) hour = 0;
    } else if (hour < 0 || hour > 23) {
      continue;
    }
    return _TimeMatch(hour, minute, _Span(m.start, m.end));
  }

  for (final m in _reTimeAmPm.allMatches(text)) {
    if (overlaps(m.start, m.end)) continue;
    var hour = int.parse(m.group(1)!);
    final ampm = m.group(2)!.toLowerCase();
    if (hour < 1 || hour > 12) continue;
    if (ampm == 'pm' && hour != 12) hour += 12;
    if (ampm == 'am' && hour == 12) hour = 0;
    return _TimeMatch(hour, 0, _Span(m.start, m.end));
  }

  for (final m in _reTimeAtBare.allMatches(text)) {
    if (overlaps(m.start, m.end)) continue;
    var hour = int.parse(m.group(1)!);
    if (hour < 0 || hour > 23) continue;
    if (hour >= 1 && hour <= 7) {
      hour += 12;
    }
    return _TimeMatch(hour, 0, _Span(m.start, m.end));
  }

  if (allowTimeWords) {
    for (final m in _reTimeWord.allMatches(text)) {
      if (overlaps(m.start, m.end)) continue;
      final (h, min) = _timeWords[m.group(1)!.toLowerCase()]!;
      return _TimeMatch(h, min, _Span(m.start, m.end));
    }
  }

  return null;
}

DateTime? _validDate(int year, int month, int day) {
  if (month < 1 || month > 12 || day < 1) return null;
  final maxDay = _daysInMonth(year, month);
  if (day > maxDay) return null;
  return DateTime(year, month, day);
}

int _daysInMonth(int year, int month) {
  if (month == 12) return 31;
  return DateTime(year, month + 1, 0).day;
}

DateTime _addMonths(DateTime base, int months) {
  final totalMonths = (base.year * 12 + (base.month - 1)) + months;
  final year = totalMonths ~/ 12;
  final month = (totalMonths % 12) + 1;
  final maxDay = _daysInMonth(year, month);
  final day = base.day > maxDay ? maxDay : base.day;
  return DateTime(year, month, day);
}

DateTime? _nextOccurrenceOfMonthDay(DateTime today, int month, int day) {
  final thisYear = _validDate(today.year, month, day);
  if (thisYear != null && !thisYear.isBefore(today)) {
    return thisYear;
  }
  return _validDate(today.year + 1, month, day);
}

DateTime? _nextOccurrenceOfDay(DateTime today, int day) {
  final thisMonth = _validDate(today.year, today.month, day);
  if (thisMonth != null && !thisMonth.isBefore(today)) {
    return thisMonth;
  }
  for (var offset = 1; offset <= 12; offset++) {
    final total = (today.year * 12 + (today.month - 1)) + offset;
    final y = total ~/ 12;
    final m = (total % 12) + 1;
    final dt = _validDate(y, m, day);
    if (dt != null) return dt;
  }
  return null;
}

String _formatDate(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

String _formatTime(int h, int m) =>
    '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}';

String _normalizeSpaces(String s) => s.trim().replaceAll(RegExp(r'\s+'), ' ');
