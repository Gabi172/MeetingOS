import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:meeting_os/models/records.dart';
import 'package:meeting_os/services/api_service.dart';

void main() {
  test('Meeting round trip keeps Bubbles and project', () {
    final meeting = Meeting(
        id: 1,
        title: 'Test',
        project: 'Course',
        date: '2026-12-23T20:00:00Z',
        audioPath: '/test.m4a',
        durationMs: 4000,
        bubbles: const [Bubble(2000, 'Decision')]);
    final result = Meeting.fromMap(meeting.toMap());
    expect(result.project, 'Course');
    expect(result.bubbles.single.milliseconds, 2000);
    expect(result.displayTitle, 'Test');
  });
  test('Record polymorphism and task completion', () {
    final ApplicationRecordBase record = Commitment(
        id: 1, meetingId: 2, task: 'Test API', owner: 'Me', completed: true);
    expect(record.displayTitle, 'Test API');
    expect(Commitment.fromMap(record.toMap()).completed, true);
  });
  test('Decode documented Gemini response shape', () {
    final payload = {
      'status': 'completed',
      'steps': [
        {
          'type': 'model_output',
          'content': [
            {
              'type': 'text',
              'text': jsonEncode({
                'transcript': 'Hello',
                'summary': 'Test',
                'decisions': '',
                'agenda': '',
                'tasks': [
                  {'task': 'Review', 'owner': 'Me'}
                ]
              })
            }
          ]
        }
      ]
    };
    final a = ApiService.decodeRemoteEnvelope(jsonEncode(payload));
    expect(a.transcript, 'Hello');
    expect(a.tasks.single.task, 'Review');
  });
  test('Reject incomplete API response', () {
    expect(() => ApiService.decodeRemoteEnvelope('{"status":"failed"}'),
        throwsException);
  });
  test(
      'Duration formatting', () => expect(formatDuration(3661000), '01:01:01'));
}
