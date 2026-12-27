# Hiyori architecture

State at `0.8.0`.

## Split

Flutter is the only presentation layer, inside an Android app. Kotlin owns what needs the platform: Media3 playback, storage access, subtitle parsing, dictionaries, network, AnkiDroid and persistence. There is no second UI stack.

| Layer | Owner | Responsibility |
|---|---|---|
| Screens | `flutter_module/lib/app_shell/` | Library, Cards, Settings, player, transcript, sheets |
| App state | Dart `AppState` (`app_shell.dart`) | Current video, cues, lookup, settings, messages |
| Bridge | `HiyoriNativeBridge.kt` | Every app-wide request, pickers, permissions |
| Activity | `MainActivity.kt` | Orientation, immersive mode, PiP |
| Player | `HiyoriPlayerView.kt` | ExoPlayer in a `SurfaceView`, tracks, progress every 200 ms |
| Data | Kotlin `data/` | Parsers, stores, clients; free of UI and mostly testable on the JVM |

Library, Cards and Settings stay alive behind each other after the first visit, so each keeps its place. The player replaces all three; one keyed surface serves portrait, landscape and PiP.

## Channels

### `dev.rizurinn.hiyori/app`

| Methods | Purpose |
|---|---|
| `bootstrap` | Everything the first screen needs |
| `refreshSources`, `thumbnail`, `openSource`, `relinkSource`, `removeSource`, `savePlaybackPosition` | Library entries |
| `scanSettings`, `saveScanSettings`, `pickScanFolder`, `scanMedia`, `requestVideoAccess`, `openAllFilesAccess` | Media scan and its optional permissions |
| `pickSubtitle`, `parseSubtitle`, `exportSubtitle` | Subtitle files |
| `searchSubtitles`, `subtitleFiles`, `downloadSubtitle`, `selectSubtitleFile`, `openSubtitleSearch`, `getSubtitleSourceSettings`, `saveSubtitleSourceSettings` | Online subtitles |
| `tokenize`, `lookup`, `warmDictionary`, `dictionaries`, `setDictionaryEnabled`, `deleteDictionary`, `downloadDictionary`, `importDictionary` | Readings and dictionaries |
| `explainSentence`, `translateSubtitles`, `setAutoTranslate`, `aiProfiles`, `saveAiProfiles`, `testAiProfile`, `clearAiCache` | AI translation |
| `saveCard`, `vocabulary`, `deleteVocabulary`, `setVocabularyState`, `exportVocabularyBackup`, `importVocabularyBackup`, `shareVocabularyCsv` | Saved words |
| `ankiStatus`, `ankiDecks`, `ankiRequestPermission`, `mineToAnki`, `ankiExport`, `syncAnki`, `setAnkiMapping` | AnkiDroid |
| `recordActivity`, `immersionStats` | Study note |
| `exportBackup`, `shareBackup`, `importBackup` | Backup |
| `setLanguage`, `setThemeMode`, `setPauseOnLookup`, `setSubtitleOffset`, `setSubtitlePreferences`, `setPlayerPreferences`, `setReaderPreferences` | Settings |

Android calls back with `dictionaryProgress` and `externalVideo` (a video opened from another app). Only one system picker can be open at a time.

Work runs on four executors: one thread for dictionary and cards, one for single AI requests, four for catalogues, batches and scans, and one of low priority for video stills. Library entries are written on the UI thread.

### `dev.rizurinn.hiyori/system`

`setFullscreen`, `setPreferredOrientation`, `enterPipMode`, `updatePipAspectRatio`; Android reports `onPipModeChanged`.

### `dev.rizurinn.hiyori/player/<viewId>`

Commands for one player view (`setMedia`, `play`, `pause`, `seekTo`, `setPlaybackSpeed`, `setVolume`, `setResizeMode`, track selection, `getState`). The view reports `playbackStateChanged`, `playbackProgress`, `videoSizeChanged` and `playerError`. `isPlaying` stays true while a seek buffers.

## Look

Colours, type and shapes live in `lib/theme/`. Day is warm paper, night is dark green-black, leaf green is the accent, and sun yellow marks only the next thing to press. `teru.dart` draws Teru, the mascot, and the sky of the home page from shapes, so neither needs an image. Teru is a *teru teru bōzu*, a traditional cloth doll hung up for good weather, and is Hiyori's own drawing; the launcher icon uses the same shapes. Nothing animates while the page rests.

## Media scan

`MediaScanner` walks the chosen SAF folders and, if switched on, the MediaStore. `ScanModels.kt` holds the rules without Android classes: filters, duplicates, path forms, what counts as a video. `SubtitleMatcher` pairs files by name.

- Results are stored whole; filters apply when the list is read, so a changed filter shows at once.
- The same name and size is one video. A readable library entry keeps its address; an unreadable one moves to the scanned file of the same name and length.
- Subtitles beside a gallery video need all-files access. Inside chosen folders they never do.
- Every start scans again in the background.

## Subtitles

1. The parser recognises SRT, WebVTT and ASS/SSA and reads the ASS `Format:` line instead of assuming columns.
2. Two-language releases are filtered by style name (`JP`, `CN` and variants). Signs, titles and staff lines are left out. Events that split one caption are joined.
3. Files are copied to `filesDir/subtitles/`, so they survive a lost permission.
4. Flutter draws parsed cues. Media3 draws only embedded tracks, so nothing appears twice.
5. The offset is applied when cues are read. Files are never rewritten.

## Storage

| Where | What |
|---|---|
| SharedPreferences (`LocalStore`) | Settings, opened videos (60 at most), positions, AI platforms with their keys |
| `noBackupFilesDir/vocabulary.db` | Saved words with learning state, activity per day |
| `noBackupFilesDir/ai_cache.sqlite` | AI answers |
| `noBackupFilesDir/dictionary/` | Installed dictionaries (FTS4) |
| `filesDir/scanned_videos.json` | Last scan |
| `cacheDir` | Video stills, Anki media, subtitle archives, shared backups |

`allowBackup` is on and the backup rules exclude nothing, so Android's cloud backup and device transfer carry the preferences (API keys included) and `filesDir`. Cards, activity, AI answers and dictionaries sit in `noBackupFilesDir` and travel only in the `.zip` from Settings.

### Backup archive

`manifest.json` comes first, then `cards.json`, `activity.json`, `ai_cache.jsonl`, `subtitles/`, and `settings.json` last. The whole archive is read once before anything is written. Restoring adds what is missing: existing cards, answers, positions, platforms and scan folders win.

## Learning state

A word is new, learning or known. `syncAnki` asks AnkiDroid with Anki's own search: `prop:ivl>=21` means known, `is:learn or is:review` means learning. The last state Anki reported is stored beside the word, so a lapse can lower it while a choice made by hand stays.

## Safety

- Subtitles, cards, dictionaries, archives and scanned names are untrusted: sizes are bounded and nothing is executed.
- A backup restores only listed preference keys with the right type. Paths inside an archive are reduced to file names.
- API keys never cross to Flutter; it only learns whether one is set. A stored key is reused only for the same provider and address.
- Exports go only where the user chose. AnkiDroid and the share sheet get single files through `FileProvider`.

## Tests

JVM tests cover parsers, scan rules, matching, backup rules, clients against a local server, and Anki note building. Flutter tests cover screens and state against a stand-in channel. `tools/test_android_wiring.py` checks compiled bridge code that neither can reach. `StoresTest` (in `androidTest`) runs cards, reviews and a whole backup against real SQLite in its own folders. SAF, Media3 and AnkiDroid are checked by hand on an emulator.
