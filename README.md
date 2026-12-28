# Hiyori Android

Hiyori is a fast, lightweight, video-player-first Android app for Japanese immersion and Anki sentence mining. It plays local videos with interactive Japanese subtitles, lets you look up words with furigana and pitch accent, attaches online subtitle files, explains lines with an optional AI provider, and exports mined cards (text, audio clip, video frame) to AnkiDroid.

**Download:** signed APKs are on the [Releases page](https://github.com/rizurinn/hiyori-android/releases). Version 0.8.0 installs over 0.7.0-alpha10 and later. Older versions use another signing key and must be uninstalled first; save **Cards › Cadangan JSON** there before you do.

The app uses a **hybrid online/offline** architecture on **Android 12 through Android 16 (API 31–36)**: the base APK stays lean, and dictionaries, subtitles and AI are fetched on demand (with caching for offline reuse).

## Architecture

```text
Flutter / Dart (flutter_module)
├── Beranda with study charts / Kartu / Pengaturan
├── Portrait transcript reader + Landscape fullscreen + Manual PiP HUD
├── Tap-to-lookup dictionary sheet + AI explanation tab
└── Online subtitle search sheet
        │ MethodChannel: dev.rizurinn.hiyori/app
        │ MethodChannel: dev.rizurinn.hiyori/system (orientation, PiP)
        ▼
Kotlin Android host (app)
├── MainActivity (API 31+ manual PiP via PictureInPictureParams, insets controller)
├── HiyoriNativeBridge (pickers, permissions, every app-wide request)
│   ├── MediaScanner + SubtitleMatcher (folders, gallery, neighbouring subtitles)
│   ├── AjattCatalog + SubtitleWebClient (AJATT, Jimaku REST)
│   ├── AiTranslationClient + AiCacheDb (Gemini, OpenAI-compatible, SQLite cache)
│   ├── MediaSource / LocalStore (durable library + subtitles + preferences)
│   ├── HiyoriBackup, ImmersionStats, VocabularyStore
│   └── AnkiDroidApi + AnkiMediaExtractor (audio clip, video frame, review progress)
└── HiyoriPlayerView (Media3/ExoPlayer platform view, SurfaceView, 200 ms progress ticker)
```

Videos and folders are chosen through Android's own picker (SAF), which needs no storage permission. Media scanning can also use two optional permissions, asked for only when switched on: video access for Android's gallery, and all-files access so subtitles beside gallery videos can be read. Google Play reviews all-files access strictly; this APK is distributed on GitHub. Cleartext HTTP is permitted through `res/xml/network_security_config.xml` so local or custom endpoints (for example `http://<host>:<port>/v1`) work on Android 15/16.

## Features

### Library and media scan

- Videos enter the library through the scan, or when another app opens one with Hiyori. There is no single-file picker; a file picker appears only to relink a lost video or to attach a subtitle the scan did not match.
- **Pindai media** (Beranda or Pengaturan) looks through chosen folders, including subfolders, and optionally through Android's video gallery, which is off at first so camera videos stay out. It runs again in the background at every start.
- A `.srt`, `.ass`, `.ssa` or `.vtt` file with a similar name in the same folder is attached automatically. Japanese files are preferred and files marked as another language are ignored.
- Filters: minimum length (60 seconds at first), excluded folders, and file name keywords regardless of case. A file found through both a folder and the gallery is listed once. TypeScript files, which Android reports as MPEG video, are ignored. A scanned video removed from the library stays away until **Tampilkan lagi**.
- An entry whose file can no longer be read, for example after restoring a backup, is linked to the scanned file of the same name and length and keeps its position and subtitle.
- A card on the home page shows this week's active watch time, subtitle lines played and words saved. A tap opens charts for each of the three: the days of a week and the last eight weeks, where tapping a column shows its value.

### Player and transcript

- **Sinkron subtitle** (subtitle or settings button of the player) shifts the subtitle while the video plays: drag the time strip, step by 100 ms or 1 s with the resulting video time on every button, or tap **Baris ini terdengar sekarang**. The transcript shows shifted times.
- Opens local videos in **Portrait first**, with video on top, a synchronized transcript in the middle and transport controls at the bottom.
- Transcript rows show a clickable `mm:ss` timestamp badge (tap to seek), Japanese tokens with furigana above kanji (toggle **Furigana + Romaji / Kana / Romaji** readings), tap-to-lookup into the dictionary and AI sheet, and AI translation previews once a line has been translated. The active row is highlighted and kept in view.
- Rotate to **Landscape fullscreen** at any time; one persistent video surface is kept across Portrait / Landscape / PiP so playback never restarts or leaves a ghost frame.
- In landscape the controls float over a full-size picture. Subtitles there show Japanese, both languages or the translation, at the bottom, at the top or split, and translations can stay blurred until tapped.
- **Android 12+ manual PiP**: Home backgrounds the app. Pressing the player’s PiP button renders the video full-bleed with a compact subtitle scrim inside the lower edge of the frame (hidden when no cue is active).
- Imported SRT, VTT, SSA and ASS tracks are rendered from parsed cues in Flutter, independently of native track discovery. Media3 renders selected embedded tracks. The overlay appears in landscape and PiP; portrait keeps the picture clear because the transcript is right below. Off hides it without losing the transcript.
- Live position and duration from a 200 ms native progress ticker drive the clock and slider (including after ready, seek, rotation and PiP changes).
- Controls: play/pause, previous/next cue, double tap left or right to seek (interval configurable; landscape shows an animated label), speed, volume/mute, A-B repeat, subtitle offset, subtitle size/position. The controls hide while playing and a single tap brings them back. The portrait picture follows the video's own ratio; landscape has a fit/fill/stretch button. The player always opens in portrait.

### Subtitles

- External `.srt`, `.ass`/`.ssa`, and `.vtt` import via SAF and online download.
- Attached subtitles are copied into `filesDir/subtitles/<sourceId>_<filename>` and the durable path is stored on the library entry, so the subtitle is reloaded automatically after an app restart.
- **Online subtitle search:** AJATT anime catalogue (no account; the index loads in the background at startup and is refreshed after six hours) and Jimaku (optional personal API key). Queries run independently; error or delay from one source does not block the rest. Open a title, then tap a file. The episode field filters files by number. Clear it to reveal unknown or alternate numbering.
- Multi-file ZIPs prompt for one episode before linking. New downloads must parse successfully before replacing a library link. See [source guide](docs/SUBTITLE_PROVIDER_PLAN.md) for limitations and the device checklist.

### Dictionary and study tools

- Japanese readings use Kuromoji IPADIC 0.9.0, loaded on first use. Its dictionary is included offline (see META-INF/NOTICE.md and LICENSE.md); readings for names or unusual words may be incomplete. For definitions, download JMdict (about 10 MB, English glosses, EDRDG licence) from Pengaturan or from the word sheet, or import a Yomichan `.zip` with plain-text glosses.
- IPADIC morphological segmentation, deinflection, SQLite FTS4 dictionary lookups, furigana and pitch-accent rendering.
- **BYOK AI translation and grammar breakdown** supporting Google Gemini and OpenAI-compatible endpoints (editable Custom Base URL, so OpenRouter, DeepSeek, Groq or local Ollama work). For OpenAI-compatible chat, enter a host, `/v1` base or complete chat endpoint. Both test buttons block edits and show progress. Opening a subtitle translates every line in batches of 30, starting at the playback position; finished lines are cached, so reopening costs nothing. Turn this off with **Terjemahkan subtitle otomatis**. Translations are stored per subtitle file and row and can be exported as `.srt` from the subtitle track sheet. The prompt asks for natural speech and slang where the original is casual. Multiple provider profiles with automatic fallback, **Tes Respons** connection test, and SQLite caching of answers for instant offline reuse.

### AnkiDroid sentence mining

- The word sheet can be dragged to any height, keeps that height, and moves to another word in one tap. Saving a card works without a dictionary.
- One-tap mining from the dictionary sheet creates an AnkiDroid note with target word, reading, pitch accent, definition, full Japanese sentence and optional AI translation.
- Captures the audio of the line (`.m4a` copied from AAC, otherwise decoded to `.wav`) and the exact video frame (`.jpg`), passed to AnkiDroid through `FileProvider`. Cards sent from the Kartu page get them too while the video is on the home page, and cards already in Anki without media are completed.
- Review progress comes back: when the app starts or returns to the foreground, or with **Ambil progres Anki**, words with an interval of 21 days or more (what Anki calls mature) become **Hafal** and reviewed ones **Belajar**. A lapse in Anki lowers the word again; a state chosen by hand is kept. Only Hiyori's note type and the one chosen in Pengaturan are read.
- Words marked **Hafal** lose their furigana and romaji in the transcript, in every episode. Tap the word to see the reading, or turn this off in Pengaturan.
- Configurable AnkiDroid field mapping (including audio and image fields), deck and note type.

### Backup

- **Cadangan** in Pengaturan saves or shares one `.zip` with cards and their states, study notes, the AI translation cache, attached subtitles, watch history and settings including AI platforms. Videos and dictionaries are not included.
- API keys are left out unless switched on; they are then stored unencrypted. Without them, restored AI platforms stay off until a key is entered.
- Restoring adds to what is on the phone. Existing cards, translations, positions and keys are kept; display and player settings are replaced. Scan folders already chosen stay.

### Look

- The home page greets by time of day under a morning, day, evening or night sky, with Teru, Hiyori's own mascot. It leads with the video to go on with; every video shows a still, taken once and cached.
- Kartu keeps each word to two lines until it is tapped. Pengaturan is a short list of groups; only an opened group is built.
- Nunito (SIL Open Font License, `flutter_module/fonts/OFL.txt`) is bundled for Latin text, about 110 KB. Japanese uses the phone's own font.

## Build and verify

Requirements:

- JDK 21 (sources compile to Java 17)
- Android SDK Platform 36 and Build Tools 36 (platform toolchain)
- Flutter 3.50.3 / Dart 3.14.3
- Gradle 9.5.0, Android Gradle Plugin 9.3.1

Android configuration:

- Application ID: `dev.rizurinn.hiyori`
- Minimum Android: API 31 (Android 12)
- Target / Compile SDK: API 36 (Android 16)
- Version: `0.8.0` (`versionCode 21`)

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
python3 tools/test_android_wiring.py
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
├── MainActivity.kt                 (orientation, fullscreen, API 31+ manual PiP)
├── data/
│   ├── LocalStore.kt               (library sources, preferences, subtitle paths, AI/subtitle settings)
│   ├── MediaSource.kt              (library entry model + JSON codec)
│   ├── Subtitle.kt, SubtitleWebClient.kt, SubtitleDnsFallback.kt
│   ├── AiTranslationClient.kt, AiCacheDb.kt
│   ├── ImmersionStats.kt, backup/..., scan/...   (weekly notes, zip backup, media scan)
│   ├── anki/AnkiDroidApi.kt, AnkiMediaExtractor.kt, AnkiModels.kt
│   └── dictionary/...              (on-demand lexicon/database, Yomichan import)
└── hybrid/
    ├── HiyoriNativeBridge.kt       (MethodChannel entry points)
    ├── HiyoriPlayerView.kt         (Media3 player platform view)
    └── PlayerStatePreserver.kt     (rotation/PiP resume state)

flutter_module/lib/
├── main.dart, app_shell.dart       (entry point, app state, shell)
├── app_shell/                      (pages, player, transcript, sheets, setting cards)
├── reader/                         (ruby/furigana text widgets)
└── dictionary/, ai/, subtitles/, library/, vocabulary/, player/, theme/
flutter_module/test/                (widget + unit tests)
```

## Known limitations

- Embedded MKV/MP4 text tracks can be selected and played by Media3, but they are shown through Media3's track selection only; interactive lookup requires an external `.srt`/`.ass`/`.vtt` file.
- Complex ASS/SSA typesetting, karaoke, effects and font attachments are not rendered with libass fidelity.
- Every feature was checked on an Android 15 emulator with AnkiDroid 2.25.3. Smoothness on a phone and libraries with hundreds of videos were not measured.
- The subtitle offset is one value for all videos.
- Dictionaries with structured glosses, among them most monolingual Yomichan ones, import without meanings.
- Release APKs come per processor: `arm64-v8a` for nearly every phone since 2017 (about 23 MB), `armeabi-v7a` for older ones, and `universal` (about 38 MB) when unsure. Over half of the smallest one is the offline reading dictionary.

## Licence

Copyright (C) 2026 rizurinn. Hiyori is free software under the [GNU General Public License, version 3](LICENSE). You may use, modify and share it, including for a fee. Whoever passes on Hiyori or a modified version must do so under the same licence and provide the source code. There is no warranty.

## Credits

- [jidoujisho](https://github.com/arianneorpilla/jidoujisho) by arianneorpilla (GPL-3.0): `Deinflector.kt` and `DeinflectRules.kt` are ported from it. Its AnkiDroid flow was a reference.
- [Yomichan](https://github.com/FooSoft/yomichan) by FooSoft (GPL-3.0): origin of those deinflection rules, and of the dictionary format Hiyori imports.
- [Miteiru](https://github.com/hockyy/miteiru) by hockyy: inspiration for the reading and pitch-accent display.
- [JMdict](https://www.edrdg.org/edrdg/licence.html) by the Electronic Dictionary Research and Development Group, in the [jmdict-yomitan](https://github.com/yomidevs/jmdict-yomitan) edition.
- Kuromoji and IPADIC, Media3, Flutter and the Nunito font: see [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
