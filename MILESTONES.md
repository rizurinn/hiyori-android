# Project Milestones & AI Progress Log — hiyori-android

> **AI Agent Tracking Protocol**
> 1. Read this file at the start of every session to determine the active milestone and next uncompleted task.
> 2. Never mark a task `[x]` until the code compiles cleanly and passes all lint/test checks.
> 3. After completing any task or milestone, update the **Status Overview** table, check off finished items, and append a concise entry to the **AI Execution Log** at the bottom of this file.

---

# Roadmap

> Phases 1 to 8 rebuilt the app as a video player first, with optional online parts. Work since then
> is counted in alpha versions. What is still open: `docs/PRODUCT_PLAN.md`. Working rules: `CLAUDE.md`.

| Phase | Focus Area | Status | Build Verified |
| :--- | :--- | :--- | :--- |
| **P1** | Audit, Asset Slimming & Docs Reset | `COMPLETE` | `PASS` — 2026-12-13: `flutter analyze` 0 issues, `flutter test` 129/129, `flutter build aar --debug` exit 0, `:app:assembleDebug :app:testDebugUnitTest :app:lintDebug` → `BUILD SUCCESSFUL`, 117 JVM tests (0 failures, 6 skipped), lint 0 errors / 36 warnings. `app-debug.apk` **216,251,343 → 161,829,681 bytes** (−54,421,662) |
| **P2** | Video-Player-First UI & 60fps Optimization | `COMPLETE` | `PASS` — 2026-12-13: gate quoted in the log entry below; `app-debug.apk` 161,893,293 bytes |
| **P3** | Online Subtitle Search & Downloader | `COMPLETE` | `PASS` — 2026-12-13: `flutter analyze` 0 issues, `flutter test` 136/136, `flutter build aar --debug` exit 0, `:app:assembleDebug :app:testDebugUnitTest :app:lintDebug` → `BUILD SUCCESSFUL`, 133 JVM tests (0 failures, 6 skipped), lint 0 errors / 36 warnings. `app-debug.apk` 186,546,889 bytes |
| **P4** | AI Contextual Translation & Sentence Breakdown | `COMPLETE` | `PASS` — 2026-12-14: `flutter analyze` 0 issues, `flutter test` 143/143, `flutter build aar --debug` exit 0, `:app:assembleDebug :app:testDebugUnitTest :app:lintDebug` → `BUILD SUCCESSFUL`, 141 JVM tests (0 failures, 6 skipped), lint 0 errors / 39 warnings, `app-debug.apk` 186,557,413 bytes |
| **P5** | Rich AnkiDroid Mining (Frame + Audio) & Final QA | `COMPLETE` | `PASS` — 2026-12-14: `flutter analyze` 0 issues, `flutter test` 147/147, `flutter build aar --debug` + `--profile` exit 0, `:app:assembleDebug :app:testDebugUnitTest :app:lintDebug` → `BUILD SUCCESSFUL`, 147 JVM tests (0 failures, 6 skipped), lint 0 errors / 40 warnings, `app-debug.apk` 186,560,279 bytes |
| **P6** | Network Fix, Portrait/Landscape/PiP Player, Smooth Settings & Multi-Platform AI | `COMPLETE` | `PASS` — 2026-12-15: verification gate + APK size recorded in the Phase 6 log entry below |
| **P7** | Android 12–16 (API 31–36) Modernization, Rotation State, Network Fix & Instant Library Sync | `COMPLETE` | `PASS` — 2026-12-15: `flutter test` 154/154, JVM 173/0f/6s, lint 0e/43w, APK 171,483,190 bytes (−15.1 MB vs P6) |
| **P8** | Portrait-First Transcript Player, Subtitle Overlap/PiP/Timestamp Fixes, Subtitle API Settings & README Update | `COMPLETE` | `PASS` — 2026-12-17: `flutter test` 160/160, JVM 176/0f/6s, lint 0e/44w, APK 195,812,792 bytes |
| **alpha03** | AI profile validation, status reporting and subtitle QA | `DEVICE QA PENDING` | Debug gate passed and signed release rebuilt 2026-12-26. |
| **alpha04** | Phone feedback: light-theme player, AI profiles, catalogue speed, transcript follow | `PHONE CONFIRMED` (follow button: emulator only) | Gate passed 2026-12-26, signed release built |
| **alpha05** | Real file names for picked videos; emulator QA in the box | `EMULATOR QA PASSED` | Gate passed 2026-12-26, signed release built |
| **alpha06** | Resizable word sheet, working dictionaries, whole-subtitle translation | `EMULATOR QA PASSED` | Gate passed 2026-12-26, signed release built |
| **alpha07** | AnkiDroid export rewritten against the real provider | `EMULATOR QA PASSED` | Gate passed 2026-12-26, signed release built |
| **alpha08** | Card media, whole captions, floating landscape controls, bilingual subtitles | `EMULATOR QA PASSED` | Gate passed 2026-12-26, signed release built |
| **alpha09** | One-tap controls, seek animation, no lock or skip buttons, always opens in portrait | `EMULATOR QA PASSED` | Gate passed 2026-12-26, signed release built |
| **alpha10** | Weekly study note, zip backup, review progress from AnkiDroid, media scan | `EMULATOR QA PASSED` | Gate passed 2026-12-26, signed release built with a new key |
| **alpha11** | Library fed by the scan only, study charts | `EMULATOR QA PASSED` | Gate passed 2026-12-26, signed release built |
| **alpha12** | Live subtitle sync, rounder look, tabs keep their place | `EMULATOR QA PASSED` | Gate passed 2026-12-26, signed release built |
| **0.7.0** | First stable release, checks-only CI | `EMULATOR QA PASSED` | Gate passed 2026-12-27, signed release built |
| **0.8.0** | New look with Teru, review fixes, database tests | `EMULATOR QA PASSED` | Gate passed 2026-12-27, signed release built |

## Phase 1: Audit, Asset Slimming & Docs Reset
- [x] Rewrite `CLAUDE.md` for the v2.0 video-player-first / hybrid online-offline architecture (done in `0b8e2d8`).
- [x] Archive the v1 M0–M6 record under `## v1 Archive` and open this roadmap.
- [x] Restore `INTERNET` and `ACCESS_NETWORK_STATE` in `app/src/main/AndroidManifest.xml` (both present in the merged debug manifest).
- [x] On-demand dictionary manager structure: `DictionaryArtifact` catalog, `DictionaryStore` in `noBackupFilesDir/dictionary`, streaming `DictionaryDownloader`, and an empty-database fallback so a missing dictionary never crashes the app.
- [x] Remove `jmdict-eng.sqlite.gz` (20,465,487 bytes) and `jmdict-eng.lexicon` (21,512,548 bytes) from `app/src/main/assets/dictionary/` (`git rm -f`, 41,978,035 bytes off disk). `unzip -l` on the rebuilt APK shows no `assets/dictionary/*` entry.
- [x] Lexicon and database both go through the on-demand Resource Manager: `DictionaryArtifact.DATABASE` / `DictionaryArtifact.LEXICON` are the two downloadable rows in Settings, installed to `noBackupFilesDir/dictionary`.
- [x] Missing-dictionary and missing-lexicon fallbacks pinned by JVM tests: `SegmenterTest."missing lexicon file degrades instead of throwing"`, `"truncated lexicon file is discarded"` and the new `"a build without the packaged dictionary stays usable"` (absent and half-written database are not reported installed; absent lexicon yields per-character tokens over the whole line). `BundledLexiconTest` skips itself (6 skipped) now that no asset is generated locally.
- [x] Build gate: `flutter analyze --no-pub` → 0 issues, `flutter test` → 129/129, `flutter build aar --debug` → exit 0, then `:app:assembleDebug :app:testDebugUnitTest :app:lintDebug` → `BUILD SUCCESSFUL`, 116/116 JVM tests (0 failures, 0 skipped), lint 0 errors / 36 warnings.

## Phase 2: Video-Player-First UI & 60fps Mid-Range Optimization — `COMPLETE` (2026-12-13)
- [x] Navigation centred on Video Library / Recent Playback, Mined Cards and Settings, launching straight into the fullscreen player.
- [x] `HiyoriPlayerView.kt` lifecycle + 100 ms notifier isolation so 60 fps playback and subtitle scrolling hold on mid-range hardware.

## Phase 3: Online Subtitle Search & Downloader — `COMPLETE` (2026-12-13)
- [x] Dependency-free Kotlin HTTP client (`SubtitleWebClient.kt`, wired through `HiyoriNativeBridge.kt`): Jimaku REST search + file lists (BYOK key from Settings), Kitsunekko directory search, 20 MB download cap, zip extraction, mapped error codes (`SUBTITLE_OFFLINE/TIMEOUT/HTTP/AUTH/BAD_RESPONSE/TOO_LARGE`).
- [x] Search falls through Jimaku → Kitsunekko automatically (Jimaku HTTP error, empty result or malformed JSON all fall through; `SubtitleWebException` only when both come up empty).
- [x] Downloads stream into `filesDir/subtitles/` with collision-safe names, are parsed and auto-linked to the library entry (`recordSourceSubtitle`) and load into the live player session.
- [x] `SubtitleSearchSheet` in Flutter, openable from the library cards and the player settings sheet: search field, source/format/language badges, loading/empty/offline-error states, one-tap attach, Kitsunekko directory expansion via `onLoadFiles`.
- [x] JVM loopback tests (`SubtitleWebClientTest.kt`, `com.sun.net.httpserver.HttpServer`): Jimaku search + file fetch with `Authorization` header, fallthrough on HTTP error / empty / malformed JSON, both-fail exception, malformed HTML, skip malformed entries, timeout code, download + 20 MB cap (declared and streamed), zip extraction of subtitle-only entries, unique file names.
- [x] Flutter widget tests (`subtitle_search_sheet_test.dart`, 7 tests): idle copy, field + button submission, loading spinner, empty next step, offline-error state with native code, badge rendering + one-tap attach, directory expansion.
- [x] Fixes found by the new tests: Kitsunekko link names now prefer the anchor text and URL-decode the href slug (percent-encoded titles like `Spy%20x%20Family` never matched queries before); `invokeListMethod` type argument and a dangling `navigatorKey` reference in `app_shell.dart` fixed.

## Phase 4: AI Contextual Translation & Sentence Breakdown — `COMPLETE` (2026-12-14)
- [x] BYOK AI service layer (Gemini `generateContent`, OpenAI-compatible `/v1/chat/completions`) configured from Settings, with an editable **Custom Base URL** for OpenRouter / DeepSeek / Groq / local Ollama alongside Google Gemini.
- [x] AI Explain section in the lookup sheet, cached in SQLite (`noBackupFilesDir/ai_cache.sqlite`, key `sha256(sentence|model|targetLang)`) for instant offline reuse with zero token spend.

## Phase 5: Rich AnkiDroid Mining (Frame + Audio) & Final QA — `COMPLETE` (2026-12-14)
- [x] Native media snippets (`AnkiMediaExtractor.kt`): cue audio trimmed with `MediaExtractor` + `MediaMuxer` to `.m4a` (cue range padded by 250 ms, clamped to duration, remuxed without re-encode; silent videos skip the field) and a `.jpg` frame at the cue start via `MediaMetadataRetriever`. Files live in `cacheDir/anki_media/`, pruned automatically after 7 days, and are handed to AnkiDroid through the new `FileProvider` (`${applicationId}.fileprovider`, `res/xml/file_paths.xml`, cache path only).
- [x] `AnkiDroidApi.addMedia`: inserts into AnkiDroid's `content://com.ichi2.anki.flashcards/media` collection with a granted FileProvider URI and preferred name, returning the stored file name for `[sound:...]` / `<img src=...>`.
- [x] `mineToAnki` in `HiyoriNativeBridge`: saves the card, extracts audio + frame from the active video, imports both, adds the note with the mapped `Audio` / `Image` / `AI Translation` fields, and degrades to the existing TSV fallback when AnkiDroid is missing or rejects the note.
- [x] Field mapping extended to 11 keys (`AnkiField.AI_TRANSLATION`, `AUDIO`, `IMAGE` on the native side; `ai_translation`, `audio`, `image` on the Flutter side) with a "Sertakan audio + frame saat mining" toggle in Settings.
- [x] Tests: `AnkiMediaTest` (7 JVM tests — padded/clamped/empty cue ranges, media field rendering, ordered values) and `anki_media_test.dart` (4 Flutter tests — mapping round-trip, AI translation on the wire, Settings slots, save payload).

