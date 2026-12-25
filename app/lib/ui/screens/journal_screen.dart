import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:just_audio/just_audio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'package:uuid/uuid.dart';

import '../../domain/stats/stats.dart';
import '../../domain/sync/models.dart';
import '../clock_provider.dart';
import '../providers.dart';
import '../widgets/snackbar_helper.dart';
import 'good_things_year_screen.dart';

/// Opens the voice/text entry sheet; [autoStart] starts recording at once.
Future<void> openRecordSheet(
  BuildContext context, {
  required String kind,
  bool autoStart = false,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  builder: (_) => _RecordOrTypeSheet(kind: kind, autoStart: autoStart),
);

/// Journal tab showing daily voice/text entries and "+ good thing" quick capture.
class JournalScreen extends ConsumerStatefulWidget {
  const JournalScreen({super.key});

  @override
  ConsumerState<JournalScreen> createState() => _JournalScreenState();
}

class _JournalScreenState extends ConsumerState<JournalScreen> {
  final _player = AudioPlayer();
  String? _playingId;

  @override
  void dispose() {
    _player.dispose();
    super.dispose();
  }

  Future<void> _togglePlay(JournalEntry entry) async {
    if (entry.audioId == null) return;
    if (_playingId == entry.id) {
      await _player.stop();
      if (mounted) setState(() => _playingId = null);
      return;
    }
    final docs = await getApplicationDocumentsDirectory();
    final file = File('${docs.path}/journal_audio/${entry.audioId}.m4a');
    if (!await file.exists()) {
      if (mounted) showAppSnackBar(context, 'Local audio was cleaned up.');
      return;
    }
    await _player.setFilePath(file.path);
    if (mounted) setState(() => _playingId = entry.id);
    unawaited(
      _player.play().then((_) {
        if (mounted && _playingId == entry.id) {
          setState(() => _playingId = null);
        }
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final now = ref.watch(clockProvider)();
    final entriesAsync = ref.watch(liveJournalEntriesProvider);
    final voice = ref.watch(voiceNotesProvider).valueOrNull ?? true;

    return entriesAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (err, _) => Center(child: Text('Error: $err')),
      data: (entries) {
        final byDate = <String, List<JournalEntry>>{};
        for (final e in entries) {
          byDate.putIfAbsent(e.date, () => []).add(e);
        }
        final dates = byDate.keys.toList()..sort((a, b) => b.compareTo(a));

        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  onPressed: () => openRecordSheet(context, kind: 'journal'),
                  icon: Icon(voice ? Icons.mic : Icons.edit_note),
                  label: Text(voice ? 'Voice / Text' : 'Write'),
                ),
                OutlinedButton.icon(
                  onPressed: () => openRecordSheet(context, kind: 'good_thing'),
                  icon: const Icon(Icons.favorite_outline),
                  label: const Text('+ Good thing'),
                ),
                OutlinedButton.icon(
                  onPressed: () {
                    final reviewYear = defaultReviewYear(now);
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => GoodThingsYearScreen(year: reviewYear),
                      ),
                    );
                  },
                  icon: const Icon(Icons.auto_awesome_outlined),
                  label: Text('Good things ${defaultReviewYear(now)}'),
                ),
              ],
            ),
            const SizedBox(height: 16),
            if (dates.isEmpty)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Text(
                    voice
                        ? 'No journal entries yet. Record a voice note or add a good thing.'
                        : 'No journal entries yet. Write one or add a good thing.',
                  ),
                ),
              )
            else
              for (final d in dates) ...[
                Padding(
                  padding: const EdgeInsets.only(top: 12, bottom: 6),
                  child: Text(
                    _formatDayHeader(d),
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                ),
                for (final e in byDate[d]!)
                  _JournalEntryCard(
                    entry: e,
                    isPlaying: _playingId == e.id,
                    onPlayToggle: e.audioId != null
                        ? () => _togglePlay(e)
                        : null,
                    onDelete: () async {
                      final repo = ref.read(repositoryProvider);
                      final bg = ref.read(backgroundSyncProvider);
                      await repo.deleteJournalEntry(e);
                      try {
                        await bg.triggerImmediateSync();
                      } on Exception {
                        // Ignored in tests.
                      }
                    },
                  ),
              ],
          ],
        );
      },
    );
  }

  String _formatDayHeader(String iso) {
    final dt = DateTime.tryParse(iso);
    if (dt == null) return iso;
    return DateFormat('EEEE, d MMM yyyy').format(dt);
  }
}

class _JournalEntryCard extends StatelessWidget {
  const _JournalEntryCard({
    required this.entry,
    required this.isPlaying,
    required this.onPlayToggle,
    required this.onDelete,
  });

  final JournalEntry entry;
  final bool isPlaying;
  final VoidCallback? onPlayToggle;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final timeText = DateFormat('HH:mm')
        .format(DateTime.fromMillisecondsSinceEpoch(entry.createdAt));

