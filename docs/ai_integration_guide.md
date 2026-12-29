# NavAstra – Team AI Integration & Hardware Testing Guide

This guide explains how **Members 1–3** (Computer Vision, Depth Estimation, and Reinforcement Learning) plug their real models into **Member 4's** FastAPI backend **without changing any API routes or Flutter mobile app code**.

---

## 1. What the Flutter App Sends

On every guidance tick (default every `2 s`, configurable `1–10 s` in Settings):

- **When camera is ready:** `POST /api/v1/navigate/frame` (`multipart/form-data`)
  - `image`: rear-camera **JPEG** (`ResolutionPreset.medium`, ~480p–720p, `enableAudio: false`)
  - `latitude`, `longitude`, `heading` (`0–360`), `speed_mps` (`>= 0`) — optional, sent when GPS has a fix
  - `voice_command`: optional transcript string
  - `session_id`: stable per-app-launch string for session tracking
- **When camera is off/unavailable:** `POST /api/v1/navigate` (JSON) with the same optional metadata fields.

---

## 2. Teammate Branch Integration Status (Implemented in `real_engine.py`)

`backend/app/services/ai_engine/real_engine.py` and `team_adapters.py` now directly integrate all three teammates' code interfaces from the repository branches:

| Member | Branch | Integrated Component | Weights Status |
|---|---|---|---|
| **Member 1** | `origin/main` (`ObjectDetection/`) | `YoloObjectDetectorAdapter` (`yolo26n.pt`, `conf=0.25`, `imgsz=640` + optional pothole model) | `yolo26n.pt` auto-downloads; **`pothole_best.pt` is missing from `origin/main`** — place at `backend/models/pothole_best.pt` |
| **Member 2** | `origin/member-2-vision` (`depth_estimation/`) | `DepthAnythingV2Adapter` (`depth-anything/Depth-Anything-V2-Small-hf`, safe clamped median bbox depth, 5-sector closeness) | Pretrained HF model auto-downloads on first run |
| **Member 3** | `origin/main` (`ReinforcementLearning/`) | `PpoPolicyAdapter` (exact 8-float observation + `0=FORWARD, 1=LEFT, 2=RIGHT, 3=STOP`) | **`ppo_navigation_v2.zip` is missing from `origin/main`** — place at `backend/models/ppo_navigation_v2.zip` (uses transparent `rules-fallback(no-rl-zip)` until added) |

> **Honest depth note:** `Depth-Anything-V2-Small-hf` produces **relative inverse depth** (not metric metres), so `distance_m` is left `null` until calibrated rather than reporting misleading metre values.

### Activating `AI_ENGINE=real`
1. Install the optional heavy ML dependencies inside `backend/.venv`:
   ```powershell
   pip install -r requirements-ai.txt
   ```
2. Optionally drop `pothole_best.pt` and `ppo_navigation_v2.zip` into `backend/models/` (see `backend/models/README.md`).
3. Copy `backend/.env.example` → `backend/.env`, set `AI_ENGINE=real`, and restart `uvicorn`.
   - FastAPI already runs `predict(...)` inside `asyncio.to_thread(...)`, so CPU/GPU inference won't block async I/O.

> **Important:** Do **not** rename response keys or add required request fields without updating `docs/api_contract.md` and `mobile_app/lib/domain/models/navigation_response.dart`.

---

## 3. First-Time Hardware Testing Checklist (After Installing NDK)

1. **Install NDK `28.2.13676358`** (and optional Android 16 / API 36) via Android Studio → **SDK Manager → SDK Tools → NDK (Side by side)**.
2. **Create backend `.venv` inside `NayanAstra\backend`** (one-time, `.venv` is gitignored):
   ```powershell
   cd "C:\Users\Public\major project\NayanAstra\backend"
   py -3.12 -m venv .venv
   .\.venv\Scripts\Activate.ps1
   pip install -r requirements.txt
   uvicorn app.main:app --host 0.0.0.0 --port 8000 --reload
   ```
3. **Connect Android phone or emulator:**
   - **Emulator:** Keep default Server URL `http://10.0.2.2:8000`.
   - **Physical phone (same Wi-Fi):** Run `ipconfig`, enter `http://<PC_IPV4>:8000` in **Server Settings → Save & Test Connection**.
   - **Physical phone (USB cable):** Run `& "$env:LOCALAPPDATA\Android\Sdk\platform-tools\adb.exe" reverse tcp:8000 tcp:8000` and select **Localhost (127.0.0.1:8000)**.
4. **Verify on device:**
   - [ ] `flutter build apk --debug` succeeds and installs on phone/emulator.
   - [ ] Grant Camera, Microphone, and Location permissions sequentially when prompted.
   - [ ] Rear camera preview renders clearly (not stretched) and FastAPI logs `POST /api/v1/navigate/frame 200`.
   - [ ] Verify English TTS + `STOP` urgent interruption + multi-pulse vibration.
   - [ ] Install **Telugu (India)** voice/speech pack in Android Settings if testing Telugu TTS & STT.
   - [ ] Enable **TalkBack-quiet mode** in Settings when Android TalkBack is turned ON to prevent double speech.
   - [ ] Test **Where Am I?** and **Find Walking Route** with internet enabled, and verify offline coordinate fallback with airplane mode/no internet.
   - [ ] Verify locking the screen / switching apps pauses guidance and releases the camera lock.
