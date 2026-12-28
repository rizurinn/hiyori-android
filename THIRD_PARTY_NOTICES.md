# Third-party notices

Hiyori is under GPL-3.0 (`LICENSE`). The parts below belong to others and keep their own licences, which still apply when you share Hiyori or a modified version.

## Ported code

`app/src/main/java/dev/rizurinn/hiyori/data/Deinflector.kt` and `DeinflectRules.kt` are a Kotlin port, made in December 2026, of the deinflector in [jidoujisho](https://github.com/arianneorpilla/jidoujisho) (GPL-3.0), which was itself ported from [Yomichan](https://github.com/FooSoft/yomichan) (GPL-3.0).

## Inside the APK

| Part | Licence | Where its text is |
| --- | --- | --- |
| Kuromoji IPADIC 0.9.0 | Apache-2.0; the IPADIC dictionary has its own terms | `META-INF/LICENSE.md` and `META-INF/NOTICE.md` in the APK |
| AndroidX, Media3, Kotlin standard library | Apache-2.0 | <https://www.apache.org/licenses/LICENSE-2.0> |
| Flutter, `material_ui`, `scrollable_positioned_list` and what they include | BSD-3-Clause and others | `assets/flutter_assets/NOTICES.Z` in the APK |
| Nunito font | SIL Open Font License 1.1 | `flutter_module/fonts/OFL.txt` |

## Downloaded by the user

JMdict is the property of the Electronic Dictionary Research and Development Group and is used under the [Group's licence](https://www.edrdg.org/edrdg/licence.html). Hiyori downloads the edition packaged by [jmdict-yomitan](https://github.com/yomidevs/jmdict-yomitan). Other dictionaries, subtitles and AI answers follow the terms of their source.

## Older versions

Versions up to 0.8.0 also contained small pitch-accent helpers based on [Miteiru](https://github.com/hockyy/miteiru) (CC BY-NC-SA 4.0). They have since been rewritten.
