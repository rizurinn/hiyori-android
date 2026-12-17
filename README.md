# Hiyori Android

Hiyori is a fast, lightweight, video-player-first Android app for Japanese immersion and Anki sentence mining. It plays local videos with interactive Japanese subtitles, lets you look up words with furigana and pitch accent, attaches online subtitle files, explains lines with an optional AI provider, and exports mined cards (text, audio clip, video frame) to AnkiDroid.

The app uses a **hybrid online/offline** architecture on **Android 12 through Android 16 (API 31–36)**: the base APK stays lean, and dictionaries, subtitles and AI are fetched on demand (with caching for offline reuse).

## Architecture

```text
Flutter / Dart (flutter_module)
├── Video Library / Recent playback / Saved Cards / Settings
├── Portrait transcript reader + Landscape fullscreen + Auto-PiP HUD
├── Tap-to-lookup dictionary sheet + AI explanation tab
└── Online subtitle search sheet
        │ MethodChannel: dev.rizurinn.hiyori/app
        │ MethodChannel: dev.rizurinn.hiyori/system (orientation, PiP)
        ▼
Kotlin Android host (app)
├── MainActivity (API 31+ auto-PiP via PictureInPictureParams, insets controller)
├── HiyoriNativeBridge (SAF pickers, subtitle persistence, HTTP clients, Anki, settings)
│   ├── SubtitleWebClient + SubtitleDnsFallback (Jimaku REST, Kitsunekko, DoH fallback)
│   ├── AiTranslationClient + AiCacheDb (Gemini, OpenAI-compatible, SQLite cache)
│   ├── MediaSource / LocalStore (durable library + subtitles + preferences)
│   └── AnkiDroidApi + AnkiMediaExtractor (audio clip + video frame)
└── HiyoriPlayerView (Media3/ExoPlayer platform view, SurfaceView, 200 ms progress ticker)
```

The app is SAF-based (no broad storage permissions) and declares only `INTERNET` and `ACCESS_NETWORK_STATE`. Cleartext HTTP is permitted through `res/xml/network_security_config.xml` so local or custom endpoints (for example `http://<host>:<port>/v1`) work on Android 15/16.

## Features

### Player and transcript

- Opens local videos from the Library in **Portrait first**, with a 16:9 viewport, compact transport controls and a synchronized, auto-scrolling interactive transcript below.
- Transcript rows show a clickable `mm:ss` timestamp badge (tap to seek), Japanese tokens with furigana above kanji (toggle **Furigana / Kana / Romaji** readings), tap-to-lookup into the dictionary and AI sheet, and AI translation previews once a line has been translated. The active row is highlighted and kept in view.
- Rotate to **Landscape fullscreen** at any time; one persistent video surface is kept across Portrait / Landscape / PiP so playback never restarts or leaves a ghost frame.
- **Android 12+ Auto-PiP**: entering Picture-in-Picture renders the video full-bleed with a compact subtitle scrim inside the lower edge of the frame (hidden when no cue is active).
- ExoPlayer's built-in `SubtitleView` is disabled so embedded MKV softsubs never double-render underneath Hiyori's interactive overlay; concurrent cues stack vertically in a Column.
- Live position and duration from a 200 ms native progress ticker drive the clock and slider (including after ready, seek, rotation and PiP changes).
- Controls: play/pause, previous/next cue, configurable seek interval, speed, volume/mute, Fit/Zoom/Fill resize, A-B repeat, subtitle offset, subtitle size/position, control lock.

### Subtitles

- External `.srt`, `.ass`/`.ssa`, and `.vtt` import via SAF and online download.
- Attached subtitles are copied into `filesDir/subtitles/<sourceId>_<filename>` and the durable path is stored on the library entry, so the subtitle is reloaded automatically after an app restart. The attached subtitle name is shown on the Library card.
- **Online subtitle search** (Jimaku + Kitsunekko) with parallel requests, DNS-over-HTTPS fallback, timeouts and source-specific error messages.
- **Online Subtitle Sources** settings card: password-masked **Jimaku API Key** (obtain one free at jimaku.cc) and an optional **Kitsunekko Base URL / mirror** (default `https://kitsunekko.net/dirlist.php?dir=subtitles%2Fjapanese%2F`). With a blank Jimaku key, search skips Jimaku cleanly, shows a non-blocking hint banner, and still returns Kitsunekko results.

### Dictionary and study tools

