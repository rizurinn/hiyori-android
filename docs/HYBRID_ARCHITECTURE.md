# Hiyori Hybrid Architecture

## Decision

Hiyori uses Flutter as its only presentation layer inside an Android application. Kotlin owns platform integration, Media3 playback, subtitle and card codecs, the fallback language engine, fullscreen system UI, and alpha persistence. The earlier Jetpack Compose prototype has been removed, so there is no second UI stack or `NativePrototypeActivity` rollback path.

This split keeps iteration on the mobile experience in Dart while retaining Android-native control over URI permissions, document pickers, ExoPlayer, subtitle tracks, lifecycle-sensitive platform views, and future language-pack storage.

## Runtime boundary

| Layer | Owner | Responsibility |
|---|---|---|
| Flutter presentation | Dart | Navigation, home, library, player controls, fullscreen route, subtitle interaction, dictionary sheet, cards, settings, and status messages |
| Application state | Dart | Current media, parsed cues, selected entry, active destination, cue timing, A-B range, player handoff, settings, and user-facing errors |
| Android bridge | Kotlin `HiyoriNativeBridge` | SAF pickers, URI permissions, subtitle parsing/reparsing, subtitle-search deep links, fallback lookup, card codecs, persistence, and import/export results |
| Android system bridge | Kotlin `MainActivity` | Landscape fullscreen and immersive system-bar behaviour across API 26–36 |
| Native video surface | Kotlin `HiyoriPlayerView` | Media3/ExoPlayer lifecycle, playback, seeking, speed, volume, resize mode, external subtitle configuration, and internal text-track selection |
| Data utilities | Kotlin `data/*` | SRT/VTT/ASS/SSA parsing, JPSC style-language filtering, card JSON/CSV codec, cue mapping, fallback tokenizer, and `LocalStore` |

## Channels

### `dev.rizurinn.hiyori/app`

App-scoped request/response methods:

| Method | Direction | Purpose |
|---|---|---|
| `bootstrap` | Flutter → Android | Load language, pause behaviour, subtitle offset/style, player preferences, cards, demo cues, and a video opened through an external intent |
| `pickSubtitle` | Flutter → Android | Open the subtitle picker and parse SRT, WebVTT, ASS, or SSA for the requested study language |
| `parseSubtitle` | Flutter → Android | Re-read a retained subtitle URI for another language, primarily Japanese/Mandarin style switching in JPSC/JPCH scripts |
| `openSubtitleSearch` | Flutter → Android | Open Nekomoe or Jimaku in the user's browser; Hiyori does not scrape or redistribute subtitle files |
| `tokenize` | Flutter → Android | Tokenise one subtitle string with the selected fallback language engine |
| `lookup` | Flutter → Android | Look up a token and return reading, meanings, and tags |
| `saveCard` | Flutter → Android | Merge one mining card into persistent alpha storage |
| `setLanguage` | Flutter → Android | Persist Japanese or Mandarin mode |
| `setPauseOnLookup` | Flutter → Android | Persist pause-on-lookup |
| `setSubtitleOffset` | Flutter → Android | Persist subtitle timing offset, clamped to ±10 seconds |
| `setSubtitlePreferences` | Flutter → Android | Persist subtitle scale and bottom position |
| `setPlayerPreferences` | Flutter → Android | Persist playback speed, volume, and seek interval |
| `savePlaybackPosition` | Flutter → Android | Persist playback position for the current media URI |
| `importCards` | Flutter → Android | Pick JSON/CSV, parse it, deduplicate it, persist it, and return counts |
| `exportCardsJson` | Flutter → Android | Ask the user for a destination and write `hiyori-cards/1` JSON |
| `exportCardsCsv` | Flutter → Android | Ask the user for a destination and write UTF-8 CSV |
| `scanSettings`, `saveScanSettings`, `pickScanFolder` | Flutter → Android | Read and change where videos are looked for and what is left out |
| `scanMedia` | Flutter → Android | Scan folders and gallery, attach neighbouring subtitles, relink lost entries |
| `requestVideoAccess`, `openAllFilesAccess` | Flutter → Android | Optional permissions of the scan |
| `syncAnki` | Flutter → Android | Read review progress from AnkiDroid and update learning states |
| `recordActivity`, `immersionStats` | Flutter → Android | Add watch time and lines to today; each day of the last eight weeks |
| `exportBackup`, `shareBackup`, `importBackup` | Flutter → Android | One `.zip` with everything except videos and dictionaries |
| `shareCard` | Flutter → Android | Open Android's share sheet with one card as plain text |

