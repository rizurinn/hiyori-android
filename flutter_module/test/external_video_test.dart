import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hiyori_flutter/main.dart';
import 'package:hiyori_flutter/vocabulary/vocabulary_models.dart';

/// A video shared into Hiyori from another app (`ACTION_VIEW` on a `video/*`
/// URI) reaches Dart in two shapes: as the `externalVideo` event when the app
/// is already running, and as the `externalVideo` key of the `bootstrap`
/// payload on a cold start. Both used to be dropped: the event had no `case`
/// in `_onNativeCall` and `bootstrap` never read the key, so "share to Hiyori"
/// opened the app and played nothing.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final calls = <MethodCall>[];
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  Map<Object?, Object?> bootstrapPayload({Object? externalVideo}) {
    return <Object?, Object?>{
      'language': 'JAPANESE',
      'pauseOnLookup': true,
      'subtitleOffsetMs': 0,
      'subtitleScale': 1.0,
      'subtitleBottomPadding': 0.08,
      'playbackSpeed': 1.0,
      'playerVolume': 1.0,
      'seekIntervalMs': 10000,
      'cards': const <Object?>[],
      'vocabulary': const <Object?>[],
      'sources': const <Object?>[],
      'externalVideo': externalVideo,
    };
  }

  setUp(() {
    calls.clear();
    messenger.setMockMethodCallHandler(hiyoriChannel, (MethodCall call) async {
      calls.add(call);
      switch (call.method) {
        case 'bootstrap':
          return bootstrapPayload();
        case 'refreshSources':
          return <Object?, Object?>{'sources': const <Object?>[]};
        case 'parseSubtitle':
          return <Object?, Object?>{
            'uri': call.arguments['uri'],
            'name': 'episode-01.ass',
            'mimeType': 'application/x-ass',
            'language': 'ja',
            'cues': const <Object?>[],
          };
      }
      return null;
    });
    messenger.setMockMethodCallHandler(hiyoriSystemChannel, (MethodCall call) async {
      calls.add(call);
      return null;
    });
  });

  tearDown(() {
    messenger.setMockMethodCallHandler(hiyoriChannel, null);
    messenger.setMockMethodCallHandler(hiyoriSystemChannel, null);
  });

  test('externalVideo event opens the shared video and its subtitle', () async {
    final AppState state = AppState();
    addTearDown(state.dispose);

    // Native sends this from `HiyoriNativeBridge.receiveExternalVideo`.
    await messenger.handlePlatformMessage(
      hiyoriChannel.name,
      const StandardMethodCodec().encodeMethodCall(
        const MethodCall('externalVideo', <String, Object?>{
          'uri': 'content://media/router/episode-01.mp4',
          'title': 'episode-01.mp4',
          'resumeMs': 42000,
          'subtitleName': 'episode-01.ass',
          'subtitleUri': 'file:///data/user/0/dev.rizurinn.hiyori/files/subtitles/ep1.ass',
          'subtitleReadable': true,
        }),
      ),
      (_) {},
    );
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);

    expect(state.mediaUri, 'content://media/router/episode-01.mp4');
    expect(state.sourceTitle, 'episode-01.mp4');
    expect(state.pendingResumeMs, 42000);
    expect(state.subtitleName, 'episode-01.ass');
    expect(state.fullscreenPlayer, isTrue);
    expect(state.destination, Destination.library);
    expect(
      calls.any((call) => call.method == 'refreshSources'),
      isTrue,
      reason: 'the library must refresh so the shared video shows up',
    );
  });

  test('cold start opens externalVideo from the bootstrap payload', () async {
    messenger.setMockMethodCallHandler(hiyoriChannel, (MethodCall call) async {
      calls.add(call);
      switch (call.method) {
        case 'bootstrap':
          return bootstrapPayload(
            externalVideo: <String, Object?>{
              'uri': 'content://media/router/cold-start.mp4',
              'title': 'cold-start.mp4',
              'resumeMs': 0,
              'subtitleReadable': true,
            },
          );
        case 'refreshSources':
          return <Object?, Object?>{'sources': const <Object?>[]};
      }
      return null;
    });

    final AppState state = AppState();
    addTearDown(state.dispose);

    await state.bootstrap();

    expect(state.mediaUri, 'content://media/router/cold-start.mp4');
    expect(state.sourceTitle, 'cold-start.mp4');
    expect(state.fullscreenPlayer, isTrue);
    expect(state.notice, contains('dibuka dari aplikasi lain'));
  });

  test('a revoked subtitle grant does not crash the shared video', () async {
    final AppState state = AppState();
    addTearDown(state.dispose);

    await state.applyExternalVideo(<Object?, Object?>{
      'uri': 'content://media/router/episode-02.mp4',
      'title': 'episode-02.mp4',
      'resumeMs': 0,
      'subtitleName': 'old.ass',
      'subtitleUri': 'file:///dead/old.ass',
      'subtitleReadable': false,
    });

    expect(state.mediaUri, 'content://media/router/episode-02.mp4');
    expect(state.cues, isEmpty);
    expect(state.subtitleUri, isNull);
    expect(
      calls.any((call) => call.method == 'parseSubtitle'),
      isFalse,
      reason: 'an unreadable subtitle must not be parsed',
    );
    expect(state.fullscreenPlayer, isTrue);
  });

  test('in-app search calls searchSubtitles; the catalogue button opens a browser',
      () async {
    messenger.setMockMethodCallHandler(hiyoriChannel, (MethodCall call) async {
      calls.add(call);
      if (call.method == 'searchSubtitles') {
        return <Object?>[<String, Object?>{
          'source': 'kitsunekko',
          'entryName': 'Spy x Family',
          'fileName': 'Spy x Family',
          'url': 'https://kitsunekko.net/dirlist.php?dir=subtitles%2Fjapanese%2FSpy+x+Family%2F',
          'isArchive': false,
          'language': 'ja',
        }];
      }
      return null;
    });

    final AppState state = AppState();
    addTearDown(state.dispose);
    state.sourceTitle = 'Spy x Family';

    await state.searchSubtitles('Spy x Family');
    expect(state.subtitleResults, hasLength(1));
    expect(calls.map((call) => call.method), contains('searchSubtitles'));
    expect(
      calls.where((call) => call.method == 'openSubtitleSearch'),
      isEmpty,
      reason: 'searching in app must not open the browser',
    );

    calls.clear();
    await state.openSubtitleSearch('nekomoe');
    final MethodCall catalogue = calls.singleWhere(
      (call) => call.method == 'openSubtitleSearch',
    );
    expect(catalogue.arguments, <Object?, Object?>{
      'source': 'nekomoe',
      'query': 'Spy x Family',
    });
  });

  test('mineToAnki forwards the current video uri for audio/frame clipping',
      () async {
    messenger.setMockMethodCallHandler(hiyoriChannel, (MethodCall call) async {
      calls.add(call);
      return null;
    });

    final AppState state = AppState();
    addTearDown(state.dispose);
    state.mediaUri = 'content://media/router/episode-01.mp4';

    await state.mineCardToAnki(
      const VocabularyEntry(
        expression: '天気',
        sentence: 'いい天気ですね。',
        startMs: 1000,
        endMs: 3000,
      ),
    );

    final MethodCall mine = calls.singleWhere(
      (call) => call.method == 'mineToAnki',
    );
    final Map<Object?, Object?> args = mine.arguments as Map<Object?, Object?>;
    expect(args['videoUri'], 'content://media/router/episode-01.mp4');
    expect(args['expression'], '天気');
  });
}