## Phase 6: Network Fix, Portrait/Landscape/PiP Player, Smooth Settings & Multi-Platform AI — `COMPLETE` (2026-12-15)
Driven by real-device QA on a Samsung Galaxy A05s (Android 15, 6GB RAM).

- [x] **Cleartext HTTP + network config.** `res/xml/network_security_config.xml` permits cleartext for arbitrary BYOK endpoints (custom base URLs, local Ollama), and `AndroidManifest.xml` sets `android:usesCleartextTraffic="true"` + `android:networkSecurityConfig`. `INTERNET` / `ACCESS_NETWORK_STATE` were already declared.
- [x] **Subtitle search timeouts + diagnostics.** `SubtitleWebClient` connect/read timeouts cut 10s/20s → **6s/10s** so a Jimaku outage falls through to Kitsunekko fast; DNS failures now name the host (`Host '<host>' tidak bisa dihubungi (DNS gagal)…`) instead of a generic timeout, and HTTP status / auth / rate-limit / offline keep their distinct codes.
- [x] **`"null"` subtitle bug (root cause).** `JSONObject.optString` returns the literal string `"null"` for JSON nulls, so every persisted source decoded with `subtitleName = "null"` and `hasSubtitle` became true → "Video + subtitle · null" and the false "Subtitle 'null' tidak dapat dibaca lagi" banner. Fixed with `sanitizeSubtitleName` in `MediaSource.kt` (decode, attach, payload, `hasSubtitle`) plus a defensive `'null'` guard in `library_source.dart` / `app_shell.dart`; relink prompts now use `subtitleTitle`. Pinned by 3 new tests in `MediaSourceTest.kt`.
- [x] **Portrait / landscape / PiP player.** `MainActivity` now owns the system channel (`dev.rizurinn.hiyori/system`): `setPreferredOrientation` (portrait / landscape / auto), `enterPipMode`, `setPlaybackActive`, auto-PiP from `onUserLeaveHint` while playing, and `onPipModeChanged` back to Flutter. Manifest has `android:supportsPictureInPicture="true"` and merged `configChanges` (orientation / screenSize / smallestScreenSize / screenLayout). Flutter HUD gains explicit **Rotate** and **floating-window (PiP)** buttons; PiP renders only video + compact active subtitle; portrait immersion pins a 16:9 viewport on top with the transcript below; landscape keeps the immersive overlay HUD.
- [x] **Settings scroll performance.** Settings stays virtualized (`ListView`) and every card section is wrapped in `RepaintBoundary`, so a slider drag repaints one card instead of the whole tree; the stale "Local-first alpha" card is gone, helper copy no longer truncates, and AI text fields live in a separate editor sheet (no per-keystroke whole-screen `setState`).
- [x] **Multi-platform AI profiles.** `LocalStore.loadAiProfiles/saveAiProfiles` store an ordered list (`id`, `name`, `provider`, `apiKey`, `model`, `baseUrl`, `enabled`) plus global `targetLanguage` (default "Bahasa Indonesia"); the pre-Phase-6 single slot migrates automatically as the first profile. `AiTranslationClient.explainWithFallback` walks enabled profiles in priority order, falls through on failure and names the platform that answered; `testProfile` powers **Tes Respons** (HTTP status, latency ms, model, endpoint, translation or exact error). Settings supports add / edit / enable / reorder / delete, a save-confirmation dialog (`Pengaturan AI berhasil disimpan` + priority summary), a validation dialog, and per-platform Tes Respons with a result popup.
- [x] **Tests.** `AiFallbackTest.kt` (7 JVM tests: priority fallthrough, disabled/unconfigured skipped, all-fail aggregate, not-configured, testProfile success/failure, profile JSON round-trip) and 5 new Flutter widget tests in `widget_test.dart` (save confirmation popup, validation popup, Tes Respons success + failure popups, orientation/PiP state toggles driving the system channel).

## Phase 7: Android 12–16 (API 31–36) Modernization, Rotation State, Network Fix & Instant Library Sync — `COMPLETE` (2026-12-15)
Driven by a second real-device QA pass on the Galaxy A05s (Android 15): ghost video frame on rotation, instant subtitle-search failures, and a stale "Media tersimpan" list.

