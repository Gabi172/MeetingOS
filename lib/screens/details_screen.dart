import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import '../models/records.dart';
import '../services/api_service.dart';
import '../services/database_service.dart';
import '../widgets/common.dart';

class DetailsScreen extends StatefulWidget {
  final int meetingId;
  const DetailsScreen({super.key, required this.meetingId});
  @override
  State<DetailsScreen> createState() => _DetailsScreenState();
}

class _DetailsScreenState extends State<DetailsScreen> {
  final _db = DatabaseService.instance;
  final _player = AudioPlayer();
  Meeting? _meeting;
  List<Commitment> _tasks = [];
  String? _error, _audioError;
  bool _busy = false, _audioReady = false;

  @override
  void initState() { super.initState(); _load(initial: true); }
  Future<void> _load({bool initial = false}) async {
    try {
      final m = await _db.getMeeting(widget.meetingId);
      final tasks = await _db.getCommitments(meetingId: m.id);
      if (!mounted) return;
      setState(() { _meeting = m; _tasks = tasks; _error = null; });
      if (initial) {
        try {
          await _player.setFilePath(m.audioPath);
          if (mounted) setState(() { _audioReady = true; _audioError = null; });
        } catch (_) { if (mounted) setState(() => _audioError = 'Cannot open this local audio file.'); }
      }
    } catch (e) { if (mounted) setState(() => _error = e.toString()); }
  }

  Future<void> _play([int? ms]) async {
    try {
      if (ms != null) await _player.seek(Duration(milliseconds: ms));
      else if (_player.playing && _player.processingState != ProcessingState.completed) { await _player.pause(); return; }
      else if (_player.processingState == ProcessingState.completed) { await _player.seek(Duration.zero); }
      unawaited(_player.play().catchError((Object e) { if (mounted) showMessage(context, e); }));
    } catch (e) { if (mounted) showMessage(context, e); }
  }

