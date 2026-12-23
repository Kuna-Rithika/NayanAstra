# NavAstra Mobile App

Flutter mobile application for **NavAstra – Context-Aware Reinforcement Learning for Vision-Based Navigation Assistance for Visually Impaired Users**.

## Implemented Through Day 7
- High-contrast accessible dark theme with large touch targets, TalkBack `Semantics`, and **TalkBack-quiet mode** (prevents double speech with `flutter_tts`)
- FastAPI backend connectivity (`GET /health`, `GET /api/v1/status`, `POST /api/v1/navigate`, multipart `POST /api/v1/navigate/frame`)
- Rear camera preview & throttled JPEG frame streaming (`camera` + `enableAudio: false`) with lifecycle pause/release, temp-file cleanup, and graceful metadata-only fallback on emulators
- Live GPS & free OpenStreetMap walking navigation (`geolocator`, Nominatim search & reverse geocoding for `"Where Am I"`, OSRM pedestrian turn-by-turn routes — no paid API keys)
- English + Telugu Text-to-Speech (`flutter_tts`) with urgent `STOP` interruption and fallback notice
- English + Telugu Speech-to-Text voice commands (`speech_to_text` + `permission_handler`) — `"start navigation"`, `"stop"`, `"repeat"`, `"next"`, `"where am I"`, `"Telugu"`, `"English"`, `"settings"`, `"help"`
- Multi-pulse tactile feedback (`STOP` triple heavy buzz, `LEFT` double medium, `RIGHT` single medium, `FORWARD` light click)
- Persistent Server Settings (URL presets, speech speed, language, refresh interval, haptics, camera streaming, GPS, TalkBack-quiet mode)

See `../docs/ai_integration_guide.md` for Members 1–3 AI handoff steps and the physical-device testing checklist.

## Run & Test
```powershell
flutter pub get
flutter analyze
flutter test
flutter run
```
See `../docs/commands.md` for backend + emulator/phone connection instructions.