- On-demand **Resource Manager** in Settings to download `jmdict` SQLite and IPADIC lexicon packs, or import Yomichan `.zip` dictionaries into app storage. No large dictionary blobs are bundled in the APK.
- IPADIC morphological segmentation, deinflection, SQLite FTS4 dictionary lookups, furigana and pitch-accent rendering.
- **BYOK AI translation and grammar breakdown** supporting Google Gemini and OpenAI-compatible endpoints (editable Custom Base URL, so OpenRouter, DeepSeek, Groq or local Ollama work). Multiple provider profiles with automatic fallback, **Tes Respons** connection test, and SQLite caching of answers for instant offline reuse.

### AnkiDroid sentence mining

- One-tap mining from the dictionary sheet creates an AnkiDroid note with target word, reading, pitch accent, definition, full Japanese sentence and optional AI translation.
- Captures a trimmed audio clip (`.m4a`/`.ogg` via `MediaExtractor` + `MediaMuxer`) for the active cue and a video frame screenshot (`.jpg`) at the cue timestamp, passed to AnkiDroid through `FileProvider`.
- Configurable AnkiDroid field mapping (including audio and image fields), deck and note type.

## Build and verify

Requirements:

- JDK 17
- Android SDK Platform 36 and Build Tools 36 (platform toolchain)
- Flutter 3.50.x / Dart 3.14.x
- Gradle 9.5.0, Android Gradle Plugin 9.3.1

Android configuration:

- Application ID: `dev.rizurinn.hiyori`
- Minimum Android: API 31 (Android 12)
- Target / Compile SDK: API 36 (Android 16)
- Version: `0.7.0-alpha01` (`versionCode 7`)

Create `local.properties`:

```properties
sdk.dir=/absolute/path/to/android-sdk
```

Flutter module SDK path (`flutter_module/.android/local.properties`):

```properties
flutter.sdk=/absolute/path/to/flutter
```

Build the Flutter module AAR first, then the Android app and tests (exact order used by the verification gate):

```bash
cd flutter_module
flutter analyze --no-pub
flutter test
flutter build aar --debug
cd ..
./gradlew :app:assembleDebug :app:testDebugUnitTest :app:lintDebug
./gradlew --stop
```

In restricted sandboxes without a writable `$HOME`, set `ANDROID_HOME` and `ANDROID_USER_HOME=/tmp/android-home` for the Flutter AAR and Gradle commands.

The debug APK is written to:

```text
app/build/outputs/apk/debug/app-debug.apk
```

## Source layout

```text
app/src/main/java/dev/rizurinn/hiyori/
├── MainActivity.kt                 (orientation, fullscreen, API 31+ auto-PiP)
├── data/
│   ├── LocalStore.kt               (library sources, preferences, subtitle paths, AI/subtitle settings)
│   ├── MediaSource.kt              (library entry model + JSON codec)
│   ├── Subtitle.kt, SubtitleWebClient.kt, SubtitleDnsFallback.kt
│   ├── AiTranslationClient.kt, AiCacheDb.kt
│   ├── anki/AnkiDroidApi.kt, AnkiMediaExtractor.kt, AnkiModels.kt
│   └── dictionary/...              (on-demand lexicon/database, Yomichan import)
└── hybrid/
    ├── HiyoriNativeBridge.kt       (MethodChannel entry points)
    ├── HiyoriPlayerView.kt         (Media3 player platform view)
    └── PlayerStatePreserver.kt     (rotation/PiP resume state)

flutter_module/lib/
├── app_shell.dart                  (app shell, player, transcript feed, settings)
├── reader/                         (ruby/furigana text widgets)
├── dictionary/, ai/, subtitles/, library/, vocabulary/, player/, theme/
└── [hidden: stored credential]
flutter_module/test/                (widget + unit tests)
```

## Known limitations

- Embedded MKV/MP4 text tracks can be selected and played by Media3, but they are shown through Media3's track selection only; interactive lookup requires an external `.srt`/`.ass`/`.vtt` file.
- Complex ASS/SSA typesetting, karaoke, effects and font attachments are not rendered with libass fidelity.
- Device-specific behaviours (60 fps playback, PiP transitions, AnkiDroid provider contract) are covered by unit/widget tests and architecture constraints; run on a physical Android 12–16 device for final sign-off.
- The debug APK is universal, debug-signed and includes Flutter debug runtime data; use an AAB or ABI-split release build for distribution.
- The repository has no final open-source licence; treat it as not licensed for redistribution until a licence file is added.