Document-picker methods keep one pending `MethodChannel.Result` and one pending action. A second picker request is rejected until the first returns. `MainActivity.onActivityResult` forwards results to the bridge. Subtitle and video URIs request persistable read access where the document provider supports it.

### `dev.rizurinn.hiyori/player/<viewId>`

Each native player platform view owns a method channel scoped by its Flutter view ID.

| Method | Purpose |
|---|---|
| `setMedia` | Load a video URI and optional resume position |
| `setExternalSubtitle` / `clearExternalSubtitle` | Attach or remove an external SRT/VTT/ASS/SSA source in the Media3 item |
| `play`, `pause`, `togglePlayPause` | Control playback |
| `seekTo`, `seekBy` | Seek absolutely or by the configured UI interval |
| `setSpeed`, `setVolume` | Set playback speed and player volume |
| `cycleResizeMode`, `setResizeMode` | Switch or restore Fit, Zoom, and Fill |
| `getTextTracks` | Return supported internal and external Media3 text tracks |
| `selectTextTrack`, `disableTextTracks` | Select one text track or put subtitle rendering in `OFF` mode |
| `setShowBuffering` | Turn the native spinner on (portrait) or off (landscape, which has its own seek animation) |
| `setSubtitleViewEnabled` | Compatibility method; final visibility is derived from the selected subtitle source |
| `getState` | Return position, duration, play state, speed, volume, resize mode, subtitle mode, and current text tracks |

`subtitleMode` is one of `OFF`, `NONE`, `EXTERNAL`, or `INTERNAL`. Parsed external files use Hiyori's interactive Flutter overlay; selected embedded tracks use Media3's `SubtitleView`. This avoids drawing an imported subtitle twice. Internal subtitle cues are not yet exposed to the interactive transcript or dictionary pipeline.

The normal and fullscreen routes create separate platform views. Before switching, Flutter captures a `PlayerHandoff` containing position, play state, speed, volume, subtitle mode, selected track identity, and A-B repeat boundaries. The new view restores these values and retries track matching while Media3 prepares the item.

A handoff belongs to one media URI and is dropped when another video is opened. The fit mode is not part of it: portrait always uses Fit and landscape keeps its own choice while the app runs. A-B repeat is enforced by the Flutter polling loop; it seeks to A when playback reaches B and validates that B is at least 250 ms after A. It is not persisted across application restarts.

### `dev.rizurinn.hiyori/system`

| Method | Purpose |
|---|---|
| `setFullscreen` | Enter landscape immersive mode or restore automatic orientation and visible system bars |

Android 11 and newer use `WindowInsetsController`; Android 8–10 use compatible immersive system-UI flags.

## Subtitle pipeline

1. Android's document picker grants access to an external subtitle URI.
2. `SubtitleParser` detects SRT, WebVTT, or ASS/SSA from the file name and contents.
3. ASS/SSA parsing reads the `[Events]` `Format:` declaration instead of assuming column order.
4. JPSC/JPCH language styles such as `JP`, `JP-Screen`, `ED-JP`, `CN`, `CN-Screen`, and `ED-CH` are filtered for the active study language; metadata styles such as staff/title/sign/comment are excluded.
5. Override tags, ASS line breaks, and basic markup are normalised for interactive text.
6. Flutter receives clean cues for transcript, cue navigation, token taps, and mining.
7. The original external file is also attached to Media3 as a selectable text source, but Hiyori hides Media3's external renderer while the interactive overlay is active.

Media3's SSA renderer is an alpha compromise. It does not promise mpv/libass fidelity for complex positioning, karaoke, typesetting, effects, or font attachments. Accurate libass rendering remains a separate native milestone.

## Card portability contract

### JSON

The stable alpha JSON envelope is:

```json
{
  "format": "hiyori-cards",
  "version": 1,
  "cards": []
}
```

The importer also accepts a root array for interoperability. Field aliases support `sourceTitle`/`source_title` and `timestampMs`/`timestamp_ms`. A missing or invalid language falls back to Japanese for backward compatibility; a blank expression is skipped.

### CSV

Columns are:

```text
expression,reading,meaning,sentence,language,sourceTitle,timestampMs
```

The parser supports UTF-8 BOM, commas, escaped quotes, multiline quoted fields, CRLF, and snake_case field aliases. An unclosed quote is rejected.

