import 'dart:io';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

class RecordingService {
  final AudioRecorder _recorder = AudioRecorder();
  final Stopwatch _clock = Stopwatch();
  int get elapsedMs => _clock.elapsedMilliseconds;
  Future<bool> isRecording() => _recorder.isRecording();

  Future<void> start() async {
    if (!await _recorder.hasPermission()) {
      throw Exception(
          'Microphone permission is required. Allow it in Android settings.');
    }
    final dir = await getApplicationDocumentsDirectory();
    final recordings =
        await Directory(p.join(dir.path, 'recordings')).create(recursive: true);
    final path =
        p.join(recordings.path, '${DateTime.now().microsecondsSinceEpoch}.m4a');
    await _recorder.start(
        const RecordConfig(
            encoder: AudioEncoder.aacLc,
            bitRate: 64000,
            sampleRate: 22050,
            numChannels: 1),
        path: path);
    _clock.reset();
    _clock.start();
  }

  Future<void> pause() async {
    await _recorder.pause();
    _clock.stop();
  }

  Future<void> resume() async {
    await _recorder.resume();
    _clock.start();
  }

  Future<String> stop() async {
    final path = await _recorder.stop();
    _clock.stop();
    if (path == null ||
        !await File(path).exists() ||
        await File(path).length() == 0) {
      throw Exception('No audio file was created. Please try again.');
    }
    return path;
  }

  Future<void> dispose() => _recorder.dispose();
}
