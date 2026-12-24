import 'package:flutter/material.dart';
import '../models/records.dart';
import '../services/database_service.dart';
import '../widgets/common.dart';
import 'details_screen.dart';
import 'recording_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _db = DatabaseService.instance;
  List<Meeting> _meetings = [];
  List<Commitment> _tasks = [];
  int _tab = 0;
  bool _loading = true;
  String _search = '', _error = '';
  bool _showCompleted = false;

  @override
  void initState() { super.initState(); _load(); }
  Future<void> _load() async {
    if (mounted) setState(() => _loading = true);
    try {
      final meetings = await _db.getMeetings();
      final tasks = await _db.getCommitments();
      if (mounted) setState(() { _meetings = meetings; _tasks = tasks; _error = ''; });
    } catch (e) { if (mounted) setState(() => _error = e.toString()); }
    finally { if (mounted) setState(() => _loading = false); }
  }

  List<String> get _projects => [..._meetings.map((m) => m.project), ..._tasks.map((t) => t.project)].where((p) => p.isNotEmpty && p != 'Inbox').toSet().toList();
  List<Commitment> get _openTasks => _tasks.where((t) => !t.completed).toList();

  Future<void> _record(String project) async {
    final id = await Navigator.push<int>(context, MaterialPageRoute(builder: (_) => RecordingScreen(project: project)));
    if (id != null && mounted) {
      await _details(id);
    }
  }
  Future<void> _details(int id) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => DetailsScreen(meetingId: id)));
    if (mounted) await _load();
  }
  Future<void> _newProject() async {
    String name = '';
    final result = await showDialog<bool>(context: context, builder: (context) => AlertDialog(
      title: const Text('Start a project meeting'),
      content: TextField(autofocus: true, onChanged: (v) => name = v, decoration: const InputDecoration(labelText: 'Project name', hintText: 'e.g. Graduation project')),
      actions: [TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Continue'))],
    ));
    if (result == true && name.trim().isNotEmpty && mounted) {
      final existing = _projects.where((p) => p.toLowerCase() == name.trim().toLowerCase()).toList();
      if (existing.isNotEmpty) { await _brief(existing.first); } else { await _record(name.trim()); }
    }
  }
  Future<void> _brief(String project) async {
    final records = _meetings.where((m) => m.project == project).toList();
    final tasks = _openTasks.where((t) => t.project == project).toList();
    final start = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => ProjectScreen(project: project, meetings: records, tasks: tasks)));
    if (start == true && mounted) await _record(project);
    if (mounted) await _load();
  }

  Widget _meetingTile(Meeting m) => Card(child: ListTile(
    leading: const CircleAvatar(child: Icon(Icons.graphic_eq)), title: RecordTitle(record: m),
    subtitle: Text('${m.project} · ${formatDuration(m.durationMs)}\n${formatDate(m.date)}'),
    isThreeLine: true, trailing: const Icon(Icons.chevron_right), onTap: () => _details(m.id!),
  ));
  Future<void> _editTask([Commitment? existing]) async {
    final formKey = GlobalKey<FormState>();
    String task = existing?.task ?? '';
    String owner = existing?.owner ?? '';
    String project = existing?.project ?? '';
    int selectedMeeting = existing?.meetingId ?? 0;
    final result = await showDialog<bool>(context: context, builder: (context) => StatefulBuilder(
      builder: (context, updateDialog) => AlertDialog(
        title: Text(existing == null ? 'New task' : 'Edit task'),
        content: SingleChildScrollView(child: Form(key: formKey, child: Column(
          mainAxisSize: MainAxisSize.min, children: [
          TextFormField(initialValue: task, autofocus: true,
              decoration: const InputDecoration(labelText: 'Task', hintText: 'What needs to be done?'),
              validator: (v) => v == null || v.trim().isEmpty ? 'Enter a task' : null,
              onChanged: (v) => task = v),
          TextFormField(initialValue: owner,
              decoration: const InputDecoration(labelText: 'Assigned to (optional)'),
              onChanged: (v) => owner = v),
          const SizedBox(height: 12),
          DropdownButtonFormField<int>(value: selectedMeeting, isExpanded: true,
              decoration: const InputDecoration(labelText: 'Link to meeting (optional)'),
              items: [const DropdownMenuItem(value: 0, child: Text('No meeting')),
                for (final m in _meetings) DropdownMenuItem(value: m.id!,
                    child: Text('${m.title} · ${m.project}', overflow: TextOverflow.ellipsis))],
              onChanged: (v) => updateDialog(() => selectedMeeting = v ?? 0)),
          if (selectedMeeting == 0) TextFormField(initialValue: project,
              decoration: const InputDecoration(labelText: 'Project (optional)', hintText: 'Inbox'),
              onChanged: (v) => project = v),
        ],
        ))),
        actions: [TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(onPressed: () {
            if (formKey.currentState!.validate()) Navigator.pop(context, true);
          }, child: const Text('Save task'))],
      ),
    ));
    if (result != true || !mounted) return;
    final item = Commitment(id: existing?.id,
        meetingId: selectedMeeting == 0 ? null : selectedMeeting,
        task: task.trim(), owner: owner.trim().isEmpty ? 'Me' : owner.trim(),
        completed: existing?.completed ?? false,
        project: project.trim().isEmpty ? 'Inbox' : project.trim());
    try {
      if (existing == null) {
        await _db.addCommitment(item);
      } else {
        await _db.updateCommitment(item);
      }
      if (!mounted) return;
      if (existing == null) setState(() => _showCompleted = false);
      await _load();
    } catch (e) { if (mounted) showMessage(context, e); }
  }

  Future<void> _removeTask(Commitment task) async {
    if (!await confirm(context, 'Delete task?', task.task, 'Delete')) return;
    try { await _db.deleteCommitment(task.id!); await _load(); }
    catch (e) { if (mounted) showMessage(context, e); }
  }

  Widget _taskTile(Commitment task) => Card(child: Row(children: [
    Expanded(child: CheckboxListTile(
      value: task.completed, title: RecordTitle(record: task),
      subtitle: Text('${task.owner} · ${task.project}'),
      onChanged: (v) async {
        try { await _db.setCompleted(task.id!, v ?? false); await _load(); }
        catch (e) { if (mounted) showMessage(context, e); }
      },
    )),
    PopupMenuButton<String>(tooltip: 'Task options', onSelected: (action) async {
      if (action == 'edit') await _editTask(task);
      if (action == 'delete') await _removeTask(task);
      if (action == 'meeting' && task.meetingId != null) await _details(task.meetingId!);
    }, itemBuilder: (_) => [
      const PopupMenuItem(value: 'edit', child: Text('Edit task')),
      if (task.meetingId != null) const PopupMenuItem(value: 'meeting', child: Text('Open source meeting')),
      const PopupMenuItem(value: 'delete', child: Text('Delete task')),
    ]),
  ]));
  Widget _projectTile(String project) {
    final count = _meetings.where((m) => m.project == project).length;
    final pending = _openTasks.where((t) => t.project == project).length;
    return Card(child: ListTile(leading: const Icon(Icons.folder_open, size: 32), title: Text(project),
        subtitle: Text('$count meetings · $pending open commitments'), trailing: const Icon(Icons.chevron_right), onTap: () => _brief(project)));
  }
  Widget _home() => ListView(padding: const EdgeInsets.all(18), children: [
    Text('Your conversations,\nconnected.', style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.bold)),
    const SizedBox(height: 6), const Text('Record. Remember. Act.'), const SizedBox(height: 20),
    Card(color: const Color(0xff2459b8), child: InkWell(borderRadius: BorderRadius.circular(12), onTap: () => _record('Inbox'),
        child: const Padding(padding: EdgeInsets.all(22), child: Row(children: [Icon(Icons.mic, color: Colors.white, size: 42), SizedBox(width: 16), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Quick meeting', style: TextStyle(fontSize: 21, fontWeight: FontWeight.bold, color: Colors.white)), Text('No setup required', style: TextStyle(color: Colors.white70)),
        ])), Icon(Icons.arrow_forward, color: Colors.white)])))),
    OutlinedButton.icon(onPressed: _newProject, icon: const Icon(Icons.create_new_folder_outlined), label: const Text('New project meeting')),
    const SectionTitle('Continue where you left off'),
    if (_projects.isEmpty) const ContentStatePanel(icon: Icons.folder_open, title: 'Your first project', message: 'Start a project meeting to build a memory of decisions and open commitments.'),
    for (final project in _projects.take(4)) _projectTile(project),
    SectionTitle('Needs attention (${_openTasks.length})'),
    if (_openTasks.isEmpty) const Text('No open commitments. You are all caught up.'),
    for (final t in _openTasks.take(3)) _taskTile(t),
    if (_openTasks.length > 3) TextButton(onPressed: () => setState(() => _tab = 2), child: const Text('See all commitments')),
    const SectionTitle('Recent meetings'),
    if (_meetings.isEmpty) const Text('Your recordings will appear here automatically.'),
    for (final m in _meetings.take(3)) _meetingTile(m),
  ]);
  Widget _library() {
    final q = _search.trim().toLowerCase();
    final matches = _meetings.where((m) => '${m.title} ${m.project} ${m.transcript} ${m.summary} ${m.decisions}'.toLowerCase().contains(q)).toList();
    return ListView(padding: const EdgeInsets.all(18), children: [
      TextField(onChanged: (v) => setState(() => _search = v), decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Search titles, projects or transcripts')),
      if (q.isEmpty && _projects.isNotEmpty) ...[const SectionTitle('Projects'), for (final p in _projects) _projectTile(p)],
      SectionTitle('Meetings (${matches.length})'),
      if (matches.isEmpty) const ContentStatePanel(icon: Icons.library_books_outlined, title: 'No meetings found', message: 'Record a meeting or try a different search.'),
      for (final m in matches) _meetingTile(m),
    ]);
  }
  Widget _commitments() {
    final matches = _tasks.where((t) => t.completed == _showCompleted).toList();
    return ListView(padding: const EdgeInsets.all(18), children: [
      Text('${_openTasks.length} open · ${_tasks.length - _openTasks.length} completed', style: Theme.of(context).textTheme.titleLarge),
      const SizedBox(height: 12),
      FilledButton.icon(onPressed: () => _editTask(), icon: const Icon(Icons.add), label: const Text('Add task')),
      const SizedBox(height: 12), Row(children: [
        ChoiceChip(label: const Text('Pending'), selected: !_showCompleted, onSelected: (_) => setState(() => _showCompleted = false)), const SizedBox(width: 8),
        ChoiceChip(label: const Text('Completed'), selected: _showCompleted, onSelected: (_) => setState(() => _showCompleted = true)),
      ]),
      if (matches.isEmpty) const ContentStatePanel(icon: Icons.task_alt, title: 'Nothing here yet', message: 'Tap Add task to create a commitment, even without a recording.'),
      for (final task in matches) _taskTile(task),
    ]);
  }
  void _about() => showDialog<void>(context: context, builder: (context) => AlertDialog(
    title: const Text('MeetingOS · Version 1.1'), content: const SingleChildScrollView(child: Text('Record. Remember. Act.\n\nYour recordings and database are local. AI analysis is optional and requires internet, permission and an available MeetingOS analysis service. Users do not need an API key.\n\nFirst release: project memory, microphone recordings, Bubbles, transcription, editable AI analysis and commitments.\n\nFuture: live transcription, calendar sync, attendee recognition, long-audio uploads and team collaboration.')),
    actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close'))],
  ));

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(['MeetingOS', 'Library', 'Commitments'][_tab]), actions: [IconButton(onPressed: _about, tooltip: 'About & privacy', icon: const Icon(Icons.info_outline))]),
    body: SafeArea(child: _loading ? const Center(child: CircularProgressIndicator()) : _error.isNotEmpty ? Center(child: Column(mainAxisSize: MainAxisSize.min, children: [Text(_error), FilledButton(onPressed: _load, child: const Text('Retry'))])) : [_home, _library, _commitments][_tab]()),
    bottomNavigationBar: NavigationBar(selectedIndex: _tab, onDestinationSelected: (i) => setState(() => _tab = i), destinations: const [
      NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'Home'),
      NavigationDestination(icon: Icon(Icons.library_books_outlined), selectedIcon: Icon(Icons.library_books), label: 'Library'),
      NavigationDestination(icon: Icon(Icons.checklist), label: 'Tasks'),
    ]),
  );
}

