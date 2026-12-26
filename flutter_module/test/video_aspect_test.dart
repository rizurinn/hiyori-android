import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:hiyori_flutter/main.dart';
import 'package:hiyori_flutter/theme/hiyori_theme.dart';

/// Regression tests for the v2.0.1 fixes: the video box follows the real frame
/// size instead of a hardcoded 16:9, and the shell no longer
/// rebuilds MaterialApp + ThemeData on every AppState notification.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(hiyoriChannel, (MethodCall call) async {
      if (call.method == 'bootstrap') {
        return <String, Object?>{
          'language': 'JAPANESE',
          'pauseOnLookup': true,
          'subtitleOffsetMs': 0,
          'subtitleScale': 1.0,
          'subtitleBottomPadding': 0.08,
          'playbackSpeed': 1.0,
          'playerVolume': 1.0,
          'seekIntervalMs': 10000,
          'cards': <Object?>[],
        };
      }
      return null;
    });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(hiyoriChannel, null);
  });

  group('effectiveVideoAspect', () {
    test('follows the decoded frame size and falls back to 16:9', () {
      expect(effectiveVideoAspect(videoWidth: 640, videoHeight: 480),
          closeTo(4 / 3, 1e-9));
      expect(effectiveVideoAspect(), closeTo(16 / 9, 1e-9));
      expect(effectiveVideoAspect(videoHeight: 1080), closeTo(16 / 9, 1e-9));
    });

    test('a broken container ratio is clamped into a sane range', () {
      expect(effectiveVideoAspect(videoWidth: 10000, videoHeight: 1),
          lessThanOrEqualTo(3.0));
      expect(effectiveVideoAspect(videoWidth: 1, videoHeight: 10000),
          greaterThanOrEqualTo(0.3));
    });
  });

  testWidgets('portrait viewport follows the frame size', (tester) async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(hiyoriSystemChannel, (call) async => null);
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(hiyoriSystemChannel, null),
    );

    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final AppState state = AppState()
      ..mediaUri = 'content://media/episode-01.mp4'
      ..fullscreenPlayer = true;

    await tester.pumpWidget(
      MaterialApp(
        theme: HiyoriTheme.light(),
        home: Material(
          child: ListenableBuilder(
            listenable: state,
            builder: (BuildContext context, Widget? _) => PlayerCard(
              state: state,
              fullscreen: true,
              surfaceBuilder: (String uri) => KeyedSubtree(
                key: state.playerSurfaceKey,
                child: Text('surface:$uri', textDirection: TextDirection.ltr),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    double viewportHeight() =>
        tester.getSize(find.byKey(const Key('portrait-video-viewport'))).height;

    final player = tester.state(find.byType(PlayerCard)) as dynamic;
    Future<void> decoded(int width, int height) async {
      player.snapshot = PlayerSnapshot(videoWidth: width, videoHeight: height);
      state.showNotice('');
      await tester.pump();
    }

    // Full width of a 390x844 phone, but never more than 42% of its height
    // (55% for upright video) so controls and transcript keep room.
    expect(viewportHeight(), closeTo(390 * 9 / 16, 0.5));
    await decoded(640, 480);
    expect(viewportHeight(), closeTo(390 * 3 / 4, 0.5));
    await decoded(500, 500);
    expect(viewportHeight(), closeTo(844 * 0.42, 0.5));
    await decoded(1080, 1920);
    expect(viewportHeight(), closeTo(844 * 0.55, 0.5));

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('shell rebuilds itself without rebuilding MaterialApp',
      (tester) async {
    await tester.pumpWidget(const HiyoriApp());
    await tester.pumpAndSettle();

    final State<HiyoriShell> shell = tester.state(find.byType(HiyoriShell));
    final AppState state = shell.widget.state;
    final MaterialApp before = tester.widget(find.byType(MaterialApp));

    // A settings change (subtitle size) must not cost a new ThemeData.
    await state.setSubtitlePreferences(scale: 1.5);
    await tester.pump();

    expect(
      identical(tester.widget(find.byType(MaterialApp)), before),
      isTrue,
      reason: 'MaterialApp must stay the same instance on non-theme state',
    );

    // The shell itself still rebuilds: navigating lands on the new page.
    // `destination` is a plain field, so go through the notifying setter the
    // UI uses.
    state.open(Destination.settings);
    await tester.pumpAndSettle();
    expect(find.text('Hybrid controls'), findsOneWidget);

    // A theme change is the one thing that does rebuild MaterialApp.
    state.setThemeMode(HiyoriThemeMode.dark);
    await tester.pumpAndSettle();
    expect(state.themeModeListenable.value, HiyoriThemeMode.dark);
    expect(
      identical(tester.widget(find.byType(MaterialApp)), before),
      isFalse,
    );
  });
}