  Future<bool> _authorizeAnalysis() async {
    // Local USB testing does not need a hosted demo access code.
    if (Uri.parse(ApiService.endpoint).scheme != 'https') return true;
    if (ApiService.accessCode != null) return true;
    String code = '';
    final entered = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('MeetingOS demo access'),
        content: TextField(
          obscureText: true,
          autocorrect: false,
          enableSuggestions: false,
          decoration: const InputDecoration(
            labelText: 'Demo access code',
            helperText: 'Provided by the MeetingOS developer',
          ),
          onChanged: (value) => code = value,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, code.trim()),
            child: const Text('Continue'),
          ),
        ],
      ),
    );
    if (entered == null || entered.isEmpty) return false;
    ApiService.accessCode = entered;
    return true;
  }

  Future<void> _analyze() async {
    if (!await confirm(context, 'Analyze with Gemini?', 'This sends a copy of this audio through the MeetingOS analysis service to Google for transcription and analysis. Only proceed with participant permission. The original stays on this device. Provider data policies apply.', 'Allow & continue')) return;
    if (!mounted) return;
    if (!await _authorizeAnalysis() || !mounted) return;
    setState(() => _busy = true);
    try {
      final result = await ApiService().analyzeAudio(_meeting!.audioPath);
      if (!mounted) return;
      final reviewed = await Navigator.push<MeetingAnalysis>(context, MaterialPageRoute(builder: (_) => AnalysisReviewScreen(analysis: result)));
      if (reviewed != null) {
        await _db.saveAnalysis(widget.meetingId, reviewed);
        await _load();
        if (mounted) showMessage(context, 'Analysis and selected commitments saved.');
      }
    } catch (e) { if (mounted) showMessage(context, e); }
    finally { if (mounted) setState(() => _busy = false); }
  }

  Future<void> _edit() async {
    final m = _meeting!;
    final result = await Navigator.push<MeetingAnalysis>(context, MaterialPageRoute(builder: (_) => AnalysisReviewScreen(
        analysis: MeetingAnalysis(transcript: m.transcript, summary: m.summary, decisions: m.decisions, agenda: m.agenda, tasks: const []), manual: true)));
    if (result != null) {
      try { await _db.saveAnalysis(widget.meetingId, result); await _load(); }
      catch (e) { if (mounted) showMessage(context, e); }
    }
  }

  Future<void> _rename() async {
    String title = _meeting!.title, project = _meeting!.project;
    final yes = await showDialog<bool>(context: context, builder: (context) => AlertDialog(title: const Text('Organize meeting'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextFormField(initialValue: title, onChanged: (v) => title = v, decoration: const InputDecoration(labelText: 'Title')),
          TextFormField(initialValue: project, onChanged: (v) => project = v, decoration: const InputDecoration(labelText: 'Project')),
        ]), actions: [TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Save'))]));
    if (yes == true && title.trim().isNotEmpty) {
      try { await _db.updateMeeting(widget.meetingId, {'title': title.trim(), 'project': project.trim().isEmpty ? 'Inbox' : project.trim()}); await _load(); }
      catch (e) { if (mounted) showMessage(context, e); }
    }
  }

  Future<void> _addTask() async {
    String task = '', owner = '';
    final yes = await showDialog<bool>(context: context, builder: (context) => AlertDialog(title: const Text('New commitment'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(onChanged: (v) => task = v, decoration: const InputDecoration(labelText: 'Action item')),
          TextField(onChanged: (v) => owner = v, decoration: const InputDecoration(labelText: 'Owner (optional)')),
        ]), actions: [TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Add'))]));
    if (yes == true && task.trim().isNotEmpty) {
      try { await _db.addCommitment(Commitment(meetingId: widget.meetingId, task: task.trim(), owner: owner.trim().isEmpty ? 'Unassigned' : owner.trim())); await _load(); }
      catch (e) { if (mounted) showMessage(context, e); }
    }
  }

  Future<void> _delete() async {
    if (!await confirm(context, 'Delete meeting?', 'Delete this recording, notes, Bubbles and its commitments? This cannot be undone.', 'Delete')) return;
    try {
      await _player.stop();
      final file = File(_meeting!.audioPath);
      if (await file.exists()) await file.delete();
      await _db.deleteMeeting(widget.meetingId);
      if (mounted) Navigator.pop(context);
    } catch (e) { if (mounted) showMessage(context, e); }
  }

  @override
  void dispose() { _player.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) {
    final m = _meeting;
    return PopScope(canPop: !_busy, child: Scaffold(
      appBar: AppBar(title: const Text('Meeting details'), automaticallyImplyLeading: !_busy, actions: [
        if (m != null && !_busy) IconButton(onPressed: _rename, tooltip: 'Rename or move', icon: const Icon(Icons.edit_outlined)),
        if (m != null && !_busy) IconButton(onPressed: _delete, tooltip: 'Delete meeting', icon: const Icon(Icons.delete_outline)),
      ]),
      body: _error != null ? Center(child: Text(_error!)) : m == null ? const Center(child: CircularProgressIndicator()) : ListView(
          padding: const EdgeInsets.all(18), children: [
        Text(m.project, style: TextStyle(color: Theme.of(context).colorScheme.primary)),
        Text(m.title, style: Theme.of(context).textTheme.headlineSmall),
        Text('${formatDate(m.date)} · ${formatDuration(m.durationMs)}'),
        const SizedBox(height: 12),
        Card(child: Padding(padding: const EdgeInsets.all(12), child: Column(children: [
          if (_audioError != null) Text(_audioError!),
          StreamBuilder<PlayerState>(stream: _player.playerStateStream, builder: (context, snapshot) {
            final playing = (snapshot.data?.playing ?? false) && snapshot.data?.processingState != ProcessingState.completed;
            return Row(children: [IconButton(onPressed: _audioReady ? () => _play() : null,
                icon: Icon(playing ? Icons.pause_circle : Icons.play_circle, size: 38)),
              Expanded(child: StreamBuilder<Duration>(stream: _player.positionStream, builder: (context, snap) {
                final max = (_player.duration?.inMilliseconds ?? m.durationMs).clamp(1, 2147483647).toDouble();
                final value = (snap.data?.inMilliseconds ?? 0).clamp(0, max).toDouble();
                return Column(children: [Slider(value: value, max: max, onChanged: _audioReady ? (v) => _player.seek(Duration(milliseconds: v.toInt())) : null),
                  Text('${formatDuration(value.toInt())} / ${formatDuration(max.toInt())}')]);
              }))]);
          }),
          Wrap(spacing: 6, children: m.bubbles.map((b) => ActionChip(label: Text('${b.label} · ${formatDuration(b.milliseconds)}'), onPressed: _audioReady ? () => _play(b.milliseconds) : null)).toList()),
          if (m.bubbles.isEmpty) const Text('No bookmarks in this recording.'),
        ]))),
        const SectionTitle('Meeting intelligence'),
        if (_busy) const Column(children: [LinearProgressIndicator(), SizedBox(height: 8), Text('Analyzing audio… keep this screen open.')])
        else FilledButton.icon(onPressed: _analyze, icon: const Icon(Icons.auto_awesome), label: Text(m.transcript.isEmpty ? 'Transcribe & analyze' : 'Analyze again')),
        TextButton.icon(onPressed: _busy ? null : _edit, icon: const Icon(Icons.edit_note), label: const Text('Write or edit notes manually')),
        for (final entry in {'Summary':m.summary,'Decisions':m.decisions,'Next agenda':m.agenda,'Transcript':m.transcript}.entries)
          if (entry.value.isNotEmpty) ...[SectionTitle(entry.key), SelectableText(entry.value)],
        const SectionTitle('Commitments'),
        if (_tasks.isEmpty) const Text('No confirmed commitments yet.'),
        for (final t in _tasks) CheckboxListTile(value: t.completed, title: RecordTitle(record: t), subtitle: Text(t.owner), onChanged: _busy ? null : (value) async {
          try { await _db.setCompleted(t.id!, value ?? false); await _load(); } catch (e) { if (context.mounted) showMessage(context, e); }
        }, secondary: IconButton(tooltip: 'Delete commitment', icon: const Icon(Icons.close), onPressed: _busy ? null : () async {
          try { await _db.deleteCommitment(t.id!); await _load(); } catch (e) { if (context.mounted) showMessage(context, e); }
        })),
        OutlinedButton.icon(onPressed: _busy ? null : _addTask, icon: const Icon(Icons.add), label: const Text('Add commitment')),
        const SizedBox(height: 20),
      ]),
    ));
  }
}

class AnalysisReviewScreen extends StatefulWidget {
  final MeetingAnalysis analysis;
  final bool manual;
  const AnalysisReviewScreen({super.key, required this.analysis, this.manual = false});
  @override
  State<AnalysisReviewScreen> createState() => _AnalysisReviewScreenState();
}

class _AnalysisReviewScreenState extends State<AnalysisReviewScreen> {
  late String transcript, summary, decisions, agenda;
  late List<bool> accepted;
  late List<String> taskNames, owners;
  @override
  void initState() { super.initState(); final a = widget.analysis;
  transcript = a.transcript; summary = a.summary; decisions = a.decisions; agenda = a.agenda;
  accepted = List.filled(a.tasks.length, false); taskNames = a.tasks.map((t) => t.task).toList(); owners = a.tasks.map((t) => t.owner).toList();
  }
  Widget field(String name, String value, ValueChanged<String> change, {int lines = 4}) => Padding(padding: const EdgeInsets.only(bottom: 14),
      child: TextFormField(initialValue: value, minLines: 2, maxLines: lines, onChanged: change, decoration: InputDecoration(labelText: name, alignLabelWithHint: true, border: const OutlineInputBorder())));
  @override
  Widget build(BuildContext context) => Scaffold(appBar: AppBar(title: Text(widget.manual ? 'Edit notes' : 'Review AI analysis')),
      body: ListView(padding: const EdgeInsets.all(18), children: [
        if (!widget.manual) const Padding(padding: EdgeInsets.only(bottom: 18), child: Text('AI can make mistakes. Correct the text and explicitly select the commitments you want to keep.')),
        field('Summary', summary, (v) => summary = v), field('Decisions', decisions, (v) => decisions = v),
        field('Next agenda', agenda, (v) => agenda = v), field('Transcript / notes', transcript, (v) => transcript = v, lines: 12),
        if (accepted.isNotEmpty) const SectionTitle('Suggested commitments'),
        for (int i = 0; i < accepted.length; i++) Card(child: Padding(padding: const EdgeInsets.all(12), child: Column(children: [
          CheckboxListTile(value: accepted[i], title: const Text('Keep this commitment'), onChanged: (v) => setState(() => accepted[i] = v ?? false)),
          field('Action item', taskNames[i], (v) => taskNames[i] = v), field('Owner', owners[i], (v) => owners[i] = v),
        ]))),
        FilledButton.icon(onPressed: () => Navigator.pop(context, MeetingAnalysis(transcript: transcript, summary: summary,
            decisions: decisions, agenda: agenda, tasks: [for (int i = 0; i < accepted.length; i++) if (accepted[i] && taskNames[i].trim().isNotEmpty) SuggestedTask(taskNames[i].trim(), owners[i].trim())])),
            icon: const Icon(Icons.save), label: const Text('Save reviewed results')),
      ]));
}
