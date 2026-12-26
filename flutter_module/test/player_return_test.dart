import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hiyori_flutter/main.dart';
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
        case 'pickVideo':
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
    await state.openVideo();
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
    expect(system.last.arguments, {'mode': 'landscape'});
  });

  test(
    'Home needs no playback opt-in and explicit PiP needs a player',
    () async {
      expect(await state.enterPipMode(), isFalse);
      expect(system, isEmpty);
      await state.openVideo();
      expect(system.any((c) => c.method == 'enterPipMode'), isFalse);
      expect(await state.enterPipMode(), isTrue);
      await state.setFullscreenPlayer(false);
      expect(state.pipMode, isFalse);
    },
  );

  for (final mode in ['portrait', 'landscape']) {
    testWidgets('lock disappears at 3s but remains recoverable in $mode', (
      tester,
    ) async {
      await state.openVideo();
      await state.setPreferredOrientation(mode);
      await render(tester, player(), landscape: mode == 'landscape');
      final lock = find.byKey(const Key('player-lock'));
      expect(lock.hitTestable(), findsOneWidget);
      await tester.pumpAndSettle();
      await tester.tap(lock);
      await tester.pump();
      final unlock = find.byKey(const Key('player-unlock'));
      expect(unlock, findsOneWidget);
      final spot = tester.getCenter(unlock);
      expect(find.byKey(const Key('surface')), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 2999));
      expect(unlock, findsOneWidget);
      await tester.pump(const Duration(milliseconds: 1));
      expect(unlock, findsNothing);
      await tester.tapAt(const Offset(110, 110));
      await tester.pump();
      expect(unlock, findsNothing);
      expect(lock, findsNothing);
      await tester.tapAt(spot);
      await tester.pump();
      expect(unlock, findsOneWidget);
      expect(tester.getCenter(unlock), spot);
      await tester.tap(unlock);
      await tester.pump();
      expect(lock, findsOneWidget);
      expect(unlock, findsNothing);
      await tester.ensureVisible(lock);
      await tester.pumpAndSettle();
      await tester.tap(lock);
      await tester.pump(const Duration(seconds: 3));
      await state.fullscreenExitHandler!();
      await tester.pump();
      expect(lock, findsOneWidget);
      expect(state.fullscreenPlayer, isTrue);
    });
  }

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
      await state.openVideo();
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
