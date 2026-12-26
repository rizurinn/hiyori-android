import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hiyori_flutter/main.dart';
import 'package:hiyori_flutter/theme/hiyori.dart';
import 'package:hiyori_flutter/vocabulary/vocabulary_models.dart';
import 'package:material_ui/material_ui.dart';

/// The word sheet and whole-subtitle translation, as asked for after alpha05.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late AppState state;
  late List<MethodCall> calls;
  late bool installed;
  Completer<void>? gate;
  late Object? Function(Map<Object?, Object?> args) translate;

  Iterable<Map<Object?, Object?>> sent(String method) => calls
      .where((call) => call.method == method)
      .map((call) => call.arguments as Map<Object?, Object?>);

  setUp(() {
    state = AppState();
    calls = [];
    installed = false;
    gate = null;
    translate = (args) => [
      for (final line in args['lines'] as List)
        args['cacheOnly'] == true ? null : 'ID $line',
    ];
    messenger.setMockMethodCallHandler(hiyoriChannel, (call) async {
      calls.add(call);
      final args = call.arguments;
      switch (call.method) {
        case 'tokenize':
          const words = [('映画', 'えいが'), ('猫', 'ねこ')];
          return [
            for (final (index, (surface, reading)) in words.indexed)
              {
                'surface': surface,
                'reading': reading,
                'baseForm': surface,
                'partOfSpeech': 'noun',
                'startOffset': index * 2,
                'endOffset': index * 2 + surface.length,
              },
          ];
        case 'lookup':
          await gate?.future;
          return {
            'surface': args['surface'],
            'entries': [
              if (installed)
                {
                  'dictionary': 'JMdict',
                  'meanings': ['movie'],
                },
            ],
          };
        case 'dictionaries':
          return [
            if (installed) {'id': 1, 'title': 'JMdict', 'termCount': 361345},
          ];
        case 'downloadDictionary':
          installed = true;
          return <Object?>[];
        case 'translateSubtitles':
          return translate(args as Map<Object?, Object?>);
        case 'pickSubtitle':
          return {
            'uri': 'file:///a.srt',
            'name': 'a.srt',
            'cues': [
              for (var i = 0; i < 65; i++)
                {'text': '行$i', 'startMs': i * 2000, 'endMs': i * 2000 + 1500},
            ],
          };
      }
      return null;
    });
    messenger.setMockMethodCallHandler(hiyoriSystemChannel, (_) async => null);
  });
  tearDown(() {
    messenger.setMockMethodCallHandler(hiyoriChannel, null);
    messenger.setMockMethodCallHandler(hiyoriSystemChannel, null);
  });

  Future<void> openPlayer(WidgetTester t) async {
    t.view.physicalSize = const Size(360, 800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    state
      ..mediaUri = 'content://video'
      ..cues = [
        for (var i = 0; i < 3; i++)
          SubtitleCue(
            index: i,
            startMs: i * 2000,
            endMs: i * 2000 + 1500,
            text: 'baris$i',
          ),
      ];
    await t.pumpWidget(
      MaterialApp(
        theme: HiyoriTheme.dark(),
        home: Scaffold(
          body: PlayerCard(
            state: state,
            fullscreen: true,
            surfaceBuilder: (_) => const SizedBox.expand(key: Key('video')),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  Finder word(int row, String text) => find.descendant(
    of: find.byKey(Key('transcript-row-$row')),
    matching: find.text(text),
  );
  final sheet = find.byKey(const Key('dictionary-resize'));

  testWidgets('dragging the handle resizes the sheet and the size is kept', (
    t,
  ) async {
    await openPlayer(t);
    await t.tap(word(0, '映画'));
    await t.pumpAndSettle();
    final top = t.getTopLeft(sheet).dy;
    await t.drag(sheet, const Offset(0, -200));
    await t.pumpAndSettle();
    expect(t.getTopLeft(sheet).dy, closeTo(top - 200, 25));
    await t.drag(sheet, const Offset(0, 130));
    await t.pumpAndSettle();
    final chosen = t.getTopLeft(sheet).dy;
    expect(chosen, closeTo(top - 70, 45));
    await t.tap(find.byKey(const Key('dictionary-close')));
    await t.pumpAndSettle();
    expect(sheet, findsNothing);
    await t.tap(word(0, '映画'));
    await t.pumpAndSettle();
    expect(t.getTopLeft(sheet).dy, closeTo(chosen, 2));
    await t.tap(find.byKey(const Key('video')));
    // The player waits for a second tap before it settles on a single one.
    await t.pump(const Duration(milliseconds: 400));
    await t.pumpAndSettle();
    expect(sheet, findsNothing, reason: 'the picture still dismisses it');
  });

  testWidgets('one tap moves the open sheet to another word and line', (
    t,
  ) async {
    await openPlayer(t);
    state.cueTranslations[1] = 'Terjemahan baris satu';
    await t.tap(word(0, '映画'));
    await t.pumpAndSettle();
    gate = Completer<void>(); // the dictionary is still searching
    await t.tap(word(1, '猫'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 50));
    expect(sheet, findsOneWidget);
    expect(state.selectedLookup?.surface, '猫');
    final shown = find.descendant(
      of: find.byKey(const Key('dictionary-sheet')),
      matching: find.text('猫'),
    );
    expect(shown.hitTestable(), findsOneWidget, reason: 'without scrolling');
    expect(state.selectedLookup?.reading, 'ねこ');
    expect(state.lookupCue?.text, 'baris1');
    expect(state.aiExplanation?.translation, 'Terjemahan baris satu');
    gate!.complete();
    await t.pumpAndSettle();
    expect(state.selectedLookup?.reading, 'ねこ', reason: 'kept without a hit');
  });

  testWidgets('the tapped line stays visible above the sheet', (t) async {
    await openPlayer(t);
    state.cues = [
      for (var i = 0; i < 30; i++)
        SubtitleCue(
          index: i,
          startMs: i * 2000,
          endMs: i * 2000 + 1500,
          text: 'baris$i',
        ),
    ];
    state.updateSheetExtent(1);
    state.closeDictionary();
    await t.pumpAndSettle();
    final low = word(3, '猫');
    final before = t.getCenter(low).dy;
    expect(before, greaterThan(800 * 0.55), reason: 'starts where the sheet opens');
    await t.tap(low);
    await t.pumpAndSettle();
    expect(state.lookupCue?.text, 'baris3');
    expect(t.getBottomLeft(low).dy, lessThan(t.getTopLeft(sheet).dy));
  });

  testWidgets('mining works without a dictionary', (t) async {
    await openPlayer(t);
    state.cueTranslations[0] = 'Film';
    await t.tap(word(0, '映画'));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('dictionary-mine')));
    await t.pumpAndSettle();
    final card = sent('saveCard').single;
    expect(card['expression'], '映画');
    expect(card['reading'], 'えいが');
    expect(card['sentence'], 'baris0');
    expect(card.values, contains('Film'));
  });

  test('an inflected word never gets the reading of its stem', () async {
    state.cues = [
      const SubtitleCue(index: 0, startMs: 0, endMs: 900, text: '待って'),
    ];
    await state.lookup(
      const WordToken(surface: '待っ', reading: 'まっ', baseForm: '待つ'),
      cue: state.cues.first,
    );
    await state.saveSelectedCard();
    expect(sent('saveCard').single['expression'], '待つ');
    expect(sent('saveCard').single['reading'], '');
  });

  testWidgets('the sheet installs JMdict and fills in the open word', (
    t,
  ) async {
    await openPlayer(t);
    await t.tap(word(0, '映画'));
    await t.pumpAndSettle();
    final button = find.byKey(const Key('dictionary-download'));
    await t.drag(sheet, const Offset(0, -300));
    await t.pumpAndSettle();
    await t.scrollUntilVisible(
      button,
      80,
      scrollable: find.descendant(
        of: find.byKey(const Key('dictionary-sheet')),
        matching: find.byType(Scrollable),
      ).last,
    );
    await t.tap(button);
    await t.pumpAndSettle();
    expect(find.text('1. movie'), findsOneWidget);
    expect(button, findsNothing);
  });

  test('Anki asks for permission once and then sends the cards', () async {
    var granted = false;
    final asked = <String>[];
    messenger.setMockMethodCallHandler(hiyoriChannel, (call) async {
      asked.add(call.method);
      switch (call.method) {
        case 'ankiRequestPermission':
          granted = true;
          return 'ready';
        case 'ankiExport':
          return granted
              ? {'status': 'ready', 'exported': 1, 'skipped': 3, 'total': 4, 'deckName': 'Hiyori'}
              : {'status': 'permissionMissing', 'total': 4};
      }
      return null;
    });
    const word = VocabularyEntry(expression: '外');
    final result = await state.exportToAnki(entries: [word]);
    expect(asked, ['ankiExport', 'ankiRequestPermission', 'ankiExport']);
    expect(
      result!.message,
      '1 kartu masuk ke deck Hiyori, 3 kartu sudah ada di Anki',
    );
    expect(state.ankiStatus, AnkiStatus.ready);
  });

  test('an AnkiDroid failure names the reason and shares nothing', () async {
    final asked = <String>[];
    messenger.setMockMethodCallHandler(hiyoriChannel, (call) async {
      asked.add(call.method);
      throw PlatformException(code: 'X', message: 'storage is not configured');
    });
    const word = VocabularyEntry(expression: '外');
    final result = await state.exportToAnki(entries: [word]);
    expect(result!.message, contains('storage is not configured'));
    expect(asked, ['ankiExport']);
  });

  test('importing a subtitle translates every line, playback first', () async {
    state.positionNotifier.value = 40 * 2000 + 100;
    var failed = false;
    translate = (args) {
      final lines = args['lines'] as List;
      if (args['cacheOnly'] == true) {
        return [for (final line in lines) line == '行3' ? 'dari cache' : null];
      }
      if (!failed) {
        failed = true;
        throw PlatformException(code: 'AI_TIMEOUT', message: 'lambat');
      }
      return [for (final line in lines) 'ID $line'];
    };
    await state.openSubtitle();
    await pumpEventQueue();
    expect(state.translating, isFalse);
    expect(state.cueTranslations, hasLength(65));
    expect(state.cueTranslations[3], 'dari cache');
    expect(state.cueTranslations[64], 'ID 行64');
    final batches = sent('translateSubtitles').skip(1).toList();
    expect((batches.first['lines'] as List).first, '行40');
    expect(batches.first['context'], ['行37', '行38', '行39']);
    expect(batches.every((b) => (b['lines'] as List).length <= 30), isTrue);
    expect(
      batches.expand((b) => b['lines'] as List),
      isNot(contains('行3')),
      reason: 'cached lines must not cost anything',
    );
  });

  test('auto translation obeys the setting and can be stopped', () async {
    state.autoTranslate = false;
    await state.openSubtitle();
    await pumpEventQueue();
    expect(sent('translateSubtitles').single['cacheOnly'], isTrue);

    final slow = Completer<Object?>();
    translate = (args) => args['cacheOnly'] == true ? [null] : slow.future;
    final run = state.translateSubtitles();
    await pumpEventQueue();
    expect(state.translating, isTrue);
    state.stopTranslation();
    final before = calls.length;
    slow.complete(['selesai']);
    await run;
    expect(state.translating, isFalse);
    expect(calls.length, before, reason: 'no batch starts after stopping');
  });

  test('no AI platform stays silent on import, but explains on request', () async {
    translate = (args) => args['cacheOnly'] == true
        ? <Object?>[]
        : throw PlatformException(code: 'AI_NOT_CONFIGURED', message: 'Atur AI');
    await state.openSubtitle();
    await pumpEventQueue();
    expect(state.translating, isFalse);
    expect(state.errorMessage, isNull);
    expect(state.notice, contains('65 baris'));
    await state.translateSubtitles();
    expect(state.notice, 'Atur AI');
  });
}
