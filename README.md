# NayanAstra
Vision-based context-aware navigation framework using reinforcement learning for visually impaired individuals.

---

## Member 4 – Mobile Application & FastAPI Backend (Days 1–7 Complete)

This branch (`member-4`) contains the independently maintainable Member 4 components:

- **`backend/`** — Python FastAPI service with pluggable `NavigationEngine` architecture (`dummy` engine returning `FORWARD`, `LEFT`, `RIGHT`, or `STOP`; `real_engine.py` ready for Members 1–3 CV + RL models).
- **`mobile_app/`** — Accessible high-contrast Flutter app with TalkBack semantics & TalkBack-quiet mode, backend connectivity, rear-camera throttled frame streaming (`camera`), live GPS + free OpenStreetMap walking navigation (`geolocator` + Nominatim/OSRM), English + Telugu Text-to-Speech (`flutter_tts`) with urgent `STOP` interruption, English + Telugu Speech-to-Text voice commands (`speech_to_text`), and multi-pulse haptic patterns.
- **`docs/`** — Shared [API contract](docs/api_contract.md), [AI integration & hardware guide](docs/ai_integration_guide.md), [beginner commands](docs/commands.md), and [design decisions](docs/decisions.md).

### Quick Start – Backend
```powershell
cd backend
py -3.12 -m venv .venv
.\.venv\Scripts\Activate.ps1
pip install -r requirements.txt
uvicorn app.main:app --host 0.0.0.0 --port 8000 --reload
```
- Swagger UI: `http://localhost:8000/docs`
- Health check: `http://localhost:8000/health`

### Quick Start – Flutter Mobile App
```powershell
cd mobile_app
flutter pub get
flutter analyze
flutter test
flutter run
```
