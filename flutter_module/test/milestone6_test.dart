import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hiyori_flutter/main.dart';
import 'package:hiyori_flutter/player/player_hud.dart';
import 'package:hiyori_flutter/theme/hiyori.dart';
import 'package:material_ui/material_ui.dart';

Map<Object?, Object?> _sourcePayload({
  required String uri,
  required String title,
  String? subtitle,
}) {
  return <Object?, Object?>{
    'uri': uri,
    'title': title,
    'subtitleName': subtitle,
    'positionMs': 250000,
    'durationMs': 1000000,
    'progress': 0.25,
    'hasSubtitle': subtitle != null,
    'updatedAt': 1,
  };
}

final List<Map<Object?, Object?>> _libraryPayload = <Map<Object?, Object?>>[
  _sourcePayload(
    uri: 'content://media/episode-01.mp4',
    title: 'Episode 01',
    subtitle: 'episode-01.ass',
  ),
];

Future<AppState> _bootstrappedState(
  WidgetTester tester, {
  required Future<Object?> Function(MethodCall call) onSourceCall,
}) async {
  final AppState state = AppState();
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    hiyoriChannel,
    (MethodCall call) async {
      switch (call.method) {
        case 'bootstrap':
          return <Object?, Object?>{
            'cards': const <Object?>[],
            'sampleCues': const <Object?>[],
            'sources': _libraryPayload,
          };
        case 'refreshSources':
          return <Object?, Object?>{'sources': _libraryPayload};
        case 'openSource':
        case 'relinkSource':
        case 'pickSubtitle':
        case 'parseSubtitle':
          return onSourceCall(call);
      }
      return null;
    },
  );
  await state.bootstrap();
  return state;
}

Widget _libraryHarness(AppState state) {
  return MaterialApp(
    theme: HiyoriTheme.light(),
    home: MediaQuery(
      data: const MediaQueryData(size: Size(390, 844)),
      child: ListenableBuilder(
        listenable: state,
        builder: (BuildContext context, Widget? child) =>
            Scaffold(body: LibraryPage(state: state)),
      ),
    ),
  );
}

