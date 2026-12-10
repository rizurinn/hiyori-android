# Hiyori (日和) Android

Hiyori is a local-first Android immersion player for Japanese and Mandarin. Its interaction model combines Miteiru's clickable, reading-aware subtitles with the compact mobile workflow and sentence-mining patterns demonstrated by jidoujisho.

> Status: functional alpha, version `0.7.0-alpha01`. The Flutter presentation layer and Kotlin/Media3 host now support local playback, SRT/WebVTT/ASS/SSA import including JPSC-style language tracks, Media3 subtitle-track selection, fullscreen player handoff, configurable seek/speed/volume, A-B repeat, fullscreen control lock, subtitle styling, transcript navigation, alpha persistence, and JSON/CSV card portability. Automated Kotlin and Flutter tests pass. Production language packs, Room/DataStore, dual subtitles, accurate libass rendering, card media capture, AnkiDroid integration, and real-device validation remain roadmap work.

## Clean implementation and licensing

This repository does not copy source code or assets from either reference project:

- `jidoujisho` is GPL-3.0 and is used for UI/UX and workflow research.
- `Miteiru` is CC BY-NC-SA 4.0 and is used for product and feature research.
- Hiyori is a new hybrid Flutter/Kotlin codebase. Review all dependency and dataset licences before selecting the final project licence or distributing dictionary data.

The repository currently has no final open-source licence. Treat it as not licensed for redistribution until a licence file is added.

## Implemented alpha features

- Flutter mobile UI hosted by an Android `FlutterActivity`
- Kotlin bridge for Android Storage Access Framework operations and local persistence
- Media3/ExoPlayer video surface embedded in Flutter through a platform view
- Local `video/*` opening, including videos sent to Hiyori from another Android app
- External SRT, WebVTT, ASS, and SSA import with a searchable cue timeline
- JPSC/JPCH-style ASS filtering for Japanese and Mandarin dialogue styles in the same script
- Media3 internal subtitle-track discovery and selection for supported MKV/MP4 tracks
- Separate subtitle rendering: interactive Flutter overlay for parsed external files, Media3 `SubtitleView` for internal tracks
- Japanese and Mandarin study modes; switching language reparses the current ASS/SSA script
- Interactive subtitle tokens and an offline fallback dictionary
- Previous, repeat, and next cue controls plus configurable ±5/10/30-second seek and double-tap seek
- Fullscreen landscape route with hidden app chrome and Android system bars
- Fullscreen control lock that suppresses gestures and controls until explicitly unlocked
- Player handoff across normal/fullscreen surfaces for position, play state, speed, volume, resize mode, selected subtitle track, and A-B repeat boundaries
- Playback speed from 0.5x to 2.0x, volume/mute, Fit/Zoom/Fill resize modes, and A-B range repeat
- Subtitle offset in 250 ms increments, bounded to ±10 seconds
- Persistent subtitle size from 0.75x to 2.00x and bottom position from 2% to 45%, applied to external overlays and internal Media3 subtitles
- Optional pause-on-lookup
- Playback resume keyed by the local video URI
- Persistent alpha storage for language, cards, playback speed, volume, seek interval, subtitle offset/style, and progress
- Browser deep links for Nekomoe JPSC, Jimaku, and Kitsunekko subtitle searches; Hiyori does not scrape or redistribute files
- Mining cards containing expression, reading, meaning, sentence, language, source, and timestamp
- JSON export format `hiyori-cards/1`
- CSV import/export with quoted commas, quotes, multiline values, UTF-8 BOM, and Windows line endings
- Import deduplication by expression, sentence, language, and timestamp
- No Internet permission in the current local-first alpha

## Card import and export

Open **Cards** and choose one of these actions:

- **Import**: select a Hiyori JSON or CSV file. The result reports new cards, duplicates, and skipped rows.
- **Export JSON**: create a portable `hiyori-cards/1` file through Android's document picker.
- **Export CSV**: create a UTF-8 CSV file through Android's document picker.

Imports are limited to 10,000,000 characters. Imported cards replace matching local cards when their deduplication key is identical, allowing corrected meanings or readings to win.

## Build requirements

- JDK 17
- Android SDK Platform 36 and Build Tools 36
- Flutter 3.50.2 / Dart 3.14.2
- Gradle 9.5.0
- Android Gradle Plugin 9.3.1

Android configuration:

- Application ID: `dev.rizurinn.hiyori`
- Minimum Android: API 26 / Android 8.0
- Target Android: API 35
- Compile SDK: API 36, required by the embedded Flutter module
- Version: `0.7.0-alpha01` (`versionCode 7`)

Create `local.properties` if necessary:

```properties
sdk.dir=/absolute/path/to/android-sdk
```

The generated Flutter module configuration expects its SDK path in `flutter_module/.android/local.properties`:

```properties
flutter.sdk=/absolute/path/to/flutter
```

## Verify and build

From the repository root:

