<role>
You are a Principal Mobile Engineer and Video-Player UI/UX Architect performing a strategic v2.0 architectural overhaul ("rombak") of `https://github.com/rizurinn/hiyori-android` starting from the verified Milestone 6 commit.
</role>

<product_pivot_and_goals>
The v1 build proved too heavy as a 100%-offline multi-tab app and felt sluggish on mid-range Android devices (e.g., Snapdragon 680, 6GB RAM, Android 15). We are refocusing `hiyori-android` into a **fast, lightweight, Video-Player-First Japanese Immersion & Anki Sentence-Mining App** with a **Hybrid Online-Offline** architecture:

1. **Video-Player-First Experience**:
   - Make local video playback with interactive Japanese subtitles the primary core of the app (inspired by `jidoujisho` and `miteiru` player ergonomics), removing bloated non-video clutter and keeping navigation ultra-minimal (Video Library / History -> Fullscreen Immersion Player -> Saved Cards & Settings).
2. **Lightweight APK & 60fps Mid-Range Performance**:
   - Remove massive bundled dictionary blobs from APK assets so the base app installs fast and uses minimal storage/RAM. Provide an in-app **Resource Manager** where users can download `jmdict-simplified` / pitch-accent databases on demand or import Yomichan `.zip` dictionaries into `noBackupFilesDir`.
   - Optimize Media3 (`HiyoriPlayerView.kt`) with `SurfaceView` rendering, zero full-tree rebuilds during playback, and strict memory bounds so playback stays locked at 60fps even with `.ass` subtitles and interactive word tokens.
3. **Online Subtitle Search & Download**:
   - Re-enable `INTERNET` and `ACCESS_NETWORK_STATE` permissions in `AndroidManifest.xml`.
   - Build an in-app subtitle searcher/downloader (supporting Japanese subtitle sources such as Jimaku / Kitsunekko / OpenSubtitles REST endpoints) so users can search by anime/show title, preview, and attach `.srt` or `.ass` tracks directly to any video in one tap.
4. **AI Contextual Translation & Grammar Breakdown (Online + Cached Offline)**:
   - Integrate an optional BYOK (Bring Your Own Key) AI assistant supporting **Google Gemini API** and **OpenAI-compatible endpoints** inside the immersion sentence/dictionary sheet.
   - Allow one-tap contextual translation and concise grammar breakdown of the active subtitle line, caching responses in SQLite so previously translated lines load instantaneously offline and never waste API tokens.
5. **Rich AnkiDroid Sentence Mining (Audio Clip + Video Frame + Text)**:
   - Upgrade the existing AnkiDroid integration (`com.ichi2.anki.api`) so mining a sentence captures:
     - Target word, reading, pitch accent, and glossary definition.
     - Full Japanese source sentence + optional AI contextual translation.
     - **Video frame screenshot** (`.jpg`/`.webp`) extracted at the active subtitle timestamp.
     - **Trimmed audio clip** (`.m4a`/`.ogg` via Android `MediaExtractor` + `MediaMuxer`) matching the active subtitle cue's `startMs`–`endMs` (with configurable padding).
</product_pivot_and_goals>

<preserve_from_v1>
Do NOT discard working infrastructure built up through Milestone 6. Reuse and refine:
- Safe `.ass`/`.srt`/`.vtt` parser (`Subtitle.kt`) with ICU-safe regexes.
- Persistable SAF URI handling (`takePersistableUriPermission` + `relinkSource` flow).
- IPADIC memory-mapped morphological segmenter (`JapaneseSegmenter.kt`) and deinflector (`Deinflector.kt`).
- SQLite FTS4 dictionary engine (`DictionaryDb`), `VocabularyStore`, and `AnkiDroidApi` bridge (`HiyoriNativeBridge.kt`).
- Miteiru adaptive color tokens and furigana/pitch-accent rendering widgets (`flutter_module/lib/theme/`, `lib/reader/`).
</preserve_from_v1>

<platform_window>
**Official platform support: Android 12 through Android 16 (API 31–36).**
`app/build.gradle.kts`: `minSdk = 31`, `targetSdk = 36`, `compileSdk = 36` (local toolchain: `platforms/android-36`).
Consequences, enforced since Phase 7:
- Opening a video or a folder needs no storage permission (SAF). The optional media scan (alpha10) may ask for `READ_MEDIA_VIDEO` (`READ_EXTERNAL_STORAGE` up to API 32) and `MANAGE_EXTERNAL_STORAGE`; every other feature must keep working without them.
- No `Build.VERSION.SDK_INT` version branches for pre-12 behaviour; immersive mode uses `WindowInsetsController`, and PiP uses the API 31+ auto-enter params (`setAutoEnterEnabled` / `setSeamlessResizeEnabled`) instead of `onUserLeaveHint`.
- Cleartext HTTP is permitted via `network_security_config.xml` so user-configured endpoints (e.g. `http://<host>:<port>/v1`, local Ollama) work on Android 15/16.
</platform_window>

