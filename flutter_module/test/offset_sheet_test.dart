import 'package:flutter_test/flutter_test.dart';
import 'package:hiyori_flutter/main.dart';
import 'package:hiyori_flutter/theme/hiyori_theme.dart';
import 'package:material_ui/material_ui.dart';

/// The subtitle offset sheet: numbers move at once and name the resulting video time.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final saved = <Object?>[];
  late AppState state;

  setUp(() {
    saved.clear();
    messenger.setMockMethodCallHandler(hiyoriChannel, (call) async {
      if (call.method == 'setSubtitleOffset') {
        saved.add((call.arguments as Map)['offsetMs']);
      }
      return null;
    });
    state = AppState()
      ..cues = const [
        SubtitleCue(index: 0, startMs: 28000, endMs: 30000, text: '水を飲みたい。'),
        SubtitleCue(index: 1, startMs: 31000, endMs: 33000, text: '魚を食べる。'),
        SubtitleCue(index: 2, startMs: 34000, endMs: 36000, text: '友達と話した。'),
      ];
    state.positionNotifier.value = 31500;
  });
  tearDown(() {
    state.dispose();
    messenger.setMockMethodCallHandler(hiyoriChannel, null);
  });

  Future<void> show(WidgetTester tester, {Size size = const Size(360, 700)}) async {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: HiyoriTheme.light(),
        home: Scaffold(body: SubtitleOffsetSheet(state: state)),
      ),
    );
  }

  String text(WidgetTester tester, String key) =>
      tester.widget<Text>(find.byKey(Key(key))).data!;

  testWidgets('a step updates the numbers on screen at once', (tester) async {
    await show(tester);
    expect(text(tester, 'offset-value'), '0,00 dtk');
    expect(text(tester, 'offset-line'), '「魚を食べる。」 muncul di 00:31,00');
    expect(find.text('jadi 00:31,10'), findsOneWidget);
    expect(find.text('jadi 00:30,00'), findsOneWidget);

    await tester.tap(find.byKey(const Key('offset-100')));
    await tester.pump();
    expect(text(tester, 'offset-value'), '+0,10 dtk');
    expect(text(tester, 'offset-line'), contains('semula 00:31,00, sekarang 00:31,10'));
    expect(find.text('jadi 00:31,20'), findsOneWidget);
    expect(saved, [100]);

    await tester.tap(find.byKey(const Key('offset--1000')));
    await tester.pump();
    expect(text(tester, 'offset-value'), '−0,90 dtk');
    await tester.tap(find.byKey(const Key('offset-reset')));
    await tester.pump();
    expect(text(tester, 'offset-value'), '0,00 dtk');
    expect(saved, [100, -900, 0]);
  });

  testWidgets('dragging the strip shifts live and saves once', (tester) async {
    await show(tester);
    final strip = find.byKey(const Key('offset-strip'));
    // 8 seconds across the strip.
    final perPixel = 8000 / tester.getSize(strip).width;
    final drag = await tester.startGesture(tester.getCenter(strip));
    await drag.moveBy(const Offset(30, 0));
    await drag.moveBy(const Offset(41, 0));
    await tester.pump();
    expect(state.subtitleOffsetMs, closeTo(41 * perPixel, 750));
    expect(state.subtitleOffsetMs, greaterThan(500));
    expect(text(tester, 'offset-value'), formatOffset(state.subtitleOffsetMs));
    expect(saved, isEmpty);
    await drag.up();
    await tester.pump();
    expect(saved, [state.subtitleOffsetMs]);
  });

  testWidgets('one tap puts the line where it is heard', (tester) async {
    await show(tester);
    await tester.tap(find.byKey(const Key('offset-now')));
    await tester.pump();
    expect(state.subtitleOffsetMs, 500);
    expect(state.currentCue?.text, '魚を食べる。');

    state.positionNotifier.value = 90000;
    await tester.pump();
    await tester.tap(find.byKey(const Key('offset-now')));
    await tester.pump();
    expect(state.subtitleOffsetMs, 500, reason: 'too far away to be this line');
  });

  testWidgets('it fits a short landscape screen and an empty track', (tester) async {
    await show(tester, size: const Size(568, 240));
    expect(tester.takeException(), isNull);
    state.cues = const [];
    await show(tester);
    expect(find.text('Belum ada subtitle untuk digeser.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('the nearest line wins, also in gaps and at the ends', () {
    String? near(int ms) => SubtitleOffsetSheet.nearestCue(state.cues, ms)?.text;
    expect(near(0), '水を飲みたい。');
    expect(near(29400), '水を飲みたい。');
    expect(near(29600), '魚を食べる。');
    expect(near(99999), '友達と話した。');
    expect(SubtitleOffsetSheet.nearestCue(const [], 5), isNull);
  });
}