- [x] **SDK window narrowed to Android 12–16.** `app/build.gradle.kts`: `minSdk = 31`, `compileSdk = 36`, `targetSdk = 36` (local toolchain has `platforms/android-36`); manifest carried no legacy storage permissions (SAF-only since v1); both `Build.VERSION.SDK_INT` branches removed from `MainActivity.kt` — immersive mode uses `WindowInsetsController` only. Documented in `CLAUDE.md` (`<platform_window>`).
- [x] **Native API 31+ auto-PiP.** `MainActivity.pipParams()` builds `PictureInPictureParams` with `setAutoEnterEnabled(playbackActive).setSeamlessResizeEnabled(true)` + video aspect ratio, refreshed on `setPlaybackActive` and `updatePipAspectRatio`; `onUserLeaveHint` removed. `HiyoriPlayerView` emits `videoSizeChanged` on `Player.Listener.onVideoSizeChanged`.
- [x] **Single-instance player across rotations.** Root cause: the portrait fullscreen branch mounted TWO AndroidViews at once (top viewport + control column) and each branch built its own view, so rotation released the platform view (ExoPlayer freed → ghost frame + 00:00 paused). Now one `_persistentSurface(uri)` under `AppState.playerSurfaceKey` feeds every layout; the control column embeds the surface only when it is the sole host. Native: process-wide `PlayerStatePreserver` snapshots `currentPosition`+`playWhenReady` on `dispose()` and media switch, restoring on the next view creation.
- [x] **Parallel subtitle search + DoH fallback + exact errors.** Jimaku and Kitsunekko run concurrently via `CompletableFuture` on a 2-thread daemon executor; new `SubtitleDnsFallback` (Cloudflare → Google DoH, 5-min cache) distinguishes an ISP DNS block (DoH resolves, system doesn't) from full offline; errors carry the host, timeout, or HTTP code — no more blanket "Koneksi habis waktu".
- [x] **Instant library sync.** `openVideo()` calls `await refreshSources()` as soon as the picker returns (native `recordSource` persists before answering); `_toggleFullscreen` refreshes on player exit; empty results stay an empty list (not an error), matching the Flutter empty state.
- [x] **Tests.** `SubtitleDnsFallbackTest.kt` (7: DoH parsing incl. IPv6 exclusion, cache, system fallback, failure), `PlayerStatePreservationTest.kt` (9: resume, blank/stale/start-guards, newest-wins, clear); Flutter: single keyed surface across portrait↔landscape×3 (`PlayerCard.surfaceBuilder` seam) and `openVideo` same-frame library refresh (mocked `pickVideo` + `refreshSources`).
- [x] **Verification gate** (all on the final tree): `flutter analyze --no-pub` → *No issues found!*; `flutter test` → **154/154 passed** (152 + 2 new); `flutter build aar --debug` → exit 0; `./gradlew :app:assembleDebug :app:testDebugUnitTest :app:lintDebug` → **BUILD SUCCESSFUL in 30s**, JVM **173 tests / 0 failures / 6 skipped**, lint **0 errors / 43 warnings**; APK **171,483,190 bytes** (Phase 6: 186,582,067 → **−15,098,877 bytes**). Merged manifest: `INTERNET` + `ACCESS_NETWORK_STATE` directly under `<manifest>`, `minSdkVersion="31"`, `targetSdkVersion="36"`.

## Phase 8: Portrait-First Transcript Player, Subtitle Overlap/PiP/Timestamp Fixes, Subtitle API Settings & README Update — `COMPLETE` (2026-12-17)
Driven by real-device QA on the Galaxy A05s (Android 15): portrait-first study layout, duplicate subtitles, PiP layout, stuck timestamps, lost subtitles after restart, and online subtitle configuration.

- [x] **Portrait-first entry.** `AppState.playerOrientation` defaults to `'portrait'`; opening a video calls `setFullscreenPlayer(true)` which applies `setPreferredOrientation('portrait')`. Landscape only on the Rotate button. One persistent `AppState.playerSurfaceKey` video surface feeds Portrait / Landscape / PiP (Phase 7 rotation regression guard stays green).
- [x] **Interactive transcript feed below the video.** `PortraitTranscriptFeed` (`ListView.builder` over `state.cues`) below the bounded 16:9 viewport and compact controls: clickable `mm:ss` seek badge, Japanese tokens with furigana reading above kanji and a Furigana → Kana → Romaji toggle (`kanaToRomaji`), tap-to-lookup into the dictionary/AI sheet, AI translation preview (`cueTranslations`), active-row highlight and auto-scroll via `Scrollable.ensureVisible` guarded by `hasClients`/`mounted`.
- [x] **Subtitle overlap fixed.** `HiyoriPlayerView` keeps ExoPlayer's `subtitleView` at `View.GONE`; Flutter overlays concurrent cues (`AppState.activeCuesFor`) stacked in a `Column` with padding and spacing.
- [x] **Full-bleed PiP.** `pipMode` renders the video `Positioned.fill` inside a `Stack` (no black bottom bar) with a compact high-contrast single-line subtitle scrim (`pip-subtitle-overlay`) at the lower frame edge, hidden completely when no cue is active.
- [x] **Live timestamp.** Native `playbackProgress` ticker (200 ms) → `HiyoriPlayerController.onPlaybackProgress` → `positionNotifier`/`updateCueForPosition` and duration sync; clock and slider wrapped in `ValueListenableBuilder<int>` (tabular numerals). Poll path also syncs duration changes after ready/seek/rotation.
- [x] **Durable subtitle persistence.** SAF-picked and downloaded subtitles are copied to `filesDir/subtitles/<sourceId>_<filename>`, the durable path is stored on `MediaSource.subtitlePath` via `MediaSourceStore.attachSubtitle`, and `videoPayload` returns the durable file URI on reopen so the subtitle auto-reloads after restart. `openSubtitle()` now passes `videoUri` and refreshes Library sources immediately; reopening a source without a subtitle clears stale cues.
- [x] **Online subtitle settings & Jimaku skip.** Settings gained `SubtitleSourcesCard`: masked Jimaku API Key (stored natively via `setJimakuApiKey`), Kitsunekko Base URL (default `https://kitsunekko.net/dirlist.php?dir=subtitles%2Fjapanese%2F`), Simpan button and `"Pengaturan subtitle online berhasil disimpan"` confirmation. Blank Jimaku key skips Jimaku cleanly (no `/api/entries/search` request), Kitsunekko results still return, and the search sheet shows a non-blocking `subtitle-jimaku-hint` banner.
- [x] **Compile fixes from partial run.** Removed duplicate `KEY_JIMAKU_API_KEY` in `LocalStore.kt`; nullable-safe `data?.flags ?: Intent.FLAG_GRANT_READ_URI_PERMISSION` in both `HiyoriNativeBridge.onActivityResult` branches.
- [x] **Tests.** JVM: `MediaSourceTest` durable `subtitlePath` round-trip + null-clear; `SubtitleWebClientTest` blank Jimaku key skips endpoint and returns Kitsunekko. Flutter: portrait default + transcript rows/seek/reading mode, stacked concurrent cues, full-bleed PiP overlay on/off, `SubtitleSourcesCard` save + confirmation, Jimaku hint banner.
- [x] **README rewritten** for v2.0 (hybrid architecture, Android 12–16, all features, build/test steps).
- [x] **Verification gate** (all on the final tree): `flutter analyze --no-pub` → *No issues found! (ran in 2.7s)*, exit 0; `flutter test` → **160 tests, All tests passed!**, exit 0 (154 previous + 6 new: portrait/transcript, PiP overlay, SubtitleSourcesCard, concurrent cues, Jimaku hint ×2); `flutter build aar --debug` → exit 0; `./gradlew :app:assembleDebug :app:testDebugUnitTest :app:lintDebug` → **BUILD SUCCESSFUL in 35s**, 104 actionable tasks, exit 0. JVM **176 tests / 0 failures / 0 errors / 6 skipped**; lint **0 errors / 44 warnings**; `app/build/outputs/apk/debug/app-debug.apk` → **195,812,792 bytes**, SHA-256 `b989999525f2f9ffc6061f6ceda0fdca7c6f77d6361c55c5c80ae7bcc6fb4f31`. `./gradlew --stop` → `2 Daemons stopped`.

### [2026-12-15] — Phase 6 verification


- **Verification (exact order, same run, on the final tree):**
  - `cd flutter_module && flutter analyze --no-pub` → **No issues found! (ran in 2.6s)**, exit 0.
  - `flutter test --no-pub` → **152 tests, All tests passed!** (147 previous + 5 new Phase 6 widget tests), exit 0.
  - `flutter build aar --debug` → **✓ Built build/host/outputs/repo**, exit 0. (Needs `ANDROID_HOME` + `ANDROID_USER_HOME=/tmp/android-home` in this sandbox; without the latter Gradle fails on the read-only `$HOME/.android`.)
  - `./gradlew :app:assembleDebug :app:testDebugUnitTest :app:lintDebug` → **BUILD SUCCESSFUL in 52s**, 104 tasks.
- **Test/lint reports from that run:** JVM **157 tests, 0 failures, 0 errors, 6 skipped** (pre-existing quarantines; +10 new: `AiFallbackTest` 7, `MediaSourceTest` +3); lint **0 errors, 44 warnings** (pre-existing backlog; `lintDebug` fails on errors only).
- **APK:** `app/build/outputs/apk/debug/app-debug.apk` — **186,582,067 bytes**, SHA-256 `dff2e98a980ce3d83f4049a2ab68a89a9a862749f651f8ad5f0b94c3600d425c` (repackaged this run; +21,788 bytes vs Phase 5 from the new XML resources and Kotlin changes).
- **Not verified:** no emulator/real-device run in this sandbox, so PiP enter/exit, physical rotation and auto-PiP on Home are covered by unit/widget state tests and code paths only — re-check on the Galaxy A05s.


### [2026-12-14] — Phase 5: Rich AnkiDroid Mining (Frame + Audio) & Final QA

- **Verification (exact order, same run, on the final tree):**
  - `flutter analyze --no-pub` → `No issues found! (ran in 2.9s)`
  - `flutter test` → `All tests passed!` (+147)
  - `flutter build aar --debug` → exit 0; `flutter build aar --profile` → exit 0
  - `./gradlew :app:assembleDebug :app:testDebugUnitTest :app:lintDebug` → `BUILD SUCCESSFUL in 20s`
  - test-results XML → `147 tests / 0 failures / 0 errors / 6 skipped`
  - lint → `0 errors, 40 warnings` (the `WrongConstant` flag-mismatch finding was fixed by mapping extractor sample flags to `MediaCodec` buffer flags); `app-debug.apk` → **186,560,279 bytes**
- **v2.0 status:** Phases 1–5 complete.
- **Not verified:** on-device mining against a real AnkiDroid install and real video codecs — no emulator/device in this sandbox. The extractor itself (MediaExtractor/MediaMuxer/MediaMetadataRetriever) runs on the device; JVM tests cover the pure range logic and field rendering, Flutter tests cover the mapping/settings wire format.

---

# v2.0 Execution Log

> One entry per verified task. Quote the exact command and its result, or label the result `Not verified:`.

### [2026-12-27] — GPL-3.0 licence and credits (after 0.8.0, not released)

- [x] `LICENSE` is the GPL-3.0 text. A noncommercial licence was asked for first, but the deinflector is ported from jidoujisho and Yomichan, which are GPL-3.0 and allow no such restriction. The owner chose GPL-3.0 over replacing that code.
- [x] Credits in `README.md`, library licences in `THIRD_PARTY_NOTICES.md`, copyright lines in `Deinflector.kt` and `DeinflectRules.kt`.
- [x] The mora and pitch helpers based on Miteiru (CC BY-NC-SA, not compatible with the GPL) are rewritten with the same results; the pitch pattern descriptions are Indonesian now.
- Gate on JDK 21: `flutter analyze` — `No issues found!`; `flutter test` — `+249: All tests passed!`; `:app:assembleDebug :app:testDebugUnitTest :app:lintDebug` — `BUILD SUCCESSFUL`, JVM 197 passed / 7 skipped / 0 failed, lint 0 errors / 71 warnings; wiring 4 passed.
- [ ] Not verified: this build on an emulator or a phone.

### [2026-12-27] — 0.8.0 · New look, review fixes

- [x] A deleted episode no longer hands its subtitle and position to another series: relinking needs the same length, and never takes over a video that was opened itself.
- [x] Restoring a backup keeps the scan folders already chosen on the phone.
- [x] Saving a word again without a translation keeps the one it had.
- [x] `StoresTest` checks cards, reviews and a whole backup against real SQLite; CI runs it on an emulator.
- [x] Four native commands nobody called are gone.
- [x] New look: warm day and night palettes, sun yellow for the next thing to press, Nunito for Latin text, sky and mascot on the home page, stills for videos, one card to go on with, short word cards, grouped settings, Indonesian names throughout. The launcher icon is Teru, an original mascot; a character from an existing anime was asked for and declined because it belongs to its creator and this app is public.
- [x] Download from 79.3 MB to 23.3 MB on arm64: one APK per processor, R8 (Java code 12.5 to 1.9 MB), unused icons left out, Dart symbols kept apart, native libraries compressed. The shrunk universal APK was tried on an emulator: scan, readings, JMdict download and lookup, card with audio and picture in AnkiDroid, review progress, backup and restore.
- [x] Found on the way: opening a settings group rebuilt the editors below it and dropped what was typed; rows are keyed now.
- Gate: `flutter analyze` — `No issues found!`; `flutter test` — `+249: All tests passed!`; `:app:assembleDebug :app:testDebugUnitTest :app:lintDebug` on JDK 21 — `BUILD SUCCESSFUL`, JVM 197 passed / 7 skipped / 0 failed, lint 0 errors / 71 warnings; wiring 4 passed; `StoresTest` — `OK (3 tests)`. Signed release versionCode 21, same certificate as 0.7.0: arm64-v8a 23281343 bytes `33e1d27deaf9702c5979ea29cd3bb24f245da92ce3da8dbb9ac4fa1ac670efa0`; armeabi-v7a 22812527 bytes `2c5cdfc56cbac92a592174f3d07d4d8b9f180a00fe0b317acf739755e76f4cba`; universal 37954321 bytes `9bd00ede357f4a793ba2b1236cc1a11772239ea0ecbea9e91292853740dbe9e8`. On an Android 15 emulator: update over 0.7.0 with its data, scan, stills, playback, both themes, landscape, launcher icon.
- [ ] Not verified: a physical phone. The history still holds 60 videos; the owner left that finding open.

### [2026-12-27] — 0.7.0 · First stable release

- User reports no problems and asks for a stable version. Same features as alpha12; only the "file too large" message lost its mention of the alpha.
- [x] CI only checks: analyze, Flutter tests, AAR, Gradle build, JVM tests, lint, wiring. It has read access and publishes nothing. The `v2.0.0-debug` release is deleted.
- Gate: `flutter analyze` — `No issues found!`; `flutter test` — `+249: All tests passed!`; `:app:assembleDebug :app:testDebugUnitTest :app:lintDebug` on JDK 21 — `BUILD SUCCESSFUL`, JVM 195 passed / 7 skipped / 0 failed, lint 0 errors / 68 warnings; wiring 4 passed. Signed release versionCode 19, 79007686 bytes, SHA-256 `61bce30ae75c3a291b3a01747732ed3321a8ad409e27a84f2c0fc17597d85759`, same certificate as alpha12. On a fresh emulator: update over alpha12 with its data, scan, playback, study note, no crash.
- [ ] Not verified: smoothness on a phone, libraries with hundreds of videos, Android 12 and 13 permission dialogs. The repository still has no licence.

### [2026-12-26] — 0.7.0-alpha12 · Subtitle sync, look, tabs

- [x] Offset numbers stayed old until the sheet was reopened, because the sheet never listened to the state. The new **Sinkron subtitle** sheet moves live: a time strip to drag, steps that name the resulting video time, and one tap to put the nearest line at the playhead. The transcript shows shifted times.
- [x] The scan took `.d.ts` files for videos: Android reports every `.ts` file as `video/mp2ts`. `.ts` and `.mts` count only from 1 MB up, `.d.ts` never.
- [x] Corners: tags 8, buttons and fields 12, cards 16, sheets 20.
- [x] Settings: "Player gestures" removed, study language sits under the theme as the same kind of pill.
- [x] Library, Cards and Settings stay alive behind each other, so each comes back where it was left. Library also keeps its place across the player.
- Checked on the emulator: two TypeScript files beside the videos stay out, offset by steps and by dragging, portrait and landscape, stored value, tab positions compared pixel by pixel.
- Documents: `CLAUDE.md`, the product plan and the architecture were rewritten for the present app; `.mlai/` removed, its rules live in `CLAUDE.md`.
- Gate: `flutter analyze` — `No issues found!`; `flutter test` — `+249: All tests passed!`; `:app:assembleDebug :app:testDebugUnitTest :app:lintDebug` on JDK 21 — `BUILD SUCCESSFUL`, JVM 195 passed / 7 skipped / 0 failed; lint 0 errors; wiring 4 passed. Signed release versionCode 18, 79007698 bytes, SHA-256 `0879950d3fe1b269500ebe1982f59d0d87aa9b4ef5ca6deb76e2f9400a82b772`, same certificate as alpha11.
- [ ] Not verified: a physical phone. The offset is still one value for all videos.

### [2026-12-26] — 0.7.0-alpha11 · Scan-only library, study charts

- [x] User feedback: with the scan, picking files one by one is no longer needed. `Open video`, `Load SRT/VTT/ASS` and the `Sumber aktif` card are gone from Library, `pickVideo` with them. Relinking a lost video and `Impor lokal` in the player stay for files the scan cannot match.
- [x] User feedback: the study note is a card with three figures and a week preview. A tap opens charts for watch time, lines and words; tapping a week shows its days, tapping a day shows its value.
- Checked on the emulator with sample activity in the dark and light theme; signed alpha11 updated over signed alpha10 with its data, then empty library, folder choice, scan and opening a video.
- Gate: `flutter analyze` — `No issues found!`; `flutter test` — `+243: All tests passed!`; `:app:assembleDebug :app:testDebugUnitTest :app:lintDebug` on JDK 21 — `BUILD SUCCESSFUL`, JVM 194 passed / 7 skipped / 0 failed, lint 0 errors / 68 warnings; wiring 4 passed. Signed release versionCode 17, 78843858 bytes, SHA-256 `b4d1bf4d7872a17142cabfd252488c52a25ad6dff7ab81fba6c2db51a8f558c9`, same certificate as alpha10.
- [ ] Not verified: a physical phone.
- Android's folder picker refuses the storage root and the top of Download; videos lying there need the gallery switch.

### [2026-12-26] — 0.7.0-alpha10 · Study note, backup, Anki progress, media scan

- [x] Library shows one line for this week (active watch time, lines played, words saved); a tap lists eight weeks. Time counts only while the picture moves.
- [x] One `.zip` backup, saved or shared, with API keys only on request. The whole archive is checked before anything is written. Restoring adds and never deletes; a lost video is linked again by the scan with its position and subtitle.
- [x] Review progress comes back from AnkiDroid through Anki's own search: `prop:ivl>=21` is Hafal, `is:learn or is:review` is Belajar. Runs at start, on return to the app and by button. Known words hide furigana and romaji.
- [x] Media scan: chosen folders, optional Android gallery, all-files shortcut, minimum length, excluded folders and keywords, automatic subtitles by name.
- [x] Fixed on the way: the AI translation of a card was never stored; saving a known word again made it new; the length of picked videos was never stored, so progress stayed at 0%; relinking a video lost its subtitle and position.
- [x] `SubtitleWebClientTest` closed its stand-in server before the headers were sent, which failed when Gradle ran on JDK 25; it flushes now.
- Checked on an Android 15 emulator with AnkiDroid 2.25.3: folder and gallery scan, every filter, permission pages, hide and show again, update install over alpha09 with a card, mining, progress up, down and up again (intervals set in the collection file, not by real reviews), backup without keys, uninstall, restore, relink through another folder, foreign and truncated archives, share sheet.
- Gate: `flutter analyze` — `No issues found!`; `flutter test` — `+243: All tests passed!`; `:app:assembleDebug :app:testDebugUnitTest :app:lintDebug` — `BUILD SUCCESSFUL`, JVM 194 passed / 7 skipped / 0 failed, lint 0 errors / 68 warnings (17 more `UseKtx` hints); wiring 4 passed. `:app:assembleRelease` — `BUILD SUCCESSFUL`, versionCode 16. Gradle part run on JDK 21.
- Signing key replaced: the old one is lost, so alpha10 cannot install over alpha09 or older. New certificate SHA-256 `29f569c97c7d70b5c3385f60c49f48b5f9da8708a1740b51baa680a655d947e2`, valid until 2076. Signed APK 78696398 bytes, SHA-256 `07f6cfb9fdfe9c334e2520299fd96b62485faf4d22c0697053851b1712ddd2e6`. Checked on the emulator: import of an alpha09 `Cadangan JSON`, folder scan, playback with the neighbouring subtitle, study note, restore of a zip.
- [ ] Not verified: a physical phone, SD card folders, libraries with hundreds of videos, Android 12 and 13 permission dialogs, backup with keys on a device (JVM test only).
- Only Hiyori's note type and the one chosen in Settings are read, so words known from other decks do not count.

### [2026-12-26] — 0.7.0-alpha09 · Player controls after phone feedback

- User confirmed alpha08 on the phone: audio and picture reach Anki, landscape controls hide, no black picture after rotating while paused.
- [x] One tap brings hidden controls back. The native video view sat deepest in the gesture arena and won every single tap; it no longer takes touches.
- [x] Controls stay hidden during a jump. A seek buffers for a moment, which was reported as paused and forced the controls up. The app now follows Media3's own play-button rule, so leaving while buffering also pauses and Play restarts a finished video.
- [x] Lock button and 10 second buttons removed. Double tap in landscape shows moving arrows and "10 detik" on that side and adds up; the native spinner is off there and stays in portrait.
- [x] Video ratio choice removed from Settings and the player sheet. Portrait follows the video; the fit button stays in landscape.
- [x] Subtitle search on a Library card opens only the search sheet and links the file to that card.
- [x] The player always opens in portrait, also after leaving from landscape.
- [x] Position, A-B repeat and play state of one video no longer carry over to the next video opened. Positions already overwritten by this bug cannot be recovered.
- Checked on the emulator: every item above except the online download from a Library card (widget test only) and pausing when the app is left while buffering (not tested). The emulator needs 1920 MB of guest memory here; with 2560 MB the box kills it.
- Gate (`/workspace/hiyori-qa19/`): analyze clean, Flutter 235 passed, JVM 180 passed / 7 skipped / 0 failed, lint 0 errors / 48 warnings, wiring 4 passed. Release versionCode 15, 78532378 bytes, SHA-256 `861a6ab18220d506c5e304093b974472a72756872980c72916dfbd57a9b71e03`.

### [2026-12-26] — 0.7.0-alpha08 · Card media, whole captions, landscape

- User confirmed alpha07 on the phone: cards reach AnkiDroid, but without audio and picture.
- [x] Cards sent from the Cards page never asked for media. They now find the video through its Library title, and cards already in Anki get only their empty fields filled. Audio other than AAC is decoded to a mono WAV. Clip and picture follow the subtitle offset.
- [x] Broadcast ASS files split one caption into two events with equal times. They are joined unless the second opens with a speaker or thought mark. AT-X episode checked against its own SRT: 483 rows became 339, the SRT has 336.
- [x] Landscape: the picture fills the screen; back, clean title and episode, fit mode, one play button and an even utility row float over it and fade after 3 seconds. Subtitles move out of the way.
- [x] Subtitle languages (Japanese, both, translation), place (bottom, top, split) and blur until tapped.
- [x] Translations are stored per subtitle file and row, so equal words in different scenes stay separate, and export as `.srt`. Existing subtitles are translated once more because of the joined rows.
- Checked on the emulator: two bare cards completed in place, mining from an Opus MKV, all display modes, `.srt` export. The media provider there crashes on MKV thumbnails and takes the app down with it; that is the emulator.
- Gate (`/workspace/hiyori-qa18/`): analyze clean, Flutter 235 passed, JVM 180 passed / 7 skipped / 0 failed, lint 0 errors / 49 warnings, wiring 4 passed. Release versionCode 14, 78532378 bytes, SHA-256 `71e42309e89ada7e7c3f142e9632ac312b8e90c6a3ccec99af1f2f7e7360067c`.
- Deferred: separate size and background per language.

### [2026-12-26] — 0.7.0-alpha07 · AnkiDroid that works

- User confirmed alpha06 on the phone: `dp-free` translations read well, JMdict installs in under a minute.
- [x] AnkiDroid never worked: the code used `ContentResolver.call("getDeckList")` and friends, which AnkiDroid's provider does not implement, so decks were always empty. Rewritten on the documented tables (`decks`, `models`, `notes`, `notes_v2`, `media`).
- [x] Deck and note type "Hiyori" are created when missing. A note type without the mapped word field is not used, because it would only give blank cards. A card already in the collection (same word and sentence) is skipped.
- [x] The permission dialog is awaited and the export continues after "Allow". Failures show AnkiDroid's own reason. CSV is shared only when AnkiDroid is not installed.
- [x] The card picture used the nearest keyframe (20.8 s for a line at 30 s in the test clip); it now takes the exact frame.
- [x] Without a dictionary hit, 待っ no longer stores まっ as the reading of 待つ. The particles は and へ are romanised as wa and e.
- Checked with AnkiDroid 2.25.3 on the emulator: permission, first export, repeat export, mining with audio, picture and translation, stored fields, generated card HTML. The emulator's old WebView crashes, so the card was viewed in Chrome instead.
- Gate (`/workspace/hiyori-qa17/`): analyze clean, Flutter 226 passed, JVM 178 passed / 7 skipped / 0 failed, lint 0 errors / 51 warnings, wiring 4 passed. Release versionCode 13, 78417690 bytes, SHA-256 `386b233e6e3f4d22908d6d63c6e98bf7e1c54ab27a94813a824584dd93a6341b`.

### [2026-12-26] — 0.7.0-alpha06 · Word sheet, dictionary, whole-subtitle translation

- [x] Word sheet: the drag handle was decoration and the sheet never received its scroll controller. It now resizes, keeps its height, and scrolls the tapped line above itself. An invisible layer swallowed the first tap outside; one tap now moves to another word.
- [x] Dictionaries: the Yomichan importer expected one row per line, so every published dictionary imported 0 terms. The real JMdict now gives 361345 terms. Scores were also ranked upside down (橋 gave "pons" before "bridge"). JMdict can be downloaded from the word sheet or Settings; an interrupted import stays disabled and is replaced by the next one.
- [x] Cards can be saved without a dictionary.
- [x] Every line is translated when a subtitle opens: 30 lines per request, two at a time, nearest to playback first, 3 retries, stop button, setting to turn it off. Cached by line and language, not by model. New prompt asks for natural speech and slang where the original is casual.
- [x] Portrait no longer draws the subtitle over the video; landscape and PiP still do.
- Emulator, release build: JMdict installed over the real network (about 8 minutes there), killed half-way once and recovered; 40 lines translated in 2 requests against a stand-in server, then shown again with that server off and no new request.
- Gate (`/workspace/hiyori-qa16/`): analyze clean, Flutter 223 passed, JVM 176 passed / 7 skipped, lint 0 errors / 48 warnings, wiring 4 passed. Release versionCode 12, 78352154 bytes, SHA-256 `741c752a2df24e159c07efb56104709df2be3f848c8977327c7a593ac8955200`.
- [ ] Not verified: translation tone with a real model, install time on a phone, AnkiDroid. Dictionaries whose glosses are structured content (default JMdict_english, most monolingual ones) still import no meanings.
- Emulator tips: `open.sh [apk]` installs and waits; set `http_proxy` to `10.0.2.2:3128` for internet; do not run `flutter test` beside it either (OOM).

### [2026-12-26] — 0.7.0-alpha05 · Emulator QA inside the box

- User confirmed alpha04 on the phone: custom AI platform is kept and works, light player, fast first search.
- Emulator without KVM works: `/workspace/hiyori-emu/boot.sh` (Android 12, API 31, about 3 minutes; `ANDROID_I_WANT_MY_TCG=yes`, 20x ANR limit). Use the release APK for flows; the debug APK is very slow but accepts a debugger (`am start -D`, `adb forward tcp:8700 jdwp:<pid>`, breakpoint hit in `HiyoriNativeBridge.bootstrapPayload`). The box has 8 GB RAM: do not run Gradle or Android Studio next to the emulator (it was OOM-killed once).
- [x] Found there and fixed: videos picked from Recent/Videos were titled by URI id ("video:18"), which also broke the subtitle query and episode guess. The provider's file name is used now; old entries heal when opened.
- Verified on the emulator: SAF pick, playback, SRT import, offline readings, cue sync, follow button, landscape, light theme, position and subtitle kept after a hard kill, update install over alpha04.
- Not covered there: internet (no route from the emulator), PiP, AnkiDroid, audio, 60 fps, ASS file.
- Gate (`/workspace/hiyori-qa15/`): analyze clean, Flutter 215 passed, Gradle debug + JVM tests + lint successful, wiring 4 passed. Release versionCode 11, 78286618 bytes, SHA-256 `2d4d40ec8f9c21f11050b84899bffeda6a4b78954dc7e2f0a82b045a398a80f5`.

### [2026-12-26] — 0.7.0-alpha04 · Phone feedback on alpha03

- User confirmed on the phone: AJATT subtitles load and the portrait subtitle view looks right.
- [x] Custom AI platform vanished after leaving Settings: the editor only changed the on-screen draft. Add, edit, toggle, reorder and delete now persist at once; the editor refuses incomplete platforms; delete asks first.
- [x] Player chrome was hard-coded dark. Portrait and landscape controls, transcript and sheets now use the app palette; the video area and PiP stay black.
- [x] Slow first search: the 3.7 MB AJATT page was re-parsed on every app start. The parsed index is stored instead, loaded in the background at bootstrap and served while stale. JVM interpreter mode, no network: restart 4310 ms to 307 ms (5162 titles, identical results). Not measured on a phone.
- [x] Transcript: dragging pauses auto-follow; "Ke subtitle saat ini" jumps back and resumes.
- [x] Kitsunekko source removed (unreachable for the user). AJATT still downloads from the Ajatt-Tools GitHub mirror.
- Gate (`/workspace/hiyori-qa14/`): analyze clean; Flutter 215 passed; JVM 174 passed, 6 BundledLexiconTest skipped (Kitsunekko tests removed); lint 0 errors / 47 warnings; wiring 4 passed. Release: versionCode 10, 78286618 bytes, SHA-256 `3185ea6ca9cfbc0c7ec72b422851498cbae725035b667b47059f2525cf440dc5`, same certificate.
- [ ] Not verified: the changes above on a physical phone.

### [2026-12-26] — 0.7.0-alpha03 · AI settings and subtitle QA

- [x] Reproduced and fixed successful HTTP 201 reported as 200, stale saved-key state after endpoint edits, and a false confirmation on failed save. Active profiles must be configured before native persistence. Tested via loopback HTTP and Flutter widgets, not a live AI provider.
- [x] SRT/ASS overlay, Off and reselect in portrait and landscape (simulated surface). Live AJATT Part 2 catalogue: 34 files; Flutter panel with live names: 2 for Ep. 1, 34 when cleared. Native parser: 483 ASS / 336 SRT cues for Ep. 1.
- Debug gate (`/workspace/hiyori-qa13.I3HSh2/final-*.log`): `flutter analyze --no-pub` — `No issues found!`; `flutter test --no-pub -r expanded` — `00:23 +211: All tests passed!`; `flutter build aar --debug --no-pub` — `✓ Built build/host/outputs/repo`; `HIYORI_LIVE_TESTS=1 ./gradlew --offline :app:assembleDebug :app:testDebugUnitTest --rerun :app:lintDebug --max-workers=2` — `BUILD SUCCESSFUL in 18s` (189 passed, 6 BundledLexiconTest skipped; lint 0 errors / 48 warnings); `python3 tools/test_android_wiring.py` — `Ran 4 tests in 1.188s`, `OK`.
- [ ] Not verified: physical Android playback/SAF, offline reopen, transcript timing and both 9Router test buttons on device. No device attached.
- Release rebuilt from the same sources: `:app:assembleRelease` — `BUILD SUCCESSFUL`, 78,303,002 bytes, SHA-256 `1e7e57616f83ec3c28e1061b5e564ba28c4433fa7df54e13f5d1af822e3fe0e6`, same signing certificate and versionCode 9. A stale incremental cache first failed `compileReleaseKotlin`; `./gradlew :app:compileReleaseKotlin --rerun` cleared it.

### [2026-12-14] — Phase 4: AI Contextual Translation & Sentence Breakdown

- **Client:** `AiTranslationClient.kt` — dependency-free `HttpURLConnection` POST, 10 s connect / 45 s read timeouts, `Hiyori/2.0 (ai explain)` User-Agent. Gemini posts `{base}/v1beta/models/{model}:generateContent?key=…` with `generationConfig.temperature=0.3`; OpenAI-compatible posts `{base}/v1/chat/completions` with `Authorization: Bearer`, system + user messages. `Custom Base URL` (Settings) overrides either endpoint, so OpenRouter/DeepSeek/Groq/Ollama work through the OpenAI path. The model is prompted to answer strict JSON and `extractModelText` + `parseExplanation` strip code fences and tolerate plain-text answers. Error codes `AI_OFFLINE/AI_TIMEOUT/AI_HTTP/AI_AUTH/AI_BAD_RESPONSE`.
- **Cache:** `AiCacheDb.kt` — SQLite at `noBackupFilesDir/ai_cache.sqlite`, `cache_key = sha256(sentence|model|targetLang)`; `explainSentence` in `HiyoriNativeBridge` answers cached rows without any network call and stores fresh answers after success. `clearAiCache` empties it.
- **Settings:** `AiSettingsCard` (Settings page, end of list) — Gemini/OpenAI segmented choice, API key, model, Custom Base URL for both providers, target language.
- **UI:** `flutter_module/lib/ai/ai_explanation.dart` + `DictionaryPanel.aiSection`, bound to the active subtitle cue and selected token, with idle/loading/error/result states and an "offline cache" chip on cached answers.
- **Verification (exact order, same run, on the final tree):**
  - `flutter analyze --no-pub` → `No issues found! (ran in 3.3s)`
  - `flutter test` → `All tests passed!` (+143, includes 7 AI widget tests)
  - `flutter build aar --debug` → exit 0
  - `./gradlew :app:assembleDebug :app:testDebugUnitTest :app:lintDebug` → `BUILD SUCCESSFUL in 1m 13s`
  - test-results XML → `141 tests / 0 failures / 0 errors / 6 skipped` (8 new AI tests)
  - lint → `0 errors, 39 warnings`; `app-debug.apk` → **186,557,413 bytes**
- **Not verified:** live calls to real Gemini/OpenAI endpoints (no API keys here); loopback HTTP tests cover the wire format, envelope parsing, auth/HTTP errors. The SQLite cache itself runs on device — JVM tests cover the key derivation and grammar codec only.

### [2026-12-13] — Phase 3: Online Subtitle Search & Downloader

- **Client:** `SubtitleWebClient.kt` — dependency-free `HttpURLConnection`, 10 s connect / 20 s read timeouts, `Hiyori/2.0 (subtitle search)` User-Agent, Jimaku REST (`/api/entries/search` → `/api/entries/{id}/files`, `Authorization: Bearer` when a key is set) and Kitsunekko HTML directory search, 20 MB download cap, in-app zip extraction, errors mapped to stable wire codes.
- **Bridge:** `HiyoriNativeBridge.openSubtitleSearch` returns hits; `kitsunekkoFiles` expands a directory; `downloadSubtitle` saves into `filesDir/subtitles/`, parses the cue format, links to the library entry via `recordSourceSubtitle` and loads it into the live player. `setJimakuApiKey` persists the BYOK key (`LocalStore`).
- **UI:** `flutter_module/lib/subtitles/subtitle_search_sheet.dart` + shell wiring from library cards and the player settings sheet.
- **Verification (exact order, same run, on the final tree):**
  - `flutter analyze --no-pub` → `No issues found! (ran in 3.3s)`
  - `flutter test` → `All tests passed!` (136/136, includes 7 new sheet tests)
  - `flutter build aar --debug` → exit 0
  - `./gradlew :app:assembleDebug :app:testDebugUnitTest :app:lintDebug` → `BUILD SUCCESSFUL in 54s`, 104 actionable tasks
  - test-results XML → `133 tests / 0 failures / 0 errors / 6 skipped` (15 new `SubtitleWebClientTest` loopback tests)
  - `app-debug.apk` → **186,546,889 bytes**
- **Not verified:** live searches against the real Jimaku/Kitsunekko hosts — the sandbox network allowlist blocks them and no emulator exists; verification covers the loopback HTTP server and widget tests only.

### [2026-12-13] — Phase 2: Video-Player-First UI & 60fps Mid-Range Optimization

- **Navigation:** `flutter_module/lib/app_shell.dart` shell trimmed to the three v2 destinations (Library / Cards / Settings); the library hero opens straight into the fullscreen player. Covered by `design_screens_test.dart`, `library_test.dart`, `widget_test.dart`.
- **Player lifecycle:** `app/src/main/java/dev/rizurinn/hiyori/hybrid/HiyoriPlayerView.kt` sets `useController = false` (PlayerView already renders a `SurfaceView` by default), pauses on `ON_STOP` through the new `PlaybackResumeGate` — returning to the foreground only resumes playback that was actually running before the interruption, never a video the user paused — and detaches its lifecycle observer in `dispose`. Pinned by a JVM test in `PlaybackCueTest.kt`.
- **Verification (exact order, same run, on the final tree):**
  - `flutter analyze --no-pub` → `No issues found!`
  - `flutter test` → `All tests passed!` (129/129)
  - `flutter build aar --debug` → exit 0 (`flutter_debug-1.0.aar` 26,154,497 bytes)
  - `./gradlew :app:assembleDebug :app:testDebugUnitTest :app:lintDebug` → `BUILD SUCCESSFUL in 53s`, 104 actionable tasks, exit 0
  - `app/build/test-results/testDebugUnitTest/*.xml` → 118 tests, 0 failures, 0 errors, 6 skipped
  - `app/build/reports/lint-results-debug.txt` → `0 errors, 36 warnings`
  - `app/build/outputs/apk/debug/app-debug.apk` → **161,893,293 bytes** (debug, unstripped; 161,829,681 at the Phase 1 commit — the delta is the resumed-playback gate and navigation work, not assets)
- **Not verified:** on-device 60 fps — this workspace has no emulator; the claim covers build/tests/lint only. Also `./gradlew --stop` → `2 Daemons stopped` after the gate; no leftover Java processes (PIDs 9804/10957/13135 from the earlier run were already gone).

### [2026-12-13] — Phase 1: Audit, Asset Slimming & Build Check

- **Session start:** `git status` clean on `a83bf31` (v1 Milestone 6 checkpoint), `git log -n 1` = `0b8e2d8 Revise CLAUDE.md for v2.0 overhaul and goals` — `CLAUDE.md` already carries the v2.0 spec, so only `MILESTONES.md` needed the roadmap reset.
- **Docs reset:** `CLAUDE.md` verified against the v2.0 brief; `MILESTONES.md` now opens with the Phase 1–5 roadmap and the v1 M0–M6 record moved under `## v1 Archive`.
- **Manifest:** `tools:node="remove"` blocks replaced with real declarations. Merged debug manifest contains `android.permission.INTERNET` and `android.permission.ACCESS_NETWORK_STATE`.
- **Dictionary manager:** new `DictionaryCatalog.kt` (`DictionaryArtifact`: `jmdict.sqlite`, `jmdict.lexicon`), `DictionaryStore.kt` (installs into `noBackupFilesDir/dictionary` through the existing 8 KB streaming copy, `.part` + rename), `DictionaryDownloader.kt` (`HttpURLConnection`, redirects, `Content-Length` verification). `DictionaryRepository.ensureReady()` now opens or creates the database even when nothing is installed and only builds the segmenter when the lexicon is present, so a missing dictionary degrades to "no segmentation" instead of an exception; `install(artifact, url)` is the download entry point. `DictionaryInstaller.installBundled()`, `InstalledAssets` and `assetSize()` are gone with the bundled-only path.
- **Verification (exact order, same run):**
  - `flutter analyze --no-pub` → `No issues found!`
  - `flutter test` → `All tests passed!` (129/129)
  - `flutter build aar --debug` → exit 0
  - `./gradlew :app:assembleDebug :app:testDebugUnitTest :app:lintDebug` → `BUILD SUCCESSFUL in 2m 38s`, 104 actionable tasks
  - `app/build/test-results/testDebugUnitTest/*.xml` → 113 tests, 0 failures, 0 errors, 0 skipped (15 suites)
  - `app/build/reports/lint-results-debug.txt` → `0 errors, 36 warnings`
  - `app/build/outputs/apk/debug/app-debug.apk` → 185 MB (debug, unstripped)
- **Toolchain installed in this workspace (not in the repo):** Flutter 3.50.3 / Dart 3.14.3 in `~/opt/flutter`, Gradle 9.5.0 distributions pre-seeded into `~/.gradle/wrapper/dists`, Android SDK platform 36 + build-tools 36.0.0 + NDK 28.2.13676358 under `~/opt/android-sdk`, proxy settings in `~/.gradle/gradle.properties`, `ANDROID_USER_HOME=/tmp/android-home`. Every one of these was needed: the repo's `compileSdk = 36`, Flutter's gradle plugin requires NDK r28c, and the sandbox's Java HTTP stack does not honour the egress proxy.
- **APK measurement (2026-12-13, re-measured because the old baseline was stale):** `./gradlew :app:assembleDebug` with `assets/dictionary/` present → `app/build/outputs/apk/debug/app-debug.apk` = **216,251,343 bytes**; with `assets/dictionary/` removed → **192,995,033 bytes** (`unzip -l` shows no `assets/dictionary/*`). Delta **23,256,310 bytes**: the SQLite blob is already gzip so it costs ~20.5 MB in the APK, while the 21.5 MB lexicon deflates to ~2.8 MB. The debug APK stays ~193 MB because a debug Flutter build packs `assets/flutter_assets/kernel_blob.bin` (74.7 MB) and four `libflutter.so` ABIs; the dictionary was never the dominant weight.
- **Lexicon fallback (code complete):** `LexiconLoader.kt` returns `null` instead of throwing for a missing/truncated lexicon (deleting a corrupt file so a re-download can install), `builtIn()` segments per character; `DictionaryRepository.ensureReady()` always ends with a working segmenter and upgrades to IPADIC once the lexicon is downloaded. `SegmenterTest` covers the built-in path; `BundledLexiconTest` skips itself when the asset is not generated.
- **Open (superseded):** the `git rm` of both blobs was approved by the user and completed in the next pass — see the entry below.

### [2026-12-13] — Phase 1 completion: blobs removed, APK measured

- **Removal:** `git rm -f app/src/main/assets/dictionary/jmdict-eng.sqlite.gz app/src/main/assets/dictionary/jmdict-eng.lexicon` → both staged as deleted, 41,978,035 bytes gone from the working tree; `app/src/main/assets/` is now empty and absent. Nothing in `app/` or `flutter_module/` opened them from assets: `DictionaryStore.installPackaged` is the only reader and returns `false` when the asset is absent.
- **Rebuild (exact order, this pass):** `flutter analyze --no-pub` → `No issues found! (ran in 1.8s)`; `flutter test` → `00:09 +129: All tests passed!`; `flutter build aar --debug` → exit 0 (1m 36s, 3 ABIs); `./gradlew :app:assembleDebug :app:testDebugUnitTest :app:lintDebug` → `BUILD SUCCESSFUL`, 117 tests / 0 failures / 6 skipped, lint `0 errors, 36 warnings`.
- **APK:** `app/build/outputs/apk/debug/app-debug.apk` = **161,829,681 bytes**, from 216,251,343 bytes with the blobs packaged (**−54,421,662 bytes**). Two causes, both measured: the blobs cost 23,256,310 bytes compressed (a byte-identical `git rm` build measured 192,995,033 earlier today), and the freshly built AAR ships 3 ABIs (`arm64-v8a`, `armeabi-v7a`, `x86_64`) instead of 4, dropping the 32-bit `x86` `libflutter.so` (~31 MB). `assets/flutter_assets/kernel_blob.bin` (74,670,280 bytes) is unchanged — a debug Flutter build, not the dictionary, is what keeps a debug APK large.
- **Fallback tests:** the new `SegmenterTest."a build without the packaged dictionary stays usable"` fails to compile against the v1 install path (`LexiconLoader.builtIn()` and the `DictionaryArtifact` catalog did not exist), so it pins the v2.0 degrade-instead-of-throw contract: absent/half-written database is not "installed", absent lexicon still tokenises every character of the line.
- **Toolchain note:** every check needs `ANDROID_HOME=/vercel/sandbox/opt/android-sdk` and `ANDROID_USER_HOME=/tmp/android-home`; without the latter the Flutter gradle plugin dies with `Failed to apply plugin 'com.android.internal.library'`.

---

# v1 Archive

> **Frozen.** The v1 M0–M6 record below is kept for history and is no longer maintained.

## v1 Status Overview

| Milestone | Focus Area | Status | Build Verified |
| :--- | :--- | :--- | :--- |
| **M0** | Repository Audit & Architecture Mapping | `COMPLETE` | `PASS` — `assembleDebug`, 23 JVM tests, `flutter test` 7/7, lint 0 errors |
| **M1** | Design System & Adaptive Theme (`miteiru` UI) | `COMPLETE` | `PASS` — 2026-12-11 11:07 UTC: `flutter analyze` 0 issues, `flutter test` 79/79, `build aar` OK, 6/6 light+dark renders at 390/834/1280, `assembleDebug`+23 JVM tests, lint 0 errors |
| **M2** | Navigation & Screen Architecture | `COMPLETE` | `PASS` — 2026-12-11 11:28 UTC: `flutter analyze` 0 issues, `flutter test` 100/100, 18/18 light+dark renders at 390/834/1280, `assembleDebug`+34 JVM tests, lint 0 errors |
| **M3** | Immersion Engine, Furigana, Pitch & Dictionary | `COMPLETE` | `PASS` — 2026-12-11: `flutter analyze` 0 issues, `flutter test` 107/107, `build aar --debug` OK, `assembleDebug`+74 JVM tests, lint 0 errors |
| **M4** | Vocabulary Mining, AnkiDroid Export & Settings | `COMPLETE` | `PASS` — 2026-12-11 13:29 UTC: `flutter analyze` 0 issues, `flutter test` 117/117, `build aar --debug` OK, `assembleDebug`+94 JVM tests, lint 0 errors / 35 warnings |
| **M5** | Performance Optimization & End-to-End QA | `COMPLETE` | `PASS` — 2026-12-11 13:46 UTC: `flutter analyze` 0 issues, `flutter test` 122/122, `build aar --debug` OK, `assembleDebug`+111 JVM tests, lint 0 errors / 35 warnings |
| **M6** | Device QA & Bug Fixes (Samsung A05s, Android 15) | `COMPLETE` | `PASS` — 2026-12-12: `flutter analyze` 0 issues, `flutter test` 129/129, `build aar --debug` OK (AAR 02:14), `assembleDebug` APK 02:15 + 113 JVM tests, lint 0 errors / 36 warnings |

---

## Milestone 0: Repository Audit & Architecture Mapping
- [x] Inspect `rizurinn/hiyori-android` directory tree, Gradle dependencies, min/target SDK, and existing architecture.
- [x] Audit `hockyy/miteiru` features, color tokens, typography hierarchy, spacing, and immersion reader/player flows.
- [x] Reference `arianneorpilla/jidoujisho` for Android-native dictionary indexing, bottom-sheet ergonomics, and AnkiDroid API patterns.
- [x] Document the file-level Gap & Architecture Mapping in the Execution Log before modifying feature code.

> M0 closed 2026-12-11 — mapping, blockers and the four decisions that gate M1 are in the Execution Log entry of that date.

## Milestone 1: Design System & Adaptive Theme
- [x] Remove the dead `127.0.0.1:3128` proxy block from `gradle.properties` (D3) and record the Flutter + Kotlin hybrid stack in `CLAUDE.md` (D1).
- [x] Port `miteiru` light and dark color palettes into theme tokens with accessible contrast ratios (D2): `flutter_module/lib/theme/hiyori_tokens.dart` (pastel study light + cinema dark, contrast-checked in `test/theme_test.dart`, 50 cases).
- [x] Configure typography scales and Japanese font metrics to prevent furigana clipping or vertical overlap (furigana line-height/ruby metrics in the token set).
- [x] Build reusable base components: content cards, status badges, pitch-accent tags, loading skeletons, and empty/error states (`flutter_module/lib/theme/hiyori_components.dart`, behaviour tests in `test/design_system_test.dart`).
- [x] Verify light/dark rendering at 390/834/1280 px via `test/design_screens_test.dart` captures with stubbed platform channels; no overflow, clipping or duplicate layouts found.

## Milestone 2: Navigation & Screen Architecture
- [x] Implement thumb-friendly bottom navigation and predictable screen transitions (`NavigationBar` with four destinations; 400 ms fade/slide `AnimatedSwitcher`, collapsed to instant under reduced motion — `test/library_test.dart` "reduced motion switches pages instantly").
- [x] Build Home and Immersion Library screens with search, status filtering, and media/reading item cards (`LibraryPage` + `LibrarySource` filters; items come from the native `MediaSourceStore` over the `LocalStore` bridge, so the list survives restarts).
- [x] Configure edge-to-edge rendering and proper `WindowInsets` handling across status bar, navigation bar, and IME keyboard (targetSdk 35 edge-to-edge; `SafeArea` body above the bar; `HiyoriSystemBars` sets transparent bars with theme-appropriate icon brightness; `windowSoftInputMode="adjustResize"`; keyboard-inset test in `test/library_test.dart`).

## Milestone 3: Immersion Engine & Instant Dictionary
- [x] Implement or refine Japanese morphological tokenization and aligned ruby/furigana rendering.
- [x] Build the pitch-accent visual indicator component faithful to `miteiru` (Heiban, Atamadaka, Nakadaka, Odaka).
- [x] Build the non-obstructive tap-to-lookup dictionary bottom sheet showing reading, pitch accent, part of speech, definitions, and example sentences while keeping the active sentence visible.
- [x] Port media/subtitle synchronization with playback controls, tap-to-seek sentence navigation, and active line highlighting.
- [x] Offline SQLite FTS dictionary (bundled jmdict-simplified + streaming Yomichan import), deinflection, memory-mapped lexicon; memory budgets enforced (no full-file heap reads, 500-row import batches, 4 MB SQLite cache, LRU caches 256 tokens / 128 lookups).

## Milestone 4: Vocabulary Mining, AnkiDroid Export & Settings
- [x] Implement local database persistence for saved vocabulary paired with exact source sentence context and timestamps.
- [x] Integrate AnkiDroid API export with field mapping (target word, reading, pitch accent, definition, full sentence, audio/frame context).
- [x] Port the Settings screen with live controls for font size, furigana visibility, pitch-accent display, dictionary behavior, and theme mode.

## Milestone 5: Performance Optimization & End-to-End QA
- [x] Optimize rendering and memory usage for long Japanese texts, large subtitle files, and fast local dictionary queries.
  - Transcript list materialises filtered indices once (was `where` + `elementAt`, O(n²) at 2 000+ cues) and rows listen to a single `activeCueNotifier` instead of re-running `findActiveCueIndex` per row per 100 ms tick.
  - `AppState.tokenize` now has a 96-sentence LRU cache plus in-flight de-duplication.
  - Subtitle read + parse moved off the UI thread (`onIo`); `BoundedTextReader` streams with a character budget instead of `readText()` into the heap, with a CP932 fallback for legacy files.
  - `VocabularyStore` was never closed on dispose → now closed with the lexicon.
- [x] Harden edge cases: offline mode, missing dictionary entries, malformed text/subtitle inputs, and missing AnkiDroid installation.
  - Non-UTF-8 / empty / oversized / binary files: strict decode → Shift_JIS retry → clear `IllegalArgumentException`.
  - Non-Yomichan or corrupt `.zip`: rejected before a dictionary row is written; a failed import rolls its row back.
  - Duplicate mining of the same expression + source line updates the existing card instead of inserting a second one.
  - `AnkiDroidApi.status()` is exception-safe (permission revoked / provider unavailable → `NotInstalled`/`Error`, never a crash).
  - Missing dictionary entry and empty transcript keep their existing empty states; empty-search and no-subtitle states added.
- [x] Run full build, static analysis, and end-to-end user flow verification across all screens.

## Milestone 6: Device QA & Bug Fixes
> Source: real-device run on a Samsung A05s (Android 15, 6 GB RAM) against the debug build. Five device-visible defects, each fixed behind a check that ran in the same task.
- [x] **T6.1 — `.ass` parser crash.** Every regex now compiles through a guarded fallback instead of a class initializer, literal braces in override tags are handled, and a hostile pattern can no longer fail class loading (`Subtitle.kt`). `SubtitleEdgeCaseTest` covers `{\i1}`, `{\pos(100,200)}`, `{\an8}`, nested braces and malformed files.
- [x] **T6.2 — SAF persistence.** Both pickers request `FLAG_GRANT_PERSISTABLE_URI_PERMISSION`, grants are taken for video and subtitle URIs, the subtitle URI is stored on the library row (`MediaSource.subtitleUri`), readability is checked before relaunch (`subtitleReadable`, `SOURCE_UNREADABLE`) and `HiyoriNativeBridge.relinkSource` re-picks a replacement file. `Player.Listener.onPlayerError` reaches Flutter.
- [x] **T6.3 — Player controls.** Native `onIsPlayingChanged` / speed events drive `isPlayingNotifier` and `liveSpeed`; `PlayerHud` (`flutter_module/lib/player/player_hud.dart`) binds the icon and tooltip to that state inside `AnimatedOpacity` + `IgnorePointer`, `HudVisibility` auto-hides after 3 s while playing (paused keeps controls, taps reset the hold), and `PlayerSpeedButton` cycles 0.75x–1.0x–1.25x–1.5x–2.0x applying `setPlaybackSpeed`.
- [x] **T6.4 — Mid-range jank.** `useController = false` and SurfaceView stay; the 100 ms tick feeds only the progress value and the active-cue notifier, and the transcript is virtualized.
- [x] **T6.5 — Verification gate.** `test/milestone6_test.dart` (7 tests: icon toggle, 3 s HUD timer + reset, paused no-hide, speed cycling, `SOURCE_UNREADABLE` relink, unreadable-subtitle relink, saved-subtitle restore). Gate run 2026-12-12 in order: `flutter analyze --no-pub` → 0 issues; `flutter test` → 129/129; `flutter build aar --debug` → exit 0, AAR 02:14; `./gradlew :app:assembleDebug :app:testDebugUnitTest :app:lintDebug` → BUILD SUCCESSFUL in 30s, 113 JVM tests / 0 failures, lint 0 errors / 36 warnings, APK 02:15 (packages the 02:14 AAR).

---

## v1 AI Execution Log

<details>
<summary>v1 execution log, M0–M6 (2026-12-11 – 2026-12-12) — expand</summary>

### [YYYY-MM-DD] — Session Initialization
- **Active Milestone:** M0
- **Completed Tasks:** Initialized `MILESTONES.md` tracking template.
- **Modified Files:** `MILESTONES.md`
- **Verification:** N/A
- **Next Step:** Inspect `rizurinn/hiyori-android` codebase structure and dependencies.

### [2026-12-11] — M0: Repository Audit & Architecture Mapping
- **Active Milestone:** M0 → complete
- **Completed Tasks:** All four M0 tasks.
- **Files Inspected (target):** `settings.gradle.kts`, `build.gradle.kts`, `app/build.gradle.kts`, `gradle.properties`, `gradle/wrapper/gradle-wrapper.properties`, `app/src/main/AndroidManifest.xml`, `MainActivity.kt`, `hybrid/HiyoriNativeBridge.kt`, `hybrid/HiyoriPlayerView.kt`, `data/{LanguageEngine,LocalStore,StudyModels,Subtitle,PlaybackCue,CardExport}.kt`, `flutter_module/pubspec.yaml`, the Flutter entrypoint (`lib/main.dart`, 2 581 lines), `app/src/test/**`, `docs/HYBRID_ARCHITECTURE.md`, `README.md`.
- **Files Inspected (miteiru):** `package.json`, `renderer/styles/globals.css`, `renderer/components/UI/miteiruUiTheme.ts`, `renderer/components/{Meaning,Subtitle,Learn,VideoPlayer,Home,Lyrics}/**`, `main/dictionary/{jmdictDb,levelDictionary}.ts`, `main/language/{pitchAccent,japaneseRuby,opencc,pinyin}.ts`, `native/rust/crates/miteiru-tokenizer/src/**`.
- **Files Inspected (jidoujisho):** `chisa/lib/pages/{player,reader,creator,viewer}_page.dart`, `chisa/lib/util/anki_creator.dart`, `chisa/lib/anki/**`, `chisa/lib/dictionary/formats/**`, `chisa/lib/language/languages/japanese_language.dart`, `assets/ipadic` bundles.
- **Modified Files:** `MILESTONES.md` only. Generated, git-ignored, not committed: `local.properties`, `flutter_module/.android/`, `flutter_module/build/`, `app/build/`.
- **Verification:** `./gradlew :app:assembleDebug :app:testDebugUnitTest` → BUILD SUCCESSFUL, 23/23 JVM tests (`CardExportTest`, `PlaybackCueTest`, `SubtitleParserTest`); `flutter test` → 7/7; `./gradlew :app:lintDebug` → 0 errors, 22 warnings (15 `UseKtx`, 4 `GradleDependency`, 1 each `OldTargetApi`, `ObsoleteSdkInt`, `NewerVersionAvailable`).
- **Next Step:** M1 after the four decisions below are confirmed.

#### 1. Target stack as found (two CLAUDE.md assumptions are wrong)

| Item | Reality in `hiyori-android` |
| :--- | :--- |
| Android host | AGP **9.3.1**, Gradle **9.5.0**, JDK 17 toolchain, `compileSdk 36`, `minSdk 26`, `targetSdk 35`; Kotlin compiled by AGP's built-in Kotlin support (no standalone Kotlin plugin, no Compose, no DI framework) |
| Native deps | `media3-exoplayer` + `media3-ui` 1.5.1, `core-ktx` 1.15.0; tests JUnit4 + `org.json` only |
| UI layer | **Flutter module** (`flutter_module`, 0.7.0-alpha01+7, Dart `^3.14.2`, `material_ui ^1.1.0`) — every screen, the theme and the dictionary sheet are Dart |
| Bridge | `MethodChannel("dev.rizurinn.hiyori/system")` → `HiyoriNativeBridge.kt` (444 lines, 9 commands); `HiyoriPlayerView.kt` (376 lines, Media3 + SubtitleView) |
| Persistence | `LocalStore.kt` — `SharedPreferences` + JSON strings. No Room, no DataStore, no SQLite |
| Networking | none; `INTERNET` permission is deliberately removed from the manifest |
| Tests | 3 JVM test classes (23 tests) + 1 Flutter widget test file (7 tests) |

Consequence: M1–M5 must be implemented in the **Dart presentation layer plus the Kotlin native/bridge layer**. "Android theme tokens" means a Dart token layer (`ColorScheme` + `TextTheme` + spacing), not `themes.xml` or a Compose `MaterialTheme`. A Compose rewrite is a separate scope decision (D1).

#### 2. Reference inventory

- **miteiru (Tauri desktop, v8.3.0)** — video.js player with subtitle delay, 50 ms nudge, shadowing and A-B loop; kuromoji-compatible IPADIC tokenizer in Rust (`miteiru-tokenizer`) with ruby/furigana, per-token learning state (`state0/1/2`), pitch accent, Mandarin tone colours; MeaningBox with JMdict + CC-CEDICT lookup, kanji/stroke-order/radical detail, user notes; Learn page with AI grammar analysis and Anki card builder; AnkiConnect export (`Miteiru::<Language>::Easy|Hard|Notes`); dictionary index in LevelDB from `jmdict-simplified` JSON; Gist sync.
- **jidoujisho** — HEAD is the Flutter rewrite (`chisa`, `yuuna`); the native Kotlin app is only in history. Usable as behaviour reference: `mecab_dart` + bundled IPADIC assets, Yomichan term-bank dictionary import, AnkiDroid API through a `MethodChannel` with graceful "no AnkiDroid installed" path, subtitle delay and 50 ms seek nudge, per-page mining flow.

#### 3. File-level gap & architecture mapping

| Area | Reference | `hiyori-android` today | Port target |
| :--- | :--- | :--- | :--- |
| Colour tokens | `miteiruUiTheme.ts`, `globals.css` | 8 `const` colours in `lib/main.dart` (`_ink #10131A`, `_inkRaised #181D27`, `_inkSoft #242A36`, `_plum #B89AF7`, `_coral #FF8066`, `_mint #7EDFC4`, `_softWhite #F4F0F8`, `_muted #AFA9B8`), dark only | M1: semantic `HiyoriTokens` with light + dark sets |
| Type scale & CJK metrics | `globals.css` (Nunito + Noto CJK), subtitle CSS 15–18 px / 1.6 | `ThemeData.dark`, no `textTheme`, no family, no scale | M1 |
| UI primitives | `MiteiruPanel`, section label bar, buttons, pills | `SectionCard`, `PageHeader` built ad hoc per screen | M1 |
| Ruby / furigana | `Subtitle/Sentence.tsx` (ruby alignment, learning colours, pitch) | `SubtitleTokens` with baseline ruby, no pitch accent | M3 |
| Navigation | `MainMenu` + Next.js routes | `HiyoriShell` `NavigationBar` (4 tabs) + fullscreen player route | M2 |
| Library & import | media groups, search, drag-drop | SAF import exists (`pickVideo`, `pickSubtitle`, `importCards`); library state is not persisted | M2: persisted media library + groups |
| Demo data in production path | — | `_demoJapaneseCues` / `_demoMandarinCues` hardcoded and used when native cues are absent (`lib/main.dart:558`) | M3: real cues or explicit empty state (violates "zero stubs") |
| Dictionary | `jmdictDb.ts` + `levelDictionary.ts` (LevelDB), MeaningBox | `FallbackLanguageEngine` with a hardcoded 25-entry mini-dictionary | M3: SQLite FTS + `jmdict-simplified` import |
| Tokenizer | `miteiru-tokenizer` (IPADIC, Rust) | `java.text.BreakIterator` word segmentation | M3: native IPADIC tokenizer, `jidoujisho` IPADIC assets as the model |
| Player sync | video.js: sub delay, 50 ms nudge, A-B loop | `HiyoriPlayerView` (Media3) + cue offset in `PlaybackCue.kt` | M3: nudge, sentence seek, active-line highlight |
| Mining / Anki | `ankiExport.ts` (AnkiConnect), `jidoujisho` AnkiDroid API channel | `CardExport.kt` — JSON/CSV + `ACTION_SEND` share, no AnkiDroid API | M4: AnkiDroid API with explicit not-installed fallback |
| Persistence | LevelDB, localStorage, Gist sync | `LocalStore` (SharedPreferences JSON) | M4: Room/DataStore + migration from the JSON store |
| Settings | settings page with theme/dictionary/font prefs | `SettingsPage` works, limited surface | M4: extend alongside the new tokens |

#### 4. Decisions required before M1 starts

1. **D1 — UI layer.** Keep Dart as the presentation layer (M1 = Dart tokens) or plan a Compose migration? Recommendation: keep Dart; the 2 581-line entrypoint is the real product surface.
2. **D2 — Palette direction.** Faithfully port miteiru's light pastel-blue/yellow panel system with a dark player shell (recommended, matches "preserve visual DNA"), or keep Hiyori's current dark plum/coral/mint base and add miteiru accents only?
3. **D3 — `gradle.properties` proxy block.** The committed file pins `127.0.0.1:3128`, which is dead in this environment; every build here needs `-Dhttps.proxyHost=… -Dhttps.proxyPort=…`. Remove the block from the repo (recommended) or keep it as the sandbox default and document the override?
4. **D4 — Scope of M3 dictionary.** Ship `jmdict-simplified` as the bundled database (≈100 MB installed, full offline fidelity) or a trimmed core subset with on-demand download?

#### 5. Build environment used for this verification

Flutter 3.50.3 / Dart 3.14.3, Android SDK 36 (platform 36, build-tools 36.0.0, platform-tools r37), NDK 28.2.13676358 and CMake 3.22.1, installed under `/vercel/sandbox/toolchain` (the toolchain root is outside the repo; `local.properties` points at it and is git-ignored). Required env: `ANDROID_HOME`, `ANDROID_USER_HOME` (the default `~/.android` is read-only here), plus the proxy `-D` flags. `flutter_module/.android/` is generated by `flutter build aar --debug` and is required before `./gradlew` can configure.

### [2026-12-11] — M1: Design System & Adaptive Theme
- **Active Milestone:** M1 → complete
- **Completed Tasks:** All five M1 tasks (per decisions D1–D3 confirmed by the user).
- **Modified Files:** `gradle.properties` (dead proxy removed); `CLAUDE.md` (audited stack); new `flutter_module/lib/theme/{hiyori_tokens,hiyori_theme,hiyori_components,hiyori}.dart`; `flutter_module/lib/main.dart` (theme wiring, token-based shell); new `flutter_module/test/{theme_test,design_system_test,design_screens_test}.dart`.
- **Scratch cleanup:** `flutter_module/[hidden: stored credential]` was byte-identical to the entrypoint (same md5, 2 613 lines) and nothing imported it; deleted, so `[hidden: stored credential]` is the only entrypoint and the theme wiring has no duplicate copy.
- **Verification (final code, 2026-12-11 11:07 UTC):**
  - `flutter analyze --no-pub` → `No issues found! (ran in 9.1s)`
  - `flutter test` → `All tests passed!` 79/79
  - `flutter build aar --debug` → exit 0
  - `HIYORI_SHOTS=1 flutter test test/design_screens_test.dart` → 6/6 (light + dark at 390 / 834 / 1280 px), 12 PNGs written to `/tmp/hiyori-shots`
  - `./gradlew :app:assembleDebug :app:testDebugUnitTest :app:lintDebug` → `BUILD SUCCESSFUL in 8s`, 23/23 JVM tests (0 failures, 0 errors), lint `0 errors, 22 warnings`
  - Captures inspected at all three widths in both themes: no overflow, clipping or overlapping text; pastel study light + cinema dark both render; Scaffold body sits above the `NavigationBar`, so nothing is hidden behind it (Ahem blocks in captures are the test font, not the product).
- **Next Step:** M2 — bottom navigation polish, persisted Home/Library screens with search and filtering, edge-to-edge + WindowInsets verification.

### [2026-12-11] — M2: Navigation & Screen Architecture
- **Active Milestone:** M2 → complete
- **Completed Tasks:** All three M2 tasks (bottom navigation + transitions, Home/Library with search and status filtering, edge-to-edge + insets).
- **Modified Files:** new `app/src/main/java/dev/rizurinn/hiyori/data/MediaSource.kt` (JSON-backed store over `LocalStore`) and `app/src/test/java/dev/rizurinn/hiyori/data/MediaSourceTest.kt`; `HiyoriNativeBridge.kt` and `LocalStore.kt` (library methods); new `flutter_module/lib/library/library_source.dart`; `flutter_module/[hidden: stored credential]` (library state/page, `Lanjutkan` resume row, `HiyoriSystemBars` overlay style, transition motion); `flutter_module/lib/theme/hiyori_theme.dart` (`HiyoriSystemBars`); new `flutter_module/test/library_test.dart`; `test/design_screens_test.dart` (library capture), `test/theme_test.dart` (system-bar test).
- **Fixed during verification:** the render test tapped a nav destination and captured after a single 500 ms `pump`, which left the outgoing page fully opaque and the incoming page transparent — captures looked identical for Home, Library and Settings. Replaced with `pumpAndSettle()` plus `LibraryPage` / `HomePage` / `SettingsPage` assertions so the wrong page can no longer be captured silently. Also removed an unused `width` parameter in `library_test.dart`.
- **Verification (final code, 2026-12-11 11:28 UTC):**
  - `flutter analyze --no-pub` → `No issues found!`
  - `flutter test` → `All tests passed!` 100/100
  - `HIYORI_SHOTS=1 flutter test test/design_screens_test.dart` → 6/6 cases, 18 PNGs (home, library, settings × light/dark × 390/834/1280) in `/tmp/hiyori-shots`; all inspected: no overflow, clipping or overlap.
  - `./gradlew :app:assembleDebug :app:testDebugUnitTest :app:lintDebug` → `BUILD SUCCESSFUL in 19s`, 34/34 JVM tests (11 new in `MediaSourceTest`), lint `0 errors, 25 warnings` (all `UseKtx` / dependency-version advisories, none blocking).
  - Not verified: no emulator/device run, so system-bar icon contrast and IME resize were checked by widget tests and code, not on hardware.
- **Next Step:** M3 — tokenizer, furigana, pitch accent and the instant dictionary sheet.


### 2026-12-11 — Milestone 3: Immersion Engine & Instant Dictionary
- **Active Milestone:** M3
- **Completed Tasks:**
  - Tokenizer: `BreakIterator` replaced by longest-dictionary-match segmentation over a memory-mapped CSR trie (`HYLX` v1, 275,635 JMdict terms) plus Yomichan deinflection (569 rules ported from `jidoujisho`); 256-sentence LRU; tokens carry surface/reading/baseForm/POS/offsets/pitch/ruby over `dev.rizurinn.hiyori/app` (`tokenize`, `lookup`).
  - Dictionary: SQLite FTS4 in `noBackupFilesDir` (WAL, synchronous NORMAL, 4 MB page cache, `idx_terms_expr`/`idx_terms_read`), bundled `jmdict-eng` asset streamed in via 8 KB gzip copy on first launch, streaming Yomichan `term_bank`/`term_meta_bank` importer in 500-row transactions with progress events, ranking by exact match → POS → frequency → priority (128-result LRU).
  - Reader UI: `RubyWord`/`TokenizedCueText` atomic ruby with reserved furigana slot; `PitchAccentDiagram` mora step-line + pattern tags (heiban/atamadaka/nakadaka/odaka); non-modal `DraggableScrollableSheet` via `OverlayPortal` (0.40/0.25/0.82) with sheet-extent → bottom padding; `Mine this word` action.
  - Player: demo cue injection removed (empty-state instead), ±50 ms/±250 ms offset nudges, 100 ms position notifier with per-row `ValueListenableBuilder` highlighting, tap-to-seek rows.
- **Modified Files:** `app/src/main/java/dev/rizurinn/hiyori/data/{DeinflectRules,Deinflector,JapaneseSegmenter,RubyAligner,MorphemeToken,LanguageEngine,StudyModels}.kt`, `data/lexicon/`, `data/dictionary/`, `hybrid/HiyoriNativeBridge.kt`, `app/src/main/assets/dictionary/` (20.5 MB sqlite.gz + 21.5 MB lexicon), `tools/build_dictionary_assets.py`, `flutter_module/lib/{reader/,dictionary/,main.dart}`, tests (`DeinflectorTest`, `SegmenterTest`, `RubyAlignerTest`, `BundledLexiconTest`, `dictionary/*Test`, `dictionary_sheet_test.dart`).
- **Verification Result:** PASS — `flutter analyze` 0 issues; `flutter test` 107/107; `flutter build aar --debug` exit 0; `./gradlew :app:assembleDebug :app:testDebugUnitTest :app:lintDebug` BUILD SUCCESSFUL, 74 JVM tests 0 failures, lint 0 errors / 26 warnings.
- **Next Step:** Milestone 4 — vocabulary mining persistence, AnkiDroid export, settings screen.

### 2026-12-11 — Milestone 4: Vocabulary Mining, AnkiDroid Export & Settings
- **Active Milestone:** M4
- **Completed Tasks:**
  - Persistence: `VocabularyStore` writes SQLite in `noBackupFilesDir` (`VocabularyRecord`: expression, reading, pitch positions, meaning, source sentence, source title, `startMs`/`endMs`, learning state 0/1/2); the alpha's SharedPreferences card list is migrated on first open; `VocabularyCodecTest` covers round-trip and migration.
  - AnkiDroid: `AnkiDroidApi` talks to AnkiDroid's public ContentProvider (`com.ichi2.anki.flashcards`, the `com.ichi2.anki.api` surface) for deck/note-type listing, add note and the permission handshake; `AnkiModels` holds the eight export fields (word, reading, pitch, meaning, sentence, source, timestamp, extra) and renders pitch HTML; `AnkiNoteBuilderTest` pins the mora split (`がっこう` = 4 mora) and the four accent patterns. Without AnkiDroid the export falls back to a TSV deck through the share sheet.
  - Bridge: `HiyoriNativeBridge` gained `vocabulary`/`saveCard`/`deleteVocabulary`/`setVocabularyState`/`setAnkiMapping`/`ankiExport`/`ankiDecks`/`setReaderPreferences`/`dictionaries`/`setDictionaryEnabled`/`setThemeMode`.
  - UI: Cards page rebuilt as Saved Vocabulary (search, All/Baru/Belajar/Hafal chips with counts, tap-to-cycle state, edit dialog, delete confirm, per-word and bulk Anki export, JSON/CSV backup, source title + timestamp, pitch diagram, loading/error/both empty states); Settings gained reader typography (font/ruby sliders, furigana and pitch switches, live preview, reset), offline dictionaries (enable switches, entry counts, Yomichan import with progress) and AnkiDroid (status, deck and note-type pickers, field mapping editor); `main.dart` is now a thin entry that imports and re-exports `app_shell.dart`.
- **Modified Files:** `app/src/main/AndroidManifest.xml`, `data/LocalStore.kt`, `hybrid/HiyoriNativeBridge.kt`, new `data/anki/{AnkiDroidApi,AnkiModels}.kt`, new `data/vocabulary/{VocabularyRecord,VocabularyStore}.kt`, new tests `AnkiNoteBuilderTest`/`VocabularyCodecTest`, `flutter_module/lib/app_shell.dart`, new `lib/vocabulary/vocabulary_models.dart`, `lib/dictionary/dictionary_panel.dart`, `lib/reader/ruby_text.dart`, `lib/theme/hiyori_theme.dart`, new `test/vocabulary_test.dart`, `test/widget_test.dart`.
- **Fixed during verification:** `main.dart` used `export` alone, so `HiyoriApp` did not resolve inside its own library (`creation_with_non_type`); it now imports and exports. A Home transcript row of five offset buttons overflowed by 319 px at 390 px width — replaced with a `Wrap`. The Anki save row overflowed 88 px and the deck/note dropdowns 20 px — both fixed (`Wrap`, `isExpanded: true`). Settings never loaded the dictionary list; `_DictionarySection` now refreshes on first build. `setThemeMode` fired an unhandled future where the channel is absent; the persist call now swallows channel exceptions.
- **Verification Result (final code, 2026-12-11 13:29 UTC):**
  - `flutter analyze --no-pub` → `No issues found!`
  - `flutter test` → `All tests passed!` 117/117 (10 new in `vocabulary_test.dart`)
  - `flutter build aar --debug` → exit 0
  - `./gradlew --offline :app:assembleDebug :app:testDebugUnitTest :app:lintDebug` → `BUILD SUCCESSFUL in 30s`, 94/94 JVM tests (0 failures, 0 skipped), lint `0 errors, 35 warnings`
  - Not verified: no emulator/device run, so the AnkiDroid ContentProvider contract and the share-sheet fallback are covered by unit tests and code only.
- **Next Step:** Milestone 5 — performance for long texts and subtitle tracks, edge-case hardening, end-to-end walkthrough.

### 2026-12-11 — Milestone 5: Performance, Edge-Case Hardening & QA
- **Active Milestone:** M5 (final)
- **Completed Tasks:** Windowed transcript rendering; tokenizer LRU + in-flight de-dupe; latest-wins dictionary lookups; subtitle read/parse moved off the UI thread; bounded streaming text decode with CP932 fallback; Yomichan archive validation and import rollback; duplicate-mining de-duplication; exception-safe AnkiDroid status; `VocabularyStore` closed on dispose; empty-search/no-subtitle transcript states.
- **Modified Files:** `data/BoundedTextReader.kt` (new), `hybrid/HiyoriNativeBridge.kt`, `data/dictionary/DictionaryRepository.kt`, `data/dictionary/YomichanImporter.kt`, `data/vocabulary/VocabularyStore.kt`, `data/anki/AnkiDroidApi.kt`, `flutter_module/lib/app_shell.dart`, new tests `BoundedTextReaderTest`, `SubtitleEdgeCaseTest`, `YomichanArchiveGuardTest`, `flutter_module/test/performance_test.dart`.
- **Performance decisions:** transcript filtering is O(n) per build with O(1) row lookup and no per-row binary search; token cache capped at 96 sentences; subtitle parsing bounded by `MAX_SUBTITLE_CHARS` while streaming (no full-file heap read); SQLite untouched (WAL, 4 MB cache from M3).
- **Verification Result (final code, 2026-12-11 13:46 UTC):**
  - `flutter analyze --no-pub` → `No issues found!`
  - `flutter test --no-pub` → 122/122 passed (5 new in `performance_test.dart`, including a 2 000-cue windowing test)
  - `flutter build aar --debug` → exit 0 (`flutter_debug-1.0.aar` written)
  - `./gradlew --offline :app:assembleDebug :app:testDebugUnitTest :app:lintDebug` → `BUILD SUCCESSFUL`, 111/111 JVM tests (17 new: BoundedTextReader 7, SubtitleEdgeCase 7, YomichanArchiveGuard 3), lint `0 errors, 35 warnings`
- **Lint review:** unchanged warning set from M4 — 28 × `UseKtx` (cosmetic KTX rewrites of `Uri.parse`/`SharedPreferences.edit`/`SQLiteDatabase.transaction`), 1 × `ObsoleteSdkInt` (resource folder `mipmap-anydpi-v26`), 5 × dependency/SDK version suggestions (need network or a compileSdk change, out of scope). None introduced by M5.
- **Not verified:** no emulator/device run — AnkiDroid provider contract, Media3 subtitle rendering and IME/inset behaviour remain covered by unit tests and code only.
- **Next Step:** Project complete (M0–M5). Future work: on-device QA pass and the deferred lint cleanups above.

### [2026-12-12] — M6: Device QA & Bug Fixes
- **Active Milestone:** M6 → complete
- **Completed Tasks:** T6.1–T6.5.
- **Modified Files:** `MILESTONES.md`; `app/src/main/java/dev/rizurinn/hiyori/{data/Subtitle.kt, data/MediaSource.kt, data/LocalStore.kt, hybrid/HiyoriNativeBridge.kt, hybrid/HiyoriPlayerView.kt}`, `app/src/test/java/dev/rizurinn/hiyori/data/{MediaSourceTest.kt, SubtitleEdgeCaseTest.kt}`; `flutter_module/lib/{app_shell.dart, library/library_source.dart, player/player_hud.dart (new)}`, `flutter_module/test/milestone6_test.dart (new)`.
- **Verification (same run, exact order):** `flutter analyze --no-pub` → No issues found; `flutter test` → 129/129; `flutter build aar --debug` → exit 0, `flutter_debug-1.0.aar` 02:14; `./gradlew :app:assembleDebug :app:testDebugUnitTest :app:lintDebug` → BUILD SUCCESSFUL, 113 JVM tests / 0 failures / 0 skipped, lint 0 errors / 36 warnings, `app-debug.apk` 02:15.
- **Fixes during the gate:** the new `subtitleUri` parameter broke `MediaSourceTest`'s positional constructor call — the helper now uses named arguments and the round-trip case covers `subtitleUri`; two unused imports in `milestone6_test.dart` removed.
- **Next Step:** install `app/build/outputs/apk/debug/app-debug.apk` on the A05s (`adb install -r`) and re-run the five device scenarios. No emulator/device is attached in this workspace, so the device pass itself is not verified here.

</details>

---

*(End of v1 archive. v2.0 work is tracked in the roadmap and execution log above.)*