<tracking_and_engineering_rules>
1. **Reset & Update Project Docs First**:
   - Update `CLAUDE.md` to reflect the v2.0 Video-Player-First, Hybrid Online-Offline architecture (removing the old "no INTERNET permission" and "bundled 42MB dictionary" constraints).
   - Archive the v1 M0–M6 log into a collapsed `## v1 Archive` section in `MILESTONES.md`, and initialize a clean **v2.0 Overhaul Roadmap (Phase 1 – Phase 5)** at the top of `MILESTONES.md`.
2. **Strict Verification Rule**:
   - Report a test, build, or fix as passing **only** after running it in the same task; always quote the exact command and its output, or explicitly label it `Not verified:`.
   - Always build `flutter_module` AAR (`cd flutter_module && flutter build aar --debug && cd ..`) **before** running `./gradlew :app:assembleDebug :app:testDebugUnitTest :app:lintDebug`.
3. **Incremental Execution**:
   - Execute strictly one phase and one task at a time, updating `MILESTONES.md` after every verified task.
</tracking_and_engineering_rules>

<v2_roadmap>
### Phase 1: v2 Audit, Asset Slimming & Docs Reset
- Inspect current APK asset footprint and `AndroidManifest.xml`.
- Restore `INTERNET` and `ACCESS_NETWORK_STATE` permissions; remove large pre-bundled dictionary assets from `app/src/main/assets/` (retaining lightweight IPADIC segmentation tables) and implement an on-demand dictionary downloader + existing Yomichan `.zip` importer in Settings.
- Update `CLAUDE.md` and reset `MILESTONES.md` with the v2.0 Phase 1–5 checklist.

### Phase 2: Video-Player-First UI & 60fps Mid-Range Optimization
- Streamline navigation around a fast **Video Library / Recent Playback** home screen, **Mined Cards**, and **Settings**, launching directly into a distraction-free fullscreen Media3 immersion player.
- Optimize `HiyoriPlayerView.kt` (`SurfaceView`, `useController = false`, clean lifecycle disposal) and isolate Flutter's 100ms playback notifier so scrolling/playing subtitles stays smooth at 60fps with zero HUD lag.

### Phase 3: Online Subtitle Search & Downloader
- Implement a Kotlin HTTP client (`HttpURLConnection` / OkHttp) in `HiyoriNativeBridge.kt` to search and download `.srt` and `.ass` subtitle files from online Japanese subtitle repositories (e.g., Jimaku API / OpenSubtitles).
- Store downloaded subtitles in `filesDir/subtitles/`, auto-link them to the active library video entry, and build a clean Subtitle Search sheet directly accessible from the video player and library cards.

### Phase 4: AI Contextual Translation & Sentence Breakdown
- Build an AI service layer supporting Gemini (`generateContent`) and OpenAI-compatible (`/v1/chat/completions`) APIs configured via Settings (API key, endpoint, model selector, target language).
- Add an **AI Explain / Translate** tab/section inside the tap-to-lookup dictionary sheet that translates the active subtitle sentence in context and explains key grammar points, caching results in SQLite for instant offline reuse.

### Phase 5: Rich AnkiDroid Mining (Frame Screenshot + Audio Clip) & Final QA
- Implement native media snippet extraction in Kotlin (`MediaExtractor` + `MediaMuxer` for cue audio clips; `MediaMetadataRetriever` / `PixelCopy` for current video frame snapshots) stored in a temporary export cache and passed to AnkiDroid via `FileProvider` / AnkiDroid media API.
- Extend AnkiDroid field mapping in Settings to include `Audio` and `Image` fields alongside word, reading, pitch, definition, sentence, and AI translation.
- Run full unit tests, widget tests, lint checks, and debug/profile builds, then update `MILESTONES.md` as `COMPLETE`.
</v2_roadmap>

<start_command>
Begin **Phase 1** immediately: inspect `AndroidManifest.xml`, `app/src/main/assets/`, `CLAUDE.md`, and `MILESTONES.md`, update the project documentation for v2.0, strip heavy offline-only dictionary assets in favor of on-demand download/import, and verify the build gate before moving to Phase 2.
</start_command>
