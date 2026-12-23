# NavAstra – Confirmed Member 4 Design Decisions

Recorded before starting Day 3:

1. **Target testing devices:** **Both** physical Android phone (real camera, mic, GPS, TTS) and Android Emulator (`Medium_Phone_API_37.0` / `Pixel_9`).
   - Backend URL presets kept for Emulator (`10.0.2.2:8000`), Localhost/USB `adb reverse` (`127.0.0.1:8000`), and custom Wi-Fi IP.
   - Graceful fallback UI when camera/GPS/STT is unavailable on an emulator.
2. **Voice languages (Day 3 TTS & Day 4 STT):** **English (`en-IN` / `en-US`) + Telugu (`te-IN`)**, selectable in Settings and persisted via `SharedPreferences`.
   - Clear spoken & visual notice if a device doesn't have the Telugu TTS/STT voice pack installed yet.
3. **Walking navigation (Day 6 GPS):** **Free OpenStreetMap** turn-by-turn walking routes & destination search (no paid API keys).
   - Live GPS (`geolocator`), destination search & reverse geocoding (`"where am I"`), turn-by-turn walking steps, proper `User-Agent`, caching, and offline fallback.
4. **Android SDK / NDK setup:** User is installing **NDK `28.2.13676358`** and **Android 16 (API 36)** in Android Studio → SDK Manager.

## Pending Confirmations (Optional — Can Share Anytime)
- **Members 1–3 AI specs:** Expected input frame size/FPS (e.g., `640×480` JPEG at 1–2 FPS), any extra outputs beyond `FORWARD`/`LEFT`/`RIGHT`/`STOP` + `obstacles`, and whether the backend will ever need Telugu instructions directly from FastAPI.
- **Git repository:** Connected to `https://github.com/Kuna-Rithika/NayanAstra.git` on branch `member-4` (`C:\Users\Public\major project\NayanAstra\`).
- **Physical phone details:** Android version/model for permission & Telugu voice pack checks.
