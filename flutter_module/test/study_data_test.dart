import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hiyori_flutter/main.dart';
import 'package:hiyori_flutter/theme/hiyori_theme.dart';
import 'package:hiyori_flutter/vocabulary/vocabulary_models.dart';
import 'package:material_ui/material_ui.dart';

/// Immersion notes, backup, AnkiDroid progress and the media scan, against a stand-in native side.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final calls = <MethodCall>[];
  final answers = <String, Object?>{};
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  Iterable<MethodCall> called(String method) =>
      calls.where((MethodCall call) => call.method == method);

  setUp(() {
    calls.clear();
    answers.clear();
    messenger.setMockMethodCallHandler(hiyoriChannel, (MethodCall call) async {
      calls.add(call);
      final Object? answer = answers[call.method];
      if (answer is PlatformException) throw answer;
      return answer;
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

  Future<void> show(WidgetTester tester, Widget child) => tester.pumpWidget(
    MaterialApp(
      theme: HiyoriTheme.light(),
      home: Scaffold(body: SingleChildScrollView(child: child)),
    ),
  );

  const card = <Object?, Object?>{
    'id': 1,
    'expression': '食べる',
    'learningState': 2,
  };

  test('watch time counts only a moving picture and each line once', () {
    final meter = ImmersionMeter();
    meter.tick(0, playing: true, cue: -1, nowMs: 0);
    meter.tick(200, playing: true, cue: 0, nowMs: 200);
    meter.tick(400, playing: true, cue: 0, nowMs: 400);
    meter.tick(400, playing: true, cue: 0, nowMs: 600); // buffering
    meter.tick(400, playing: false, cue: 0, nowMs: 60000); // paused
    meter.tick(600, playing: true, cue: 1, nowMs: 60200);
    meter.tick(200, playing: true, cue: 0, nowMs: 60400); // heard again
    expect(meter.take(), (800, 2));
    expect(meter.take(), (0, 0));
    // A tick after a long gap cannot add the gap.
    meter.tick(5000, playing: true, nowMs: 900000);
    expect(meter.watchMs, 1000);
    // The same row number in another subtitle is another line.
    meter.newTrack();
    meter.tick(5200, playing: true, cue: 0, nowMs: 900200);
    expect(meter.take(), (1200, 1));
  });

  /// Eight weeks up to 27 December 2026; the values land on single days.
  List<ImmersionWeek> weeks(Map<String, (int, int, int)> days) {
    final first = DateTime(2026, 11, 2);
    return ImmersionWeek.listFrom([
      for (var i = 0; i < 56; i++)
        () {
          final date = DateTime(first.year, first.month, first.day + i)
              .toIso8601String()
              .substring(0, 10);
          final (minutes, lines, words) = days[date] ?? (0, 0, 0);
          return <Object?, Object?>{
            'date': date,
            'watchMs': minutes * 60000,
            'lines': lines,
            'words': words,
          };
        }(),
    ]);
  }

  testWidgets('the study note opens charts that answer to taps', (tester) async {
    tester.view
      ..physicalSize = const Size(360, 900)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await show(tester, ImmersionNote(weeks: weeks(const {})));
    expect(find.byKey(const Key('immersion-note')), findsNothing);

    await show(
      tester,
      ImmersionNote(
        weeks: weeks(const {
          '2026-12-21': (100, 300, 10),
          '2026-12-23': (33, 112, 8),
          '2026-12-16': (24, 60, 3),
        }),
      ),
    );
    for (final figure in ['2 j 13 mnt', '412', '18']) {
      expect(find.text(figure), findsOneWidget);
    }
    await tester.tap(find.byKey(const Key('immersion-note')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    String text(String key) => tester.widget<Text>(find.byKey(Key(key))).data!;
    expect(text('immersion-total'), '2 j 13 mnt');
    expect(text('immersion-change'), contains('1 j 49 mnt lebih banyak'));
    expect(find.text('2 dari 7'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('bar-Rabu, 23 Des')));
    await tester.pumpAndSettle();
    expect(find.text('Rabu, 23 Des'), findsOneWidget);
    expect(find.text('33 mnt'), findsOneWidget);

    expect(ImmersionMetric.lines.format(1234567), '1.234.567');
    expect(ImmersionMetric.lines.format(412), '412');
    expect(ImmersionMetric.watch.format(20000), '<1 mnt');
    await tester.tap(find.text('Dialog'));
    await tester.pumpAndSettle();
    expect(text('immersion-total'), '412');

    await tester.tap(find.byKey(const ValueKey('bar-14 Des – 20 Des')));
    await tester.pumpAndSettle();
    expect(text('immersion-total'), '60');
    expect(find.text('Rabu, 16 Des'), findsOneWidget);
    expect(find.byKey(const ValueKey('bar-Rabu, 16 Des')), findsOneWidget);
  });

  test('quiet anki sync skips an empty list and never asks for permission', () async {
    answers['bootstrap'] = <Object?, Object?>{};
    final state = AppState();
    addTearDown(state.dispose);
    await state.bootstrap();
    await state.syncAnki(quiet: true);
    expect(called('syncAnki'), isEmpty);

    state.vocabulary = [VocabularyEntry.fromMap(const {'expression': '食べる'})];
    answers['syncAnki'] = <Object?, Object?>{'status': 'permissionMissing'};
    await state.syncAnki(quiet: true);
    expect(called('ankiRequestPermission'), isEmpty);
    expect(state.vocabulary, hasLength(1));
    expect(state.notice, isNull);

    answers['syncAnki'] = <Object?, Object?>{
      'status': 'ready',
      'changed': 1,
      'vocabulary': [card],
    };
    await state.syncAnki();
    expect(state.isKnown(const WordToken(surface: '食べ', baseForm: '食べる')), isTrue);
    expect(state.isKnown(const WordToken(surface: '飲む', baseForm: '飲む')), isFalse);
    expect(state.notice, '1 kata diperbarui dari Anki · 1 hafal.');
  });

  testWidgets('known words lose their reading, new words keep it', (tester) async {
    answers['tokenize'] = <Object?>[
      for (final (surface, base, reading) in [
        ('食べ', '食べる', 'たべ'),
        ('水', '水', 'みず'),
      ])
        <Object?, Object?>{
          'surface': surface,
          'baseForm': base,
          'reading': reading,
          'ruby': [
            {'text': surface, 'reading': reading},
          ],
        },
    ];
    final state = AppState()
      ..vocabulary = [VocabularyEntry.fromMap(card)]
      ..cues = const [SubtitleCue(index: 0, startMs: 0, endMs: 1000, text: '食べ水')];
    addTearDown(state.dispose);
    Future<void> pump() async {
      await tester.pumpWidget(
        MaterialApp(
          theme: HiyoriTheme.light(),
          home: Scaffold(
            body: ListenableBuilder(
              listenable: state,
              builder: (_, _) => PortraitTranscriptFeed(state: state, onSeek: (_) {}),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    await pump();
    expect(find.text('食べ'), findsOneWidget);
    expect(find.text('たべ'), findsNothing);
    expect(find.text('tabe'), findsNothing);
    expect(find.text('みず'), findsOneWidget);
    expect(find.text('mizu'), findsOneWidget);

    await state.setReaderPreferences(hideKnown: false);
    await tester.pumpAndSettle();
    expect(find.text('たべ'), findsOneWidget);
    expect((called('setReaderPreferences').single.arguments as Map)['hideKnown'], isFalse);

    // Asking for kana is asking for every reading.
    await state.setReaderPreferences(hideKnown: true);
    await tester.tap(find.byKey(const Key('transcript-reading-mode')));
    await tester.pumpAndSettle();
    expect(find.text('たべ'), findsOneWidget);
  });

  testWidgets('backup leaves keys out unless switched on, restore asks first', (tester) async {
    answers['bootstrap'] = <Object?, Object?>{
      'vocabulary': [card],
      'externalVideo': {'uri': 'content://shared'},
    };
    answers['importBackup'] = <Object?, Object?>{
      'cards': 1,
      'translations': 340,
      'keysMissing': true,
    };
    final state = AppState();
    addTearDown(state.dispose);
    await show(tester, BackupCard(state: state));
    await tester.tap(find.byKey(const Key('backup-save')));
    await tester.pumpAndSettle();
    expect(called('exportBackup').single.arguments, {'includeKeys': false});

    await tester.tap(find.byKey(const Key('backup-include-keys')));
    await tester.pumpAndSettle();
    expect(find.textContaining('tanpa enkripsi'), findsOneWidget);
    await tester.tap(find.byKey(const Key('backup-share')));
    await tester.pumpAndSettle();
    expect(called('shareBackup').single.arguments, {'includeKeys': true});

    await tester.tap(find.byKey(const Key('backup-restore')));
    await tester.pumpAndSettle();
    expect(called('importBackup'), isEmpty);
    await tester.tap(find.byKey(const Key('backup-restore-accept')));
    await tester.pumpAndSettle();
    expect(state.vocabulary.single.expression, '食べる');
    expect(state.restores, 1);
    expect(state.mediaUri, isNull, reason: 'the shared video must not reopen');
    expect(state.notice, contains('340 terjemahan'));
    expect(state.notice, contains('API key'));
  });

  testWidgets('scan settings are saved and scanned with', (tester) async {
    Map<Object?, Object?> settings({bool gallery = false}) => {
      'enabled': true,
      'gallery': gallery,
      'galleryAccess': 'none',
      'allFiles': false,
      'minDurationMs': 60000,
      'keywords': ['trailer'],
      'folders': [
        {'uri': 'content://tree/a', 'label': 'primary:Anime', 'readable': false},
      ],
      'excludedFolders': ['primary:Anime/Sample'],
      'hidden': 2,
      'videos': 12,
    };
    answers['scanSettings'] = settings();
    answers['saveScanSettings'] = settings();
    answers['scanMedia'] = <Object?, Object?>{'videos': 12, 'subtitles': 9};
    answers['requestVideoAccess'] = 'none';
    final state = AppState();
    addTearDown(state.dispose);
    await show(tester, MediaScanCard(state: state));
    await tester.pumpAndSettle();
    expect(find.text('Anime'), findsOneWidget);
    expect(find.textContaining('Izin hilang'), findsOneWidget);

    // Refused access leaves the switch off.
    await tester.tap(find.byKey(const Key('scan-gallery')));
    await tester.pumpAndSettle();
    expect(called('saveScanSettings'), isEmpty);

    answers['requestVideoAccess'] = 'full';
    await tester.tap(find.byKey(const Key('scan-gallery')));
    await tester.pumpAndSettle();
    expect(called('saveScanSettings').single.arguments, {'gallery': true});
    expect(called('scanMedia'), hasLength(1));
    expect(state.notice, '12 video ditemukan · 9 dengan subtitle.');

    Future<Object?> change(Finder button) async {
      calls.clear();
      await tester.ensureVisible(button);
      await tester.tap(button);
      await tester.pumpAndSettle();
      return called('saveScanSettings').singleOrNull?.arguments;
    }

    expect(await change(find.byKey(const Key('scan-minimum-0'))), {'minDurationMs': 0});
    await tester.enterText(find.byKey(const Key('scan-keyword')), ' TRAILER ');
    expect(await change(find.byTooltip('Tambah kata kunci')), isNull);
    await tester.enterText(find.byKey(const Key('scan-keyword')), 'NCOP');
    expect(await change(find.byTooltip('Tambah kata kunci')), {
      'keywords': ['trailer', 'NCOP'],
    });
    expect(
      await change(find.byTooltip('Hapus Anime dari daftar')),
      {'removeFolder': 'content://tree/a'},
    );
    expect(await change(find.byKey(const Key('scan-show-hidden'))), {'showHidden': true});
  });

  testWidgets('the pause button saves what was watched', (tester) async {
    tester.view
      ..physicalSize = const Size(800, 360)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final state = AppState()
      ..mediaUri = 'content://video'
      ..playerOrientation = 'landscape';
    addTearDown(state.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: HiyoriTheme.light(),
        home: Scaffold(
          body: PlayerCard(
            state: state,
            fullscreen: true,
            surfaceBuilder: (_) => const SizedBox(),
          ),
        ),
      ),
    );
    await tester.tap(find.byIcon(Icons.play_arrow));
    await tester.pump();
    state.meterPlayback(0, playing: true);
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
    state.meterPlayback(200, playing: true);
    await tester.tap(find.byIcon(Icons.pause));
    await tester.pump();
    final saved = called('recordActivity').single.arguments as Map;
    expect(saved['watchMs'], greaterThan(0));
    await tester.pumpWidget(const SizedBox());
  });

  test('playback sends watched time and the length of the video', () async {
    final state = AppState()..mediaUri = 'content://video';
    addTearDown(state.dispose);
    await state.persistPlaybackPosition(5000, durationMs: 60000);
    expect(called('savePlaybackPosition').single.arguments, {
      'uri': 'content://video',
      'positionMs': 5000,
      'durationMs': 60000,
    });
    await state.saveActivity();
    expect(called('recordActivity'), isEmpty, reason: 'nothing was watched');
  });
}
