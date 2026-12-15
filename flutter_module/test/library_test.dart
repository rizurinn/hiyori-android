import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hiyori_flutter/library/library_source.dart';
import 'package:hiyori_flutter/main.dart';
import 'package:hiyori_flutter/theme/hiyori.dart';
import 'package:material_ui/material_ui.dart';

LibrarySource _parsed(Map<Object?, Object?> map) =>
    LibrarySource.fromMap(map) ?? (throw StateError('payload not parsed'));

Map<Object?, Object?> _sourcePayload({
  required String uri,
  required String title,
  String? subtitle,
  int positionMs = 0,
  int durationMs = 0,
  double progress = 0,
  int updatedAt = 0,
}) {
  return <Object?, Object?>{
    'uri': uri,
    'title': title,
    'subtitleName': subtitle,
    'positionMs': positionMs,
    'durationMs': durationMs,
    'progress': progress,
    'hasSubtitle': subtitle != null,
    'updatedAt': updatedAt,
  };
}

final List<Map<Object?, Object?>> _libraryPayload = <Map<Object?, Object?>>[
  _sourcePayload(
    uri: 'content://media/episode-01.mp4',
    title: 'Episode 01',
    subtitle: 'episode-01.ass',
    positionMs: 250000,
    durationMs: 1000000,
    progress: 0.25,
    updatedAt: 1,
  ),
  _sourcePayload(
    uri: 'content://media/episode-02.mp4',
    title: 'Episode 02',
    subtitle: 'episode-02.ass',
    positionMs: 1000000,
    durationMs: 1000000,
    progress: 1,
    updatedAt: 2,
  ),
  _sourcePayload(
    uri: 'content://media/podcast.mp4',
    title: 'Podcast harian',
    positionMs: 0,
    durationMs: 0,
    updatedAt: 3,
  ),
];

Future<AppState> _bootstrappedState(
  WidgetTester tester, {
  List<Map<Object?, Object?>> sources = const <Map<Object?, Object?>>[],
  Map<String, Object?> Function(MethodCall call)? extra,
}) async {
  final AppState state = AppState();
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    hiyoriChannel,
    (MethodCall call) async {
      switch (call.method) {
        case 'bootstrap':
          return <Object?, Object?>{
            'cards': const <Object?>[],
            'sampleCues': const <Object?>[],
            'sources': sources,
          };
        case 'refreshSources':
          return <Object?, Object?>{'sources': sources};
        case 'removeSource':
          return <Object?, Object?>{'sources': const <Object?>[]};
        case 'openSource':
          return <Object?, Object?>{
            'uri': (call.arguments as Map<Object?, Object?>)['uri'],
            'title': 'Episode 01',
            'resumeMs': 250000,
          };
      }
      return extra?.call(call);
    },
  );
  await state.bootstrap();
  return state;
}

