import 'dart:async';
import 'package:flutter/material.dart';
import '../models/records.dart';
import '../services/database_service.dart';
import '../services/recording_service.dart';
import '../widgets/common.dart';

class RecordingScreen extends StatefulWidget {
  final String project;
  const RecordingScreen({super.key, required this.project});
  @override
  State<RecordingScreen> createState() => _RecordingScreenState();
}

class _RecordingScreenState extends State<RecordingScreen> {
  final _service = RecordingService();
  final _bubbles = <Bubble>[];
  Timer? _timer;
  bool _active = false, _paused = false, _busy = false;
  Meeting? _pending;
  DateTime? _started;

  Future<void> _start() async {
    setState(() => _busy = true);
    try {
      await _service.start();
      _bubbles.clear();
      _started = DateTime.now();
      if (!mounted) return;
      setState(() {
        _active = true;
        _paused = false;
      });
      _timer = Timer.periodic(const Duration(milliseconds: 250), (_) {
        if (mounted) setState(() {});
      });
    } catch (e) {
      if (mounted) showMessage(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _togglePause() async {
    setState(() => _busy = true);
    try {
      if (_paused) {
        await _service.resume();
      } else {
        await _service.pause();
      }
      if (mounted) setState(() => _paused = !_paused);
    } catch (e) {
      if (mounted) showMessage(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _stopAndSave() async {
    setState(() => _busy = true);
    try {
      if (_pending == null) {
        final path = await _service.stop();
        _timer?.cancel();
        final date = (_started ?? DateTime.now()).toUtc().toIso8601String();
        _pending = Meeting(
            title: 'Meeting ${formatDate(date)}',
            project: widget.project,
            date: date,
            audioPath: path,
            durationMs: _service.elapsedMs,
            bubbles: List.of(_bubbles));
        if (mounted) setState(() => _active = false);
      }
      final id = await DatabaseService.instance.insertMeeting(_pending!);
      _pending = null;
      if (mounted) Navigator.pop(context, id);
    } catch (e) {
      // If native recording already ended without a file, let the user retry recording.
      if (_pending == null) {
        try {
          if (!await _service.isRecording()) {
            _timer?.cancel();
            if (mounted)
              setState(() {
                _active = false;
                _paused = false;
              });
          }
        } catch (_) {
          /* Preserve the current state if the recorder is unavailable. */
        }
      }
      if (mounted) showMessage(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _service.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: !_active && !_busy && _pending == null,
        child: Scaffold(
          appBar: AppBar(
              title: const Text('Capture meeting'),
              automaticallyImplyLeading:
                  !_active && !_busy && _pending == null),
          body: SafeArea(
              child: ListView(padding: const EdgeInsets.all(22), children: [
            Text(widget.project,
                style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 32),
            Icon(_active ? Icons.mic : Icons.mic_none,
                size: 78,
                color: _active && !_paused
                    ? Colors.redAccent
                    : Theme.of(context).colorScheme.primary),
            const SizedBox(height: 12),
            Center(
                child: Text(formatDuration(_service.elapsedMs),
                    style: Theme.of(context).textTheme.displaySmall)),
            Center(
                child: Text(_pending != null
                    ? 'Audio saved • retry database save'
                    : _active
                        ? (_paused ? 'PAUSED' : 'RECORDING')
                        : 'Ready to record')),
            const SizedBox(height: 32),
            if (!_active && _pending == null) ...[
              const Text(
                  'Get permission from everyone before recording. Keep the app open while recording.',
                  textAlign: TextAlign.center),
              const SizedBox(height: 14),
              FilledButton.icon(
                  onPressed: _busy ? null : _start,
                  icon: const Icon(Icons.mic),
                  label: const Text('Start recording')),
            ],
            if (_active) ...[
              Row(children: [
                Expanded(
                    child: OutlinedButton.icon(
                        onPressed: _busy ? null : _togglePause,
                        icon: Icon(_paused ? Icons.play_arrow : Icons.pause),
                        label: Text(_paused ? 'Resume' : 'Pause'))),
                const SizedBox(width: 12),
                Expanded(
                    child: FilledButton.icon(
                        onPressed: _busy ? null : _stopAndSave,
                        icon: const Icon(Icons.stop),
                        label: const Text('Stop & save')))
              ]),
              const SectionTitle('Mark a moment'),
              Wrap(
                  spacing: 8,
                  children: ['Important', 'Decision', 'Action item']
                      .map((label) => ActionChip(
                            avatar: const Icon(Icons.bookmark_border),
                            label: Text(label),
                            onPressed: _busy
                                ? null
                                : () => setState(() => _bubbles
                                    .add(Bubble(_service.elapsedMs, label))),
                          ))
                      .toList()),
            ],
            if (_pending != null)
              FilledButton(
                  onPressed: _busy ? null : _stopAndSave,
                  child: const Text('Retry save')),
            if (_busy)
              const Padding(
                  padding: EdgeInsets.all(12),
                  child: LinearProgressIndicator()),
            SectionTitle('Bubbles (${_bubbles.length})'),
            if (_bubbles.isEmpty)
              const Text('Tap a marker to bookmark the current audio time.'),
            for (final b in _bubbles)
              ListTile(
                  leading: const Icon(Icons.bookmark),
                  title: Text(b.label),
                  trailing: Text(formatDuration(b.milliseconds))),
          ])),
        ),
      );
}
