import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:hiyori_flutter/dictionary/dictionary_models.dart';
import 'package:hiyori_flutter/main.dart';
import 'package:hiyori_flutter/theme/hiyori_theme.dart';

/// The two maintenance actions on the Settings page: removing an installed
/// offline dictionary and emptying the AI explanation cache. Both native
/// handlers existed for a while with no Dart caller, so nothing could reach
/// them from the UI.
///
/// The widgets are rendered directly instead of through the full Settings page:
/// that page is a lazy `ListView`, so driving it needs a long scroll before the
/// cards exist and the assertions end up testing the scroll, not the buttons.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final calls = <MethodCall>[];
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  setUp(() {
    calls.clear();
    messenger.setMockMethodCallHandler(hiyoriChannel, (MethodCall call) async {
      calls.add(call);
      switch (call.method) {
        case 'bootstrap':
          return <Object?, Object?>{};
        case 'refreshSources':
          return <Object?, Object?>{'sources': const <Object?>[]};
        case 'dictionaries':
          return <Object?>[
            <String, Object?>{
              'id': 7,
              'title': 'JMdict',
              'revision': '2026-01',
              'priority': 0,
              'enabled': true,
              'termCount': 310000,
            },
          ];
        case 'deleteDictionary':
          return <Object?>[];
        case 'aiProfiles':
          return <Object?, Object?>{
            'profiles': const <Object?>[],
            'targetLanguage': 'Bahasa Indonesia',
          };
      }
      return null;
    });
    messenger.setMockMethodCallHandler(
      hiyoriSystemChannel,
      (MethodCall call) async => null,
    );
  });

  tearDown(() {
    messenger.setMockMethodCallHandler(hiyoriChannel, null);
    messenger.setMockMethodCallHandler(hiyoriSystemChannel, null);
  });

  test('deleteDictionary sends the id and swaps in the native list', () async {
    final AppState state = AppState();
    addTearDown(state.dispose);
    state.dictionaries = <DictionaryInfo>[
      const DictionaryInfo(id: 7, title: 'JMdict', termCount: 310000),
    ];

    await state.deleteDictionary(state.dictionaries.single);

    final MethodCall call = calls.singleWhere(
      (MethodCall call) => call.method == 'deleteDictionary',
    );
    expect(call.arguments, <Object?, Object?>{'id': 7});
    expect(state.dictionaries, isEmpty);
    expect(state.notice, contains('JMdict'));
  });

  test('clearAiCache invokes the native method', () async {
    final AppState state = AppState();
    addTearDown(state.dispose);

    await state.clearAiCache();

    expect(
      calls.map((MethodCall call) => call.method),
      contains('clearAiCache'),
    );
    expect(state.notice, contains('Cache'));
  });

  testWidgets('dictionary row deletes after confirmation', (tester) async {
    final AppState state = AppState();
    addTearDown(state.dispose);
    state.dictionaries = <DictionaryInfo>[
      const DictionaryInfo(id: 7, title: 'JMdict', termCount: 310000),
    ];

    await tester.pumpWidget(
      MaterialApp(
        theme: HiyoriTheme.light(),
        home: Scaffold(
          body: SingleChildScrollView(
            child: DictionarySectionCard(state: state),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // initState refreshes the list; the mock answers with the same single row.
    expect(find.byKey(const Key('dictionary-delete-7')), findsOneWidget);
    expect(find.byKey(const Key('dictionary-row-7')), findsOneWidget);

    await tester.tap(find.byKey(const Key('dictionary-delete-7')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('dictionary-delete-confirm')), findsOneWidget);

    // Cancel keeps it: no native call, row still there.
    await tester.tap(find.text('Batal'));
    await tester.pumpAndSettle();
    expect(
      calls.where((MethodCall call) => call.method == 'deleteDictionary'),
      isEmpty,
    );
    expect(find.byKey(const Key('dictionary-row-7')), findsOneWidget);

    await tester.tap(find.byKey(const Key('dictionary-delete-7')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('dictionary-delete-accept')));
    await tester.pump(); // allow the async deleteDictionary to finish + notifyListeners
    await tester.pumpAndSettle();

    final MethodCall call = calls.singleWhere(
      (MethodCall call) => call.method == 'deleteDictionary',
    );
    expect(call.arguments, <Object?, Object?>{'id': 7});
    // The native side answered with an empty list, so the row is gone.
    expect(find.byKey(const Key('dictionary-row-7')), findsNothing);
  });

  testWidgets('AI cache button clears after confirmation', (tester) async {
    final AppState state = AppState();
    addTearDown(state.dispose);

    await tester.pumpWidget(
      MaterialApp(
        theme: HiyoriTheme.light(),
        home: Scaffold(
          body: SingleChildScrollView(
            child: AiSettingsCard(state: state),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final Finder clearButton = find.byKey(const Key('ai-cache-clear'));
    await tester.ensureVisible(clearButton);
    await tester.pumpAndSettle();
    await tester.tap(clearButton);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('ai-cache-confirm')), findsOneWidget);

    await tester.tap(find.byKey(const Key('ai-cache-accept')));
    await tester.pumpAndSettle();

    expect(
      calls.map((MethodCall call) => call.method),
      contains('clearAiCache'),
    );
  });
}