Widget _hudHarness(Widget child) {
  return MaterialApp(
    theme: HiyoriTheme.dark(),
    home: Scaffold(body: Center(child: SizedBox(width: 320, height: 180, child: child))),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('PlayerHud', () {
    testWidgets('play/pause icon follows the native isPlaying state', (
      WidgetTester tester,
    ) async {
      final ValueNotifier<bool> playing = ValueNotifier<bool>(false);
      final HudVisibility hud = HudVisibility();
      addTearDown(playing.dispose);
      addTearDown(hud.dispose);

      await tester.pumpWidget(
        _hudHarness(
          PlayerHud(
            visibility: hud,
            isPlaying: playing,
            onTogglePlay: () => playing.value = !playing.value,
          ),
        ),
      );

      expect(find.byTooltip('Putar'), findsOneWidget);
      expect(find.byIcon(Icons.play_arrow), findsOneWidget);

      await tester.tap(find.byKey(const Key('player-play-toggle')));
      await tester.pump();
      expect(find.byTooltip('Jeda'), findsOneWidget);
      expect(find.byIcon(Icons.pause), findsOneWidget);

      playing.value = false;
      await tester.pump();
      expect(find.byTooltip('Putar'), findsOneWidget);
    });

    testWidgets('HUD hides 3 s after playback starts and returns on tap', (
      WidgetTester tester,
    ) async {
      final ValueNotifier<bool> playing = ValueNotifier<bool>(true);
      final HudVisibility hud = HudVisibility();
      addTearDown(playing.dispose);
      addTearDown(hud.dispose);

      await tester.pumpWidget(
        _hudHarness(
          PlayerHud(visibility: hud, isPlaying: playing, onTogglePlay: () {}),
        ),
      );
      hud.setPlaying(true);
      await tester.pump();
      expect(_hudOpacity(tester), 1);

      await tester.pump(const Duration(milliseconds: 2500));
      expect(hud.visible, isTrue, reason: 'still inside the 3 s hold');
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pumpAndSettle();
      expect(hud.visible, isFalse);
      expect(_hudOpacity(tester), 0);
      expect(_hudIgnoresPointer(tester), isTrue);

      hud.toggle();
      await tester.pump();
      expect(hud.visible, isTrue);
      expect(_hudOpacity(tester), 1);
      expect(_hudIgnoresPointer(tester), isFalse);

      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      expect(hud.visible, isFalse, reason: 'timer restarted after the tap');

      hud.setPlaying(false);
      await tester.pump();
      expect(hud.visible, isTrue, reason: 'a paused player keeps controls up');
      await tester.pump(const Duration(seconds: 4));
      expect(hud.visible, isTrue, reason: 'no auto-hide while paused');
    });

    testWidgets('speed chip cycles 1.0x → 1.25x → 1.5x → 2.0x → 0.75x', (
      WidgetTester tester,
    ) async {
      final ValueNotifier<double> speed = ValueNotifier<double>(1);
      final List<double> applied = <double>[];
      addTearDown(speed.dispose);

      await tester.pumpWidget(
        _hudHarness(
          Center(
            child: PlayerSpeedButton(
              speed: speed,
              onChanged: (double value) {
                applied.add(value);
                speed.value = value;
              },
            ),
          ),
        ),
      );
      expect(find.text('1.0x'), findsOneWidget);

      for (final String label in <String>[
        '1.25x',
        '1.5x',
        '2.0x',
        '0.75x',
        '1.0x',
      ]) {
        await tester.tap(find.byKey(const Key('player-speed')));
        await tester.pump();
        expect(find.text(label), findsOneWidget);
      }
      expect(applied, <double>[1.25, 1.5, 2.0, 0.75, 1.0]);
    });

    test('formatSpeedLabel keeps one or two decimals', () {
      expect(formatSpeedLabel(1), '1.0x');
      expect(formatSpeedLabel(0.75), '0.75x');
      expect(formatSpeedLabel(2), '2.0x');
      expect(nextSpeed(2), 0.75);
    });
  });

  group('Library relaunch', () {
    testWidgets('SOURCE_UNREADABLE offers a working Relink', (
      WidgetTester tester,
    ) async {
      final AppState state = await _bootstrappedState(
        tester,
        onSourceCall: (MethodCall call) async {
          if (call.method == 'openSource') {
            throw PlatformException(
              code: 'SOURCE_UNREADABLE',
              message: 'Izin untuk "Episode 01" sudah dicabut.',
            );
          }
          return <Object?, Object?>{
            'uri': 'content://media/episode-01.mp4',
            'title': 'Episode 01',
            'resumeMs': 250000,
            'subtitleUri': null,
            'subtitleReadable': true,
          };
        },
      );

      await tester.pumpWidget(_libraryHarness(state));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Episode\u00A001'));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('relink-prompt')), findsOneWidget);
      expect(find.text('Video tidak dapat dibaca'), findsOneWidget);
      expect(find.text('Relink video'), findsOneWidget);
      expect(state.mediaUri, isNull);

      await tester.tap(find.byKey(const Key('relink-action')));
      await tester.pumpAndSettle();

      expect(state.relinkPrompt, isNull);
      expect(state.mediaUri, 'content://media/episode-01.mp4');
      expect(state.pendingResumeMs, 250000);
      expect(find.byKey(const Key('relink-prompt')), findsNothing);
    });

    testWidgets('unreadable subtitle offers a subtitle relink', (
      WidgetTester tester,
    ) async {
      final AppState state = await _bootstrappedState(
        tester,
        onSourceCall: (MethodCall call) async {
          if (call.method == 'pickSubtitle') {
            final Map<Object?, Object?> arguments =
                call.arguments as Map<Object?, Object?>;
            expect(arguments['videoUri'], 'content://media/episode-01.mp4');
            return <Object?, Object?>{
              'uri': 'content://media/episode-01.ass',
              'name': 'episode-01.ass',
              'mimeType': 'application/x-ass',
              'language': 'japanese',
              'cues': <Object?>[
                <Object?, Object?>{
                  'index': 0,
                  'startMs': 0,
                  'endMs': 2000,
                  'text': 'おはよう',
                },
              ],
            };
          }
          return <Object?, Object?>{
            'uri': 'content://media/episode-01.mp4',
            'title': 'Episode 01',
            'resumeMs': 0,
            'subtitleUri': 'content://media/episode-01.ass',
            'subtitleName': 'episode-01.ass',
            'subtitleReadable': false,
          };
        },
      );

      await tester.pumpWidget(_libraryHarness(state));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Episode\u00A001'));
      await tester.pumpAndSettle();

      expect(find.text('Subtitle tidak dapat dibaca'), findsOneWidget);
      expect(find.text('Pilih subtitle'), findsOneWidget);

      await tester.tap(find.byKey(const Key('relink-action')));
      await tester.pumpAndSettle();

      expect(state.relinkPrompt, isNull);
      expect(state.subtitleName, 'episode-01.ass');
      expect(state.cues, hasLength(1));
      expect(find.byKey(const Key('relink-prompt')), findsNothing);
    });

    testWidgets('a readable saved subtitle is restored when reopening', (
      WidgetTester tester,
    ) async {
      final AppState state = await _bootstrappedState(
        tester,
        onSourceCall: (MethodCall call) async {
          if (call.method == 'parseSubtitle') {
            return <Object?, Object?>{
              'uri': 'content://media/episode-01.ass',
              'name': 'episode-01.ass',
              'mimeType': 'application/x-ass',
              'language': 'japanese',
              'cues': <Object?>[
                <Object?, Object?>{
                  'index': 0,
                  'startMs': 0,
                  'endMs': 2000,
                  'text': 'おはよう',
                },
                <Object?, Object?>{
                  'index': 1,
                  'startMs': 2000,
                  'endMs': 4000,
                  'text': '今日はいい天気ですね',
                },
              ],
            };
          }
          return <Object?, Object?>{
            'uri': 'content://media/episode-01.mp4',
            'title': 'Episode 01',
            'resumeMs': 250000,
            'subtitleUri': 'content://media/episode-01.ass',
            'subtitleName': 'episode-01.ass',
            'subtitleReadable': true,
          };
        },
      );

      await tester.pumpWidget(_libraryHarness(state));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Episode\u00A001'));
      await tester.pumpAndSettle();

      expect(state.relinkPrompt, isNull);
      expect(state.cues, hasLength(2));
      expect(state.subtitleName, 'episode-01.ass');
    });
  });
}

double _hudOpacity(WidgetTester tester) {
  final AnimatedOpacity opacity = tester.widget<AnimatedOpacity>(
    find.byKey(const Key('player-hud')),
  );
  return opacity.opacity;
}

bool _hudIgnoresPointer(WidgetTester tester) {
  final IgnorePointer pointer = tester.widget<IgnorePointer>(
    find
        .ancestor(
          of: find.byKey(const Key('player-hud')),
          matching: find.byType(IgnorePointer),
        )
        .first,
  );
  return pointer.ignoring;
}
