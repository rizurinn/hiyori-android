# CLAUDE.md — hiyori-android Engineering & Porting Guide

You are acting as a Principal Android Engineer and Mobile UI/UX Architect continuing and completing the Japanese immersion Android application **`rizurinn/hiyori-android`**. Every change must adhere to strict architectural discipline, near-zero regressions, code-level fidelity to the local reference repositories, and mandatory progress tracking in `MILESTONES.md`.

---

## 1. Repository Roles & Source of Truth

1. **Target Repository (`hiyori-android` — current working directory)**
   - The single source of truth for the existing codebase, package structure, Gradle configuration, SDK targets, and current implementation state.
   - Never assume libraries, DI frameworks, or UI toolkits without inspecting the project files first.

### 1.1 Verified stack (audited in M0, do not re-derive)

**Hiyori is a Flutter + Kotlin hybrid app, not a Compose app.** Flutter owns all presentation; Kotlin owns media, documents, storage and the platform integrations.

| Layer | Where | What it is |
|---|---|---|
| Android host | `app/src/main/java/dev/rizurinn/hiyori/MainActivity.kt` | `FlutterActivity` + `configureFlutterEngine`; registers the platform view factory and the system method channel |
| Native bridge | `app/src/main/java/dev/rizurinn/hiyori/hybrid/HiyoriNativeBridge.kt` | `MethodChannel("dev.rizurinn.hiyori/app")` — tokens, lookup, cards, export, subtitle prefs |
| Platform view | `app/src/main/java/dev/rizurinn/hiyori/hybrid/HiyoriPlayerView.kt` | Media3 ExoPlayer surface embedded into Flutter |
| Native data | `app/src/main/java/dev/rizurinn/hiyori/data/` | `LocalStore` (SQLite), `LanguageEngine`, `Subtitle`/`PlaybackCue`, `CardExport`, `StudyModels` |
| Presentation | `flutter_module/lib/` | Dart: `ChangeNotifier` `AppState` (no Bloc/Riverpod/Provider), Material widgets |

- **Namespaces and channels**: application id `dev.rizurinn.hiyori`; Flutter module package `dev.rizurinn.hiyori_flutter`; channels `dev.rizurinn.hiyori/app` (native bridge) and `dev.rizurinn.hiyori/system` (`MainActivity`).
- **Dart package**: `hiyori_flutter` (`flutter_module/pubspec.yaml`). Material comes from the **`material_ui`** package (`import 'package:material_ui/material_ui.dart';`), not `package:flutter/material.dart`. Keep new code on the same import.
- **SDK levels**: `compileSdk 36`, `minSdk 26`, `targetSdk 35`, Java 17, AGP 9.3.1 (root `build.gradle.kts`).
- **Flutter module wiring**: `settings.gradle.kts` applies `flutter_module/.android/include_flutter.groovy`; that file is generated (git-ignored) and only exists after `cd flutter_module && flutter build aar` (or a Gradle `:flutter` build). `local.properties` must hold `sdk.dir` and `flutter.sdk`.
- **State shape**: `AppState` exposes fields plus `notifyListeners()`; screens receive the `AppState` instance as a constructor argument. Follow that pattern rather than introducing a DI container.
- **No external UI kit**: no shadcn/Radix analogue, no Google Fonts package. Type and colour come from ThemeData and the in-repo token layer (`flutter_module/lib/theme/`).

2. **Primary Feature & UI/UX Blueprint (`miteiru` — `https://github.com/hockyy/miteiru`)**
   - Inspect local source files directly to extract exact color palettes, light/dark theme tokens, typography scales, corner radii, spacing rhythm, immersion reader/player flows, furigana/ruby layout, pitch-accent indicators, instant dictionary popup UX, sentence mining workflow, and settings options.

3. **Android Immersion Architecture Reference (`jidoujisho` — `https://github.com/arianneorpilla/jidoujisho`)**
   - Inspect local source files directly as the technical benchmark for mobile-native Japanese immersion mechanics on Android:
     - **Non-obstructive dictionary ergonomics**: Tap-to-lookup interaction with bottom-anchored sheets/cards that keep the active sentence visible.
     - **Offline dictionary indexing**: Fast SQLite/Room/FTS storage for Yomichan/JMDict formats executed off the main UI thread.
     - **AnkiDroid integration**: Direct Android-native export via the AnkiDroid API (`com.ichi2.anki.api`) with customizable field mapping.
     - **Media & subtitle synchronization**: Smooth playback controls, interactive subtitle lists, tap-to-seek navigation, and active line highlighting.

---

## 2. Local Reference Discovery Protocol

Before extracting design tokens or implementing features:
1. Search the workspace and parent directories (e.g., `../miteiru`, `../jidoujisho`, or `.references/`) for local copies of both reference repositories.
2. If either repository is missing on disk, clone it into `.references/miteiru` and/or `.references/jidoujisho` inside this workspace and ensure `.references/` is added to `.gitignore` so reference code is never committed to `hiyori-android`.
3. Read actual source files from both local repositories—never guess color hex codes, component structures, or immersion logic from memory.

---

## 3. Mandatory Progress Tracking (`MILESTONES.md`)

You MUST maintain `MILESTONES.md` at the root of `hiyori-android` as the persistent state tracker across all sessions:

