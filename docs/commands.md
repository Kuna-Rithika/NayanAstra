# NavAstra – Beginner Command Cheat Sheet (PowerShell)

## Backend Setup (One-Time)

```powershell
# Go to the backend folder
cd "C:\Users\Public\major project\NayanAstra\backend"

# Create virtual environment using Python 3.12 (keeps NavAstra isolated)
py -3.12 -m venv .venv

# Activate the virtual environment
.\.venv\Scripts\Activate.ps1

# If PowerShell blocks script execution, run this once for your user:
# Set-ExecutionPolicy -Scope CurrentUser RemoteSigned

# Install dependencies
python -m pip install --upgrade pip
pip install -r requirements.txt
```

## Running the Backend

```powershell
cd "C:\Users\Public\major project\NayanAstra\backend"
.\.venv\Scripts\Activate.ps1

# Default dummy mode (cycles FORWARD -> LEFT -> RIGHT -> STOP)
uvicorn app.main:app --host 0.0.0.0 --port 8000 --reload
```

> Why `--host 0.0.0.0`? It lets both your PC (`localhost:8000`), the Android emulator (`10.0.2.2:8000`), and your phone on the same Wi-Fi (`http://<PC_IP>:8000`) connect to the server.

## Switching Dummy Strategies

```powershell
# Random direction on every request
$env:DUMMY_STRATEGY="random"
uvicorn app.main:app --host 0.0.0.0 --port 8000 --reload

# Always return STOP (handy for testing urgent TTS interruption)
$env:DUMMY_STRATEGY="fixed"
$env:DUMMY_FIXED_DIRECTION="STOP"
uvicorn app.main:app --host 0.0.0.0 --port 8000 --reload
```

## Running Automated Tests

```powershell
cd "C:\Users\Public\major project\NayanAstra\backend"
.\.venv\Scripts\Activate.ps1
pytest -v
```

## Finding Your PC's Wi-Fi IP (for Physical Phone Testing)

```powershell
ipconfig
# Look for "IPv4 Address" under Wireless LAN adapter Wi-Fi (e.g., 192.168.1.25)
```

## Checking Flutter / Android Outside the IDE

```powershell
flutter doctor -v
& "$env:LOCALAPPDATA\Android\Sdk\platform-tools\adb.exe" devices
& "$env:LOCALAPPDATA\Android\Sdk\emulator\emulator.exe" -list-avds
```

## Mobile App Setup & Testing (Flutter – Day 2)

```powershell
cd "C:\Users\Public\major project\NayanAstra\mobile_app"

# Install dependencies (already done once)
flutter pub get

# Check for lint/code issues
flutter analyze

# Run all unit & widget tests
flutter test

# Run on an Android emulator or connected physical phone
flutter run
```

> **Tip for Emulator vs Physical Phone:**
> - **Android Emulator:** Keep the default Server URL `http://10.0.2.2:8000` in **Server Settings**.
> - **Physical Phone (same Wi-Fi):** Run `ipconfig` on your PC, copy your **IPv4 Address**, and set `http://<YOUR_IPV4>:8000` in **Server Settings**. (Make sure the backend is started with `--host 0.0.0.0`.)
> - **USB Cable alternative:** Run `& "$env:LOCALAPPDATA\Android\Sdk\platform-tools\adb.exe" reverse tcp:8000 tcp:8000` and tap the **Localhost (127.0.0.1:8000)** preset in **Server Settings**.
