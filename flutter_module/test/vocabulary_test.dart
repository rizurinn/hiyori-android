import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:hiyori_flutter/main.dart';

Map<String, Object?> _entry({
  required int id,
  required String expression,
  String reading = '',
  String meaning = '',
  String sentence = '',
  int state = 0,
  List<int> pitch = const <int>[],
}) => <String, Object?>{
  'id': id,
  'expression': expression,
  'reading': reading,
  'meaning': meaning,
  'sentence': sentence,
  'sourceTitle': 'Episode 01.mkv',
  'startMs': 12000,
  'endMs': 16000,
  'pitchAccent': pitch,
  'learningState': state,
};

/// The bridge stub every test in this file shares; records the method names.
class _Bridge {
  _Bridge() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(hiyoriChannel, (MethodCall call) async {
      calls.add(call);
      switch (call.method) {
        case 'bootstrap':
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
            'readerFontScale': 1.0,
            'rubyScale': 0.68,
            'furiganaVisible': true,
            'pitchVisible': true,
            'ankiStatus': 'ready',
            'ankiMapping': '{"deckName":"Hiyori","noteType":"Hiyori Sentence",'
                '"fields":{"word":"Word","reading":"Reading"}}',
            'vocabulary': <Object?>[
              _entry(
                id: 1,
                expression: '日和',
                reading: 'ひより',
                meaning: 'fine weather',
                sentence: '今日はいい日和ですね。',
                pitch: <int>[1],
              ),
              _entry(
                id: 2,
                expression: '勉強',
                reading: 'べんきょう',
                meaning: 'study',
                sentence: '毎日勉強します。',
                state: 1,
                pitch: <int>[0],
              ),
              _entry(
                id: 3,
                expression: '静か',
                reading: 'しずか',
                meaning: 'quiet',
                sentence: '静かな夜。',
                state: 2,
              ),
            ],
          };
        case 'dictionaries':
          return <Object?>[
            <String, Object?>{
              'id': 1,
              'title': 'JMDict (bundled)',
              'revision': '3.6.2',
              'priority': 0,
              'enabled': true,
              'termCount': 275635,
            },
            <String, Object?>{
              'id': 2,
              'title': 'Yomichan import',
              'priority': 1,
              'enabled': false,
              'termCount': 1200,
            },
          ];
        case 'ankiDecks':
          return <Object?, Object?>{
            'status': 'ready',
            'decks': <Object?>[
              <String, Object?>{'id': 1, 'name': 'Hiyori'},
            ],
            'models': <Object?>[
              <String, Object?>{'id': 2, 'name': 'Hiyori Sentence'},
            ],
          };
        case 'ankiExport':
          return <Object?, Object?>{
            'status': 'ready',
            'fallback': false,
            'exported': 3,
            'total': 3,
            'deck': 'Hiyori',
          };
        case 'deleteVocabulary':
        case 'setVocabularyState':
        case 'setDictionaryEnabled':
          return <Object?>[];
        case 'saveCard':
          return <Object?, Object?>{'vocabulary': <Object?>[]};
        default:
          return null;
      }
    });
  }

  final List<MethodCall> calls = <MethodCall>[];

  void dispose() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(hiyoriChannel, null);
  }

  Iterable<MethodCall> named(String method) =>
      calls.where((MethodCall call) => call.method == method);
}

/// A tall phone surface so a whole page renders in one frame (the default
/// 800x600 test window hides page content under the navigation bar).
Future<void> _sizeSurface(WidgetTester tester) async {
  await tester.binding.setSurfaceSize(const Size(420, 3600));
  addTearDown(() => tester.binding.setSurfaceSize(null));
}

Future<void> _openCards(WidgetTester tester) async {
  await _sizeSurface(tester);
  await tester.pumpWidget(const HiyoriApp());
  await tester.pumpAndSettle();
  await tester.tap(find.widgetWithText(NavigationDestination, 'Kartu'));
  await tester.pumpAndSettle();
}

Future<void> _openGroup(WidgetTester tester, String group) async {
  await tester.tap(find.byKey(Key('settings-group-$group')));
  await tester.pumpAndSettle();
}

