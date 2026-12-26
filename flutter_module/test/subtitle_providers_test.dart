import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hiyori_flutter/library/library_source.dart';
import 'package:hiyori_flutter/main.dart';
import 'package:hiyori_flutter/subtitles/subtitle_search_sheet.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late AppState state;
  final calls = <MethodCall>[];
  final slow = Completer<Object?>();
  Map<String, Object?> prefs = {};
  Map<String, Object?> file(String title) => {
    'fileName': '$title.srt',
    'entryName': title,
    'source': 'ajatt',
    'url': 'https://example.test/$title.srt',
    'language': 'ja',
  };
  setUp(() {
    calls.clear();
    prefs = {};
    messenger.setMockMethodCallHandler(hiyoriChannel, (call) async {
      calls.add(call);
      final args = call.arguments as Map? ?? {};
      if (call.method == 'getSubtitleSourceSettings') return prefs;
      if (call.method == 'saveSubtitleSourceSettings') {
        return prefs = Map<String, Object?>.from(args);
      }
      if (call.method == 'searchSubtitles') {
        if (args['source'] == 'jimaku') {
          if (args['query'] == 'broken') {
            throw PlatformException(
              code: 'SUBTITLE_TIMEOUT',
              message: 'timeout',
            );
          }
          return slow.future;
        }
        return [
          file(
            args['episode'] == null
                ? args['query'] as String
                : "${args['query']} - ${args['episode']}",
          ),
        ];
      }
      if (call.method == 'downloadSubtitle') {
        return {
          'uri': 'file:///ok.srt',
          'name': 'ok.srt',
          'cues': [
            {'text': '空', 'startMs': 1, 'endMs': 1100},
          ],
        };
      }
      return null;
    });
    state = AppState();
  });
  tearDown(() {
    state.dispose();
    messenger.setMockMethodCallHandler(hiyoriChannel, null);
  });
  test('default search needs no key', () async {
    await state.searchSubtitles('Chitose');
    expect(calls.single.arguments['source'], 'ajatt');
  });
  test('provider progress, isolated errors and superseded responses', () async {
    prefs = {'jimakuApiKeySet': true};
    await state.loadSubtitleSourceSettings();
    await state.searchSubtitles('broken');
    expect(state.subtitleResults.single.fileName, 'broken.srt');
    expect(state.subtitleSearchError, contains('timeout'));
    calls.clear();
    final pending = state.searchSubtitles('old');
    await Future<void>.delayed(Duration.zero);
    expect(calls.where((c) => c.method == 'searchSubtitles'), hasLength(2));
    expect(state.subtitleResults.single.fileName, 'old.srt');
    prefs = {'jimakuEnabled': false};
    await state.loadSubtitleSourceSettings();
    await state.searchSubtitles('fresh');
    slow.complete([file('late')]);
    await pending;
    expect(state.subtitleResults.single.fileName, 'fresh.srt');
    expect(state.subtitleSearchError, isNull);
  });
  test('all sources disabled makes no network calls', () async {
    prefs = {
      'ajattEnabled': false,
      'jimakuEnabled': false,
      'jimakuApiKeySet': true,
    };
    await state.loadSubtitleSourceSettings();
    await state.searchSubtitles('Test');
    expect(calls.where((c) => c.method == 'searchSubtitles'), isEmpty);
    expect(state.subtitleSearchError, contains('Pengaturan'));
  });
  test('download from player links its URI and selected language', () async {
    state.mediaUri = 'content://video/episode2';
    await state.downloadSubtitle(SubtitleHit.fromMap(file('ep2')));
    final args = calls
        .firstWhere((c) => c.method == 'downloadSubtitle')
        .arguments;
    expect(args['videoUri'], state.mediaUri);
    expect(args['language'], 'JAPANESE');
    expect(state.cues.single.text, '空');
  });
  testWidgets('source switches persist without sending a stored key', (
    tester,
  ) async {
    await tester.pumpWidget(
      HiyoriApp.preview(
        child: SingleChildScrollView(child: SubtitleSourcesCard(state: state)),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('subtitle-ajatt-enabled')));
    await tester.pumpAndSettle();
    final save = find.byKey(const Key('subtitle-sources-save'));
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(prefs['ajattEnabled'], false);
    expect(prefs['jimakuApiKey'], '');
  });

  testWidgets(
    'phone search sheet guesses episode, allows correction and attaches to player',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      state.mediaUri = 'content://video/episode2';
      state.sourceTitle = 'Otakudesu.io_CRBN.P2--02_720p.mp4';
      await tester.pumpWidget(
        MaterialApp(navigatorKey: state.navigatorKey, home: const Scaffold()),
      );
      final closing = state.showSubtitleSearchSheet();
      await tester.pumpAndSettle();
      final ep = find.byKey(const Key('subtitle-episode'));
      expect(tester.widget<TextFormField>(ep).initialValue, '2');
      await tester.enterText(ep, '3');
      await tester.enterText(
        find.byKey(const Key('subtitle-search-field')),
        'Chitose',
      );
      await tester.tap(find.byKey(const Key('subtitle-search-submit')));
      await tester.pumpAndSettle();
      expect(
        calls
            .firstWhere((c) => c.method == 'searchSubtitles')
            .arguments['episode'],
        3,
      );
      await tester.tap(find.text('Chitose - 3.srt'));
      await tester.pumpAndSettle();
      expect(state.subtitleUri, 'file:///ok.srt');
      expect(find.byType(SubtitleSearchPanel), findsNothing);
      await closing;
    },
  );
  testWidgets(
    'disabled sources offer import and settings instead of a dead search',
    (tester) async {
      prefs = {'ajattEnabled': false};
      await state.loadSubtitleSourceSettings();
      await tester.pumpWidget(
        MaterialApp(navigatorKey: state.navigatorKey, home: const Scaffold()),
      );
      unawaited(state.showSubtitleSearchSheet());
      await tester.pumpAndSettle();
      expect(find.text('Atur sumber'), findsOneWidget);
      await tester.tap(find.text('Impor lokal'));
      await tester.pumpAndSettle();
      expect(calls.last.method, 'pickSubtitle');
    },
  );

  testWidgets('zip waits for explicit choice before attaching episode two', (
    tester,
  ) async {
    state.mediaUri = 'content://video/a';
    final log = <MethodCall>[];
    messenger.setMockMethodCallHandler(hiyoriChannel, (call) async {
      log.add(call);
      if (call.method == 'downloadSubtitle') {
        return {
          'archiveId': 'pack',
          'choices': ['first.srt', 'second.srt'],
        };
      }
      if (call.method == 'selectSubtitleFile') {
        return {
          'uri': 'file:///second.srt',
          'name': 'second.srt',
          'cues': [
            {'text': '空'},
          ],
        };
      }
      return null;
    });
    await tester.pumpWidget(
      MaterialApp(navigatorKey: state.navigatorKey, home: const Scaffold()),
    );
    final done = state.downloadSubtitle(
      SubtitleHit.fromMap({
        ...file('archive'),
        'fileName': 'set.zip',
        'isArchive': true,
      }),
    );
    await tester.pumpAndSettle();
    expect(state.subtitleUri, isNull);
    expect(find.text('second.srt'), findsOneWidget);
    await tester.tap(find.text('second.srt'));
    await tester.pumpAndSettle();
    expect(await done, isTrue);
    expect(state.subtitleName, 'second.srt');
    expect(
      log
          .firstWhere((c) => c.method == 'selectSubtitleFile')
          .arguments['index'],
      1,
    );
  });
  test(
    'opening a different video clears the previous online track',
    () async {
      state.mediaUri = 'content://old';
      state.subtitleUri = 'file:///old.srt';
      messenger.setMockMethodCallHandler(
        hiyoriChannel,
        (call) async => call.method == 'openSource'
            ? {'uri': 'content://new', 'title': 'Episode 2'}
            : null,
      );
      await state.openSource(
        const LibrarySource(uri: 'content://new', title: 'Episode 2'),
      );
      expect(state.subtitleUri, isNull);
    },
  );

  test(
    'release names keep the series and part without resolution or episode',
    () {
      expect(subtitleTitle('Otakudesu.io_CRBN.P2--02_720p.mp4'), 'CRBN Part 2');
      expect(subtitleTitle('[Group] Dr. Stone - 12 [1080p].mkv'), 'Dr. Stone');
      expect(episodeIn('Dr. Stone S02E03.mkv'), 3);
      expect(episodeIn('Show - 1080p.mkv'), isNull);
    },
  );
  testWidgets('episode two excludes every other episode in a landscape list', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 360);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final directory = SubtitleHit.fromMap({
      ...file('Title'),
      'isDirectory': true,
    });
    final files = [
      for (final i in ['01', '02', '03'])
        SubtitleHit.fromMap(file('Series S2 - $i (1080p)')),
    ];
    await tester.pumpWidget(
      HiyoriApp.preview(
        child: SubtitleSearchPanel(
          phase: SubtitleSearchPhase.results,
          results: [directory],
          expandedUrl: directory.url,
          expandedFiles: files,
          episode: 2,
          onEpisode: (_) {},
          onSearch: (_) {},
          onDownload: (_) {},
          providers: const ['ajatt'],
          error: 'jimaku: timeout',
        ),
      ),
    );
    await tester.pumpAndSettle();
    final a = find.text(files[1].fileName);
    final b = find.text(files[0].fileName);
    await tester.scrollUntilVisible(
      a,
      65,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('EP 2'), findsOneWidget);
    expect(tester.getCenter(a).dy, lessThan(360));
    await tester.drag(find.byType(ListView).last, const Offset(0, -450));
    await tester.pumpAndSettle();
    expect(b, findsNothing);
    expect(find.text(files[2].fileName), findsNothing);
    expect(episodeIn('anime.S01E13.5.srt'), isNull);
    expect(episodeIn('Anime [02] [1080p].ass'), 2);
    expect(episodeIn('Anime 12.srt'), 12);
    expect(episodeIn('Anime - 2025.mkv'), isNull);
  });

  testWidgets(
    'empty portrait transcript opens the search sheet without leaving the player',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      state.mediaUri = 'content://video/a';
      state.sourceTitle = 'Otakudesu.io_CRBN.P2--02_720p.mp4';
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: state.navigatorKey,
          home: Scaffold(
            body: PlayerCard(
              state: state,
              fullscreen: true,
              surfaceBuilder: (_) => const SizedBox.expand(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('portrait-online-subtitles')));
      await tester.pumpAndSettle();
      expect(find.byType(SubtitleSearchPanel), findsOneWidget);
      expect(find.text('CRBN Part 2'), findsOneWidget);
      await tester.tap(find.byTooltip('Tutup'));
      await tester.pumpAndSettle();
      expect(find.byType(PlayerCard), findsOneWidget);
    },
  );
}
