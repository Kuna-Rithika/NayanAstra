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

## 2. How Members 1–3 Plug In the Real Model (5 Steps)

1. Add your model dependencies (e.g., `ultralytics`, `opencv-python-headless`, `torch`, `stable-baselines3`) to `backend/requirements.txt` (or a separate requirements file).
2. Open `backend/app/services/ai_engine/real_engine.py`.
3. In `RealNavigationEngine.__init__()`:
   - Load object detection (YOLO), depth estimator, and RL policy **once at startup** (not per request!).
4. In `RealNavigationEngine.predict(...)`:
   - Handle `image_bytes is None` safely (return a conservative `STOP` or fallback response).
   - Decode `image_bytes` → frame array (`cv2.imdecode` or `PIL.Image.open`).
   - Run detection + depth + RL policy → map action to `Direction.FORWARD | LEFT | RIGHT | STOP`.
   - Return `NavigationResponse(...)` with `engine="real"`, `model_version`, `direction`, `instruction`, `confidence`, `obstacles` (`label`, `confidence`, `distance_m`, `position`), `distance_m`, `frame_received=True`, and `frame_info=frame_info`.
5. Set environment variable `AI_ENGINE=real` (in `backend/.env` or PowerShell) and restart `uvicorn`.
   - Note: FastAPI already runs `predict(...)` inside `asyncio.to_thread(...)`, so CPU/GPU inference won't block async I/O.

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
