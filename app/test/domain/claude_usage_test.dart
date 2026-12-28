import 'package:tasks/domain/claude/claude_usage.dart';
import 'package:tasks/domain/sync/models.dart';
import 'package:test/test.dart';

void main() {
  int s(DateTime t) => t.millisecondsSinceEpoch ~/ 1000;
  final checked = DateTime(2026, 12, 28, 21, 7);
  ClaudeUsage? parse(String name) => ClaudeUsage.fromHabits([
    const Habit(
      id: 'swim',
      name: '1 2 3 4',
      kind: 'check',
      position: 0,
      updatedAt: 1,
    ),
    Habit(
      id: 'claude-usage',
      name: name,
      kind: 'check',
      position: 0,
      active: false,
      updatedAt: checked.millisecondsSinceEpoch,
    ),
  ]);
  final name =
      '30 ${s(DateTime(2026, 12, 28, 22, 30))} '
      '31 ${s(DateTime(2027, 1, 2, 12, 30))}';

  test('shows what is left and when each limit resets', () {
    final u = parse(name)!;
    expect(u.title(checked), 'Claude: 5 h 70% left · week 69% left');
    expect(u.resets(checked), '5 h resets 22:30 · week resets Sat 2 Jan 12:30');
    expect(u.footer(checked), startsWith('2x limits until '));
    expect(u.footer(checked), endsWith(' · checked 21:07'));
  });

  test('a passed reset counts as full again', () {
    final u = parse(name)!;
    final at = DateTime(2026, 12, 28, 22, 30);
    expect(u.title(at), 'Claude: 5 h 100% left · week 69% left');
    expect(u.resets(at), startsWith('5 h was reset 22:30'));
  });

  test('the holiday line ends with the offer', () {
    final u = parse(name)!;
    final end = ClaudeUsage.doubledUntil.toLocal();
    expect(
      u.footer(end.subtract(const Duration(minutes: 1))),
      contains('2x limits'),
    );
    expect(u.footer(end), 'checked Mon 28 Dec 21:07');
  });

  test('unused limit, and data that is missing or not understood', () {
    expect(
      parse('0 0 5 ${s(checked)}')!.resets(checked),
      startsWith('5 h not'),
    );
    expect(parse('30 1 31'), isNull);
    expect(parse('Something else'), isNull);
    expect(ClaudeUsage.fromHabits(const []), isNull);
  });
}
