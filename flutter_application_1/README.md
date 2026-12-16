# Aster AI

Aster is a Flutter AI assistant with a responsive dashboard, chat, session
history, and settings for the local Flask API.

## Run locally

1. Install the Python dependencies from the workspace root:

   ```powershell
   python -m pip install -r requirements.txt
   ```

2. Set `GEMINI_API_KEY` in `backend\.env`. Keep this key private and do not
   commit the `.env` file.
3. Start the backend:

   ```powershell
   Set-Location backend
   python app.py
   ```

4. In another terminal, launch the Flutter app:

   ```powershell
   Set-Location flutter_application_1
   flutter run --no-pub
   ```

The default chat endpoint is `http://127.0.0.1:5000/chat`. For an Android
emulator, open **Settings** in Aster and change it to
`http://10.0.2.2:5000/chat`. Chat history and the endpoint setting are kept
only for the current app session.

## Verify

```powershell
Set-Location flutter_application_1
flutter analyze --no-pub
flutter test --no-pub
```

The Android app permits cleartext HTTP to support a local development backend.
Use HTTPS and an appropriately restricted network policy before deploying a
production backend.
