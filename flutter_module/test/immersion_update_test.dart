import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:hiyori_flutter/main.dart';
import 'package:hiyori_flutter/theme/hiyori_theme.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late AppState state;
  late Completer<Object?> answer;
  int count = 0;
  setUp(() {
    state = AppState();
    count = 0;
    messenger.setMockMethodCallHandler(hiyoriChannel, (call) async {
      switch (call.method) {
        case 'aiProfiles':
          return {
            'profiles': [
              {
                'id': 'one',
                'provider': 'openai',
                'name': 'Router',
                'model': 'dp-free',
                'apiKeySet': true,
                'baseUrl': 'https://example.test/v1',
              },
            ],
          };
        case 'testAiProfile':
          count++;
          return answer.future;
        case 'tokenize':
          return [
            {
              'surface': '映画',
              'reading': 'えいが',
              'ruby': [
                {'text': '映画', 'reading': 'えいが'},
              ],
              'startOffset': 0,
              'endOffset': 2,
              'partOfSpeech': 'noun',
            },
          ];
        case 'explainSentence':
          return {'translation': 'Film', 'grammar': []};
      }
      return null;
    });
    messenger.setMockMethodCallHandler(
      hiyoriSystemChannel,
      (call) async => null,
    );
  });
  tearDown(() {
    state.dispose();
    messenger.setMockMethodCallHandler(hiyoriChannel, null);
    messenger.setMockMethodCallHandler(hiyoriSystemChannel, null);
  });
  Future<void> pump(WidgetTester t, Widget body) async {
    t.view.physicalSize = state.playerOrientation == 'landscape'
        ? const Size(800, 360)
        : const Size(360, 800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        theme: HiyoriTheme.dark(),
        home: Scaffold(body: body),
      ),
    );
    await t.pumpAndSettle();
  }

  for (final edit in [false, true]) {
    testWidgets('AI test locks controls until completion editor=$edit', (
      t,
    ) async {
      answer = Completer<Object?>();
      await pump(t, SingleChildScrollView(child: AiSettingsCard(state: state)));
      if (edit) {
        await t.tap(find.byKey(const Key('ai-edit-0')));
        await t.pumpAndSettle();
      }
      final tap = find.byKey(Key(edit ? 'ai-editor-test' : 'ai-test-0'));
      await t.tap(tap);
      await t.pump();
      await t.pump(const Duration(milliseconds: 270));
      expect(find.byKey(const Key('ai-test-loading')), findsOneWidget);
      await t.binding.handlePopRoute();
      await t.pump();
      expect(find.byKey(const Key('ai-test-loading')), findsOneWidget);
      expect(count, 1);
      answer.complete({
        'ok': false,
        'httpStatus': 405,
        'error': 'Metode ditolak',
        'latencyMs': 110,
      });
      await t.pumpAndSettle();
      expect(find.byKey(const Key('ai-test-loading')), findsNothing);
      expect(find.textContaining('HTTP 405'), findsOneWidget);
      await t.tap(find.text('OK'));
      await t.pumpAndSettle();
      if (edit) {
        expect(find.byKey(const Key('ai-platform-editor')), findsOneWidget);
      }
    });
  }

  Future<void> editEndpoint(WidgetTester t, String url) async {
    await t.tap(find.byKey(const Key('ai-edit-0')));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('ai-endpoint')), url);
    await t.tap(find.byKey(const Key('ai-editor-save')));
    await t.pumpAndSettle();
  }

  testWidgets('changed endpoint cannot save with the previous key', (t) async {
    await pump(t, SingleChildScrollView(child: AiSettingsCard(state: state)));
    await editEndpoint(t, 'https://other.test/v1');
    expect(find.byKey(const Key('ai-platform-editor')), findsOneWidget);
    expect(find.textContaining('Isi API key'), findsOneWidget);
    await t.enterText(
      find.byKey(const Key('ai-endpoint')),
      'https://example.test/v1/',
    );
    await t.tap(find.byKey(const Key('ai-editor-save')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('ai-platform-editor')), findsNothing);
  });

  testWidgets('failed AI save does not confirm success', (t) async {
    await pump(t, SingleChildScrollView(child: AiSettingsCard(state: state)));
    await t.tap(find.byKey(const Key('ai-save')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('ai-save-confirm')), findsNothing);
    expect(find.byKey(const Key('ai-save-error')), findsOneWidget);
  });

  Widget player() => PlayerCard(
    state: state,
    fullscreen: true,
    surfaceBuilder: (_) =>
        const ColoredBox(key: Key('video-test'), color: Colors.black),
  );
  void prepare(String ext) {
    state.mediaUri = 'content://video';
    state.subtitleUri = 'file:///abc/test.$ext';
    state.subtitleName = 'c43e26b2_Anime.$ext';
    state.cues = [
      const SubtitleCue(index: 0, startMs: 1000, endMs: 3000, text: '映画'),
    ];
    state.positionNotifier.value = 1200;
    state.updateCueForPosition(1200);
  }

  for (final mode in ['portrait', 'landscape']) {
    for (final ext in ['srt', 'ass']) {
      testWidgets(
        '$mode $ext renders independently of Media3, Off and reselect work',
        (t) async {
          prepare(ext);
          state.playerOrientation = mode;
          // Portrait reads from the transcript; only landscape draws over the video.
          final overlay = mode == 'portrait' ? findsNothing : findsOneWidget;
          await pump(t, player());
          expect(find.byKey(const Key('subtitle-cue-stack')), overlay);
          expect(find.byIcon(Icons.aspect_ratio), findsNothing);
          final tracks = find.byTooltip('Subtitle tracks');
          await t.tap(tracks);
          await t.pumpAndSettle();
          expect(find.text('Anime.$ext'), findsOneWidget);
          expect(find.text('Belum ada track subtitle'), findsNothing);
          await t.tap(find.text('Off'));
          await t.pumpAndSettle();
          expect(find.byKey(const Key('subtitle-cue-stack')), findsNothing);
          await t.tap(tracks);
          await t.pumpAndSettle();
          await t.ensureVisible(find.text('Anime.$ext'));
          await t.pumpAndSettle();
          await t.tap(find.text('Anime.$ext'));
          await t.pumpAndSettle();
          expect(find.byKey(const Key('subtitle-cue-stack')), overlay);
          expect(find.byKey(const Key('video-test')), findsOneWidget);
        },
      );
    }
  }
  testWidgets('combined readings, row translation and bottom transport', (
    t,
  ) async {
    prepare('srt');
    state.cueTranslations[0] = 'Film';
    await pump(t, player());
    final row = find.byKey(const Key('transcript-row-0'));
    for (final s in ['映画', 'えいが', 'eiga', 'Film']) {
      expect(
        find.descendant(of: row, matching: find.text(s)),
        findsWidgets,
        reason: s,
      );
    }
    expect(
      t.getTopLeft(find.byTooltip('Subtitle tracks')).dy,
      greaterThan(
        t.getBottomLeft(find.byKey(const Key('portrait-transcript-feed'))).dy,
      ),
    );
  });
  testWidgets('late seek tracks variable rows and respects offset on tap', (
    t,
  ) async {
    state.cues = List.generate(
      2000,
      (i) => SubtitleCue(
        index: i,
        startMs: i * 2000,
        endMs: i * 2000 + 1600,
        text: '映画',
      ),
    );
    state.subtitleOffsetMs = 350;
    int? sought;
    await pump(
      t,
      PortraitTranscriptFeed(state: state, onSeek: (pos) => sought = pos),
    );
    for (final index in [1503, 48, 1999, 0, 912]) {
      state.updateCueForPosition(index * 2000 + 500);
      await t.pump();
      await t.pumpAndSettle();
      final badge = find.byKey(Key('transcript-time-$index'));
      expect(badge.hitTestable(), findsOneWidget, reason: 'seek to $index');
      await t.tap(badge);
      expect(sought, index * 2000 + 350);
    }
  });
  test(
    'duplicate sentence translation belongs to the active occurrence',
    () async {
      prepare('srt');
      state.cues.add(
        const SubtitleCue(index: 1, startMs: 4000, endMs: 5000, text: '映画'),
      );
      state.updateCueForPosition(4200);
      await state.explainSentence(sentence: '映画');
      expect(state.translationForCue(1), 'Film');
      expect(state.translationForCue(0), isNull);
    },
  );

  test('long kana vowels and overlapping cues are preserved', () {
    expect(kanaToRomaji('アーニャ'), 'aanya');
    expect(
      findActiveCueIndex([
        const SubtitleCue(index: 0, startMs: 100, endMs: 4000, text: 'A'),
        const SubtitleCue(index: 1, startMs: 800, endMs: 2000, text: 'B'),
      ], 2200),
      0,
    );
  });
  testWidgets('typing or clearing the episode filters AJATT immediately', (
    t,
  ) async {
    state.mediaUri = 'content://video';
    state.sourceTitle = 'Title';
    messenger.setMockMethodCallHandler(hiyoriChannel, (call) async {
      if (call.method == 'searchSubtitles') {
        return [
          {
            'fileName': 'Title',
            'source': 'ajatt',
            'url': 'dir',
            'isDirectory': true,
          },
        ];
      }
      if (call.method == 'subtitleFiles') {
        return [
          for (final i in ['01', '02', '11'])
            {
              'source': 'ajatt',
              'fileName': 'Title S2 - $i (AT-X TV 1080p).ass',
              'url': 'ep$i',
            },
        ];
      }
      return null;
    });
    await t.pumpWidget(
      MaterialApp(navigatorKey: state.navigatorKey, home: const Scaffold()),
    );
    unawaited(state.showSubtitleSearchSheet());
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('subtitle-search-submit')));
    await t.pumpAndSettle();
    await t.tap(find.text('Title').last);
    await t.pumpAndSettle();
    final field = find.byKey(const Key('subtitle-episode'));
    await t.enterText(field, '1');
    await t.pumpAndSettle();
    expect(find.textContaining(' - 01 '), findsOneWidget);
    expect(find.textContaining(' - 02 '), findsNothing);
    expect(find.textContaining(' - 11 '), findsNothing);
    await t.enterText(field, '');
    await t.pumpAndSettle();
    expect(find.textContaining(' - 02 '), findsOneWidget);
    await t.enterText(field, '99');
    await t.pumpAndSettle();
    expect(find.textContaining('Episode tidak ditemukan'), findsOneWidget);
  });

  test('overlapping short cue does not lose the correct translation when offset changes', () async {
    prepare('ass');
    state.cues.add(
      const SubtitleCue(index: 1, startMs: 3000, endMs: 4100, text: '行く'),
    );
    state.positionNotifier.value = 3200;
    state.updateCueForPosition(3200);
    await state.setSubtitleOffset(450);
    expect(state.activeCueNotifier.value, 0);
    expect(state.currentCueIndex, 0);
  });
  testWidgets(
    'a late translation follows the requested line rather than the next one',
    (t) async {
      prepare('srt');
      state.cues.add(
        const SubtitleCue(index: 1, startMs: 3000, endMs: 4100, text: '映画'),
      );
      final pending = Completer<Object?>();
      messenger.setMockMethodCallHandler(
        hiyoriChannel,
        (call) async =>
            call.method == 'explainSentence' ? pending.future : null,
      );
      await pump(t, player());
      await t.tap(find.byKey(const Key('translate-cue-0')));
      await t.pump();
      state.positionNotifier.value = 3200;
      state.updateCueForPosition(3200);
      pending.complete({'translation': 'Film', 'grammar': []});
      await t.pumpAndSettle();
      expect(state.translationForCue(0), 'Film');
      expect(state.translationForCue(1), isNull);
    },
  );
}
