import 'package:flutter_test/flutter_test.dart';
import 'package:hiyori_flutter/main.dart';
import 'package:hiyori_flutter/theme/hiyori.dart';
import 'package:material_ui/material_ui.dart';

/// Regressions reported from the phone on 0.7.0-alpha03.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late AppState state;
  late List<Map<Object?, Object?>> stored;

  setUp(() {
    state = AppState();
    stored = [];
    messenger.setMockMethodCallHandler(hiyoriChannel, (call) async {
      final payload = {'profiles': stored, 'targetLanguage': 'Bahasa Indonesia'};
      if (call.method == 'aiProfiles') return payload;
      if (call.method == 'saveAiProfiles') {
        // Same contract as the native side: the key never comes back.
        stored = [
          for (final row in (call.arguments as Map)['profiles'] as List)
            {
              ...(row as Map),
              'id': row['id'] == '' ? 'p1' : row['id'],
              'apiKeySet': row['apiKey'] != '' || row['id'] != '',
            }..remove('apiKey'),
        ];
        return {...payload, 'profiles': stored};
      }
      return null;
    });
    messenger.setMockMethodCallHandler(hiyoriSystemChannel, (_) async => null);
  });
  tearDown(() {
    state.dispose();
    messenger.setMockMethodCallHandler(hiyoriChannel, null);
    messenger.setMockMethodCallHandler(hiyoriSystemChannel, null);
  });

  Future<void> pump(WidgetTester t, Widget body, {Size? size}) async {
    t.view.physicalSize = size ?? const Size(360, 800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(theme: HiyoriTheme.light(), home: Scaffold(body: body)),
    );
    await t.pumpAndSettle();
  }

  testWidgets('a custom AI platform survives leaving Settings', (t) async {
    Widget card() => SingleChildScrollView(child: AiSettingsCard(state: state));
    Future<void> reopen() async {
      await pump(t, const SizedBox());
      await pump(t, card());
    }

    await pump(t, card());
    await t.tap(find.byKey(const Key('ai-add-platform')));
    await t.pumpAndSettle();
    await t.tap(find.text('OpenAI'));
    await t.enterText(find.byKey(const Key('ai-platform-name')), 'Router');
    await t.enterText(
      find.byKey(const Key('ai-endpoint')),
      'https://example.test/v1',
    );
    final save = find.byKey(const Key('ai-editor-save'));
    await t.ensureVisible(save);
    await t.tap(save);
    await t.pumpAndSettle();
    expect(save, findsOneWidget, reason: 'incomplete: the editor stays open');
    expect(stored, isEmpty);
    await t.enterText(find.byKey(const Key('ai-model')), 'dp-free');
    await t.enterText(find.byKey(const Key('ai-api-key')), 'test-key');
    await t.ensureVisible(save);
    await t.tap(save);
    await t.pumpAndSettle();
    expect(find.byKey(const Key('ai-save-confirm')), findsOneWidget);
    await t.tap(find.text('OK'));
    await t.pumpAndSettle();
    await reopen();
    expect(find.text('1. Router'), findsOneWidget);

    await t.tap(find.byKey(const Key('ai-enabled-0')));
    await t.pumpAndSettle();
    await reopen();
    expect(t.widget<Switch>(find.byKey(const Key('ai-enabled-0'))).value, false);

    await t.tap(find.byKey(const Key('ai-delete-0')));
    await t.pumpAndSettle();
    expect(stored, hasLength(1), reason: 'a stored key needs a confirmation');
    await t.tap(find.byKey(const Key('ai-delete-accept')));
    await t.pumpAndSettle();
    await reopen();
    expect(find.text('1. Router'), findsNothing);
    expect(stored, isEmpty);
  });

  for (final mode in ['portrait', 'landscape']) {
    testWidgets('$mode player chrome suits the light theme', (t) async {
      state
        ..mediaUri = 'content://video'
        ..playerOrientation = mode
        ..cues = [
          const SubtitleCue(index: 0, startMs: 0, endMs: 9000, text: '映画'),
        ];
      await pump(
        t,
        PlayerCard(
          state: state,
          fullscreen: true,
          surfaceBuilder: (_) => const SizedBox.expand(key: Key('surface')),
        ),
        size: mode == 'landscape' ? const Size(800, 360) : null,
      );
      Color behind(Finder child) => t
          .widget<ColoredBox>(
            find.ancestor(of: child, matching: find.byType(ColoredBox)).first,
          )
          .color;
      final canvas = HiyoriPalette.study.canvas;
      // Landscape controls float over the picture; portrait ones sit on the app theme.
      expect(
        behind(find.byTooltip('Subtitle tracks')),
        mode == 'portrait' ? canvas : Colors.black,
      );
      expect(behind(find.byKey(const Key('surface'))), Colors.black);
      if (mode == 'portrait') {
        expect(behind(find.byKey(const Key('portrait-transcript-feed'))), canvas);
      }
    });
  }

  testWidgets('scrolling the transcript pauses following until asked', (
    t,
  ) async {
    state.cues = List.generate(
      300,
      (i) => SubtitleCue(
        index: i,
        startMs: i * 2000,
        endMs: i * 2000 + 1600,
        text: '映画',
      ),
    );
    void play(int index, [int ms = 500]) =>
        state.updateCueForPosition(state.positionNotifier.value = index * 2000 + ms);
    play(50);
    await pump(t, PortraitTranscriptFeed(state: state, onSeek: (_) {}));
    final button = find.byKey(const Key('transcript-follow'));
    Finder row(int i) => find.byKey(Key('transcript-time-$i')).hitTestable();
    expect(row(50), findsOneWidget);
    expect(button, findsNothing);

    await t.fling(
      find.byKey(const Key('portrait-transcript-list')),
      const Offset(0, -500),
      3000,
    );
    await t.pumpAndSettle();
    expect(row(50), findsNothing);
    play(51);
    await t.pumpAndSettle();
    expect(row(51), findsNothing, reason: 'must not pull the reader back');
    play(51, 1800); // the gap after line 51
    await t.pumpAndSettle();
    await t.tap(button);
    await t.pumpAndSettle();
    expect(row(51), findsOneWidget);
    expect(button, findsNothing);
    play(150);
    await t.pumpAndSettle();
    expect(row(150), findsOneWidget, reason: 'following resumed');
  });
}
