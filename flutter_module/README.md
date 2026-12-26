# hiyori_flutter

The Flutter user interface of [Hiyori Android](../README.md). It is a module, not an app of its own: the Android host in `../app` provides the player and every native channel.

```bash
flutter pub get
flutter analyze
flutter test
flutter build aar --debug
```

Build the AAR before running Gradle in the repository root.