    final bodyText = entry.text.isNotEmpty
        ? entry.text
        : (entry.transcriptStatus == 'pending'
              ? 'Transcribing...'
              : (entry.transcriptStatus == 'failed'
                    ? 'Transcription failed'
                    : ''));

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                if (entry.kind == 'good_thing')
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: Icon(
                      Icons.favorite,
                      size: 16,
                      color: scheme.primary,
                    ),
                  ),
                Text(
                  entry.kind == 'good_thing'
                      ? 'Good thing · $timeText'
                      : timeText,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                if (entry.audioSeconds != null) ...[
                  const SizedBox(width: 8),
                  Text(
                    '${entry.audioSeconds}s',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
                const Spacer(),
                if (onPlayToggle != null)
                  IconButton(
                    icon: Icon(isPlaying ? Icons.stop : Icons.play_arrow),
                    tooltip: isPlaying ? 'Stop audio' : 'Play audio',
                    onPressed: onPlayToggle,
                  ),
                IconButton(
                  icon: const Icon(Icons.delete_outline, size: 20),
                  tooltip: 'Delete entry',
                  onPressed: onDelete,
                ),
              ],
            ),
            if (bodyText.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(bodyText, style: theme.textTheme.bodyMedium),
            ],
          ],
        ),
      ),
    );
  }
}

class _RecordOrTypeSheet extends ConsumerStatefulWidget {
  const _RecordOrTypeSheet({required this.kind, required this.autoStart});

  final String kind;
  final bool autoStart;

  @override
  ConsumerState<_RecordOrTypeSheet> createState() => _RecordOrTypeSheetState();
}

class _RecordOrTypeSheetState extends ConsumerState<_RecordOrTypeSheet> {
  final _recorder = AudioRecorder();
  final _textCtrl = TextEditingController();
  bool _recording = false;
  bool _saving = false;
  int _seconds = 0;
  Timer? _timer;
  String? _audioId;
  String? _audioPath;

  // 10 min at 32 kbps is about 2.4 MB, which uploads within the 60 s
  // proxy read timeout even on a slow (50 KB/s) mobile connection.
  int get _maxSeconds => widget.kind == 'good_thing' ? 60 : 600;

  @override
  void initState() {
    super.initState();
    if (widget.autoStart) unawaited(_autoStart());
  }

  @override
  void dispose() {
    _timer?.cancel();
    _recorder.dispose();
    _textCtrl.dispose();
    super.dispose();
  }

  Future<void> _autoStart() async {
    if (await ref.read(voiceNotesProvider.future) && mounted) {
      await _toggleRecord();
    }
  }

  Future<void> _toggleRecord() async {
    if (_recording) {
      await _stopAndSave();
      return;
    }
    final allowed = await _recorder.hasPermission();
    if (!allowed) {
      if (mounted) {
        showAppSnackBar(
          context,
          'Microphone permission is required to record.',
        );
      }
      return;
    }
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory('${docs.path}/journal_audio');
    if (!await dir.exists()) await dir.create(recursive: true);

    final id = const Uuid().v4();
    final path = '${dir.path}/$id.m4a';
    await _recorder.start(
      const RecordConfig(
        encoder: AudioEncoder.aacLc,
        bitRate: 32000,
        numChannels: 1,
      ),
      path: path,
    );
    _audioId = id;
    _audioPath = path;
    _seconds = 0;
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() => _seconds++);
      if (_seconds >= _maxSeconds) {
        _stopAndSave();
      }
    });
    setState(() => _recording = true);
  }

  Future<void> _stopAndSave() async {
    if (!_recording || _saving) return;
    _timer?.cancel();
    setState(() {
      _recording = false;
      _saving = true;
    });
    await _recorder.stop();
    if (_audioId != null && _audioPath != null) {
      final repo = ref.read(repositoryProvider);
      final bg = ref.read(backgroundSyncProvider);
      await repo.createJournalEntry(
        kind: widget.kind,
        audioId: _audioId,
        audioSeconds: _seconds > 0 ? _seconds : 1,
      );
      try {
        await bg.triggerImmediateSync();
      } on Exception {
        // Ignored in tests.
      }
    }
    if (!mounted) return;
    Navigator.of(context).pop();
  }

  Future<void> _saveTyped() async {
    final text = _textCtrl.text.trim();
    if (text.isEmpty || _saving) return;
    setState(() => _saving = true);
    final repo = ref.read(repositoryProvider);
    final bg = ref.read(backgroundSyncProvider);
    await repo.createJournalEntry(kind: widget.kind, text: text);
    try {
      await bg.triggerImmediateSync();
    } on Exception {
      // Ignored in tests.
    }
    if (!mounted) return;
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.viewInsetsOf(context).bottom;
    final voice = ref.watch(voiceNotesProvider).valueOrNull ?? true;
    final title = widget.kind == 'good_thing'
        ? 'Add a good thing'
        : (voice ? 'Voice or text journal' : 'Journal');

    return Padding(
      padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 12),
          if (voice) ...[
            Center(
              child: FilledButton.tonalIcon(
                onPressed: _saving ? null : _toggleRecord,
                icon: Icon(_recording ? Icons.stop : Icons.mic),
                label: Text(
                  _recording
                      ? 'Stop (${_seconds}s / ${_maxSeconds}s)'
                      : 'Record voice',
                ),
              ),
            ),
            const SizedBox(height: 12),
          ],
          TextField(
            controller: _textCtrl,
            maxLines: widget.kind == 'good_thing' ? 2 : 4,
            enabled: !_recording,
            decoration: InputDecoration(
              hintText: widget.kind == 'good_thing'
                  ? 'One good thing that happened today...'
                  : (voice
                        ? 'Or type your journal entry...'
                        : 'Type your journal entry...'),
            ),
          ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: _recording || _saving ? null : _saveTyped,
            child: const Text('Save text'),
          ),
        ],
      ),
    );
  }
}
