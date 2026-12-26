import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hiyori_flutter/main.dart';
import 'package:hiyori_flutter/player/player_hud.dart';
import 'package:hiyori_flutter/theme/hiyori.dart';
import 'package:hiyori_flutter/vocabulary/vocabulary_models.dart';
import 'package:material_ui/material_ui.dart';

/// Floating landscape controls and the subtitle language, place and blur choices.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late AppState state;
  late List<MethodCall> calls;

  setUp(() {
    calls = [];
    messenger.setMockMethodCallHandler(hiyoriChannel, (call) async {
      calls.add(call);
      return null;
    });
    messenger.setMockMethodCallHandler(hiyoriSystemChannel, (_) async => null);
    state = AppState()
      ..mediaUri = 'content://video'
      ..sourceTitle = 'Otakudesu.io_CRBN.P2--02_720p.mp4'
      ..subtitleUri = 'file:///a.ass'
      ..playerOrientation = 'landscape'
      ..cues = [
        const SubtitleCue(index: 0, startMs: 0, endMs: 9000, text: '本気だ'),
      ];
    state.cueTranslations[0] = 'Aku serius';
  });
  tearDown(() {
    messenger.setMockMethodCallHandler(hiyoriChannel, null);
    messenger.setMockMethodCallHandler(hiyoriSystemChannel, null);
  });

  Future<void> pump(
    WidgetTester t, {
    Size size = const Size(800, 360),
    Widget surface = const SizedBox.expand(key: Key('video')),
  }) async {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        theme: HiyoriTheme.light(),
        home: Scaffold(
          body: PlayerCard(
            state: state,
            fullscreen: true,
            surfaceBuilder: (_) => surface,
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  for (final size in const [Size(800, 360), Size(568, 320)]) {
    testWidgets('controls float over a full-size picture at $size', (t) async {
      await pump(t, size: size);
      expect(t.takeException(), isNull);
      expect(t.getSize(find.byKey(const Key('video'))), size);
      expect(find.text('CRBN Part 2 · Episode 2'), findsOneWidget);
      expect(find.byIcon(Icons.play_arrow), findsOneWidget);
      for (final key in ['player-back', 'player-resize', 'player-play-toggle']) {
        expect(find.byKey(Key(key)).hitTestable(), findsOneWidget, reason: key);
      }
      final controls = t.getTopLeft(find.byType(Slider)).dy;
      expect(
        t.getBottomLeft(find.text('本気だ')).dy,
        lessThanOrEqualTo(controls),
        reason: 'the subtitle moves out of the way',
      );
    });
  }

  testWidgets('empty picture area toggles the controls', (t) async {
    await pump(t);
    final hud = find.byKey(const Key('player-hud'));
    final player = t.state(find.byType(PlayerCard)) as dynamic;
    player.hud.setPlaying(true);
    await t.pump();
    await t.tapAt(const Offset(120, 180));
    await t.pump(const Duration(milliseconds: 350));
    await t.pumpAndSettle();
    expect(t.widget<AnimatedOpacity>(hud).opacity, 0);
    await t.tapAt(const Offset(120, 180));
    await t.pump(const Duration(milliseconds: 350));
    expect(t.widget<AnimatedOpacity>(hud).opacity, 1);
    player.hud.setPlaying(false);
  });

  testWidgets('one tap brings hidden controls back over a tappable native view', (
    t,
  ) async {
    await pump(
      t,
      // Stands in for AndroidView, whose recognizer sits deepest in the gesture arena.
      surface: GestureDetector(behavior: HitTestBehavior.opaque, onTap: () {}),
    );
    final hud = find.byKey(const Key('player-hud'));
    final player = t.state(find.byType(PlayerCard)) as dynamic;
    player.hud.setPlaying(true);
    await t.pump(const Duration(seconds: 3));
    await t.pumpAndSettle();
    expect(t.widget<AnimatedOpacity>(hud).opacity, 0);
    await t.tapAt(const Offset(120, 180));
    await t.pump(const Duration(milliseconds: 350));
    expect(t.widget<AnimatedOpacity>(hud).opacity, 1);
    player.hud.setPlaying(false);
  });

  Future<void> doubleTap(WidgetTester t, Offset at) async {
    await t.tapAt(at);
    await t.pump(const Duration(milliseconds: 60));
    await t.tapAt(at);
    await t.pump(const Duration(milliseconds: 150));
  }

  testWidgets('double tap shows the jump on its side and adds up', (t) async {
    await pump(t);
    final player = t.state(find.byType(PlayerCard)) as dynamic;
    player.hud.setPlaying(true);
    await t.pump(const Duration(seconds: 3));
    await t.pumpAndSettle();
    await doubleTap(t, const Offset(700, 180));
    expect(t.getCenter(find.text('10 detik')).dx, greaterThan(500));
    await doubleTap(t, const Offset(700, 180));
    expect(find.text('20 detik'), findsOneWidget);
    await doubleTap(t, const Offset(100, 180));
    expect(t.getCenter(find.text('10 detik')).dx, lessThan(300));
    final hud = find.byKey(const Key('player-hud'));
    expect(
      t.widget<AnimatedOpacity>(hud).opacity,
      0,
      reason: 'seeking does not call the controls up',
    );
    await t.pumpAndSettle();
    expect(find.textContaining('detik'), findsNothing);
    player.hud.setPlaying(false);
  });

  testWidgets('no lock or skip buttons, and no label in portrait', (t) async {
    await pump(t);
    for (final icon in [
      Icons.lock_open,
      Icons.replay_10,
      Icons.forward_10,
    ]) {
      expect(find.byIcon(icon), findsNothing);
    }
    expect(find.byIcon(Icons.skip_previous), findsOneWidget);
    expect(find.byIcon(Icons.skip_next), findsOneWidget);
    state.playerOrientation = 'portrait';
    await pump(t, size: const Size(360, 800));
    expect(find.byType(SeekFlash), findsNothing);
    expect(find.byKey(const Key('player-resize')), findsNothing);
    expect(find.byIcon(Icons.replay_10), findsNothing);
  });

  testWidgets('language, place and blur', (t) async {
    await pump(t);
    final japanese = find.text('本気だ');
    final meaning = find.text('Aku serius');
    expect(meaning, findsNothing);

    await t.tap(find.byKey(const Key('subtitle-languages')));
    await t.pumpAndSettle();
    expect(calls.last.arguments, {'languages': 'dual'});
    expect(t.getTopLeft(meaning).dy, greaterThan(t.getTopLeft(japanese).dy));
    expect(
      t.getRect(japanese).top,
      greaterThan(t.getRect(find.byKey(const Key('player-play-toggle'))).bottom),
      reason: 'two lines must fit below the play button',
    );

    await state.setSubtitleDisplay(placement: 'split');
    await t.pumpAndSettle();
    expect(t.getCenter(japanese).dy, lessThan(180));
    expect(t.getCenter(meaning).dy, greaterThan(180));

    await state.setSubtitleDisplay(placement: 'top', languages: 'id');
    await t.pumpAndSettle();
    expect(japanese, findsNothing);
    expect(t.getCenter(meaning).dy, lessThan(180));

    await state.setSubtitleDisplay(blur: true);
    await t.pumpAndSettle();
    final blurred = find.ancestor(of: meaning, matching: find.byType(ImageFiltered));
    expect(blurred, findsOneWidget);
    await t.tap(meaning);
    await t.pump(const Duration(milliseconds: 350));
    await t.pumpAndSettle();
    expect(blurred, findsNothing);
  });

  testWidgets('a line without a translation falls back to Japanese', (t) async {
    state.cueTranslations.clear();
    state.subtitleLanguages = 'id';
    await pump(t);
    expect(find.text('本気だ'), findsOneWidget);
  });

  test('exported srt follows the shifted times', () {
    const cues = [
      SubtitleCue(index: 0, startMs: 500, endMs: 1500, text: '一'),
      SubtitleCue(index: 1, startMs: 3723004, endMs: 3724000, text: '二'),
    ];
    expect(
      buildSrt(cues, {1: 'Dua'}, bilingual: false, offsetMs: 250),
      '1\n01:02:03,254 --> 01:02:04,250\nDua\n\n',
    );
    expect(
      buildSrt(cues, {1: 'Dua'}, bilingual: true, offsetMs: -1000),
      '1\n00:00:00,000 --> 00:00:00,500\n一\n\n'
      '2\n01:02:02,004 --> 01:02:03,000\n二\nDua\n\n',
    );
  });

  test('the exported file is named after the subtitle', () async {
    state.subtitleName = '4b3643f5_Episode 01.ass';
    await state.exportSubtitle(bilingual: false);
    expect((calls.last.arguments as Map)['name'], 'Episode 01.id.srt');
  });

  test('cards carry video time when the subtitle was shifted', () async {
    state.subtitleOffsetMs = 1200;
    await state.lookup(
      const WordToken(surface: '本気', reading: 'ほんき'),
      cue: state.cues.first,
    );
    await state.saveSelectedCard();
    final card = calls.firstWhere((c) => c.method == 'saveCard').arguments as Map;
    expect(card['startMs'], 1200);
    expect(card['endMs'], 10200);
  });

  test('the Anki summary says which cards were completed', () {
    final result = AnkiExportResult.fromMap(const {
      'status': 'ready',
      'completed': 4,
      'total': 4,
      'deckName': 'Hiyori',
    });
    expect(result.message, '4 kartu dilengkapi audio dan gambar');
  });
}
