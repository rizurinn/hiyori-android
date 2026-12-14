import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hiyori_flutter/ai/ai_explanation.dart';

Widget _host(Widget child) {
  return MaterialApp(
    theme: ThemeData.light(),
    home: Scaffold(body: SingleChildScrollView(child: child)),
  );
}

void main() {
  testWidgets('empty sentence collapses to nothing', (tester) async {
    await tester.pumpWidget(
      _host(
        AiExplainSection(sentence: '  ', onExplain: () {}),
      ),
    );
    await tester.pump();

    expect(find.text('AI Explain'), findsNothing);
  });

  testWidgets('idle state invites the first explanation', (tester) async {
    await tester.pumpWidget(
      _host(
        AiExplainSection(sentence: '今日は店へ行きます。', onExplain: () {}),
      ),
    );
    await tester.pump();

    expect(find.text('AI Explain'), findsOneWidget);
    expect(find.text('今日は店へ行きます。'), findsOneWidget);
    expect(
      find.text('Minta terjemahan kontekstual + poin tata bahasa untuk kalimat ini.'),
      findsOneWidget,
    );
  });

  testWidgets('loading state shows skeletons and disables the button', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(
        AiExplainSection(sentence: '文', loading: true, onExplain: () {}),
      ),
    );
    await tester.pump();

    expect(find.byType(LinearProgressIndicator), findsNothing);
    final IconButton button = tester.widget(
      find.widgetWithIcon(IconButton, Icons.refresh_rounded),
    );
    expect(button.onPressed, isNull);
  });

  testWidgets('error state shows the message from the native side', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(
        AiExplainSection(
          sentence: '文',
          error: 'AI_AUTH',
          onExplain: () {},
        ),
      ),
    );
    await tester.pump();

    expect(find.text('AI_AUTH'), findsOneWidget);
    expect(find.byIcon(Icons.cloud_off_rounded), findsOneWidget);
  });

  testWidgets('explanation renders translation, nuance and grammar points', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(
        AiExplainSection(
          sentence: '今日は店へ行きます。',
          explanation: const AiExplanation(
            translation: 'Hari ini aku ke toko.',
            nuance: 'Kasual, bicara dengan teman.',
            grammar: <String>['〜へ: penanda arah.', '〜ます: bentuk sopan.'],
            cached: false,
          ),
          onExplain: () {},
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Hari ini aku ke toko.'), findsOneWidget);
    expect(find.text('Kasual, bicara dengan teman.'), findsOneWidget);
    expect(find.text('〜へ: penanda arah.'), findsOneWidget);
    expect(find.text('〜ます: bentuk sopan.'), findsOneWidget);
    expect(find.text('cache'), findsNothing);
  });

  testWidgets('cached answers carry the offline chip', (tester) async {
    await tester.pumpWidget(
      _host(
        AiExplainSection(
          sentence: '文',
          explanation: const AiExplanation(
            translation: 'Terjemahan.',
            nuance: '',
            grammar: <String>[],
            cached: true,
          ),
          onExplain: () {},
        ),
      ),
    );
    await tester.pump();

    expect(find.text('cache'), findsOneWidget);
  });

  testWidgets('tapping refresh asks for a fresh explanation', (tester) async {
    var asked = 0;
    await tester.pumpWidget(
      _host(
        AiExplainSection(sentence: '文', onExplain: () => asked++),
      ),
    );
    await tester.pump();

    await tester.tap(find.byIcon(Icons.refresh_rounded));
    expect(asked, 1);
  });
}