```bash
cd flutter_module
flutter pub get
flutter analyze
flutter test
cd ..
./gradlew testDebugUnitTest lintDebug assembleDebug --no-daemon
```

The debug APK is written to:

```text
app/build/outputs/apk/debug/app-debug.apk
```

Latest verified debug artifact (10 December 2026):

```text
Version: 0.7.0-alpha01 (versionCode 7)
Size: 161,511,475 bytes (154.03 MiB)
SHA-256: 6a8fc121c8d42129d3e0c406d93335f79382d98629a3479138fd77c110025026
Kotlin/JUnit: 23 passed, 0 failed
Flutter: 7 passed, 0 failed
Android Lint: 0 errors, 23 non-blocking warnings
```

The APK contains no `INTERNET`, broad storage, camera, or microphone permission. The only declared permission is AndroidX's app-scoped dynamic-receiver signature permission. The large debug size is expected because this universal Flutter APK includes debug runtime data and three ABIs; release distribution should use an Android App Bundle or ABI-split APKs.

## Architecture

```text
Flutter / Dart
├── navigation and mobile screens
├── application state
├── subtitle interaction and dictionary sheet
└── cards, settings, and user-facing status
        │ MethodChannel: dev.rizurinn.hiyori/app
        ▼
Kotlin Android host
├── MainActivity
├── HiyoriNativeBridge
│   ├── file pickers and URI permissions
│   ├── subtitle parsing and fallback language engine
│   ├── card import/export
│   └── LocalStore alpha persistence
└── HiyoriPlayerView
    └── Media3 / ExoPlayer platform view
```

The Compose prototype has been removed. Flutter is the only presentation layer; Kotlin owns Android integration, media playback, parsers, codecs, and persistence until those components are moved behind durable repositories.

Key source locations:

```text
app/src/main/java/dev/rizurinn/hiyori/
├── MainActivity.kt
├── data/
│   ├── CardExport.kt
│   ├── LanguageEngine.kt
│   ├── LocalStore.kt
│   ├── PlaybackCue.kt
│   ├── StudyModels.kt
│   └── Subtitle.kt
└── hybrid/
    ├── HiyoriNativeBridge.kt
    └── HiyoriPlayerView.kt

flutter_module/
├── lib/main.dart
└── test/widget_test.dart
```

See `docs/HYBRID_ARCHITECTURE.md` for channel contracts and ownership rules, and `docs/PRODUCT_PLAN.md` for milestones.

## Current limitations

- Persistence uses app-private `SharedPreferences`, not Room and DataStore.
- Tokenisation and dictionary entries are demonstrations, not production Japanese or Mandarin language packs.
- External ASS/SSA is parsed and can be passed to Media3, but complex positioning, karaoke, typesetting, effects, and font attachments are not rendered with libass/mpv fidelity.
- Embedded MKV/MP4 text tracks can be discovered, selected, and rendered by Media3, but their cues are not yet exposed to Hiyori's interactive transcript, lookup, or mining pipeline.
- Fullscreen player handoff is implemented in source but still requires device validation for position, play state, resize mode, and internal/external subtitle-track restoration.
- There is no dual-subtitle mode, vertical volume/brightness gesture, Picture-in-Picture, frame step, temporary-speed gesture, screenshot capture, audio clipping, or AnkiDroid bridge. A-B repeat and fullscreen control lock are implemented but still need real-device lifecycle validation.
- Subtitle search opens the user's browser; Hiyori has no in-app search results, downloader, or `.7z` extraction.
- Card imports offer one conflict strategy: matching imported cards replace local values.
- Video, subtitle, card picker, fullscreen, and track-selection workflows have not yet been exercised on an emulator or physical device.
- The APK is universal, debug-signed, and includes three ABIs plus Flutter debug runtime data; it must not be treated as a production release.
- The project has no final licence or complete third-party notices yet.

## Next engineering priorities

1. Run device smoke tests for video selection, ASS/JPSC import, internal MKV subtitle selection, subtitle Off, seeking, speed/volume, and fullscreen handoff on API 26, 30, 35, and 36.
2. Add Android instrumentation tests for SAF URI persistence, Media3 lifecycle, subtitle renderer modes, Back-to-exit-fullscreen, and process recreation.
3. Stabilise the immersion player with dual subtitles, gesture volume/brightness, Picture-in-Picture, frame step, temporary speed, and real-device validation of A-B repeat, control lock, and subtitle styling.
4. Decide whether accurate ASS presentation justifies a libass/NDK renderer; keep Media3 as the compatibility fallback.
5. Replace `SharedPreferences` card/progress storage with Room and settings with DataStore, including migrations.
6. Add progress/loading state and cancellation for large imports and exports.
7. Add Japanese and Mandarin production language packs after dataset licence audits.
8. Add screenshot/audio mining and AnkiDroid export.
9. Choose a project licence, add `THIRD_PARTY_NOTICES`, and configure signed AAB or ABI-split release builds.
