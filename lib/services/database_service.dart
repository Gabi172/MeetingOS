import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart' as p;
import '../models/records.dart';

class DatabaseService {
  DatabaseService._();
  static final instance = DatabaseService._();
  Future<Database>? _opening;

  Future<Database> get database => _opening ??= _open();

  Future<Database> _open() async {
    final path = p.join(await getDatabasesPath(), 'meeting_os.db');
    return openDatabase(path, version: 2,
        onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
        onCreate: (db, version) async {
          await db.execute('''CREATE TABLE meetings (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          title TEXT NOT NULL, project TEXT NOT NULL, date TEXT NOT NULL,
          audio_path TEXT NOT NULL, duration_ms INTEGER NOT NULL,
          bubbles TEXT NOT NULL, transcript TEXT NOT NULL, summary TEXT NOT NULL,
          decisions TEXT NOT NULL, agenda TEXT NOT NULL
        )''');
          await _createCommitments(db);
        },
        onUpgrade: (db, oldVersion, newVersion) async {
          if (oldVersion < 2) {
            await db.execute('ALTER TABLE commitments RENAME TO commitments_old');
            await _createCommitments(db);
            await db.execute('''INSERT INTO commitments
            (id, meeting_id, task, owner, completed, project)
            SELECT c.id, c.meeting_id, c.task, c.owner, c.completed, m.project
            FROM commitments_old c JOIN meetings m ON c.meeting_id = m.id''');
            await db.execute('DROP TABLE commitments_old');
          }
        });
  }

  Future<void> _createCommitments(Database db) async {
    await db.execute('''CREATE TABLE commitments (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      meeting_id INTEGER REFERENCES meetings(id) ON DELETE CASCADE,
      task TEXT NOT NULL COLLATE NOCASE, owner TEXT NOT NULL COLLATE NOCASE,
      completed INTEGER NOT NULL DEFAULT 0,
      project TEXT NOT NULL DEFAULT 'Inbox',
      UNIQUE(meeting_id, task, owner)
    )''');
  }

  Future<int> insertMeeting(Meeting meeting) async =>
      (await database).insert('meetings', meeting.toMap());

  Future<List<Meeting>> getMeetings() async {
    final rows = await (await database).query('meetings', orderBy: 'date DESC');
    return rows.map(Meeting.fromMap).toList();
  }

  Future<Meeting> getMeeting(int id) async {
    final rows = await (await database).query('meetings', where: 'id = ?', whereArgs: [id]);
    return Meeting.fromMap(rows.single);
  }

  Future<void> updateMeeting(int id, Map<String, Object?> values) async {
    await (await database).update('meetings', values, where: 'id = ?', whereArgs: [id]);
  }

  Future<List<Commitment>> getCommitments({int? meetingId}) async {
    final rows = await (await database).rawQuery('''SELECT c.id, c.meeting_id, c.task, c.owner, c.completed,
      COALESCE(m.project, c.project) AS project
      FROM commitments c LEFT JOIN meetings m ON c.meeting_id = m.id
      ${meetingId == null ? '' : 'WHERE c.meeting_id = ?'}
      ORDER BY c.completed, c.id DESC''', meetingId == null ? [] : [meetingId]);
    return rows.map(Commitment.fromMap).toList();
  }

  Future<void> saveAnalysis(int meetingId, MeetingAnalysis analysis) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.update('meetings', {'transcript': analysis.transcript,
        'summary': analysis.summary, 'decisions': analysis.decisions, 'agenda': analysis.agenda},
          where: 'id = ?', whereArgs: [meetingId]);
      for (final item in analysis.tasks) {
        await txn.insert('commitments', Commitment(meetingId: meetingId,
            task: item.task, owner: item.owner.isEmpty ? 'Unassigned' : item.owner).toMap(),
            conflictAlgorithm: ConflictAlgorithm.ignore);
      }
    });
  }

  Future<void> addCommitment(Commitment item) async {
    await (await database).insert('commitments', item.toMap());
  }

  Future<void> updateCommitment(Commitment item) async {
    final values = item.toMap()..remove('id');
    await (await database).update('commitments', values,
        where: 'id = ?', whereArgs: [item.id]);
  }

  Future<void> setCompleted(int id, bool completed) async {
    await (await database).update('commitments', {'completed': completed ? 1 : 0},
        where: 'id = ?', whereArgs: [id]);
  }

  Future<void> deleteCommitment(int id) async {
    await (await database).delete('commitments', where: 'id = ?', whereArgs: [id]);
  }

  Future<void> deleteMeeting(int id) async {
    await (await database).delete('meetings', where: 'id = ?', whereArgs: [id]);
  }
}
