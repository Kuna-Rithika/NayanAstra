# NavAstra API Contract (v1)

This contract decouples **Member 4** (Flutter + FastAPI) from **Members 1–3** (Computer Vision + Reinforcement Learning models).

## Base URLs
- Local PC (Swagger / curl): `http://localhost:8000`
- Android Emulator → PC: `http://10.0.2.2:8000`
- Physical Android Phone → PC (same Wi-Fi): `http://<YOUR_PC_LAN_IP>:8000`

## Endpoints

### 1. `GET /health`
Quick liveness check.
```json
{
  "status": "ok",
  "app": "NavAstra Backend",
  "version": "0.1.0",
  "engine": "dummy"
}
```

### 2. `GET /api/v1/status`
Reports active AI engine (`dummy` or `real`) and supported directions.

### 3. `POST /api/v1/navigate` (JSON – no camera frame)
Useful for Day 2 connection tests and emulators without a camera.

Request body (all fields optional):
```json
{
  "location": {
    "latitude": 17.3850,
    "longitude": 78.4867,
    "heading": 90.0,
    "speed_mps": 1.1
  },
  "voice_command": "start navigation",
  "session_id": "abc-123"
}
```

### 4. `POST /api/v1/navigate/frame` (`multipart/form-data`)
Main endpoint for live navigation with camera frames.

Form fields:
- `image` *(required)* — JPEG, PNG, or WebP file (default max 10 MB)
- `latitude` *(optional float)*
- `longitude` *(optional float)*
- `heading` *(optional float, 0–360)*
- `speed_mps` *(optional float, >= 0)*
- `voice_command` *(optional string)*
- `session_id` *(optional string)*

## Standard Response (Both `/navigate` and `/navigate/frame`)
```json
{
  "direction": "STOP",
  "instruction": "Stop. Obstacle detected ahead.",
  "confidence": 0.85,
  "obstacles": [
    {
      "label": "simulated_obstacle",
      "confidence": 0.9,
      "distance_m": 1.2,
      "position": "center"
    }
  ],
  "distance_m": 1.2,
  "engine": "dummy",
  "model_version": "dummy-v1",
  "frame_received": true,
  "frame_info": {
    "filename": "frame.jpg",
    "content_type": "image/jpeg",
    "size_bytes": 20480
  },
  "timestamp": "2026-12-21T07:25:00Z"
}
```

### Allowed `direction` values
- `FORWARD`
- `LEFT`
- `RIGHT`
- `STOP`

## Error Responses
| HTTP Status | Meaning | Example Cause |
|---|---|---|
| `400 Bad Request` | Invalid image upload | Empty file, unsupported MIME/extension, or spoofed non-image bytes |
| `413 Content Too Large` | Frame exceeds limit | Image larger than `MAX_UPLOAD_SIZE_MB` (default `10 MB`) |
| `422 Unprocessable Content` | Validation error | Missing `image`, out-of-range GPS, or `latitude` sent without `longitude` |

## How Members 1–3 Plug In the Real AI Model Later
1. Implement `RealNavigationEngine.predict(...)` in `backend/app/services/ai_engine/real_engine.py`.
2. Return a `NavigationResponse` using the exact JSON shape above.
3. Set environment variable `AI_ENGINE=real` and restart `uvicorn`.
4. **No changes are needed** in the API routes or the Flutter mobile app.
