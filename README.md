## OVDA - (Online Video Download App)

Flutter client for the download server in the `Online-vid-dl-app` repository.

It can download only the audio of the video as well :)
## Setup

1. Install Flutter 3.33 or newer.
2. Create the platform folders in this project:
   ```
   flutter create --platforms=android,ios .
   ```
   This keeps the existing `lib/` and `test/` files.
3. Apply the Android and iOS settings described in the server repository's `docs/PLATFORM_SETUP.md`.
4. Run:
   ```
   flutter pub get
   flutter run
   ```

## Connecting to the server

Start the server on your computer, then open **Settings** in the app and enter the server address and API key. The key is stored in the device's secure storage and is never written into the code.

## Notes

- Do not commit `android/local.properties`, signing keys, or any file containing an API key. The `.gitignore` covers these.
- The app needs the server running and the phone on the same Wi-Fi network.