Future<void> _openSettings(WidgetTester tester) async {
  await _sizeSurface(tester);
  await tester.pumpWidget(const HiyoriApp());
  await tester.pumpAndSettle();
  await tester.tap(find.widgetWithText(NavigationDestination, 'Pengaturan'));
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _Bridge bridge;

  setUp(() => bridge = _Bridge());
  tearDown(() => bridge.dispose());

  testWidgets('saved vocabulary lists mined words with source sentence', (
    tester,
  ) async {
    await _openCards(tester);

    expect(find.text('日和'), findsOneWidget);
    expect(find.text('ひより'), findsOneWidget);
    expect(find.text('fine weather'), findsOneWidget);
    // A closed card stays short; a tap opens the sentence and its source.
    expect(find.text('今日はいい日和ですね。'), findsNothing);
    await tester.tap(find.byKey(const Key('vocabulary-card-1')));
    await tester.pumpAndSettle();
    expect(find.text('今日はいい日和ですね。'), findsOneWidget);
    expect(find.text('Episode 01 · 00:12'), findsOneWidget);
    expect(find.byKey(const Key('vocabulary-search')), findsOneWidget);
  });

  testWidgets('search narrows the list and reset restores it', (tester) async {
    await _openCards(tester);

    await tester.enterText(
      find.byKey(const Key('vocabulary-search')),
      '勉強',
    );
    await tester.pumpAndSettle();

    expect(find.text('勉強'), findsWidgets);
    expect(find.text('日和'), findsNothing);
    expect(find.text('静か'), findsNothing);

    await tester.enterText(find.byKey(const Key('vocabulary-search')), 'zzz');
    await tester.pumpAndSettle();
    expect(find.text('Tidak ada hasil'), findsOneWidget);

    await tester.tap(find.text('Reset filter'));
    await tester.pumpAndSettle();
    expect(find.text('日和'), findsOneWidget);
    expect(find.text('静か'), findsOneWidget);
  });

  testWidgets('learning-state chip cycles and calls the bridge', (
    tester,
  ) async {
    await _openCards(tester);

    await tester.tap(find.byKey(const Key('vocabulary-state-chip')).first);
    await tester.pumpAndSettle();

    final MethodCall call = bridge.named('setVocabularyState').single;
    expect(call.arguments['id'], 1);
    expect(call.arguments['state'], 1);
  });

  testWidgets('delete asks for confirmation before removing', (tester) async {
    await _openCards(tester);

    await tester.tap(find.byKey(const Key('vocabulary-card-1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('vocabulary-delete-1')));
    await tester.pumpAndSettle();

    expect(find.text('Hapus kata?'), findsOneWidget);
    expect(bridge.named('deleteVocabulary'), isEmpty);

    await tester.tap(find.byKey(const Key('vocabulary-delete-confirm')));
    await tester.pumpAndSettle();

    final MethodCall call = bridge.named('deleteVocabulary').single;
    expect(call.arguments['id'], 1);
  });

  testWidgets('edit dialog saves the changed meaning', (tester) async {
    await _openCards(tester);

    await tester.tap(find.byKey(const Key('vocabulary-card-1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('vocabulary-edit-1')));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextField, 'fine weather'),
      'clear skies',
    );
    await tester.tap(find.byKey(const Key('vocabulary-edit-save')));
    await tester.pumpAndSettle();

    final MethodCall call = bridge.named('saveCard').single;
    expect(call.arguments['id'], 1);
    expect(call.arguments['meaning'], 'clear skies');
  });

  testWidgets('export sends every visible word to AnkiDroid', (tester) async {
    await _openCards(tester);

    await tester.tap(find.byKey(const Key('vocabulary-export-anki')));
    await tester.pumpAndSettle();

    final MethodCall call = bridge.named('ankiExport').single;
    expect(call.arguments['ids'], <int>[1, 2, 3]);
    expect(call.arguments['mapping'], isA<String>());
  });

  testWidgets('settings reader sliders persist and preview rescales', (
    tester,
  ) async {
    await _openSettings(tester);

    await _openGroup(tester, 'Tampilan');
    final Finder slider = find.byKey(const Key('reader-font-slider'));
    await tester.drag(slider, const Offset(60, 0));
    await tester.pumpAndSettle();

    final MethodCall call = bridge.named('setReaderPreferences').last;
    expect(call.arguments['fontScale'], greaterThan(1.0));
    expect(find.byKey(const Key('reader-style-preview')), findsOneWidget);
  });

  testWidgets('settings toggles furigana and pitch off', (tester) async {
    await _openSettings(tester);

    await _openGroup(tester, 'Tampilan');
    final Finder toggle = find.byKey(const Key('reader-furigana-toggle'));
    await tester.tap(toggle);
    await tester.pumpAndSettle();

    final MethodCall call = bridge.named('setReaderPreferences').last;
    expect(call.arguments['furiganaVisible'], isFalse);
  });

  testWidgets('settings lists dictionaries and toggles one', (tester) async {
    await _openSettings(tester);
    await _openGroup(tester, 'Kamus');

    final Finder toggle = find.byKey(const Key('dictionary-toggle-2'));
    expect(find.textContaining('275635 entri'), findsOneWidget);

    await tester.tap(toggle);
    await tester.pumpAndSettle();

    final MethodCall call = bridge.named('setDictionaryEnabled').single;
    expect(call.arguments['id'], 2);
    expect(call.arguments['enabled'], isTrue);
  });

  testWidgets('settings saves Anki deck, note type and field mapping', (
    tester,
  ) async {
    await _openSettings(tester);
    await _openGroup(tester, 'AnkiDroid');

    final Finder save = find.byKey(const Key('anki-save-mapping'));
    expect(find.text('Hiyori'), findsWidgets);
    expect(find.text('Hiyori Sentence'), findsWidgets);

    await tester.enterText(
      find.byKey(const Key('anki-field-meaning')),
      'Glossary',
    );
    // Settings is a lazy list and the dictionary rows now carry a delete
    // button, so the Anki save button sits below the fold: bring it into the
    // viewport before tapping instead of tapping an off-screen offset.
    await tester.ensureVisible(save);
    await tester.pumpAndSettle();
    await tester.tap(save);
    await tester.pumpAndSettle();

    final MethodCall call = bridge.named('setAnkiMapping').single;
    final Map<String, Object?> mapping =
        jsonDecode(call.arguments['mapping'] as String) as Map<String, Object?>;
    expect(mapping['deckName'], 'Hiyori');
    expect(mapping['noteType'], 'Hiyori Sentence');
    expect((mapping['fields'] as Map<String, Object?>)['meaning'], 'Glossary');
  });
}