class ProjectScreen extends StatelessWidget {
  final String project;
  final List<Meeting> meetings;
  final List<Commitment> tasks;
  const ProjectScreen({super.key, required this.project, required this.meetings, required this.tasks});
  @override
  Widget build(BuildContext context) {
    final last = meetings.isEmpty ? null : meetings.first;
    final recent = meetings.where((m) => m.summary.trim().isNotEmpty || m.decisions.trim().isNotEmpty || m.agenda.trim().isNotEmpty || m.transcript.trim().isNotEmpty).take(3).toList();
    return Scaffold(appBar: AppBar(title: Text(project)), body: ListView(padding: const EdgeInsets.all(18), children: [
      Text('Before your next meeting', style: Theme.of(context).textTheme.headlineSmall),
      const Text('Your saved context, ready to use.'),
      const SizedBox(height: 12), FilledButton.icon(onPressed: () => Navigator.pop(context, true), icon: const Icon(Icons.mic), label: const Text('Start this meeting')),
      const SectionTitle('Previous discussion'),
      if (last == null) const Text('No previous meetings yet.') else Text('Last meeting: ${last.title} · ${formatDate(last.date)}'),
      if (recent.isEmpty) const Text('No reviewed summaries yet. Add notes or analyze a recording to build context.'),
      for (final m in recent) Card(child: Padding(padding: const EdgeInsets.all(14), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(m.title, style: Theme.of(context).textTheme.titleMedium),
        if (m.summary.isNotEmpty) Text(m.summary) else if (m.transcript.isNotEmpty) Text(m.transcript.length > 350 ? '${m.transcript.substring(0, 350)}…' : m.transcript),
        if (m.decisions.isNotEmpty) Text('Decisions: ${m.decisions}'),
        if (m.agenda.isNotEmpty) Text('Suggested agenda: ${m.agenda}'),
      ]))),
      SectionTitle('Open commitments (${tasks.length})'),
      if (tasks.isEmpty) const Text('No unfinished commitments.'),
      for (final t in tasks) ListTile(leading: const Icon(Icons.pending_actions), title: RecordTitle(record: t), subtitle: Text(t.owner)),
      const SectionTitle('Meeting timeline'),
      for (final m in meetings) ListTile(leading: const Icon(Icons.graphic_eq), title: RecordTitle(record: m), subtitle: Text(formatDate(m.date)), trailing: const Icon(Icons.chevron_right), onTap: () async {
        await Navigator.push(context, MaterialPageRoute(builder: (_) => DetailsScreen(meetingId: m.id!)));
        if (context.mounted) Navigator.pop(context, false); // Refresh the project from the workspace after edits.
      }),
    ]));
  }
}
