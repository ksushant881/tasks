import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'clock_provider.dart';
import 'widgets/labeled_field.dart';
import 'widgets/snackbar_helper.dart';

/// Sample screen used to verify theme, typography, clock injection, and golden rendering.
class SampleScreen extends ConsumerStatefulWidget {
  const SampleScreen({super.key});

  @override
  ConsumerState<SampleScreen> createState() => _SampleScreenState();
}

class _SampleScreenState extends ConsumerState<SampleScreen> {
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final now = ref.watch(clockProvider)();
    final theme = Theme.of(context);
    final dateLabel =
        '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';

    return Scaffold(
      appBar: AppBar(title: const Text('Tasks')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Today ($dateLabel)',
              style: theme.textTheme.titleMedium?.copyWith(
                color: theme.colorScheme.onSurface,
              ),
            ),
            const SizedBox(height: 16),
            LabeledField(
              label: 'New reminder',
              controller: _controller,
              hintText: 'Pay rent tomorrow at 5pm',
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () {
                showAppSnackBar(
                  context,
                  'Reminder saved',
                  actionLabel: 'Undo',
                  onAction: () {},
                );
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }
}
