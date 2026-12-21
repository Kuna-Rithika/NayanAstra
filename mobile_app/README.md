# NavAstra Mobile App

Flutter mobile application for **NavAstra – Context-Aware Reinforcement Learning for Vision-Based Navigation Assistance for Visually Impaired Users**.

## Implemented Through Day 3
- High-contrast accessible dark theme with large touch targets and TalkBack `Semantics(liveRegion: true)`
- FastAPI backend connectivity (`GET /health`, `GET /api/v1/status`, `POST /api/v1/navigate`, multipart `/api/v1/navigate/frame` ready for Day 5)
- English + Telugu Text-to-Speech (`flutter_tts`) with urgent `STOP` interruption and fallback notice
- Multi-pulse tactile feedback (`STOP` triple heavy buzz, `LEFT` double medium, `RIGHT` single medium, `FORWARD` light click)
- Persistent Server Settings (URL presets, speech speed, language, refresh interval, haptics toggle)

## Run & Test
```powershell
flutter pub get
flutter analyze
flutter test
flutter run
```
See `../docs/commands.md` for backend + emulator/phone connection instructions.
