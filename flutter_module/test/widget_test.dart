import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:hiyori_flutter/main.dart';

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
}
