MeetingOS — Record. Remember. Act.
Mobile Application Development · Final Project  
Computer Network Engineering · Flutter / Dart · V1 prototype
MeetingOS is the first working version of a context-aware meeting operating system. It aims to turn individual meetings into a continuous project memory: record conversations, retrieve previous decisions and track commitments. The original long-term vision is a desktop meeting workspace with calendar-aware context, smart filing and a non-intrusive meeting assistant. The current version focuses on a practical Android implementation.
Features
Record microphone audio on Android; pause, resume, and save recordings locally.
Add timestamp bookmarks (Bubbles) and replay the original audio from a saved moment.
Organize meetings under project labels and view past meetings and pending commitments.
Optionally transcribe and analyze recordings through a real Gemini API integration.
Review and edit transcripts, summaries, decisions, agenda and AI-suggested tasks before saving.
Add, edit, complete and delete independent or meeting-linked tasks.
Persist meetings and commitments in SQLite across application restarts.
Technology and architecture
Layer	Technology
Interface	Flutter / Dart, Material widgets, Navigator and setState
Recording and playback	record, just_audio, local audio files
Local data	sqflite (SQLite), path, path_provider
Networking	HTTP, HTTPS, JSON, async/await
Hosted backend	Python, Gunicorn, Render
External AI	Google Gemini API
```text
Android app ── HTTPS POST /analyze ──> Render backend ──> Gemini API
    │                    <── structured JSON response ──────┘
    ├── Local audio files
    └── SQLite (reviewed analysis, projects and commitments)
```
Running the Flutter app
Prerequisites: Flutter SDK, Android SDK and an Android device/emulator with microphone permission. This prototype targets Android, not Windows desktop or web. Use the dependency versions in `pubspec.yaml` and `pubspec.lock`. The developed project uses Android minSdk 24 or higher.
```bash
flutter pub get
flutter analyze
flutter test
flutter devices
flutter run -d YOUR_ANDROID_DEVICE_ID
```
To build an APK, ensure the main Android manifest includes `android.permission.INTERNET` and `android.permission.RECORD_AUDIO`, then run:
```bash
flutter build apk --release
```
Output: `build/app/outputs/flutter-apk/app-release.apk`. Install and test on an Android device. No local Python server or USB connection is required for the installed app to use the hosted API.
Real API integration
The Flutter client (`lib/services/api_service.dart`) sends M4A audio as base64 JSON to the configured HTTPS endpoint, `/analyze`, with a bearer demo access code. The default endpoint is the deployed Render service. The endpoint can be overridden with `--dart-define=MEETINGOS_API_URL=https://YOUR-SERVICE.onrender.com/analyze`.
The backend validates the demo access code, calls the real Gemini API, and forwards the structured response. `decodeRemoteEnvelope` extracts the model output and `MeetingAnalysis.fromJson` converts it into Dart objects. The response contains transcript, summary, decisions, agenda and suggested tasks. The user reviews the output before saving it. The phone does not need a Gemini API key.
For the evaluation, request the demo access code from the developer privately. The code is retained in app session memory only; never commit it or the Gemini API key. Recording and local playback can be used without AI access. AI analysis requires internet and an available backend.
Backend deployment (optional for independent hosting)
The cloud backend source is included under `backend/` if copied from the supplied cloud backend package. Deploy that folder to Render as a Python web service, using:
Build: `pip install -r requirements.txt`
Start: `gunicorn --bind 0.0.0.0:$PORT --workers 1 --threads 2 --timeout 210 server:app`
Health check: `/health`
Private environment variables: `GEMINI_API_KEY`, `GEMINI_MODEL`, `MEETINGOS_ACCESS_CODE`.
Set the model to an audio-capable Gemini model supported by your account. Generate a strong random demo code (at least 24 characters). Configure the Flutter endpoint to the deployed HTTPS URL. Do not publish secret values. The hosted service used in the classroom demo was tested on a physical Android phone without a local server or USB connection.
Database
The local SQLite database (`meeting_os.db`) has two tables:
Table	Data
`meetings`	ID, title, project, date, audio path, duration, Bubbles JSON, transcript, summary, decisions, agenda
`commitments`	ID, optional meeting ID, task, owner, completion status, project
One meeting can have many linked commitments. Standalone commitments have no meeting ID. Deleting a meeting cascades to its linked commitments. Projects are labels, not a separate table. Audio is stored in files, not database blobs. CRUD operations and an analysis-saving transaction are implemented by `DatabaseService`.
Implementation Trace Notes / OOP
Abstraction: `ApplicationRecordBase` defines the shared `displayTitle` and `toMap()` contract.
Inheritance: `Meeting` and `Commitment` extend the base record class.
Polymorphism: `RecordTitle` accepts an `ApplicationRecordBase`; the actual subclass determines its displayed title.
Encapsulation: `DatabaseService` hides initialization in `_open()` and `_opening`; `RecordingService` manages recording details behind methods.
Data conversion: `fromMap`, `toMap`, `fromJson`, `jsonDecode`, and `jsonEncode` connect data models with SQLite and API responses.
Asynchronous work: `Future`, `async` and `await` are used for database access, file operations and HTTP requests; UI screens use `setState` and navigation.
Demonstration and limitations
Record a short non-sensitive sample, add a Bubble, save the meeting, replay a timestamp, request AI analysis with upload consent, review the results, save a task and mark it completed. Reopen the project to see its history and pending commitments. Test offline recording/playback and an API failure separately.
Audio and records are stored locally on the phone. Optional analysis transmits audio to the hosted backend and Gemini; this is not fully offline or zero-retention processing. The demo backend does not intentionally save uploaded audio to disk, but provider data policies apply. Obtain consent before recording or uploading others' conversations. AI results can be inaccurate and require review. The classroom backend has a shared access code and process-level rate limits, not full user authentication. The analysis limit is 14 MB per audio file; hosting availability, provider quota and connectivity may affect results.
Future roadmap
Calendar integration (Google Calendar / Outlook) and attendee-aware pre-flight context briefs.
Smart filing and suggested project tags, with manual control.
Desktop support and system-audio recording.
Live transcription, optional silent Whisper reminders, and better cross-meeting commitment matching.
Individual authentication, team collaboration and stronger privacy controls.
These are proposed features, not capabilities of the current Android prototype. V1 proves the record–remember–act workflow and establishes the foundation for future development.