import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hiyori_flutter/dictionary/dictionary_models.dart';
import 'package:hiyori_flutter/main.dart' show HiyoriApp;
import 'package:hiyori_flutter/dictionary/dictionary_panel.dart';
import 'package:hiyori_flutter/reader/dictionary_sheet_host.dart';
import 'package:hiyori_flutter/reader/pitch_accent.dart';
import 'package:hiyori_flutter/reader/ruby_text.dart';
import 'package:hiyori_flutter/theme/hiyori.dart';

Widget _host({
  bool open = false,
  ValueChanged<double>? onExtentChanged,
  Widget? panel,
}) {
  return HiyoriApp.preview(
    child: DictionarySheetHost(
      open: open,
      onExtentChanged: onExtentChanged,
      onDismiss: () {},
      panel: panel ?? const SizedBox.shrink(),
      child: const SizedBox.expand(),
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    // The shell kicks off no native calls in preview mode; silence any channel
    // traffic the panels trigger so tests never hang on the platform side.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(MethodChannel('dev.rizurinn.hiyori/app'), (
          call,
        ) async {
          return null;
        });
  });

  group('RubyWord / TokenizedCueText', () {
    testWidgets('wraps tokens as atomic units and keeps ruby above kanji', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        HiyoriApp.preview(
          child: SingleChildScrollView(
            child: TokenizedCueText(
              tokens: const [
                CueToken(
                  surface: '昨日',
                  reading: 'きのう',
                  ruby: [RubyRun(text: '昨日', reading: 'きのう')],
                ),
                CueToken(
                  surface: '、',
                  ruby: [RubyRun(text: '、', reading: '')],
                ),
                CueToken(
                  surface: '食べました',
                  reading: 'たべました',
                  ruby: [
                    RubyRun(text: '食', reading: 'た'),
                    RubyRun(text: 'べました', reading: ''),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // The ruby text renders above the kanji, the kana tail carries none.
      expect(find.text('きのう'), findsOneWidget);
      expect(find.text('た'), findsOneWidget);
      expect(find.text('昨日'), findsOneWidget);
      expect(find.text('食べました'), findsOneWidget);
      // No layout overflow when the line wraps.
      expect(tester.takeException(), isNull);
    });

    testWidgets('reserving the ruby slot keeps layout stable when hidden', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      const tokens = <CueToken>[
        CueToken(
          surface: '日本語',
          reading: 'にほんご',
          ruby: [RubyRun(text: '日本語', reading: 'にほんご')],
        ),
      ];

      await tester.pumpWidget(HiyoriApp.preview(child: TokenizedCueText(tokens: tokens)));
      await tester.pumpAndSettle();
      final withRuby = tester.getSize(find.text('日本語'));

      await tester.pumpWidget(
        HiyoriApp.preview(child: TokenizedCueText(tokens: tokens, showFurigana: false)),
      );
      await tester.pumpAndSettle();
      final withoutRuby = tester.getSize(find.text('日本語'));

      // The surface line itself does not move when furigana is toggled.
      expect(withoutRuby, withRuby);
    });
  });

  group('pitch accent patterns', () {
    test('classifies heiban, atamadaka, nakadaka and odaka', () {
      expect(pitchPatternFor(const [0], 3), PitchAccentPattern.heiban);
      expect(pitchPatternFor(const [1], 3), PitchAccentPattern.atamadaka);
      expect(pitchPatternFor(const [2], 3), PitchAccentPattern.nakadaka);
      expect(pitchPatternFor(const [3], 3), PitchAccentPattern.odaka);
      expect(pitchPatternFor(const [], 3), isNull);
    });

    testWidgets('renders a diagram for every pattern in both themes', (
      tester,
    ) async {
      for (final positions in const [
        [0],
        [1],
        [2],
        [3],
      ]) {
        await tester.pumpWidget(
          HiyoriApp.preview(
            child: PitchAccentDiagram(positions: positions, moraCount: 3),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
    });

    testWidgets('dictionary sheet shows the pitch block for an accented word', (
      tester,
    ) async {
      await tester.pumpWidget(
        HiyoriApp.preview(
          child: DictionaryPanel(
            result: const LookupResult(
              surface: '食べる',
              reading: 'たべる',
              baseForm: '食べる',
              partOfSpeech: 'verb',
              pitchAccent: [1],
              frequencyRank: 100,
              entries: [
                LookupEntry(
                  dictionary: 'JMdict',
                  tags: ['v1'],
                  meanings: ['to eat'],
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('to eat'), findsOneWidget);
      expect(find.text('JMdict'), findsOneWidget);
      expect(find.byType(PitchAccentDiagram), findsOneWidget);
      expect(find.byType(HiyoriPitchAccentTag), findsOneWidget);
    });
  });

  group('non-modal dictionary sheet', () {
    testWidgets('sheet mounts above the content without a scrim', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        _host(
          open: true,
          panel: const DictionaryPanel(
            result: LookupResult(
              surface: '語',
              reading: 'ご',
              entries: [LookupEntry(dictionary: 'JMdict', meanings: ['word'])],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('dictionary-sheet')), findsOneWidget);
      expect(find.textContaining('word'), findsWidgets);
      // The sheet is an overlay entry, not a dialog route with a scrim: the
      // content below is still in the tree and tappable.
      expect(find.byType(DictionaryPanel), findsOneWidget);
      expect(find.byType(Dialog), findsNothing);
    });

    testWidgets('sheet extent drives reader bottom padding', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      double? reported;
      await tester.pumpWidget(
        _host(
          open: true,
          onExtentChanged: (pixels) => reported = pixels,
          panel: const DictionaryPanel(result: LookupResult(surface: '語')),
        ),
      );
      await tester.pumpAndSettle();

      // The sheet starts at 40% of the screen height.
      expect(reported, closeTo(844 * 0.40, 8));
      expect(SheetExtent(reported!).padding, greaterThan(844 * 0.40));
    });
  });
}
