import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:hiyori_flutter/main.dart';
import 'package:hiyori_flutter/vocabulary/vocabulary_models.dart';

class _Bridge {
  _Bridge() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(hiyoriChannel, (MethodCall call) async {
      calls.add(call);
      switch (call.method) {
        case 'bootstrap':
          return <String, Object?>{
            'language': 'JAPANESE',
            'cards': <Object?>[],
            'sampleCues': <Object?>[],
            'vocabulary': <Object?>[],
            'ankiStatus': 'ready',
            'ankiMapping': '{"deckName":"Hiyori","noteType":"Hiyori Sentence",'
                '"fields":{"word":"Word"}}',
          };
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
        case 'mineToAnki':
          return <Object?, Object?>{
            'status': 'ready',
            'fallback': false,
            'exported': 1,
            'noteId': 42,
            'audio': 'clip.m4a',
            'image': 'frame.jpg',
          };
        case 'dictionaries':
          return <Object?>[];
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

Future<void> _openSettings(WidgetTester tester) async {
  await tester.binding.setSurfaceSize(const Size(420, 4200));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(const HiyoriApp());
  await tester.pumpAndSettle();
  await tester.tap(find.widgetWithText(NavigationDestination, 'Pengaturan'));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('settings-group-AnkiDroid')));
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _Bridge bridge;

  setUp(() => bridge = _Bridge());
  tearDown(() => bridge.dispose());

  test('mapping round-trips the AI and media field keys', () {
    const mapping = AnkiMapping(
      deckName: 'Hiyori',
      noteType: 'Hiyori Sentence',
      fields: <String, String>{
        'word': 'Word',
        'ai_translation': 'Context',
        'audio': 'Audio',
        'image': 'Image',
      },
    );

    final AnkiMapping decoded = AnkiMapping.fromJson(mapping.toJson());

    expect(decoded.deckName, 'Hiyori');
    expect(decoded.fields['ai_translation'], 'Context');
    expect(decoded.fields['audio'], 'Audio');
    expect(decoded.fields['image'], 'Image');
  });

  test('vocabulary entries carry the AI translation to the wire', () {
    const VocabularyEntry entry = VocabularyEntry(
      expression: '日和',
      aiTranslation: 'Hari ini cuacanya bagus.',
    );

    final String wire = jsonEncode(entry.toMap());

    expect(wire, contains('"aiTranslation":"Hari ini cuacanya bagus."'));
    expect(
      VocabularyEntry.fromMap(<String, Object?>{
        'expression': '日和',
        'aiTranslation': 'Hari ini cuacanya bagus.',
      }).aiTranslation,
      'Hari ini cuacanya bagus.',
    );
  });

  testWidgets('settings expose AI Translation, Audio and Image field slots', (
    tester,
  ) async {
    await _openSettings(tester);

    expect(find.byKey(const Key('anki-field-ai_translation')), findsOneWidget);
    expect(find.byKey(const Key('anki-field-audio')), findsOneWidget);
    expect(find.byKey(const Key('anki-field-image')), findsOneWidget);
    expect(find.text('AI Translation'), findsWidgets);
    expect(find.text('Audio'), findsWidgets);
    expect(find.text('Image'), findsWidgets);
    expect(find.byKey(const Key('anki-media-toggle')), findsOneWidget);
  });

  testWidgets('saving the mapping sends the media field headers to native', (
    tester,
  ) async {
    await _openSettings(tester);

    await tester.enterText(
      find.byKey(const Key('anki-field-audio')),
      'HiyoriAudio',
    );
    await tester.enterText(
      find.byKey(const Key('anki-field-image')),
      'HiyoriImage',
    );
    await tester.enterText(
      find.byKey(const Key('anki-field-ai_translation')),
      'HiyoriContext',
    );
    await tester.tap(find.byKey(const Key('anki-save-mapping')));
    await tester.pumpAndSettle();

    final MethodCall save = bridge.named('setAnkiMapping').single;
    final Map<Object?, Object?> arguments =
        save.arguments as Map<Object?, Object?>;
    final Map<String, Object?> fields = jsonDecode(
      arguments['mapping'] as String,
    )['fields'] as Map<String, Object?>;

    expect(fields['audio'], 'HiyoriAudio');
    expect(fields['image'], 'HiyoriImage');
    expect(fields['ai_translation'], 'HiyoriContext');
  });
}
