import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hiyori_flutter/library/library_source.dart';
import 'package:hiyori_flutter/main.dart';
import 'package:hiyori_flutter/subtitles/subtitle_search_sheet.dart';
import 'package:hiyori_flutter/theme/hiyori_theme.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const video = {'uri': 'content://videos/12', 'title': '12.mp4'};
  final calls = <String>[];
  final system = <MethodCall>[];
  late AppState state;
  setUp(() {
    calls.clear();
    system.clear();
    messenger.setMockMethodCallHandler(hiyoriChannel, (call) async {
      calls.add(call.method);
      switch (call.method) {
        case 'bootstrap':
        case 'refreshSources':
          return {
            'sources': [video],
          };
        case 'openSource':
          return video;
        case 'dictionaries':
          return [];
      }
      return null;
    });
    messenger.setMockMethodCallHandler(hiyoriSystemChannel, (call) async {
      system.add(call);
      return call.method == 'enterPipMode' ? true : null;
    });
    state = AppState();
  });
  tearDown(() {
    state.dispose();
    messenger.setMockMethodCallHandler(hiyoriChannel, null);
    messenger.setMockMethodCallHandler(hiyoriSystemChannel, null);
  });

  Future<void> render(
    WidgetTester tester,
    Widget body, {
    bool landscape = false,
  }) async {
    tester.view.physicalSize = landscape
        ? const Size(800, 360)
        : const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: HiyoriTheme.dark(),
        home: Scaffold(body: body),
      ),
    );
    await tester.pump();
  }

  Widget player() => PlayerCard(
    state: state,
    fullscreen: true,
    surfaceBuilder: (_) =>
        const ColoredBox(key: Key('surface'), color: Colors.blue),
  );

  testWidgets('empty settings editors load once even after scrolling back', (
    tester,
  ) async {
    await render(tester, SettingsPage(state: state));
    // Nothing loads until its group is opened.
    expect(calls.where((name) => name == 'aiProfiles'), isEmpty);
    for (final group in ['AnkiDroid', 'Terjemahan AI', 'Kamus', 'Pemutar dan subtitle']) {
      await tester.tap(find.byKey(Key('settings-group-$group')));
      await tester.pumpAndSettle();
    }
    final scroll = tester
        .state<ScrollableState>(
          find
              .descendant(
                of: find.byKey(const Key('settings-list')),
                matching: find.byType(Scrollable),
              )
              .first,
        )
        .position;
    for (final forward in [true, false, true]) {
      for (var i = 0; i < 35; i++) {
        scroll.jumpTo(
          (scroll.pixels + (forward ? 420 : -420)).clamp(
            0,
            scroll.maxScrollExtent,
          ),
        );
        await tester.pumpAndSettle();
        if (forward ? scroll.extentAfter == 0 : scroll.extentBefore == 0) break;
      }
    }
    for (final method in [
      'dictionaries',
      'ankiDecks',
      'aiProfiles',
      'getSubtitleSourceSettings',
    ]) {
      expect(
        calls.where((name) => name == method),
        hasLength(1),
        reason: method,
      );
    }
  });

  testWidgets('picker then Library reopen keeps video above transcript', (
    tester,
  ) async {
    await state.openSource(LibrarySource.fromMap(video)!);
    await state.setFullscreenPlayer(false);
    expect(system.last.arguments, {'mode': 'auto'});
    await state.openSource(state.sources.single);
    await render(tester, player());
    final viewport = find.byKey(const Key('portrait-video-viewport'));
    expect(viewport, findsOneWidget);
    expect(tester.getTopLeft(viewport).dy, 0);
    expect(
      tester.getBottomLeft(viewport).dy,
      lessThan(
        tester.getTopLeft(find.byKey(const Key('portrait-transcript-feed'))).dy,
      ),
    );
    expect(system.last.arguments, {'mode': 'portrait'});
    await state.setPreferredOrientation('landscape');
    await state.setFullscreenPlayer(false);
    await state.setFullscreenPlayer(true);
    expect(system.last.arguments, {'mode': 'portrait'});
    expect(state.playerOrientation, 'portrait');
  });

  test('a player hands its position only to the same video', () async {
    await state.openSource(LibrarySource.fromMap(video)!);
    state.capturePlayerHandoff(const PlayerSnapshot(positionMs: 1254000));
    expect(state.takePlayerHandoff()?.positionMs, 1254000);
    state.capturePlayerHandoff(const PlayerSnapshot(positionMs: 1254000));
    state.mediaUri = 'content://videos/13';
    expect(state.takePlayerHandoff(), isNull);
  });

  testWidgets('subtitle search from Library stays in Library', (tester) async {
    await state.bootstrap();
    state.mediaUri = 'content://videos/99';
    final other = state.sources.single;
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: state.navigatorKey,
        theme: HiyoriTheme.dark(),
        home: Scaffold(body: LibraryPage(state: state)),
      ),
    );
    await tester.pumpAndSettle();
    calls.clear();
    await tester.tap(find.byTooltip('Menu video').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cari subtitle online'));
    await tester.pumpAndSettle();
    expect(find.byType(SubtitleSearchPanel), findsOneWidget);
    expect(state.subtitleSearchQuery, '12');
    expect(calls, isNot(contains('openSource')));
    expect(state.fullscreenPlayer, isFalse);
    expect(state.mediaUri, 'content://videos/99');

    // The file goes to the entry that asked and leaves the loaded video alone.
    final linked = <Object?>[];
    messenger.setMockMethodCallHandler(hiyoriChannel, (call) async {
      if (call.method == 'refreshSources') return {'sources': [video]};
      if (call.method != 'downloadSubtitle') return null;
      linked.add((call.arguments as Map)['videoUri']);
      return {
        'uri': 'file:///x.srt',
        'name': 'x.srt',
        'cues': [
          {'startMs': 0, 'endMs': 900, 'text': '一'},
        ],
      };
    });
    final ok = await state.downloadSubtitle(
      SubtitleHit.fromMap(const {'title': 'x', 'url': 'https://x/x.srt'}),
      linkTo: other,
    );
    expect(ok, isTrue);
    expect(linked, [other.uri]);
    expect(state.cues, isEmpty);
    expect(state.notice, 'Subtitle terpasang · 1 baris');
    state.navigatorKey.currentState!.pop();
    await tester.pumpAndSettle();
  });

  test(
    'Home needs no playback opt-in and explicit PiP needs a player',
    () async {
      expect(await state.enterPipMode(), isFalse);
      expect(system, isEmpty);
      await state.openSource(LibrarySource.fromMap(video)!);
      expect(system.any((c) => c.method == 'enterPipMode'), isFalse);
      expect(await state.enterPipMode(), isTrue);
      await state.setFullscreenPlayer(false);
      expect(state.pipMode, isFalse);
    },
  );

  testWidgets('brief landscape messages do not queue or span the screen', (
    tester,
  ) async {
    await state.bootstrap();
    await render(tester, HiyoriShell(state: state), landscape: true);
    state.showNotice('Lama');
    await tester.pumpAndSettle();
    state.showNotice('Lanjut 00:45');
    await tester.pumpAndSettle();
    expect(find.text('Lama'), findsNothing);
    expect(find.text('Lanjut 00:45'), findsOneWidget);
    final bar = tester.widget<SnackBar>(find.byType(SnackBar));
    expect(bar.width, lessThanOrEqualTo(360));
    expect(bar.duration, lessThanOrEqualTo(const Duration(seconds: 2)));
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(find.byType(SnackBar), findsNothing);
  });

  test(
    'relaunch loads saved source and opening it uses a short notice',
    () async {
      await state.openSource(LibrarySource.fromMap(video)!);
      final saved = state.mediaUri;
      state.dispose();
      state = AppState();
      await state.bootstrap();
      expect(state.sources.single.uri, saved);
      await state.openSource(state.sources.single);
      expect(state.mediaUri, saved);
      expect(state.notice, 'Video dimuat.');
    },
  );
}
