import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/sync/models.dart';
import '../../domain/wake/wake_rules.dart';
import '../clock_provider.dart';
import '../providers.dart';
import 'snackbar_helper.dart';
import 'weight_dialog.dart';

/// Ticks or unticks a check habit, or asks for the value of a number habit,
/// for [date]; then starts a sync.
Future<void> toggleOrLogHabit({
  required BuildContext context,
  required WidgetRef ref,
  required Habit habit,
  required String date,
  required String value,
  required List<HabitEntry> allEntries,
}) async {
  final repo = ref.read(repositoryProvider);
  final bg = ref.read(backgroundSyncProvider);
  if (habit.kind == 'number') {
    final recent = allEntries
        .where((e) => e.habitId == habit.id)
        .map((e) => double.tryParse(e.value))
        .whereType<double>()
        .take(7)
        .toList();
    final initial =
        double.tryParse(value) ?? (recent.isNotEmpty ? recent.first : 70.0);
    final picked = await showDialog<String>(
      context: context,
      builder: (_) => WeightDialog(
        habitName: habit.name,
        initialValue: initial,
        recentValues: recent,
      ),
    );
    if (picked == null) return;
    await repo.setHabitValue(date: date, habitId: habit.id, value: picked);
  } else {
    final now = ref.read(clockProvider)();
    final wake = await ref.read(settingsStoreProvider).loadWakeSettings();
    final day = DateTime.tryParse(date) ?? now;
    if (wake.enabled &&
        habit.id == wake.habitId &&
        !canTickWakeHabit(
          now: now,
          day: day,
          goalTime: wake.goalFor(day),
          graceMinutes: wake.graceMinutes,
          currentlyDone: value == 'x',
        )) {
      if (context.mounted) {
        showAppSnackBar(
          context,
          formatWakeDeadlineMessage(
            goalTime: wake.goalFor(day),
            graceMinutes: wake.graceMinutes,
            day: day,
            now: now,
          ),
        );
      }
      return;
    }
    await repo.setHabitValue(
      date: date,
      habitId: habit.id,
      value: value == 'x' ? '' : 'x',
    );
  }
  try {
    await bg.triggerImmediateSync();
  } on Exception {
    // Ignored in tests.
  }
}

/// Circular progress ring with a centred [child].
class ProgressRing extends StatelessWidget {
  const ProgressRing({
    required this.progress,
    required this.color,
    required this.trackColor,
    super.key,
    this.size = 64,
    this.strokeWidth = 7,
    this.child,
  });

  /// 0..1.
  final double progress;
  final Color color;
  final Color trackColor;
  final double size;
  final double strokeWidth;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: size,
      child: CustomPaint(
        painter: _RingPainter(
          progress: progress.clamp(0.0, 1.0),
          color: color,
          trackColor: trackColor,
          strokeWidth: strokeWidth,
        ),
        child: Center(child: child),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter({
    required this.progress,
    required this.color,
    required this.trackColor,
    required this.strokeWidth,
  });

  final double progress;
  final Color color;
  final Color trackColor;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final rect =
        Offset(strokeWidth / 2, strokeWidth / 2) &
        Size(size.width - strokeWidth, size.height - strokeWidth);
    final track = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;
    canvas.drawArc(rect, 0, math.pi * 2, false, track);
    if (progress <= 0) return;
    final arc = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = strokeWidth;
    canvas.drawArc(rect, -math.pi / 2, math.pi * 2 * progress, false, arc);
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.progress != progress ||
      old.color != color ||
      old.trackColor != trackColor ||
      old.strokeWidth != strokeWidth;
}

/// Round habit button: filled with a tick when done, outlined with the
/// habit's mark when open, dimmed with a dash on a skip day.
class HabitTickButton extends StatelessWidget {
  const HabitTickButton({
    required this.mark,
    required this.done,
    required this.onTap,
    super.key,
    this.skipped = false,
    this.valueText,
    this.size = 52,
    this.semanticLabel,
  });

  final String mark;
  final bool done;
  final bool skipped;

  /// Shown instead of the tick for a logged number habit.
  final String? valueText;
  final double size;
  final VoidCallback onTap;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final Color fill;
    final Color fg;
    final BorderSide border;
    if (done) {
      fill = scheme.primary;
      fg = scheme.onPrimary;
      border = BorderSide.none;
    } else if (skipped) {
      fill = scheme.surfaceContainerHigh;
      fg = scheme.onSurfaceVariant;
      border = BorderSide.none;
    } else {
      fill = Colors.transparent;
      fg = scheme.onSurface;
      border = BorderSide(color: scheme.outline, width: 2);
    }

    final Widget content;
    if (done && valueText != null) {
      content = Text(
        valueText!,
        style: text.labelMedium?.copyWith(
          color: fg,
          fontWeight: FontWeight.w700,
        ),
      );
    } else if (done) {
      content = Icon(Icons.check_rounded, color: fg, size: size * 0.5);
    } else {
      content = Text(
        skipped ? '–' : mark,
        style: text.titleSmall?.copyWith(
          color: fg,
          fontWeight: FontWeight.w700,
        ),
      );
    }

    return Semantics(
      button: true,
      label: semanticLabel,
      child: Material(
        color: fill,
        shape: CircleBorder(side: border),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox.square(
            dimension: size,
            child: Center(
              child: AnimatedSwitcher(
                duration: MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : const Duration(milliseconds: 180),
                transitionBuilder: (child, anim) =>
                    ScaleTransition(scale: anim, child: child),
                child: KeyedSubtree(
                  key: ValueKey('$done$skipped$valueText'),
                  child: content,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Small uppercase section title with an optional count pill.
class SectionTitle extends StatelessWidget {
  const SectionTitle({
    required this.title,
    super.key,
    this.count,
    this.color,
    this.icon,
  });

  final String title;
  final int? count;
  final Color? color;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final c = color ?? scheme.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
      child: Row(
        children: [
          if (icon != null) ...[
            Icon(icon, size: 16, color: c),
            const SizedBox(width: 6),
          ],
          Text(
            title.toUpperCase(),
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
              color: c,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.1,
            ),
          ),
          if (count != null) ...[
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
              decoration: BoxDecoration(
                color: c.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                '$count',
                style: Theme.of(context).textTheme.labelSmall
                    ?.copyWith(color: c, fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
