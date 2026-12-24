import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../models/records.dart';

class ApiService {
  // The URL is public configuration, not an API credential.
  static const endpoint = String.fromEnvironment('MEETINGOS_API_URL',
      defaultValue: 'https://meetingos-backend-3lgh.onrender.com/analyze');

  // Demo access code is entered by the authorized tester, never built into the app.
  static String? accessCode;

  Future<MeetingAnalysis> analyzeAudio(String audioPath) async {
    final file = File(audioPath);
    if (!await file.exists()) throw Exception('The local audio file is missing.');
    if (await file.length() > 14000000) {
      throw Exception('Audio exceeds the 14 MB analysis limit. Your recording is still saved.');
    }
    final uri = Uri.parse(endpoint);
    if (uri.scheme != 'https' && !(kDebugMode && uri.scheme == 'http' && uri.host == '127.0.0.1')) {
      throw Exception('AI service is not configured for this release. Your recording is saved.');
    }
    if (uri.scheme == 'https' && (accessCode == null || accessCode!.isEmpty)) {
      throw Exception('Enter the MeetingOS demo access code first.');
    }
    late http.Response response;
    try {
      response = await http.post(uri,
        headers: {
          'Content-Type': 'application/json',
          if (uri.scheme == 'https') 'Authorization': 'Bearer ${accessCode!}',
        },
        body: jsonEncode({'audio': base64Encode(await file.readAsBytes())}),
      ).timeout(const Duration(minutes: 4));
    } catch (_) {
      throw Exception('Analysis service is unavailable. Try again later. Your recording is saved.');
    }
    if (response.statusCode == 401) {
      accessCode = null;
      throw Exception('Incorrect demo access code. Tap Transcribe & analyze to try again. Your recording is saved.');
    }
    if (response.statusCode == 429) {
      throw Exception('The analysis service is busy or has reached its demo limit. Your recording is saved.');
    }
    if (response.statusCode == 503) {
      throw Exception('AI service temporarily unavailable. Your recording is saved.');
    }
    if (response.statusCode != 200) {
      throw Exception('Analysis failed (HTTP ${response.statusCode}). Your recording is saved.');
    }
    return decodeRemoteEnvelope(response.body);
  }

  // Parse the structured response forwarded by our service.
  static MeetingAnalysis decodeRemoteEnvelope(String body) {
    final json = jsonDecode(body) as Map<String, dynamic>;
    if (json['status'] != 'completed') throw Exception('Analysis did not complete. Try again.');
    final buffer = StringBuffer();
    for (final step in (json['steps'] as List? ?? [])) {
      if (step['type'] == 'model_output') {
        for (final part in (step['content'] as List? ?? [])) {
          if (part['type'] == 'text') buffer.write(part['text']);
        }
      }
    }
    if (buffer.isEmpty) throw Exception('The API returned no analysis.');
    return MeetingAnalysis.fromJson(jsonDecode(buffer.toString()) as Map<String, dynamic>);
  }
}