1. **Session Start Sync**: Always read `MILESTONES.md` first before inspecting or editing application code to identify the active milestone (`IN PROGRESS`) and the next unchecked (`[ ]`) task. If `MILESTONES.md` does not exist yet, create it immediately with Milestones **M0** through **M5** before proceeding.
2. **Strict Verification Before Check-Off**: Never mark a task `[x]` or set `Build Verified` to `PASSED` until the project compiles cleanly and passes all lint and unit test checks.
3. **Mandatory Post-Task Update**: Immediately after completing any task or milestone, update `MILESTONES.md` in the same turn by:
   - Checking off completed items (`[ ]` -> `[x]`).
   - Updating the **Status Overview** table (`NOT STARTED` / `IN PROGRESS` / `COMPLETED` and `Build Verified`).
   - Appending a dated entry under `## AI Execution Log` containing: **Active Milestone**, **Completed Tasks**, **Modified Files**, **Verification**, and **Next Step**.

---

## 4. Build, Lint & Verification Gate

After **every** implementation task, run the full gate — both halves of the hybrid stack:

```bash
./gradlew :app:assembleDebug :app:testDebugUnitTest :app:lintDebug   # Kotlin host + 23 JVM tests + Android lint
cd flutter_module && flutter test                                    # Dart/widget tests
cd flutter_module && flutter analyze --no-pub                        # Dart static analysis
```

- Known-good baseline: Kotlin tests 23/23, Flutter tests 7/7, `:app:lintDebug` 0 errors. A new `flutter analyze` finding that the baseline did not have is a regression.
- Do **not** proceed to the next task or check off `MILESTONES.md` if compilation fails, new lint errors are introduced, or existing tests break.
- Design-system work additionally requires the contrast test in `flutter_module/test/theme_test.dart` to pass: every semantic text/background token pair must reach WCAG AA (4.5:1).

---

## 5. Android Engineering & Code Quality Standards

- **Audit Before Coding**: Produce a concrete, file-level Gap & Architecture Mapping referencing actual files across `hiyori-android`, `miteiru`, and `jidoujisho` before writing feature code.
- **Incremental Execution**: Work strictly one milestone and one task at a time in the order listed in `MILESTONES.md`. Never perform massive, unverified cross-repo rewrites in a single step.
- **Architectural Consistency**: Follow the repository's existing state management and layering patterns (e.g., MVVM/MVI, unidirectional data flow, repository pattern).
- **Zero Placeholders**: Never leave `TODO` comments, stubbed click handlers, mock data in production paths, or dead UI controls.
- **Resilient State Handling**: Every screen and asynchronous component must explicitly handle **Loading**, **Empty**, **Offline**, and **Error** states without crashing.

---

## 6. UI/UX Porting Standards (`miteiru` Desktop -> Android)

- **Adaptive Theme Parity**: Port `miteiru` light and dark color tokens into Android theme schemes with verified WCAG contrast ratios, matching surface elevations, corner radii, and spacing rhythm.
- **Touch Interaction Translation**:
  - Single tap on a Japanese token -> open the instant dictionary bottom sheet.
  - Long press or dedicated action button -> mine word/sentence to local deck or AnkiDroid.
  - Horizontal swipe or compact step controls -> previous/next sentence navigation.
- **Non-Obstructive Dictionary Sheet**: Anchor the dictionary sheet at the bottom of the screen and dynamically adjust reader/subtitle scroll padding so the tapped word and its full surrounding sentence remain clearly visible in the upper viewport.
- **Japanese Typography & Furigana Precision**: Configure proper Japanese font fallbacks, generous line-height, and vertical alignment so ruby/furigana annotations never clip, collide with adjacent lines, or cause horizontal reflow.
- **Pitch Accent Visualization**: Render pitch accent patterns (**Heiban**, **Atamadaka**, **Nakadaka**, **Odaka**) using clean, high-contrast visual indicators faithful to `miteiru`.
- **Android System Integration**: Enforce edge-to-edge rendering (`enableEdgeToEdge`), handle `WindowInsets` properly for status bar, navigation bar, and IME keyboard, and prioritize one-handed thumb-accessible bottom navigation.

---

## 7. Android Immersion Architecture (`jidoujisho` Benchmarks)

- **Offline Dictionary Engine**: Store imported Yomichan/JMDict dictionaries in indexed local storage (SQLite/Room/FTS) with background coroutine/worker indexing and fast prefix/inflection lookup.
- **AnkiDroid Export**: Integrate `com.ichi2.anki.api` with user-configurable field mapping (target expression, reading, pitch accent, definition, full source sentence, audio clip, and screenshot/frame context), plus graceful fallback UI if AnkiDroid is not installed.
- **Media & Subtitle Synchronization**: Support smooth audio/video playback controls, interactive subtitle lists, tap-to-seek sentence jumps, and real-time active line highlighting.

---

## 8. Milestone Roadmap (M0 – M5)

- **M0 — Local Repository Audit & Architecture Mapping**: Inspect `hiyori-android`, `miteiru`, and `jidoujisho`; verify build health; document file-level Gap & Architecture Mapping in `MILESTONES.md`.
- **M1 — Design System & Adaptive Theme**: Port `miteiru` light/dark color palettes, typography/furigana metrics, and reusable UI components (cards, badges, pitch tags, skeletons, empty/error states).
- **M2 — Navigation & Screen Architecture**: Implement thumb-friendly bottom navigation, Home and Immersion Library screens with search/filters, and edge-to-edge `WindowInsets`.
- **M3 — Immersion Engine & Instant Dictionary**: Build Japanese morphological tokenization, aligned furigana rendering, pitch-accent display, non-obstructive dictionary bottom sheet, and media/subtitle synchronization.
- **M4 — Vocabulary Mining, AnkiDroid Export & Settings**: Implement persistent local vocabulary/sentence storage, AnkiDroid API export with field mapping, and the live Settings screen.
- **M5 — Performance Optimization & End-to-End QA**: Optimize memory and rendering for large texts/subtitles/dictionaries, harden offline and malformed-input edge cases, and run full end-to-end build and flow verification.