### Deduplication

The identity key is the normalised combination of:

1. expression;
2. sentence;
3. language;
4. timestamp.

Matching imported cards replace local values, allowing meaning, reading, or source corrections. Repeated imported rows collapse to one card. The import result reports newly introduced keys, duplicate/conflicting rows, and invalid skipped rows.

## Persistence

`LocalStore` is an alpha adapter over app-private `SharedPreferences`. It stores:

- selected language;
- pause-on-lookup;
- subtitle offset, scale, and bottom position;
- playback speed;
- player volume;
- seek interval;
- cards as JSON;
- last playback position keyed by a hash of the media URI.

This is intentionally temporary. The production split should be:

- **Room:** media library, subtitle metadata, playback progress, mining cards, and language-pack metadata;
- **DataStore:** preferences such as language, pause behaviour, offsets, subtitle style, speed, volume, seek interval, audio padding, and theme;
- **SAF URI permissions:** references to user-selected media and exported files.

Room migration must preserve the `hiyori-cards/1` export contract so users can recover data independently of database schema changes.

## Build boundary

The host app compiles against Android API 36 because Flutter 3.50.2's Android library requires it. The app still targets API 35 and supports API 26 and later. Flutter and Android versions are aligned for this alpha:

- Android host: `0.7.0-alpha01`, version code `7`;
- Flutter module: `0.7.0-alpha01+7`.

The generated `flutter_module/.android` directory is build plumbing and must not become the source of application logic. Long-lived Android code belongs under `app/src/main`.

## Error and security rules

- File content is untrusted input. Subtitle and card imports have size limits and are parsed as data, never executed.
- The bridge returns user-actionable error messages to Flutter instead of silently swallowing failures.
- Picked files and folders go through Android's document APIs. Gallery and all-files access are optional, used only by the media scan, and requested when the user switches them on.
- A backup is untrusted input: only listed preference keys with the right type are restored, archive paths are reduced to file names, and sizes are bounded.
- The host manifest explicitly removes `INTERNET` and `ACCESS_NETWORK_STATE` entries contributed by Flutter debug and Media3 library manifests; the verified APK contains neither permission.
- Subtitle search launches the user's browser through `ACTION_VIEW`, so networking remains outside Hiyori.
- Media URIs and subtitle contents must not be included in production telemetry or crash logs.
- Only one document-picker operation can be active at a time.
- Export writes only to a URI explicitly approved by the user.

## Test responsibilities

| Area | Test owner | Current coverage |
|---|---|---|
| Cue mapping and offsets | Kotlin/JUnit and Dart unit tests | Boundaries, gaps, positive and negative offsets |
| SRT/WebVTT | Kotlin/JUnit | Markup, line endings, malformed ranges, cue IDs, NOTE blocks |
| ASS/SSA/JPSC | Kotlin/JUnit | BOM, JP/CN style filtering, screen/ending styles, tags, line breaks, alternate column order, commas, and opposite-language rejection |
| JSON/CSV cards | Kotlin/JUnit | Round trips, aliases, BOM, CRLF, quotes, multiline cells, skips, and deduplication |
| Flutter shell and pure player state | Flutter widget/unit tests | Bootstrap, navigation, language switch, subtitle style reset, card actions, A-B loop boundaries, and handoff preservation |
| Player handoff and renderer modes | Android instrumentation/manual | Not yet implemented; required before beta |
| SAF and Media3 integration | Android instrumentation/manual | Not yet implemented; required before beta |

The `0.7.0-alpha01` automated baseline is 23 Kotlin/JUnit tests and 7 Flutter tests, with Android Lint at 0 errors and 23 non-blocking warnings.

## Migration path

1. Keep the current MethodChannel contracts stable while adding tests around every method payload.
2. Add instrumentation coverage for normal/fullscreen handoff, subtitle `OFF`/`EXTERNAL`/`INTERNAL`, text-track restoration, SAF, and process recreation.
3. Move cards and media progress from `LocalStore` to Room with explicit migrations.
4. Move user settings to DataStore and expose changes through the existing bridge.
5. Add cancellable background execution and progress events for large card imports and future language packs.
6. Replace fallback language data with versioned Japanese and Mandarin packs behind `LanguageEngine`.
7. Expose internal subtitle cues to transcript/mining or document the container/codec limits where extraction is unavailable.
8. Introduce a versioned typed bridge only if MethodChannel maps become a measurable maintenance problem.
