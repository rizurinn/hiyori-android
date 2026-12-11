import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hiyori_flutter/main.dart';
import 'package:hiyori_flutter/theme/hiyori_theme.dart';
import 'package:material_ui/material_ui.dart';

/// Guards the Milestone 5 budgets: a 2 000-cue track must stay windowed, the
/// tokenizer must not be asked for the same sentence twice, and a slow
/// dictionary lookup must never overwrite a newer selection.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late List<MethodCall> calls;

  setUp(() {
    calls = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(hiyoriChannel, (call) async {
      calls.add(call);
      switch (call.method) {
        case 'bootstrap':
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
          };
        case 'lookup':
          final Map<Object?, Object?> args =
              call.arguments as Map<Object?, Object?>;
          final String surface = args['surface'] as String;
          if (surface == '遅い') {
            await Future<void>.delayed(const Duration(milliseconds: 60));
          }
          return <String, Object?>{
            'surface': surface,
            'reading': 'かな',
            'baseForm': surface,
            'entries': <Object?>[],
            'pitchAccent': <Object?>[],
          };
        case 'tokenize':
          final Map<Object?, Object?> args =
              call.arguments as Map<Object?, Object?>;
          final String text = args['text'] as String;
          return <Object?>[
            <String, Object?>{'surface': text, 'reading': text},
          ];
      }
      return null;
    });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(hiyoriChannel, null);
  });

  test('latest dictionary tap wins over a slower earlier one', () async {
    final AppState state = AppState()..bootstrap();
    await Future<void>.delayed(Duration.zero);

    final Future<void> slow = state.lookup(const WordToken(surface: '遅い'));
    await Future<void>.delayed(const Duration(milliseconds: 5));
    final Future<void> fast = state.lookup(const WordToken(surface: '早い'));
    await Future.wait(<Future<void>>[slow, fast]);

    expect(state.selectedLookup?.surface, '早い');
    expect(state.lookupLoading, isFalse);
    state.dispose();
  });

  test('tokenizer reuses cached sentences and their in-flight request',
      () async {
    final AppState state = AppState();

    final List<List<WordToken>> results = await Future.wait(<Future<List<WordToken>>>[
      state.tokenize('今日はいい天気ですね。'),
      state.tokenize('今日はいい天気ですね。'),
    ]);
    await state.tokenize('今日はいい天気ですね。');

    expect(results.first.single.surface, '今日はいい天気ですね。');
    expect(results.first, same(results.last));
    expect(
      calls.where((MethodCall call) => call.method == 'tokenize').length,
      1,
    );
    state.dispose();
  });

  test('tokenizer cache stays bounded', () async {
    final AppState state = AppState();

    for (var i = 0; i < AppState.tokenCacheLimit + 20; i++) {
      await state.tokenize('行$i');
    }
    final int before = calls
        .where((MethodCall call) => call.method == 'tokenize')
        .length;
    await state.tokenize('行0');
    final int after = calls
        .where((MethodCall call) => call.method == 'tokenize')
        .length;

    expect(before, AppState.tokenCacheLimit + 20);
    expect(after, before + 1, reason: 'the oldest entry should be evicted');
    state.dispose();
  });

  testWidgets('a 2 000-cue transcript stays windowed while scrolling', (
    WidgetTester tester,
  ) async {
    final AppState state = AppState()
      ..cues = List<SubtitleCue>.generate(
        2_000,
        (int i) => SubtitleCue(
          index: i + 1,
          startMs: i * 2_000,
          endMs: i * 2_000 + 1_800,
          text: '第${i + 1}番目の字幕です。',
        ),
        growable: false,
      );

    await tester.pumpWidget(
      MaterialApp(
        theme: HiyoriTheme.light(),
        home: Scaffold(
          body: SingleChildScrollView(child: CueTools(state: state)),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(ListView), findsOneWidget);
    expect(
      tester.widgetList(find.byType(ListTile)).length,
      lessThan(40),
      reason: 'only the visible window should be built for 2 000 cues',
    );

    await tester.dragUntilVisible(
      find.text('第2000番目の字幕です。'),
      find.byType(ListView),
      const Offset(0, -5_000),
      maxIteration: 120,
    );
    await tester.pumpAndSettle();
    expect(find.text('第2000番目の字幕です。'), findsOneWidget);

    state.activeCueNotifier.value = 1_999;
    await tester.pump();
    final ListTile last = tester.widget<ListTile>(
      find.ancestor(
        of: find.text('第2000番目の字幕です。'),
        matching: find.byType(ListTile),
      ),
    );
    expect(last.selected, isTrue);

    await tester.enterText(find.byType(TextField), '第2000');
    await tester.pumpAndSettle();
    expect(find.byType(ListTile), findsOneWidget);
    expect(find.text('第1番目の字幕です。'), findsNothing);

    state.dispose();
  });

  testWidgets('a track with no cues shows an empty state instead of a blank box',
      (WidgetTester tester) async {
    final AppState state = AppState();

    await tester.pumpWidget(
      MaterialApp(
        theme: HiyoriTheme.light(),
        home: Scaffold(
          body: SingleChildScrollView(child: CueTools(state: state)),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('Belum ada subtitle'), findsOneWidget);
    state.dispose();
  });
}
