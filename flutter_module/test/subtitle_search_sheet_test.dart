import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hiyori_flutter/main.dart' show HiyoriApp;
import 'package:hiyori_flutter/subtitles/subtitle_search_sheet.dart';

SubtitleHit _hit({
  String source = 'jimaku',
  String fileName = 'ep1.ass',
  bool isArchive = false,
  bool isDirectory = false,
}) {
  return SubtitleHit(
    source: source,
    entryName: 'Spy x Family',
    fileName: fileName,
    url: 'https://example.test/$fileName',
    isArchive: isArchive,
    isDirectory: isDirectory,
    language: 'ja',
  );
}

Widget _host(Widget child) => HiyoriApp.preview(child: child);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    // The panel is stateless and makes no native calls itself; silence any
    // channel traffic so tests never hang on the platform side.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(MethodChannel('dev.rizurinn.hiyori/app'), (
          call,
        ) async {
          return null;
        });
  });

  Future<void> pumpPanel(
    WidgetTester tester,
    SubtitleSearchPhase phase, {
    List<SubtitleHit> results = const <SubtitleHit>[],
    String? error,
    ValueChanged<String>? onSearch,
    ValueChanged<SubtitleHit>? onDownload,
    ValueChanged<SubtitleHit>? onLoadFiles,
    bool jimakuKeyMissing = false,
  }) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      _host(
        SubtitleSearchPanel(
          phase: phase,
          results: results,
          error: error,
          onSearch: onSearch ?? (_) {},
          onDownload: onDownload ?? (_) {},
          onLoadFiles: onLoadFiles,
          jimakuKeyMissing: jimakuKeyMissing,
        ),
      ),
    );
  }

  testWidgets('blank Jimaku key shows a non-blocking hint banner', (
    tester,
  ) async {
    await pumpPanel(
      tester,
      SubtitleSearchPhase.results,
      results: <SubtitleHit>[_hit(source: 'ajatt')],
      jimakuKeyMissing: true,
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('subtitle-jimaku-hint')), findsOneWidget);
    expect(find.textContaining('Jimaku API key belum diatur'), findsOneWidget);
    // AJATT results still render below the hint.
    expect(find.text('ajatt'), findsOneWidget);
  });

  testWidgets('no hint banner when a Jimaku key is configured', (tester) async {
    await pumpPanel(tester, SubtitleSearchPhase.idle);
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('subtitle-jimaku-hint')), findsNothing);
  });

  testWidgets('idle phase explains what the search does', (tester) async {
    await pumpPanel(tester, SubtitleSearchPhase.idle);
    await tester.pumpAndSettle();

    expect(find.text('Cari subtitle online'), findsOneWidget);
    expect(find.text('Cari berdasarkan judul anime'), findsOneWidget);
    expect(find.text('jimaku'), findsNothing);
  });

  testWidgets('submits the typed query from the field and the button', (
    tester,
  ) async {
    final List<String> queries = <String>[];
    await pumpPanel(tester, SubtitleSearchPhase.idle, onSearch: queries.add);
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const Key('subtitle-search-field')),
      'すずめの戸締まり',
    );
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(queries, <String>['すずめの戸締まり']);

    await tester.enterText(
      find.byKey(const Key('subtitle-search-field')),
      'Frieren',
    );
    await tester.tap(find.byKey(const Key('subtitle-search-submit')));
    await tester.pumpAndSettle();
    expect(queries.last, 'Frieren');
  });

  testWidgets('loading phase shows a spinner instead of results', (
    tester,
  ) async {
    await pumpPanel(tester, SubtitleSearchPhase.loading);
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });

  testWidgets('empty phase offers a next step', (tester) async {
    await pumpPanel(tester, SubtitleSearchPhase.empty);
    await tester.pumpAndSettle();

    expect(find.text('Tidak ada hasil'), findsOneWidget);
    expect(
      find.text('Coba judul Jepang atau romaji lain, lalu cari lagi.'),
      findsOneWidget,
    );
  });

  testWidgets('error phase shows the offline hint and the native error code', (
    tester,
  ) async {
    await pumpPanel(
      tester,
      SubtitleSearchPhase.error,
      error: 'SUBTITLE_TIMEOUT',
    );
    await tester.pumpAndSettle();

    expect(find.text('Pencarian gagal'), findsOneWidget);
    expect(
      find.text('Periksa koneksi internet lalu coba lagi.'),
      findsOneWidget,
    );
    expect(find.textContaining('SUBTITLE_TIMEOUT'), findsOneWidget);
  });

  testWidgets('results render badges and attach on one tap', (tester) async {
    SubtitleHit? attached;
    final SubtitleHit hit = _hit();
    await pumpPanel(
      tester,
      SubtitleSearchPhase.results,
      results: <SubtitleHit>[hit],
      onDownload: (SubtitleHit value) => attached = value,
    );
    await tester.pumpAndSettle();

    expect(find.text('ep1.ass'), findsOneWidget);
    expect(find.text('jimaku'), findsOneWidget);
    expect(find.text('ASS'), findsOneWidget);
    expect(find.text('JA'), findsOneWidget);

    await tester.tap(find.byKey(Key('subtitle-attach-${hit.fileName}')));
    await tester.pumpAndSettle();
    expect(attached, same(hit));
  });

  testWidgets('AJATT titles expand through onLoadFiles', (
    tester,
  ) async {
    SubtitleHit? requested;
    final SubtitleHit directory = _hit(
      source: 'ajatt',
      fileName: 'Spy x Family',
      isDirectory: true,
    );
    await pumpPanel(
      tester,
      SubtitleSearchPhase.results,
      results: <SubtitleHit>[directory],
      onLoadFiles: (SubtitleHit hit) => requested = hit,
    );
    await tester.pumpAndSettle();

    // A directory tile opens its file list instead of attaching immediately.
    expect(
      find.byKey(Key('subtitle-attach-${directory.fileName}')),
      findsNothing,
    );
    await tester.tap(find.text('Spy x Family').first);
    await tester.pumpAndSettle();
    expect(requested, same(directory));
  });

  testWidgets(
    'a file inside a dotted title sends its own URL, including episode 14',
    (tester) async {
      SubtitleHit? chosen;
      final directory = _hit(
        source: 'ajatt',
        fileName: 'Dr. Stone',
        isDirectory: true,
      );
      final files = List.generate(
        16,
        (i) => _hit(source: 'ajatt', fileName: 'episode${i + 1}.srt'),
      );
      await tester.pumpWidget(
        _host(
          SubtitleSearchPanel(
            phase: SubtitleSearchPhase.results,
            results: [directory],
            expandedUrl: directory.url,
            expandedFiles: files,
            onSearch: (_) {},
            onLoadFiles: (_) {},
            onDownload: (v) => chosen = v,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('episode1.srt'));
      expect(chosen?.url, files.first.url);
      await tester.scrollUntilVisible(
        find.text('episode14.srt'),
        250,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(find.text('episode14.srt'));
      expect(chosen?.url, files[13].url);
    },
  );
}
