import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:tasks/domain/dateparse/date_parser.dart';
import 'package:test/test.dart';

void main() {
  final raw = File('test/domain/dateparse_cases.json').readAsStringSync();
  final cases = (jsonDecode(raw) as List<dynamic>).cast<Map<String, dynamic>>();

  group('dateparse fixture cases', () {
    for (final c in cases) {
      final input = c['input'] as String;
      final now = DateTime.parse(c['now'] as String);
      test('parses "$input" at ${c['now']}', () {
        final res = parseDate(input, now);
        expect(res.title, equals(c['title']));
        expect(res.dueDate, equals(c['due_date']));
        expect(res.remindTime, equals(c['remind_time']));
        expect(res.someday, equals((c['someday'] as bool?) ?? false));
      });
    }
  });

  group('dateparse fuzz and invariants', () {
    test('2000 seeded random inputs never throw and strip matched phrase', () {
      final rng = Random(42);
      final words = [
        'pay',
        'rent',
        'call',
        'bank',
        'buy',
        'milk',
        'today',
        'tomorrow',
        'tmrw',
        'tonight',
        'monday',
        'friday',
        'in',
        '2',
        'weeks',
        '3',
        'days',
        '1',
        'month',
        'at',
        '5pm',
        '17:30',
        '9',
        'morning',
        'evening',
        'on',
        '25th',
        '25/12',
        '2027-01-14',
        'may',
        'kg',
        '31/02',
        '25:00',
      ];
      final now = DateTime(2026, 12, 18, 14, 0);

      for (var i = 0; i < 2000; i++) {
        final count = 1 + rng.nextInt(6);
        final tokens = List.generate(
          count,
          (_) => words[rng.nextInt(words.length)],
        );
        final input = tokens.join(' ');
        final res = parseDate(input, now);
        expect(res.title.trim(), equals(res.title));
        if (res.matchStart != null || res.matchEnd != null) {
          expect(res.matchStart, isNotNull);
          expect(res.matchEnd, isNotNull);
          expect(res.matchStart!, greaterThanOrEqualTo(0));
          expect(res.matchEnd!, greaterThan(res.matchStart!));
          expect(res.matchEnd!, lessThanOrEqualTo(input.length));
        }
      }
    });

    test('title never retains single matched phrase', () {
      final now = DateTime(2026, 12, 18, 14, 0);
      final samples = [
        'call bank in 2 weeks about card',
        'pay rent by tomorrow morning',
        'meeting on 25th at 17:30 with team',
      ];
      for (final s in samples) {
        final res = parseDate(s, now);
        expect(res.matchStart, isNotNull);
        final matched = s.substring(res.matchStart!, res.matchEnd!);
        expect(res.title.toLowerCase(), isNot(contains(matched.toLowerCase())));
      }
    });
  });
}
