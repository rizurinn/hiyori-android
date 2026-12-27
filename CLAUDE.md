# Hiyori Android — project guide

Hiyori is a video player for learning Japanese: local videos, interactive subtitles, an offline dictionary, optional AI translation and AnkiDroid sentence mining. Flutter draws every screen; Kotlin hosts Media3, storage and network. It must stay fast on mid-range phones (Snapdragon 680, 6 GB RAM).

Read first: the newest entries of `MILESTONES.md`, then `README.md` (features, build) and `docs/HYBRID_ARCHITECTURE.md` (channels, storage, rules).

## Working rules

1. Change only what the task needs. Answer the owner in Indonesian; the app's own texts are Indonesian too.
2. Report a test, build or fix as passing only after running it in the same task. Quote the command and its result, or write `Not verified:`.
3. Test on an emulator before asking for a check on a phone. Say what was not tested.
4. After each finished task add an entry to `MILESTONES.md`.
5. Before finishing, stop the servers, emulators and background commands you started.
6. Never ask for, print or commit API keys, tokens, passwords or keystores.

## Checks, in this order

```bash
cd flutter_module && flutter pub get && flutter analyze && flutter test && flutter build aar --debug && cd ..
./gradlew :app:assembleDebug :app:testDebugUnitTest :app:lintDebug
python3 tools/test_android_wiring.py
```

Use Flutter 3.50.3, JDK 21 and SDK platform 36. The AAR comes before Gradle because the app links against it. Android Studio may create `gradle/gradle-daemon-jvm.properties`, which moves Gradle to another JDK; do not commit it.

## Versions and releases

- Do not change `applicationId` `dev.rizurinn.hiyori`.
- Raise `versionCode` for every build that leaves this machine. Keep the version equal in `app/build.gradle.kts`, `flutter_module/pubspec.yaml`, `README.md` and `docs/SUBTITLE_PROVIDER_PLAN.md`.
- Release APKs are signed with the certificate SHA-256 `29f569c97c7d70b5c3385f60c49f48b5f9da8708a1740b51baa680a655d947e2`. Check it with `apksigner verify --print-certs` before handing one over; any other certificate forces users to uninstall and lose their data. The keystore is not in the repository.
- Ask before every push. A push to `main` or a pull request runs `.github/workflows/check.yml`: the checks above, nothing is published.
- Build releases with `-Ptree-shake-icons=true -Psplit-debug-info=<folder outside the repository> :app:assembleRelease`. That gives one APK per processor and a universal one. Keep the symbols and `mapping.txt` of every release; crash reports cannot be read without them. R8 shrinks the code, so try a release build itself, not only the debug one: readings, dictionary, Anki, backup.
- Releases are made by hand on GitHub, tagged `v<versionName>`, with the signed APKs and their `.sha256`. Alpha versions are marked as pre-release.

## Platform

Android 12 to 16: `minSdk = 31`, `targetSdk = compileSdk = 36`.

- Opening a video or a folder needs no storage permission (SAF). Only the media scan may ask for `READ_MEDIA_VIDEO` (`READ_EXTERNAL_STORAGE` up to API 32) and `MANAGE_EXTERNAL_STORAGE`; every other feature must work without them.
- No version branches for anything before Android 12.
- Picture-in-Picture starts only from the player's button (`setAutoEnterEnabled(false)`).
- Cleartext HTTP stays allowed through `network_security_config.xml`, so AI endpoints on the local network work.

## Keep

- The subtitle parser (`Subtitle.kt`) with ICU-safe regexes: escape `[`, `]`, `{` and `}`.
- One persistent video surface for portrait, landscape and PiP.
- Playback position in its own notifiers; do not rebuild the whole tree on a tick.
- Dictionaries outside the APK, downloaded or imported into `noBackupFilesDir`. IPADIC readings come from the Kuromoji library.
- Colours, spacing and radii from `flutter_module/lib/theme/`.
