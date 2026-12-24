import 'dart:convert';

// A common interface for records displayed in the workspace.
abstract class ApplicationRecordBase {
  final int? id;
  const ApplicationRecordBase({this.id});
  String get displayTitle;
  Map<String, Object?> toMap();
}

class Meeting extends ApplicationRecordBase {
  final String title, project, date, audioPath, transcript, summary, decisions, agenda;
  final int durationMs;
  final List<Bubble> bubbles;
  const Meeting({super.id, required this.title, required this.project,
    required this.date, required this.audioPath, required this.durationMs,
    this.bubbles = const [], this.transcript = '', this.summary = '',
    this.decisions = '', this.agenda = ''});

  @override
  String get displayTitle => title;

  @override
  Map<String, Object?> toMap() => {
    if (id != null) 'id': id, 'title': title, 'project': project,
    'date': date, 'audio_path': audioPath, 'duration_ms': durationMs,
    'bubbles': jsonEncode(bubbles.map((b) => b.toMap()).toList()),
    'transcript': transcript, 'summary': summary, 'decisions': decisions, 'agenda': agenda,
  };

  factory Meeting.fromMap(Map<String, Object?> map) => Meeting(
    id: map['id'] as int, title: map['title'] as String, project: map['project'] as String,
    date: map['date'] as String, audioPath: map['audio_path'] as String,
    durationMs: map['duration_ms'] as int,
    bubbles: (jsonDecode(map['bubbles'] as String) as List)
        .map((b) => Bubble.fromMap(Map<String, dynamic>.from(b as Map))).toList(),
    transcript: map['transcript'] as String, summary: map['summary'] as String,
    decisions: map['decisions'] as String, agenda: map['agenda'] as String,
  );
}

class Bubble {
  final int milliseconds;
  final String label;
  const Bubble(this.milliseconds, this.label);
  Map<String, Object?> toMap() => {'ms': milliseconds, 'label': label};
  factory Bubble.fromMap(Map<String, dynamic> map) => Bubble(map['ms'] as int, map['label'] as String);
}

class Commitment extends ApplicationRecordBase {
  final int? meetingId;
  final String task, owner;
  final bool completed;
  final String project;
  const Commitment({super.id, required this.meetingId, required this.task,
    required this.owner, this.completed = false, this.project = ''});

  @override
  String get displayTitle => task;
  @override
  Map<String, Object?> toMap() => {
    if (id != null) 'id': id, 'meeting_id': meetingId,
    'task': task, 'owner': owner, 'completed': completed ? 1 : 0, 'project': project,
  };
  factory Commitment.fromMap(Map<String, Object?> map) => Commitment(
    id: map['id'] as int, meetingId: map['meeting_id'] as int?,
    task: map['task'] as String, owner: map['owner'] as String,
    completed: map['completed'] == 1, project: map['project'] as String? ?? '',
  );
}

class SuggestedTask {
  final String task, owner;
  const SuggestedTask(this.task, this.owner);
  factory SuggestedTask.fromJson(Map<String, dynamic> json) => SuggestedTask(
    (json['task'] as String).trim(), (json['owner'] as String).trim(),
  );
}

class MeetingAnalysis {
  final String transcript, summary, decisions, agenda;
  final List<SuggestedTask> tasks;
  const MeetingAnalysis({required this.transcript, required this.summary,
    required this.decisions, required this.agenda, required this.tasks});
  factory MeetingAnalysis.fromJson(Map<String, dynamic> json) => MeetingAnalysis(
    transcript: json['transcript'] as String, summary: json['summary'] as String,
    decisions: json['decisions'] as String, agenda: json['agenda'] as String,
    tasks: (json['tasks'] as List).map((t) => SuggestedTask.fromJson(
        Map<String, dynamic>.from(t as Map))).where((t) => t.task.isNotEmpty).toList(),
  );
}

String formatDuration(int ms) {
  final d = Duration(milliseconds: ms);
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(d.inHours)}:${two(d.inMinutes % 60)}:${two(d.inSeconds % 60)}';
}

String formatDate(String date) {
  final d = DateTime.parse(date).toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${d.year}-${two(d.month)}-${two(d.day)} · ${two(d.hour)}:${two(d.minute)}';
}
