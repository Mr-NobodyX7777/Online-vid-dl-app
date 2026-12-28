# OVDA (Online Video Download App)

A Flutter app for Android and iOS that controls a personal download server. Paste a link, pick a quality, and the server downloads it. Then preview the video, save it to your phone, or share it.

The app does not download anything itself. It sends requests to the server (see the [server repository](https://github.com/Mr-NobodyX7777/Online-vid-dl-server)), which does the work with yt-dlp and FFmpeg. The server must be running on a computer on the same Wi-Fi network as your phone.

## Features

- Connect to the server with its address and API key. The key is stored in the Keychain (iOS) or Keystore (Android), never in the code.
- Inspect a link to see its title, thumbnail, and available qualities before downloading.
- Choose video (best or a chosen maximum height) or audio (MP3, M4A, WAV, FLAC).
- Queue view with live progress, speed, and ETA. Cancel, retry, or remove jobs.
- Library of finished downloads.
- **Preview** plays the video inside the app, with seeking, fullscreen, fill mode, and controls that hide while playing. Rotating to landscape enters fullscreen.
- **Download** saves a copy to the phone's Downloads folder (Android 10 or newer). On iOS, it keeps the copy in the app.
- **Share** opens the system share sheet, so you can save to Files, Google Drive, or another app.
- Links shared from other apps (for example, YouTube) are added to the queue with your default settings. This needs the platform setup below.

## Requirements

- Flutter 3.33 or newer
- Android: Android Studio, or the Android SDK with platform 37 installed
- iOS: a Mac with Xcode, and an Apple ID to sign in on your device
- A running server on your network

## Getting started

### 1. Create the platform folders

This repository contains only the Dart code. Generate the Android and iOS folders once:

```bash
flutter create --platforms=android,ios .
flutter pub get
```

This keeps the existing `lib/` and `test/` files. Check that `pubspec.yaml` still lists the packages from this repo.

### 2. Apply the platform settings

The steps below are required for network access, sharing, and Downloads to work.

#### Android

**`android/app/src/main/AndroidManifest.xml`**

Add `usesCleartextTraffic` to the opening `<application>` tag. The server uses plain HTTP on your home network:

```xml
<application
    android:usesCleartextTraffic="true"
    android:label="OVDA"
    ...>
```

Inside the main `<activity>`, add an intent filter so the app appears in the share sheet for links, and set `launchMode` so a share while the app is open doesn't start a second copy:

```xml
<activity
    android:launchMode="singleTop"
    ...>
    <intent-filter>
        <action android:name="android.intent.action.SEND" />
        <category android:name="android.intent.category.DEFAULT" />
        <data android:mimeType="text/plain" />
    </intent-filter>
</activity>
```

**`android/app/build.gradle.kts`**

Set the compile SDK to 37, which the sharing plugin requires:

```kotlin
android {
    compileSdk = 37
    // ...
}
```

Install Android SDK platform 37 from Android Studio's SDK Manager first.

**`android/app/src/main/kotlin/<your package path>/MainActivity.kt`**

To save into the public Downloads folder, the app needs a small native method. Replace the file's contents with this, adjusting the `package` line to match your project:

```kotlin
package com.example.youtube_dl_mobile

import android.content.ContentValues
import android.os.Build
import android.provider.MediaStore
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    private val channelName = "youtube_dl_mobile/media"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "saveToDownloads" -> {
                        val path = call.argument<String>("path")
                        val name = call.argument<String>("name")
                        val mime = call.argument<String>("mime") ?: "application/octet-stream"
                        if (path == null || name == null) {
                            result.error("bad_args", "Missing file path or name.", null)
                        } else {
                            try {
                                result.success(saveToDownloads(File(path), name, mime))
                            } catch (e: Exception) {
                                result.error("save_failed", e.message ?: "Could not save the file.", null)
                            }
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    /// Copies the file into the public Downloads folder using MediaStore (no storage permission needed).
    private fun saveToDownloads(source: File, name: String, mime: String): String {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) {
            throw IllegalStateException("Saving to Downloads needs Android 10 or newer.")
        }
        val folder = "Download/YouTubeDL"
        val collection = MediaStore.Downloads.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY)
        val values = ContentValues().apply {
            put(MediaStore.MediaColumns.DISPLAY_NAME, name)
            put(MediaStore.MediaColumns.MIME_TYPE, mime)
            put(MediaStore.MediaColumns.RELATIVE_PATH, folder)
            put(MediaStore.MediaColumns.IS_PENDING, 1)
        }
        val resolver = contentResolver
        val uri = resolver.insert(collection, values)
            ?: throw IllegalStateException("Could not create the file in Downloads.")
        try {
            val out = resolver.openOutputStream(uri)
                ?: throw IllegalStateException("Could not open the file for writing.")
            out.use { output -> source.inputStream().use { input -> input.copyTo(output) } }
            val done = ContentValues().apply { put(MediaStore.MediaColumns.IS_PENDING, 0) }
            resolver.update(uri, done, null, null)
        } catch (e: Exception) {
            resolver.delete(uri, null, null)
            throw e
        }
        return "$folder/$name"
    }
}
```

#### iOS

**`ios/Runner/Info.plist`**

Allow connections to devices on your local network, and explain why the app asks for that permission:

```xml
<key>NSAppTransportSecurity</key>
<dict>
  <key>NSAllowsLocalNetworking</key>
  <true/>
</dict>
<key>NSLocalNetworkUsageDescription</key>
<string>Connects to your download server on your Wi-Fi network.</string>
```

Without `NSLocalNetworkUsageDescription`, iOS 14 and later blocks the connection silently.

**Share extension (optional)**

Sharing links into the app from other apps needs a Share Extension target in Xcode, with an App Group. Follow the steps in the `receive_sharing_intent` plugin's documentation, which changes between releases. Until this is done, sharing into the app works on Android only. The Download button saves inside the app on iOS, and Share sends the file out.

### 3. Run

```bash
flutter clean
flutter run
```

Run `flutter clean` after changing the platform files, so the new settings take effect.

## Connecting to the server

1. Start the server on your computer. On Windows, double-click `start_server.bat` in the server's `backend` folder. The window shows the address and API key.
2. Open **Settings** in the app.
3. Enter the server address, for example `192.168.1.20:8765`.
4. Paste the API key.
5. Tap **Test and save**. When it says the connection works, the status dot at the top right turns green.

If the server's address changes (for example after a router restart), update it here. The key doesn't change.

## Using the app

- **Home:** paste a link and tap **Inspect link**. Choose Video or Audio and a quality, then **Add to queue**.
- **Queue:** shows active and failed downloads with progress. Cancel, retry, or remove them.
- **Library:** finished downloads. Each has:
  - **Preview:** plays the video. Tap the screen to show or hide the controls. Use the fullscreen button or rotate the phone to landscape.
  - **Download:** saves to Downloads on Android. On iOS, saves inside the app.
  - **Share:** opens the share sheet.
  - **Delete:** removes the file from the server and the app. A copy in Downloads is kept.
- **Settings:** server connection, default quality and audio format, and server information.

## Project structure

```
lib/
  main.dart                  app shell, navigation, share handling
  core/
    api_client.dart          HTTP client for the server
    app_state.dart           connection, job list, defaults
    local_store.dart         copies kept in app storage
    media_saver.dart         saves to Downloads (Android)
    models.dart              media info and download job models
    theme.dart               colours
    widgets.dart             shared widgets and formatters
  screens/
    home_screen.dart         paste, inspect, queue
    queue_screen.dart        progress and job actions
    library_screen.dart      finished downloads
    preview_screen.dart      video player
    settings_screen.dart     server connection and defaults
  services/
    share_intake.dart        receives links shared from other apps
test/
  core_test.dart             models, API client, helpers
  widget_smoke_test.dart     formatters and basic widgets
```

## Testing

```bash
flutter analyze
flutter test
```

The unit tests cover the models, the API client (using a mock HTTP client), and the helper functions. They don't need a server or a device.

For real testing, run the app on a phone with the server running, and try a short public video.

## Troubleshooting

| Message | Likely cause |
|---|---|
| "Cannot reach the server" | Server not running, wrong address, or phone on a different Wi-Fi network. Check the server window and the address. |
| "The API key was rejected" | The key was copied incorrectly, or the server was started from a different backend folder with its own key. |
| Video preview shows "Source error" | Cleartext traffic isn't allowed on Android. Check `usesCleartextTraffic` and run `flutter clean`. |
| Blank screen for a long time on startup | Server unreachable. The app opens immediately in current versions; the status dot shows the connection state. |
| "Audio downloads need FFmpeg on the server" | Install FFmpeg on the computer running the server. |
| Download fails with "Requested format is not available" | FFmpeg or Deno is missing on the server, or the site changed. Update yt-dlp on the server. |
| Share doesn't bring the app up (iOS) | Share Extension not set up yet. See the iOS section. |

## Limitations

- Preview works for finished downloads only.
- **Download** on iOS keeps the file inside the app; use Share to save it to Files.
- Background downloads continue on the server, but the app updates only while it's open. Android notifications aren't implemented yet.
- Pause and resume aren't supported by the server.
- Only tested on Android so far. The iOS build needs checking on a Mac.
- The app isn't set up for store publishing. App Store and Google Play restrict YouTube downloaders.

## Security

- The API key is stored in the device's secure storage (Keychain or Keystore), never in the source code.
- Don't commit `android/local.properties`, signing keys (`*.jks`, `*.keystore`, `key.properties`), or any file containing a key. The `.gitignore` excludes these, but check `git status` before committing.
- The connection to the server is plain HTTP, so use the app only on a Wi-Fi network you trust.

## Legal

Use this app only for content you own, have permission to save, or are otherwise legally entitled to download. Check each site's terms of service. The app doesn't bypass DRM, paywalls, or access controls.

## License

GNU General Public License v3.0. See [LICENSE](LICENSE).