Widget _libraryHarness(AppState state) {
  return MaterialApp(
    theme: HiyoriTheme.light(),
    home: MediaQuery(
      data: const MediaQueryData(size: Size(390, 844)),
      child: ListenableBuilder(
        listenable: state,
        builder: (BuildContext context, Widget? child) =>
            Scaffold(body: LibraryPage(state: state)),
      ),
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('LibrarySource parsing', () {
    test('maps a native payload and derives progress when missing', () {
      final LibrarySource source = _parsed(
        _sourcePayload(
          uri: 'content://media/ep-01.mp4',
          title: 'Episode 01',
          subtitle: 'ep-01.ass',
          positionMs: 500,
          durationMs: 1000,
        ),
      );

      expect(source.title, 'Episode 01');
      expect(source.hasSubtitle, isTrue);
      expect(source.progress, 0.5);
      expect(source.isInProgress, isTrue);
      expect(source.isCompleted, isFalse);
    });

    test('falls back to the file name and clamps negative values', () {
      final LibrarySource source = _parsed(<Object?, Object?>{
        'uri': 'content://media/lesson.mp4',
        'title': '   ',
        'positionMs': -20,
        'durationMs': 4000,
        'progress': 2.0,
      });

      expect(source.title, 'lesson.mp4');
      expect(source.positionMs, 0);
      expect(source.progress, 1.0);
      expect(source.isCompleted, isTrue);
    });

    test('drops entries without a uri and keeps the rest in order', () {
      final List<LibrarySource> sources = LibrarySource.listFrom(<Object?>[
        <Object?, Object?>{'title': 'no uri'},
        _sourcePayload(uri: 'a.mp4', title: 'A'),
        'garbage',
      ]);

      expect(sources.map((LibrarySource s) => s.title), <String>['A']);
    });

    test('blank subtitle names count as missing', () {
      final LibrarySource source = _parsed(
        _sourcePayload(uri: 'a.mp4', title: 'A', subtitle: '   '),
      );

      expect(source.hasSubtitle, isFalse);
      expect(source.subtitleLabel, 'Belum ada subtitle');
      expect(source.kindLabel, 'Video');
    });
  });

  group('Library search and filters', () {
    final List<LibrarySource> items = LibrarySource.listFrom(_libraryPayload);

    test('search matches title, subtitle and uri, case insensitive', () {
      expect(LibrarySource.filter(items, query: 'episode 02').length, 1);
      expect(
        LibrarySource.filter(items, query: 'EPISODE-01.ASS').single.title,
        'Episode 01',
      );
      expect(LibrarySource.filter(items, query: 'podcast').length, 1);
      expect(LibrarySource.filter(items, query: '   ').length, 3);
    });

    test('multi token queries must all match', () {
      expect(LibrarySource.filter(items, query: 'episode 02').length, 1);
      expect(LibrarySource.filter(items, query: 'episode podcast').length, 0);
    });

    test('status filters bucket items by progress and subtitles', () {
      expect(
        LibrarySource.filter(items, filter: LibraryFilter.inProgress).single.title,
        'Episode 01',
      );
      expect(
        LibrarySource.filter(items, filter: LibraryFilter.completed).single.title,
        'Episode 02',
      );
      expect(
        LibrarySource.filter(items, filter: LibraryFilter.noSubtitle).single.title,
        'Podcast harian',
      );
    });

    test('search and filter combine', () {
      expect(
        LibrarySource.filter(
          items,
          query: 'episode',
          filter: LibraryFilter.completed,
        ).single.title,
        'Episode 02',
      );
    });

    test('relative timestamps stay readable', () {
      final DateTime now = DateTime(2026, 12, 11, 12);
      final LibrarySource fresh = _parsed(
        _sourcePayload(
          uri: 'a.mp4',
          title: 'A',
          updatedAt: now.millisecondsSinceEpoch - 90 * 1000,
        ),
      );
      final LibrarySource yesterday = _parsed(
        _sourcePayload(
          uri: 'b.mp4',
          title: 'B',
          updatedAt: now.millisecondsSinceEpoch - 26 * 3600 * 1000,
        ),
      );
      final LibrarySource unknown = _parsed(
        _sourcePayload(uri: 'c.mp4', title: 'C'),
      );

      expect(fresh.updatedLabel(now), '1 menit lalu');
      expect(yesterday.updatedLabel(now), '1 hari lalu');
      expect(unknown.updatedLabel(now), 'Belum pernah dibuka');
    });
  });

  group('LibraryPage states', () {
    testWidgets('shows the empty state when nothing is stored', (
      WidgetTester tester,
    ) async {
      final AppState state = await _bootstrappedState(tester);

      await tester.pumpWidget(_libraryHarness(state));
      await tester.pumpAndSettle();

      expect(find.text('Belum ada media'), findsOneWidget);
      expect(find.text('Buka video'), findsOneWidget);
    });

    testWidgets('lists stored media with status and progress', (
      WidgetTester tester,
    ) async {
      final AppState state = await _bootstrappedState(
        tester,
        sources: _libraryPayload,
      );

      await tester.pumpWidget(_libraryHarness(state));
      await tester.pumpAndSettle();

      expect(find.text('Episode 01'), findsOneWidget);
      expect(find.text('Podcast harian'), findsOneWidget);
      expect(find.text('Berjalan'), findsWidgets);
      expect(find.text('Selesai'), findsWidgets);
      expect(find.textContaining('25%'), findsWidgets);
      expect(find.textContaining('Belum ada subtitle'), findsWidgets);
    });

    testWidgets('search narrows the list and empty results offer a reset', (
      WidgetTester tester,
    ) async {
      final AppState state = await _bootstrappedState(
        tester,
        sources: _libraryPayload,
      );

      await tester.pumpWidget(_libraryHarness(state));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'podcast');
      await tester.pumpAndSettle();
      expect(find.text('Podcast harian'), findsOneWidget);
      expect(find.text('Episode 01'), findsNothing);

      await tester.enterText(find.byType(TextField), 'tidak ada');
      await tester.pumpAndSettle();
      expect(find.text('Tidak ada hasil'), findsOneWidget);

      await tester.tap(find.text('Reset filter'));
      await tester.pumpAndSettle();
      expect(find.text('Episode 01'), findsOneWidget);
      expect(find.text('Podcast harian'), findsOneWidget);
    });

    testWidgets('status chip filters to one bucket', (WidgetTester tester) async {
      final AppState state = await _bootstrappedState(
        tester,
        sources: _libraryPayload,
      );

      await tester.pumpWidget(_libraryHarness(state));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Selesai · 1'));
      await tester.pumpAndSettle();

      expect(find.text('Episode 02'), findsOneWidget);
      expect(find.text('Episode 01'), findsNothing);
    });

    testWidgets('opening an item hands the uri to the player', (
      WidgetTester tester,
    ) async {
      final AppState state = await _bootstrappedState(
        tester,
        sources: _libraryPayload,
      );

      await tester.pumpWidget(_libraryHarness(state));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Episode 01'));
      await tester.pumpAndSettle();

      expect(state.mediaUri, 'content://media/episode-01.mp4');
      expect(state.pendingResumeMs, 250000);
      expect(state.destination, Destination.library);
    });

    testWidgets('removing an item asks first, then drops it', (
      WidgetTester tester,
    ) async {
      final AppState state = await _bootstrappedState(
        tester,
        sources: _libraryPayload,
      );

      await tester.pumpWidget(_libraryHarness(state));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Hapus dari library').first);
      await tester.pumpAndSettle();
      expect(find.text('Hapus dari library?'), findsOneWidget);

      await tester.tap(find.text('Hapus'));
      await tester.pumpAndSettle();

      expect(state.sources, isEmpty);
      expect(find.text('Belum ada media'), findsOneWidget);
    });

    testWidgets('openVideo refreshes "Media tersimpan" on the same frame', (
      WidgetTester tester,
    ) async {
      // Native persists the picked video before answering, then returns it — so
      // openVideo must pull the fresh list immediately, with no restart needed.
      final AppState state = await _bootstrappedState(tester);
      expect(state.sources, isEmpty);

      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        hiyoriChannel,
        (MethodCall call) async {
          switch (call.method) {
            case 'pickVideo':
              return <Object?, Object?>{
                'uri': 'content://media/new-episode.mp4',
                'title': 'New Episode',
                'resumeMs': 0,
              };
            case 'refreshSources':
              return <Object?, Object?>{
                'sources': <Map<Object?, Object?>>[
                  _sourcePayload(
                    uri: 'content://media/new-episode.mp4',
                    title: 'New Episode',
                    updatedAt: 9,
                  ),
                ],
              };
          }
          return null;
        },
      );

      // The player state touches the system channel (fullscreen/orientation);
      // without a mock the test binding never resolves the call.
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(hiyoriSystemChannel, (call) async => null);
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(hiyoriSystemChannel, null),
      );

      await tester.pumpWidget(_libraryHarness(state));
      await tester.pump();

      await state.openVideo();
      await tester.pump();
      await tester.pump();

      expect(state.mediaUri, 'content://media/new-episode.mp4');
      expect(state.sources, hasLength(1));
      expect(state.sources.first.title, 'New Episode');
      expect(find.text('New Episode'), findsOneWidget);
      expect(find.text('Belum ada media'), findsNothing);
    });

    testWidgets('shows a retry state when loading failed', (
      WidgetTester tester,
    ) async {
      final AppState state = AppState();
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        hiyoriChannel,
        (MethodCall call) async =>
            throw PlatformException(code: 'IO', message: 'Berkas rusak'),
      );
      await state.bootstrap();

      await tester.pumpWidget(_libraryHarness(state));
      await tester.pumpAndSettle();

      expect(find.text('Library tidak bisa dimuat'), findsOneWidget);
      expect(find.textContaining('Berkas rusak'), findsOneWidget);
      expect(find.text('Coba lagi'), findsOneWidget);
    });
  });

  group('Shell navigation and insets', () {
    Widget shell(AppState state, {MediaQueryData? media}) {
      return MaterialApp(
        theme: HiyoriTheme.light(),
        home: MediaQuery(
          data: media ?? const MediaQueryData(size: Size(390, 844)),
          child: ListenableBuilder(
            listenable: state,
            builder: (BuildContext context, Widget? child) =>
                HiyoriShell(state: state),
          ),
        ),
      );
    }

    testWidgets('destinations switch pages with a screen transition', (
      WidgetTester tester,
    ) async {
      final AppState state = await _bootstrappedState(
        tester,
        sources: _libraryPayload,
      );

      await tester.pumpWidget(shell(state));
      await tester.pumpAndSettle();

      final AnimatedSwitcher switcher = tester.widget<AnimatedSwitcher>(
        find.byType(AnimatedSwitcher).first,
      );
      expect(switcher.duration, HiyoriMotion.screen);

      await tester.tap(find.text('Library'));
      await tester.pumpAndSettle();

      expect(find.text('Media tersimpan'), findsOneWidget);
      expect(state.destination, Destination.library);
    });

    testWidgets('reduced motion switches pages instantly', (
      WidgetTester tester,
    ) async {
      final AppState state = await _bootstrappedState(tester);

      await tester.pumpWidget(
        shell(
          state,
          media: const MediaQueryData(
            size: Size(390, 844),
            disableAnimations: true,
          ),
        ),
      );
      await tester.pumpAndSettle();

      final AnimatedSwitcher switcher = tester.widget<AnimatedSwitcher>(
        find.byType(AnimatedSwitcher).first,
      );
      expect(switcher.duration, Duration.zero);
    });

    testWidgets('body clears the status bar and nav bar', (
      WidgetTester tester,
    ) async {
      final AppState state = await _bootstrappedState(tester);

      await tester.pumpWidget(
        shell(
          state,
          media: const MediaQueryData(
            size: Size(390, 844),
            viewPadding: EdgeInsets.only(top: 44, bottom: 34),
            padding: EdgeInsets.only(top: 44, bottom: 34),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final Rect header = tester.getRect(find.text('HIYORI'));
      expect(header.top, greaterThanOrEqualTo(44));

      final Rect navigation = tester.getRect(find.byType(NavigationBar));
      expect(navigation.bottom, lessThanOrEqualTo(844 - 34 + 0.5));
      expect(navigation.height, greaterThan(0));
    });

    testWidgets('keyboard inset keeps the search field reachable', (
      WidgetTester tester,
    ) async {
      final AppState state = await _bootstrappedState(
        tester,
        sources: _libraryPayload,
      );

      await tester.pumpWidget(
        shell(
          state,
          media: const MediaQueryData(
            size: Size(390, 844),
            viewInsets: EdgeInsets.only(bottom: 320),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Library'));
      await tester.pumpAndSettle();

      final Rect field = tester.getRect(find.byType(TextField));
      expect(field.top, greaterThanOrEqualTo(0));
      expect(field.bottom, lessThan(844 - 320));
      expect(tester.takeException(), isNull);
    });
  });
}
