import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:hiyori_flutter/main.dart';
import 'package:hiyori_flutter/theme/hiyori.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(hiyoriChannel, (call) async {
          if (call.method == 'bootstrap') {
            return <String, Object?>{
              'language': 'JAPANESE',
              'pauseOnLookup': true,
              'subtitleOffsetMs': 0,
              'subtitleScale': 1.25,
              'subtitleBottomPadding': 0.12,
              'playbackSpeed': 1.0,
              'playerVolume': 1.0,
              'seekIntervalMs': 10000,
              'cards': <Object?>[],
              'sampleCues': <Object?>[],
            };
          }
          return null;
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(hiyoriChannel, null);
  });

  test('findActiveCueIndex handles boundaries, gaps, and offsets', () {
    const cues = <SubtitleCue>[
      SubtitleCue(index: 1, startMs: 1000, endMs: 2000, text: 'one'),
      SubtitleCue(index: 2, startMs: 3000, endMs: 4000, text: 'two'),
    ];

    expect(findActiveCueIndex(cues, 999), -1);
    expect(findActiveCueIndex(cues, 1000), 0);
    expect(findActiveCueIndex(cues, 2000), -1);
    expect(findActiveCueIndex(cues, 2500), -1);
    expect(findActiveCueIndex(cues, 1500, 500), 0);
  });

  test('repeatSeekTarget loops only after a valid B point', () {
    expect(repeatSeekTarget(3999, 1000, 4000), isNull);
    expect(repeatSeekTarget(4000, 1000, 4000), 1000);
    expect(repeatSeekTarget(4500, 1000, 4000), 1000);
    expect(repeatSeekTarget(4500, null, 4000), isNull);
    expect(repeatSeekTarget(4500, 4000, 4000), isNull);
  });

  test('player handoff retains A-B repeat boundaries', () {
    const snapshot = PlayerSnapshot(positionMs: 3500, isPlaying: true);
    final handoff = PlayerHandoff.fromSnapshot(
      snapshot,
      repeatStartMs: 1000,
      repeatEndMs: 4000,
    );

    expect(handoff.positionMs, 3500);
    expect(handoff.wasPlaying, isTrue);
    expect(handoff.repeatStartMs, 1000);
    expect(handoff.repeatEndMs, 4000);
  });

  testWidgets('Hiyori shell boots and shows primary navigation', (
    tester,
  ) async {
    await tester.pumpWidget(const HiyoriApp());
    await tester.pumpAndSettle();

    expect(find.text('HIYORI'), findsOneWidget);
    expect(find.text('Library'), findsWidgets);
    expect(find.text('Cards'), findsOneWidget);
    expect(find.text('Settings'), findsOneWidget);
    expect(find.text('Open video'), findsOneWidget);
  });

  testWidgets('language selector switches to Mandarin', (tester) async {
    await tester.pumpWidget(const HiyoriApp());
    await tester.pumpAndSettle();

    // The study-language control sits at the foot of Settings after the v2.0
    // navigation slimming, so it has to be scrolled into view first.
    await tester.tap(find.byType(NavigationDestination).at(2));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('中文 · Mandarin'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('中文 · Mandarin'));
    await tester.pump();

    final chip = tester.widget<ChoiceChip>(
      find.widgetWithText(ChoiceChip, '中文 · Mandarin'),
    );
    expect(chip.selected, isTrue);
  });

  testWidgets('subtitle style controls load, update, and reset', (
    tester,
  ) async {
    final calls = <String>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(hiyoriChannel, (call) async {
          calls.add(call.method);
          if (call.method == 'bootstrap') {
            return <String, Object?>{
              'language': 'JAPANESE',
              'pauseOnLookup': true,
              'subtitleOffsetMs': 0,
              'subtitleScale': 1.25,
              'subtitleBottomPadding': 0.12,
              'playbackSpeed': 1.0,
              'playerVolume': 1.0,
              'seekIntervalMs': 10000,
              'cards': <Object?>[],
              'sampleCues': <Object?>[],
            };
          }
          return null;
        });

    await tester.pumpWidget(const HiyoriApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();

    expect(find.text('Tampilan subtitle'), findsOneWidget);
    expect(find.text('1.25x'), findsOneWidget);
    expect(find.text('12%'), findsOneWidget);
    expect(find.byKey(const Key('subtitle-style-preview')), findsOneWidget);

    final reset = find.byKey(const Key('subtitle-style-reset'));
    await tester.scrollUntilVisible(
      reset,
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(reset);
    await tester.pumpAndSettle();

    expect(find.text('1.00x'), findsOneWidget);
    expect(find.text('8%'), findsOneWidget);
    expect(
      calls.where((method) => method == 'setSubtitlePreferences'),
      hasLength(1),
    );
  });

  testWidgets('cards page exposes vocabulary import and export actions', (
    tester,
  ) async {
    await tester.pumpWidget(const HiyoriApp());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Cards'));
    await tester.pumpAndSettle();

    expect(find.text('Impor cadangan'), findsOneWidget);
    expect(find.text('Cadangan JSON'), findsOneWidget);
    expect(find.text('CSV'), findsOneWidget);
  });

  // ---- Phase 6: multi-platform AI settings and player PiP/orientation ----

  List<Object?> phase6Profiles({bool missingCredentials = false}) => <Object?>[
        <Object?, Object?>{
          'id': '1',
          'name': 'Gemini Flash',
          'provider': 'gemini',
          'apiKeySet': !missingCredentials,
          'model': missingCredentials ? '' : 'gemini-2.0-flash',
          'baseUrl': '',
          'enabled': true,
        },
        <Object?, Object?>{
          'id': '2',
          'name': 'OpenRouter',
          'provider': 'openai',
          'apiKeySet': true,
          'model': 'mistral',
          'baseUrl': 'https://openrouter.ai/api/v1',
          'enabled': false,
        },
      ];

  Future<void> pumpAiCard(WidgetTester tester, AppState state) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: HiyoriTheme.light(),
        home: Scaffold(
          body: SingleChildScrollView(child: AiSettingsCard(state: state)),
        ),
      ),
    );
    await tester.pump();
    await tester.pumpAndSettle();
  }

  testWidgets('AI save shows the confirmation popup with the priority summary', (
    tester,
  ) async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(hiyoriChannel, (call) async {
          if (call.method == 'aiProfiles') {
            return <Object?, Object?>{
              'profiles': phase6Profiles(),
              'targetLanguage': 'Bahasa Indonesia',
            };
          }
          if (call.method == 'saveAiProfiles') {
            final args = call.arguments as Map<Object?, Object?>;
            return <Object?, Object?>{
              'profiles': args['profiles'],
              'targetLanguage': args['targetLanguage'],
            };
          }
          return null;
        });

    final state = AppState();
    await pumpAiCard(tester, state);

    expect(find.byKey(const Key('ai-profile-0')), findsOneWidget);
    expect(find.text('1. Gemini Flash'), findsOneWidget);
    expect(find.text('2. OpenRouter'), findsOneWidget);

    await tester.tap(find.byKey(const Key('ai-save')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('ai-save-confirm')), findsOneWidget);
    expect(find.text('Pengaturan AI berhasil disimpan'), findsOneWidget);
    expect(find.textContaining('1. Gemini Flash'), findsWidgets);
  });

  testWidgets('AI save with missing credentials shows the validation popup', (
    tester,
  ) async {
    var saveCalled = false;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(hiyoriChannel, (call) async {
          if (call.method == 'aiProfiles') {
            return <Object?, Object?>{
              'profiles': phase6Profiles(missingCredentials: true),
              'targetLanguage': 'Bahasa Indonesia',
            };
          }
          if (call.method == 'saveAiProfiles') {
            saveCalled = true;
            return null;
          }
          return null;
        });

    final state = AppState();
    await pumpAiCard(tester, state);

    await tester.tap(find.byKey(const Key('ai-save')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('ai-validation-error')), findsOneWidget);
    expect(find.text('Data belum lengkap'), findsOneWidget);
    expect(saveCalled, isFalse);
  });

  testWidgets('Tes Respons opens a popup with status, latency and answer', (
    tester,
  ) async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(hiyoriChannel, (call) async {
          if (call.method == 'aiProfiles') {
            return <Object?, Object?>{
              'profiles': phase6Profiles(),
              'targetLanguage': 'Bahasa Indonesia',
            };
          }
          if (call.method == 'testAiProfile') {
            return <Object?, Object?>{
              'ok': true,
              'httpStatus': 200,
              'latencyMs': 812,
              'model': 'gemini-2.0-flash',
              'baseUrl': 'https://generativelanguage.googleapis.com',
              'translation': 'Kucing sedang tidur.',
            };
          }
          return null;
        });

    final state = AppState();
    await pumpAiCard(tester, state);

    await tester.tap(find.byKey(const Key('ai-test-0')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('ai-test-result')), findsOneWidget);
    expect(find.text('Tes Respons berhasil'), findsOneWidget);
    expect(find.textContaining('HTTP 200'), findsOneWidget);
    expect(find.textContaining('812 ms'), findsOneWidget);
    expect(find.textContaining('Kucing sedang tidur.'), findsOneWidget);
  });

  testWidgets('Tes Respons failure surfaces the exact error', (tester) async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(hiyoriChannel, (call) async {
          if (call.method == 'aiProfiles') {
            return <Object?, Object?>{
              'profiles': phase6Profiles(),
              'targetLanguage': 'Bahasa Indonesia',
            };
          }
          if (call.method == 'testAiProfile') {
            return <Object?, Object?>{
              'ok': false,
              'httpStatus': 401,
              'latencyMs': 340,
              'model': 'gemini-2.0-flash',
              'baseUrl': 'https://generativelanguage.googleapis.com',
              'error': 'API key ditolak (HTTP 401).',
            };
          }
          return null;
        });

    final state = AppState();
    await pumpAiCard(tester, state);

    await tester.tap(find.byKey(const Key('ai-test-0')));
    await tester.pumpAndSettle();

    expect(find.text('Tes Respons gagal'), findsOneWidget);
    expect(find.textContaining('API key ditolak'), findsOneWidget);
  });

  test('orientation and PiP toggles drive the system channel', () async {
    final calls = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(hiyoriSystemChannel, (call) async {
          calls.add(call);
          if (call.method == 'enterPipMode') return true;
          return null;
        });

    final state = AppState();

    await state.setPreferredOrientation('portrait');
    expect(state.playerOrientation, 'portrait');
    expect(calls.last.method, 'setPreferredOrientation');
    expect(calls.last.arguments, <String, Object?>{'mode': 'portrait'});

    await state.setFullscreenPlayer(true);
    expect(
      calls.map((MethodCall call) => call.method),
      containsAllInOrder(<String>['setFullscreen', 'setPreferredOrientation']),
    );

    expect(await state.enterPipMode(), isTrue);
    expect(state.pipMode, isTrue);

    calls.clear();
    await state.setPlaybackActive(true);
    expect(calls.single.method, 'setPlaybackActive');
    expect(calls.single.arguments, <String, Object?>{'active': true});

    // Native exit event restores the full HUD.
    await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .handlePlatformMessage(
      hiyoriSystemChannel.name,
      const StandardMethodCodec().encodeMethodCall(
        const MethodCall('onPipModeChanged', <String, Object?>{'isInPip': false}),
      ),
      (ByteData? _) {},
    );
    expect(state.pipMode, isFalse);

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(hiyoriSystemChannel, null);
  });

  testWidgets(
    'portrait to landscape keeps a single keyed player surface',
    (tester) async {
      // Regression: the pre-Phase-7 build mounted one AndroidView per layout
      // branch (portrait even mounted two: the top viewport and the control
      // column), so rotating released the native player — ghost frame plus a
      // 00:00 paused restart. The surface must be one keyed widget, always.
      // setPreferredOrientation talks to the system channel; without a mock the
      // test binding never resolves the call.
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(hiyoriSystemChannel, (call) async => null);
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(hiyoriSystemChannel, null),
      );

      final state = AppState()
        ..mediaUri = 'content://media/episode-01.mp4'
        ..fullscreenPlayer = true;

      await tester.pumpWidget(
        MaterialApp(
          theme: HiyoriTheme.light(),
          // HUD sliders need a Material ancestor (PlayerCard renders its own
          // control stack, not a Scaffold).
          home: Material(
            child: ListenableBuilder(
              listenable: state,
              builder: (context, _) => PlayerCard(
                state: state,
                fullscreen: true,
                surfaceBuilder: (uri) => KeyedSubtree(
                  key: state.playerSurfaceKey,
                  child: Text('surface:$uri', textDirection: TextDirection.ltr),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      Finder surface() => find.text('surface:content://media/episode-01.mp4');
      expect(surface(), findsOneWidget);

      for (final orientation in <String>['portrait', 'landscape', 'portrait']) {
        await state.setPreferredOrientation(orientation);
        await tester.pump();
        // Exactly one live surface in every layout: no duplicate platform view.
        expect(
          surface(),
          findsOneWidget,
          reason: 'duplicate player surface at $orientation',
        );
        expect(
          tester.widget<KeyedSubtree>(find.byKey(state.playerSurfaceKey)).key,
          same(state.playerSurfaceKey),
        );
      }
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
