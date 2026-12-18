import 'package:material_ui/material_ui.dart';

import '../../domain/reminders/reminder_groups.dart';

/// Modal dialog for entering a numeric habit value (such as weight in kg).
class WeightDialog extends StatefulWidget {
  const WeightDialog({
    required this.habitName,
    required this.initialValue,
    required this.recentValues,
    super.key,
  });

  final String habitName;
  final double initialValue;
  final List<double> recentValues;

  @override
  State<WeightDialog> createState() => _WeightDialogState();
}

class _WeightDialogState extends State<WeightDialog> {
  late final TextEditingController _controller;
  double? _pendingConfirmValue;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(
      text: widget.initialValue.toStringAsFixed(2),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _step(double delta) {
    final current =
        double.tryParse(_controller.text.trim()) ?? widget.initialValue;
    final next = (current + delta).clamp(0.0, 500.0);
    setState(() {
      _pendingConfirmValue = null;
      _errorText = null;
      _controller.text = next.toStringAsFixed(2);
    });
  }

  void _submit() {
    final raw = _controller.text.trim();
    final parsed = double.tryParse(raw);
    if (parsed == null || parsed < 0 || parsed > 500) {
      setState(() {
        _errorText = 'Enter a value between 0 and 500';
      });
      return;
    }
    final rounded = double.parse(parsed.toStringAsFixed(2));
    if (_pendingConfirmValue != rounded &&
        isWeightSuspicious(rounded, widget.recentValues)) {
      setState(() {
        _pendingConfirmValue = rounded;
        _errorText = null;
      });
      return;
    }
    Navigator.of(context).pop(rounded.toStringAsFixed(2));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      title: Text(widget.habitName),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              IconButton.filledTonal(
                onPressed: () => _step(-0.05),
                tooltip: 'Decrease by 0.05',
                icon: const Icon(Icons.remove),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: _controller,
                  autofocus: true,
                  textAlign: TextAlign.center,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: InputDecoration(
                    errorText: _errorText,
                    floatingLabelBehavior: FloatingLabelBehavior.never,
                  ),
                  onSubmitted: (_) => _submit(),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filledTonal(
                onPressed: () => _step(0.05),
                tooltip: 'Increase by 0.05',
                icon: const Icon(Icons.add),
              ),
            ],
          ),
          if (_pendingConfirmValue != null) ...[
            const SizedBox(height: 12),
            Text(
              'Save ${_pendingConfirmValue!.toStringAsFixed(1)} kg?',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.error,
              ),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _submit,
          child: Text(_pendingConfirmValue != null ? 'Confirm' : 'Save'),
        ),
      ],
    );
  }
}
