import 'dart:async';
import 'dart:math' show max;
import 'dart:ui' show ImageFilter;
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/services.dart';

import 'ai/ai_explanation.dart';
import 'dictionary/dictionary_models.dart';
import 'dictionary/dictionary_panel.dart';
import 'subtitles/subtitle_search_sheet.dart';
import 'library/library_source.dart';
import 'player/player_hud.dart';
import 'reader/dictionary_sheet_host.dart';
import 'reader/pitch_accent.dart';
import 'reader/ruby_text.dart';
import 'theme/hiyori.dart';
import 'vocabulary/vocabulary_models.dart';

part 'app_shell/player_card.dart';
part 'app_shell/transcript_feed.dart';
part 'app_shell/subtitle_overlay.dart';
part 'app_shell/library_page.dart';
part 'app_shell/cards_page.dart';
part 'app_shell/subtitle_sources_card.dart';
part 'app_shell/ai_settings_card.dart';
part 'app_shell/settings_page.dart';
part 'app_shell/immersion_card.dart';
part 'app_shell/backup_card.dart';
part 'app_shell/media_scan_card.dart';
part 'app_shell/offset_sheet.dart';

@visibleForTesting
const hiyoriChannel = MethodChannel('dev.rizurinn.hiyori/app');
const hiyoriSystemChannel = MethodChannel('dev.rizurinn.hiyori/system');

HiyoriPalette _paletteOf(BuildContext context) =>
    HiyoriTokens.of(context).palette;

/// Morae in [reading]: a small kana merges into the mora before it, so
/// きょう is two morae and がっこう is four (`っ` stays out of the merge set,
/// matching miteiru's `splitIntoMorae`).
int _moraCount(String reading) {
  const String small = 'ゃゅょぁぃぅぇぉゎゕゖャュョァィゥェォヮヵヶ';
  int count = 0;
  for (final int rune in reading.runes) {
    final String char = String.fromCharCode(rune);
    if (count > 0 && small.contains(char)) continue;
    count++;
  }
  return count;
}

enum StudyLanguage {
  japanese('JAPANESE', 'Japanese', '日本語'),
  mandarin('MANDARIN', 'Mandarin', '中文');

  const StudyLanguage(this.nativeCode, this.label, this.nativeLabel);

  final String nativeCode;
  final String label;
  final String nativeLabel;

  static StudyLanguage fromNative(String? value) =>
      StudyLanguage.values.firstWhere(
        (language) => language.nativeCode == value,
        orElse: () => StudyLanguage.japanese,
      );
}

enum Destination { library, cards, settings }

@immutable
class SubtitleCue {
  const SubtitleCue({
    required this.index,
    required this.startMs,
    required this.endMs,
    required this.text,
  });

  final int index;
  final int startMs;
  final int endMs;
  final String text;

  factory SubtitleCue.fromMap(Map<Object?, Object?> map) => SubtitleCue(
    index: (map['index'] as num?)?.toInt() ?? 0,
    startMs: (map['startMs'] as num?)?.toInt() ?? 0,
    endMs: (map['endMs'] as num?)?.toInt() ?? 0,
    text: map['text']?.toString() ?? '',
  );

  Map<String, Object?> toMap() => {
    'index': index,
    'startMs': startMs,
    'endMs': endMs,
    'text': text,
  };
}

@immutable
class WordToken {
  const WordToken({
    required this.surface,
    this.reading = '',
    this.baseForm = '',
    this.partOfSpeech = 'other',
    this.startOffset = 0,
    this.endOffset = 0,
    this.pitchAccent = const <int>[],
    this.ruby = const <RubyRun>[],
  });

  final String surface;
  final String reading;
  final String baseForm;
  final String partOfSpeech;
  final int startOffset;
  final int endOffset;
  final List<int> pitchAccent;
  final List<RubyRun> ruby;

  factory WordToken.fromMap(Map<Object?, Object?> map) => WordToken(
    surface: map['surface']?.toString() ?? '',
    reading: map['reading']?.toString() ?? '',
    baseForm: map['baseForm']?.toString() ?? '',
    partOfSpeech: map['partOfSpeech']?.toString() ?? 'other',
    startOffset: (map['startOffset'] as num?)?.toInt() ?? 0,
    endOffset: (map['endOffset'] as num?)?.toInt() ?? 0,
    pitchAccent: (map['pitchAccent'] as List<Object?>? ?? const <Object?>[])
        .whereType<num>()
        .map((value) => value.toInt())
        .toList(growable: false),
    ruby: (map['ruby'] as List<Object?>? ?? const <Object?>[])
        .whereType<Map<Object?, Object?>>()
        .map(RubyRun.fromMap)
        .toList(growable: false),
  );

  CueToken toCueToken() => CueToken(
    surface: surface,
    reading: reading,
    baseForm: baseForm,
    partOfSpeech: partOfSpeech,
    startOffset: startOffset,
    endOffset: endOffset,
    pitchAccent: pitchAccent,
    ruby: ruby,
  );
}

@immutable
class MiningCard {
  const MiningCard({
    required this.expression,
    required this.reading,
    required this.meaning,
    required this.sentence,
    required this.language,
    required this.sourceTitle,
    required this.timestampMs,
  });

  final String expression;
  final String reading;
  final String meaning;
  final String sentence;
  final StudyLanguage language;
  final String sourceTitle;
  final int timestampMs;

  factory MiningCard.fromMap(Map<Object?, Object?> map) => MiningCard(
    expression: map['expression']?.toString() ?? '',
    reading: map['reading']?.toString() ?? '',
    meaning: map['meaning']?.toString() ?? '',
    sentence: map['sentence']?.toString() ?? '',
    language: StudyLanguage.fromNative(map['language']?.toString()),
    sourceTitle: map['sourceTitle']?.toString() ?? '',
    timestampMs: (map['timestampMs'] as num?)?.toInt() ?? 0,
  );

  Map<String, Object?> toMap() => {
    'expression': expression,
    'reading': reading,
    'meaning': meaning,
    'sentence': sentence,
    'language': language.nativeCode,
    'sourceTitle': sourceTitle,
    'timestampMs': timestampMs,
  };
}

class TextTrackInfo {
  const TextTrackInfo({
    required this.groupIndex,
    required this.trackIndex,
    required this.label,
    this.language = '',
    this.mimeType = '',
    this.selected = false,
    this.supported = true,
    this.external = false,
  });

  final int groupIndex;
  final int trackIndex;
  final String label;
  final String language;
  final String mimeType;
  final bool selected;
  final bool supported;
  final bool external;

  factory TextTrackInfo.fromMap(Map<Object?, Object?> map) => TextTrackInfo(
    groupIndex: (map['groupIndex'] as num?)?.toInt() ?? -1,
    trackIndex: (map['trackIndex'] as num?)?.toInt() ?? -1,
    label: map['label']?.toString() ?? 'Subtitle',
    language: map['language']?.toString() ?? '',
    mimeType: map['mimeType']?.toString() ?? '',
    selected: map['selected'] == true,
    supported: map['supported'] != false,
    external: map['external'] == true,
  );
}

@immutable
class PlayerHandoff {
  const PlayerHandoff({
    required this.uri,
    required this.positionMs,
    required this.wasPlaying,
    required this.speed,
    required this.volume,
    required this.subtitleMode,
    this.selectedTrack,
    this.repeatStartMs,
    this.repeatEndMs,
  });

  final String uri;
  final int positionMs;
  final bool wasPlaying;
  final double speed;
  final double volume;
  final String subtitleMode;
  final TextTrackInfo? selectedTrack;
  final int? repeatStartMs;
  final int? repeatEndMs;

  factory PlayerHandoff.fromSnapshot(
    String uri,
    PlayerSnapshot snapshot, {
    int? repeatStartMs,
    int? repeatEndMs,
  }) => PlayerHandoff(
    uri: uri,
    positionMs: snapshot.positionMs,
    wasPlaying: snapshot.isPlaying,
    speed: snapshot.speed,
    volume: snapshot.volume,
    subtitleMode: snapshot.subtitleMode,
    selectedTrack: snapshot.textTracks
        .where((track) => track.selected)
        .firstOrNull,
    repeatStartMs: repeatStartMs,
    repeatEndMs: repeatEndMs,
  );
}

class PlayerSnapshot {
  const PlayerSnapshot({
    this.positionMs = 0,
    this.durationMs = 0,
    this.isPlaying = false,
    this.playbackState = 0,
    this.speed = 1,
    this.volume = 1,
    this.resizeMode = 'FIT',
    this.subtitleMode = 'NONE',
    this.textTracks = const [],
    this.videoWidth = 0,
    this.videoHeight = 0,
  });

  final int positionMs;
  final int durationMs;
  final bool isPlaying;
  final int playbackState;
  final double speed;
  final double volume;
  final String resizeMode;
  final String subtitleMode;
  final List<TextTrackInfo> textTracks;

  /// Decoded frame size as reported by Media3 (`0` until the first frame).
  final int videoWidth;
  final int videoHeight;

  PlayerSnapshot copyWith({
    int? positionMs,
    int? durationMs,
    bool? isPlaying,
    double? speed,
    double? volume,
    int? videoWidth,
    int? videoHeight,
  }) => PlayerSnapshot(
        positionMs: positionMs ?? this.positionMs,
        durationMs: durationMs ?? this.durationMs,
        isPlaying: isPlaying ?? this.isPlaying,
        playbackState: playbackState,
        speed: speed ?? this.speed,
        volume: volume ?? this.volume,
        resizeMode: resizeMode,
        subtitleMode: subtitleMode,
        textTracks: textTracks,
        videoWidth: videoWidth ?? this.videoWidth,
        videoHeight: videoHeight ?? this.videoHeight,
      );

  factory PlayerSnapshot.fromMap(Map<Object?, Object?>? map) => PlayerSnapshot(
    positionMs: (map?['positionMs'] as num?)?.toInt() ?? 0,
    durationMs: (map?['durationMs'] as num?)?.toInt() ?? 0,
    isPlaying: map?['isPlaying'] == true,
    playbackState: (map?['playbackState'] as num?)?.toInt() ?? 0,
    speed: (map?['speed'] as num?)?.toDouble() ?? 1,
    volume: (map?['volume'] as num?)?.toDouble() ?? 1,
    resizeMode: map?['resizeMode']?.toString() ?? 'FIT',
    subtitleMode: map?['subtitleMode']?.toString() ?? 'NONE',
    textTracks: _mapList(map?['textTracks'])
        .map(TextTrackInfo.fromMap)
        .toList(growable: false),
    videoWidth: (map?['videoWidth'] as num?)?.toInt() ?? 0,
    videoHeight: (map?['videoHeight'] as num?)?.toInt() ?? 0,
  );
}

/// Width / height of the portrait video box: the decoded frame size, 16:9 until it is known.
/// Clamped so a broken container header cannot hand the layout an absurd box.
double effectiveVideoAspect({int videoWidth = 0, int videoHeight = 0}) =>
    videoWidth > 0 && videoHeight > 0
    ? (videoWidth / videoHeight).clamp(0.3, 3.0).toDouble()
    : 16 / 9;

class AppState extends ChangeNotifier {
  AppState() {
    hiyoriChannel.setMethodCallHandler(_onNativeCall);
    hiyoriSystemChannel.setMethodCallHandler(_onSystemCall);
  }

  /// System-activity events (PiP changes) arrive on their own channel.
  Future<Object?> _onSystemCall(MethodCall call) async {
    switch (call.method) {
      case 'onPipModeChanged':
        final Object? args = call.arguments;
        final bool inPip = args is Map<Object?, Object?>
            ? args['isInPip'] == true
            : false;
        if (inPip && !fullscreenPlayer) return null;
        if (pipMode != inPip) {
          pipMode = inPip;
          notifyListeners();
        }
    }
    return null;
  }

  /// Navigator access for sheet opening from the state layer (no widget
  /// context available there).
  final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

  /// Stable key around the single native player surface. Flutter reparents the
  /// same AndroidView between PiP / portrait / landscape layouts on rotation,
  /// instead of disposing the platform view (which released ExoPlayer mid-frame
  /// and showed a ghost surface while a fresh view restarted at 00:00).
  final GlobalKey playerSurfaceKey = GlobalKey();

  /// Native events: dictionary import progress, vocabulary syncs and videos
  /// handed over by other apps (`ACTION_VIEW` on a video URI).
  Future<Object?> _onNativeCall(MethodCall call) async {
    switch (call.method) {
      case 'dictionaryProgress':
        final Object? args = call.arguments;
        dictionaryImport = DictionaryImportProgress.fromMap(
          args is Map<Object?, Object?> ? args : const <Object?, Object?>{},
        );
        notifyListeners();
      case 'vocabularyChanged':
        final Object? args = call.arguments;
        vocabulary = _vocabularyList(
          args is Map<Object?, Object?> ? args['vocabulary'] : args,
        );
        notifyListeners();
      case 'externalVideo':
        // The event is the only signal a video was shared into Hiyori from
        // another app; ignoring it meant the app opened and played nothing.
        unawaited(applyExternalVideo(call.arguments));
    }
    return null;
  }

  /// Opens a payload from the native `externalVideo` event or the bootstrap
  /// key of the same name: sets the media, restores its saved subtitle and
  /// drops into the fullscreen player.
  Future<void> applyExternalVideo(Object? raw) async {
    if (raw is! Map<Object?, Object?>) return;
    final String? uri = raw['uri']?.toString();
    if (uri == null || uri.isEmpty) return;
    mediaUri = uri;
    sourceTitle = raw['title']?.toString() ?? 'Local video';
    pendingResumeMs = (raw['resumeMs'] as num?)?.toInt() ?? 0;
    final String? savedSubtitle = raw['subtitleUri']?.toString();
    final bool subtitleReadable = raw['subtitleReadable'] != false;
    _clearSubtitle();
    if (savedSubtitle != null && savedSubtitle.isNotEmpty && subtitleReadable) {
      try {
        final Map<Object?, Object?>? payload = await hiyoriChannel
            .invokeMapMethod<Object?, Object?>('parseSubtitle', <String, Object?>{
              'uri': savedSubtitle,
              'language': language.nativeCode,
            });
        if (payload != null) _applySubtitlePayload(payload);
      } on PlatformException {
        _clearSubtitle();
      }
    }
    notice = pendingResumeMs > 0
        ? 'Lanjut ${formatTime(pendingResumeMs)}'
        : 'Video dibuka dari aplikasi lain.';
    destination = Destination.library;
    await refreshSources();
    await setFullscreenPlayer(true);
    notifyListeners();
  }

  void _clearSubtitle() {
    _meter.newTrack();
    cueTranslations.clear();
    lookupCue = null;
    aiExplanation = null;
    selectedLookup = null;
    selectedToken = null;
    _lookupEpoch++;
    subtitleUri = null;
    subtitleName = null;
    cues = const <SubtitleCue>[];
    currentCueIndex = -1;
    activeCueNotifier.value = -1;
  }

  Destination _destination = Destination.library;
  Destination get destination => _destination;
  set destination(Destination value) {
    if (_destination == value) return;
    _destination = value;
    shellRevision.value++;
  }

  /// Changes that alter shell structure: destination and fullscreen route.
  /// Ordinary content state no longer rebuilds navigation + screen scaffold.
  final ValueNotifier<int> shellRevision = ValueNotifier<int>(0);
  StudyLanguage language = StudyLanguage.japanese;
  List<SubtitleCue> cues = const <SubtitleCue>[];
  List<MiningCard> cards = const [];
  bool pauseOnLookup = true;
  int subtitleOffsetMs = 0;
  double subtitleScale = 1;
  double subtitleBottomPadding = 0.08;
  double playbackSpeed = 1;
  double playerVolume = 1;
  int seekIntervalMs = 10000;
  bool _fullscreenPlayer = false;
  bool get fullscreenPlayer => _fullscreenPlayer;
  set fullscreenPlayer(bool value) {
    if (_fullscreenPlayer == value) return;
    _fullscreenPlayer = value;
    shellRevision.value++;
  }

  /// Player orientation preference: `portrait`, `landscape` or `auto` (Phase 6).
  String playerOrientation = 'portrait';

  /// Fit of the picture in landscape (`FIT`, `ZOOM`, `FILL`), kept while the app runs.
  String landscapeResizeMode = 'FIT';

  /// True while the activity renders in the Android floating window (PiP).
  bool pipMode = false;
  int currentCueIndex = 0;
  String? mediaUri;
  int pendingResumeMs = 0;
  bool jimakuApiKeySet = false;
  bool ajattEnabled = true;
  bool jimakuEnabled = true;
  List<String> get subtitleProviders => [
    if (jimakuEnabled && jimakuApiKeySet) 'jimaku',
    if (ajattEnabled) 'ajatt',
  ];
  final Map<int, String> cueTranslations = <int, String>{};
  final Map<String, AiExplanation> _explanations = <String, AiExplanation>{};

  /// Identifies the dialogue of the open subtitle; translations are stored under it.
  String subtitleId = '';

  /// Shown over the video: `ja`, `dual` or `id` (the translation alone).
  String subtitleLanguages = 'ja';

  /// `bottom`, `top`, or `split` (Japanese on top, translation at the bottom).
  String subtitlePlacement = 'bottom';

  /// Translations stay blurred until tapped.
  bool blurTranslation = false;
  final Set<int> revealedCues = <int>{};

  /// Translate every line as soon as a subtitle opens. Persisted natively.
  bool autoTranslate = true;

  /// True while a whole-subtitle translation runs; progress is [cueTranslations].
  bool translating = false;
  int _translationRun = 0;
  String? subtitleUri;
  String? subtitleName;
  String? subtitleMimeType;
  String? subtitleLanguage;
  void Function(int positionMs)? seekHandler;
  Future<void> Function()? fullscreenExitHandler;
  PlayerHandoff? _playerHandoff;
  String sourceTitle = 'Japanese Daily Scene';
  LookupResult? selectedLookup;
  bool lookupLoading = false;
  WordToken? selectedToken;
  double sheetExtent = 0;
  final ValueNotifier<int> positionNotifier = ValueNotifier<int>(0);
  final ValueNotifier<int> activeCueNotifier = ValueNotifier<int>(-1);
  String? errorMessage;
  String? notice;
  RelinkPrompt? relinkPrompt;
  HiyoriThemeMode themeMode = HiyoriThemeMode.system;

  /// Narrow notifier for the MaterialApp theme. The shell rebuilds on every
  /// state change, but rebuilding MaterialApp + ThemeData on each one was what
  /// made settings sliders and scrolling stutter.
  final ValueNotifier<HiyoriThemeMode> themeModeListenable =
      ValueNotifier<HiyoriThemeMode>(HiyoriThemeMode.system);
  List<LibrarySource> sources = const <LibrarySource>[];
  String libraryQuery = '';

  /// Where the Library list stood when the player took over the screen.
  double libraryScroll = 0;
  LibraryFilter libraryFilter = LibraryFilter.all;
  List<VocabularyEntry> _vocabulary = const <VocabularyEntry>[];
  List<VocabularyEntry> get vocabulary => _vocabulary;
  set vocabulary(List<VocabularyEntry> value) {
    _vocabulary = value;
    _knownWords = {
      for (final entry in value)
        if (entry.learningState == LearningState.known) entry.expression,
    };
  }

  Set<String> _knownWords = const <String>{};

  /// True for a word marked "Hafal", by hand or by its reviews in AnkiDroid.
  bool isKnown(WordToken token) =>
      _knownWords.contains(token.baseForm) ||
      _knownWords.contains(token.surface);

  bool get selectedKnown {
    final token = selectedToken;
    return token != null && isKnown(token);
  }

  /// Known words show no furigana or romaji in the transcript.
  bool hideKnownReadings = true;
  String vocabularyQuery = '';
  VocabularyFilter vocabularyFilter = VocabularyFilter.all;
  double readerFontScale = 1;
  double rubyScale = 0.68;
  bool furiganaVisible = true;
  bool pitchVisible = true;
  AnkiStatus ankiStatus = AnkiStatus.unknown;
  List<AnkiCollectionEntry> ankiDecks = const <AnkiCollectionEntry>[];
  List<AnkiCollectionEntry> ankiModels = const <AnkiCollectionEntry>[];
  AnkiMapping ankiMapping = AnkiMapping.defaults;
  List<DictionaryInfo> dictionaries = const <DictionaryInfo>[];
  DictionaryImportProgress? dictionaryImport;
  bool _bootstrapped = false;
  /// `externalVideo` from the bootstrap payload, opened once the first frame
  /// is built (see [bootstrap]).
  Map<Object?, Object?>? _pendingExternalVideo;

  bool get bootstrapped => _bootstrapped;

  List<LibrarySource> get libraryItems =>
      LibrarySource.filter(sources, query: libraryQuery, filter: libraryFilter);

  /// Mined words after the Saved Vocabulary search box and state chips.
  List<VocabularyEntry> get visibleVocabulary => filterVocabulary(
    vocabulary,
    query: vocabularyQuery,
    filter: vocabularyFilter,
  );

  int vocabularyCount(LearningState state) =>
      vocabulary.where((entry) => entry.learningState == state).length;

  void setVocabularyQuery(String query) {
    if (vocabularyQuery == query) return;
    vocabularyQuery = query;
    notifyListeners();
  }

  void setVocabularyFilter(VocabularyFilter filter) {
    if (vocabularyFilter == filter) return;
    vocabularyFilter = filter;
    notifyListeners();
  }

  /// Navigates from a page action (empty states, hand-off rows).
  void open(Destination next) {
    if (destination == next) return;
    destination = next;
    notifyListeners();
  }

  /// Stored items per status bucket, shown as counts on the filter chips.
  int libraryCount(LibraryFilter filter) =>
      sources.where((item) => item.matchesFilter(filter)).length;

  /// Most recently opened item, used by the "lanjutkan" row on Home.
  LibrarySource? get lastOpened => sources.isEmpty ? null : sources.first;

  void setLibraryQuery(String query) {
    if (libraryQuery == query) return;
    libraryQuery = query;
    notifyListeners();
  }

  void setLibraryFilter(LibraryFilter filter) {
    if (libraryFilter == filter) return;
    libraryFilter = filter;
    notifyListeners();
  }

  final ImmersionMeter _meter = ImmersionMeter();

  /// Study activity per week, this week first; empty until loaded.
  List<ImmersionWeek> immersionWeeks = const <ImmersionWeek>[];

  /// Called on every playback tick; writes to the store twice a minute.
  void meterPlayback(int positionMs, {required bool playing}) {
    _meter.tick(
      positionMs,
      playing: playing,
      cue: activeCueNotifier.value,
    );
    if (_meter.watchMs >= 30000) unawaited(saveActivity());
  }

  Future<void> saveActivity() async {
    final (int watchMs, int lines) = _meter.take();
    if (watchMs == 0 && lines == 0) return;
    try {
      await hiyoriChannel.invokeMethod<void>('recordActivity', {
        'watchMs': watchMs,
        'lines': lines,
      });
    } on Exception {
      // Statistics never get in the way of playback.
    }
  }

  Future<void> refreshImmersion() async {
    await saveActivity();
    try {
      final result = await hiyoriChannel.invokeListMethod<Object?>(
        'immersionStats',
      );
      immersionWeeks = ImmersionWeek.listFrom(result);
      notifyListeners();
    } on Exception {
      // The note stays hidden.
    }
  }

  /// Settings of the media scan as the native side reports them; null until loaded.
  Map<Object?, Object?>? scanSettings;
  bool scanning = false;
  bool _scanAgain = false;

  Future<void> loadScanSettings() async {
    try {
      scanSettings = await hiyoriChannel.invokeMapMethod<Object?, Object?>(
        'scanSettings',
      );
      notifyListeners();
    } on Exception {
      // Hosts without the scanner keep the picker.
    }
  }

  /// Runs a scan setting change ([method] with [arguments]) and scans with the result.
  Future<void> changeScan(
    String method, [
    Map<String, Object?> arguments = const <String, Object?>{},
  ]) async {
    try {
      final result = await hiyoriChannel.invokeMapMethod<Object?, Object?>(
        method,
        arguments,
      );
      if (result == null) return;
      scanSettings = result;
      notifyListeners();
      await scanMedia();
    } on PlatformException catch (error) {
      showNotice(error.message ?? 'Pengaturan pemindaian gagal disimpan.');
    }
  }

  /// Turns on Android's video library, asking for access first.
  Future<void> setGalleryScan(bool enabled) async {
    if (enabled) {
      try {
        final access = await hiyoriChannel.invokeMethod<String>(
          'requestVideoAccess',
        );
        if (access == 'none') {
          showNotice('Izin video belum diberikan.');
          return;
        }
      } on PlatformException catch (error) {
        showNotice(error.message ?? 'Izin video tidak dapat diminta.');
        return;
      }
    }
    await changeScan('saveScanSettings', {'gallery': enabled});
  }

  /// Looks for new videos and subtitles. [quiet] runs in the background after a start.
  Future<void> scanMedia({bool quiet = false}) async {
    if (scanning) {
      _scanAgain = true;
      return;
    }
    scanning = true;
    if (!quiet) notifyListeners();
    try {
      Map<Object?, Object?>? result;
      do {
        _scanAgain = false;
        result = await hiyoriChannel.invokeMapMethod<Object?, Object?>(
          'scanMedia',
        );
      } while (_scanAgain);
      await refreshSources();
      await loadScanSettings();
      if (!quiet && result != null) {
        notice =
            '${result['videos']} video ditemukan · '
            '${result['subtitles']} dengan subtitle.';
      }
    } on PlatformException catch (error) {
      if (!quiet) notice = error.message ?? 'Pemindaian gagal.';
    } on MissingPluginException {
      // Hosts without the scanner keep the picker.
    }
    scanning = false;
    notifyListeners();
  }

  /// Counts restores, so open setting editors reload what was replaced under them.
  int restores = 0;

  Future<void> exportBackup({
    required bool includeKeys,
    bool share = false,
  }) async {
    try {
      final saved = await hiyoriChannel.invokeMethod<Object?>(
        share ? 'shareBackup' : 'exportBackup',
        {'includeKeys': includeKeys},
      );
      if (saved == true) showNotice('Cadangan disimpan.');
    } on PlatformException catch (error) {
      showNotice(error.message ?? 'Cadangan gagal dibuat.');
    }
  }

  Future<void> importBackup() async {
    try {
      final result = await hiyoriChannel.invokeMapMethod<Object?, Object?>(
        'importBackup',
      );
      if (result == null) return;
      await bootstrap(again: true);
      restores++;
      unawaited(refreshImmersion());
      showNotice(
        '${result['cards']} kartu dan ${result['translations']} terjemahan dipulihkan.'
        '${result['keysMissing'] == true ? ' Isi API key, lalu aktifkan lagi platform AI.' : ''}',
      );
    } on PlatformException catch (error) {
      showNotice(error.message ?? 'Cadangan gagal dipulihkan.');
    }
  }

  /// Takes over review progress from AnkiDroid. [quiet] runs never ask for permission.
  Future<void> syncAnki({bool quiet = false}) async {
    if (quiet && (!_bootstrapped || vocabulary.isEmpty)) return;
    final arguments = <String, Object?>{'mapping': ankiMapping.toJson()};
    try {
      final result = quiet
          ? await hiyoriChannel.invokeMapMethod<Object?, Object?>(
              'syncAnki',
              arguments,
            )
          : await _askAnki('syncAnki', arguments);
      if (result == null) return;
      ankiStatus = AnkiStatus.fromName(result['status']?.toString());
      final int changed = (result['changed'] as num?)?.toInt() ?? 0;
      if (ankiStatus == AnkiStatus.ready) {
        vocabulary = _vocabularyList(result['vocabulary']);
      }
      if (!quiet) {
        notice = ankiStatus == AnkiStatus.ready
            ? '$changed kata diperbarui dari Anki · '
                  '${vocabularyCount(LearningState.known)} hafal.'
            : ankiStatus.label;
      }
      notifyListeners();
    } on PlatformException catch (error) {
      if (!quiet) showNotice(error.message ?? 'AnkiDroid tidak menjawab.');
    } on MissingPluginException {
      // Hosts without the handler keep manual states.
    }
  }

  Future<void> refreshSources() async {
    try {
      final result = await hiyoriChannel.invokeMapMethod<Object?, Object?>(
        'refreshSources',
      );
      if (result != null) sources = LibrarySource.listFrom(result['sources']);
    } on PlatformException catch (error) {
      errorMessage = error.message ?? 'Gagal memuat library.';
    }
    notifyListeners();
  }

  Future<void> openSource(LibrarySource source) async {
    relinkPrompt = null;
    try {
      final result = await hiyoriChannel.invokeMapMethod<Object?, Object?>(
        'openSource',
        <String, Object?>{'uri': source.uri},
      );
      if (result == null) return;
      await _applyOpenedSource(result, source);
      destination = Destination.library;
      await setFullscreenPlayer(true);
      await refreshSources();
    } on PlatformException catch (error) {
      if (error.code == sourceUnreadableCode) {
        relinkPrompt = RelinkPrompt(
          source: source,
          kind: RelinkKind.video,
          message: error.message?.isNotEmpty == true
              ? error.message!
              : '"${source.title}" tidak dapat dibaca lagi. Izin file mungkin dicabut atau file dipindahkan.',
        );
      } else {
        errorMessage = error.message ?? 'Gagal membuka video.';
      }
    }
    notifyListeners();
  }

  /// Applies an `openSource`/`relinkSource` payload and restores the saved subtitle.
  Future<void> _applyOpenedSource(
    Map<Object?, Object?> result,
    LibrarySource source,
  ) async {
    _clearSubtitle();
    mediaUri = result['uri']?.toString();
    sourceTitle = result['title']?.toString() ?? source.title;
    final resumeMs = (result['resumeMs'] as num?)?.toInt() ?? 0;
    pendingResumeMs = resumeMs;
    final savedSubtitle = result['subtitleUri']?.toString();
    final subtitleNameFromNative = result['subtitleName']?.toString();
    // Persisted JSON nulls can arrive as the literal string "null" (Phase 6 fix).
    final subtitleTitle = (subtitleNameFromNative == null ||
            subtitleNameFromNative.isEmpty ||
            subtitleNameFromNative.toLowerCase() == 'null')
        ? source.subtitleTitle
        : subtitleNameFromNative;
    final subtitleReadable = result['subtitleReadable'] != false;
    notice = resumeMs > 0
        ? 'Lanjut ${formatTime(resumeMs)}'
        : 'Video dimuat.';
    if (savedSubtitle == null || savedSubtitle.isEmpty) {
      subtitleUri = null;
      subtitleName = null;
      cues = const <SubtitleCue>[];
      currentCueIndex = -1;
      activeCueNotifier.value = -1;
      return;
    }
    if (!subtitleReadable) {
      subtitleUri = null;
      subtitleName = subtitleTitle;
      cues = const <SubtitleCue>[];
      currentCueIndex = -1;
      activeCueNotifier.value = -1;
      relinkPrompt = RelinkPrompt(
        source: source,
        kind: RelinkKind.subtitle,
        message:
            'Subtitle "$subtitleTitle" tidak dapat dibaca lagi. Pilih ulang file subtitle untuk item ini.',
      );
      return;
    }
    try {
      final payload = await hiyoriChannel.invokeMapMethod<Object?, Object?>(
        'parseSubtitle',
        <String, Object?>{'uri': savedSubtitle, 'language': language.nativeCode},
      );
      if (payload == null) return;
      _applySubtitlePayload(payload);
      notice = '${cues.length} baris ${subtitleName ?? 'subtitle'} dimuat.';
    } on PlatformException {
      relinkPrompt = RelinkPrompt(
        source: source,
        kind: RelinkKind.subtitle,
        message:
            'Subtitle "$subtitleTitle" gagal dimuat ulang. Pilih file subtitle-nya lagi.',
      );
    }
  }

  /// Re-picks the video file behind a library entry whose SAF grant was lost.
  Future<void> relinkSource(LibrarySource source) async {
    try {
      final result = await hiyoriChannel.invokeMapMethod<Object?, Object?>(
        'relinkSource',
        <String, Object?>{'uri': source.uri},
      );
      if (result == null) return;
      final updated = LibrarySource(
        uri: result['uri']?.toString() ?? source.uri,
        title: result['title']?.toString() ?? source.title,
        subtitleName: source.subtitleName,
        positionMs: source.positionMs,
        durationMs: source.durationMs,
        progress: source.progress,
        updatedAtMs: source.updatedAtMs,
      );
      relinkPrompt = null;
      await _applyOpenedSource(result, updated);
      destination = Destination.library;
      await setFullscreenPlayer(true);
      notice = '${updated.title} terhubung ulang.';
      await refreshSources();
    } on PlatformException catch (error) {
      errorMessage = error.message ?? 'Gagal menghubungkan ulang video.';
    }
    notifyListeners();
  }

  /// Picks the subtitle file of a saved entry, which need not be the loaded video.
  Future<void> relinkSubtitle(LibrarySource source) async {
    relinkPrompt = null;
    try {
      final result = await hiyoriChannel.invokeMapMethod<Object?, Object?>(
        'pickSubtitle',
        <String, Object?>{'language': language.nativeCode, 'videoUri': source.uri},
      );
      if (result == null) {
        notifyListeners();
        return;
      }
      if (source.uri == mediaUri) _applySubtitlePayload(result);
      notice =
          '${_mapList(result['cues']).length} baris '
          '${result['name'] ?? 'subtitle'} dimuat.';
      await refreshSources();
    } on PlatformException catch (error) {
      errorMessage = error.message ?? 'Gagal membuka subtitle.';
    }
    notifyListeners();
  }

  void dismissRelinkPrompt() {
    if (relinkPrompt == null) return;
    relinkPrompt = null;
    notifyListeners();
  }

  static const String sourceUnreadableCode = 'SOURCE_UNREADABLE';

  Future<void> removeSource(LibrarySource source) async {
    try {
      final result = await hiyoriChannel.invokeMapMethod<Object?, Object?>(
        'removeSource',
        <String, Object?>{'uri': source.uri},
      );
      sources = result == null
          ? sources.where((item) => item.uri != source.uri).toList()
          : LibrarySource.listFrom(result['sources']);
      notice = '${source.title} dihapus dari library.';
    } on PlatformException catch (error) {
      errorMessage = error.message ?? 'Gagal menghapus item.';
    }
    notifyListeners();
  }
  bool get hasMedia => mediaUri != null;
  /// What the last player left behind, unless another video has been opened since.
  PlayerHandoff? takePlayerHandoff() {
    final handoff = _playerHandoff;
    _playerHandoff = null;
    return handoff?.uri == mediaUri ? handoff : null;
  }

  void capturePlayerHandoff(
    PlayerSnapshot snapshot, {
    int? repeatStartMs,
    int? repeatEndMs,
  }) {
    final uri = mediaUri;
    if (uri == null) return;
    _playerHandoff = PlayerHandoff.fromSnapshot(
      uri,
      snapshot,
      repeatStartMs: repeatStartMs,
      repeatEndMs: repeatEndMs,
    );
  }

  void showNotice(String message) {
    notice = message;
    notifyListeners();
  }

  void setThemeMode(HiyoriThemeMode mode) {
    if (themeMode == mode) return;
    themeMode = mode;
    themeModeListenable.value = mode;
    notifyListeners();
    unawaited(_persistThemeMode(mode.name));
  }

  /// The native setting is a nicety: a host without the channel (widget tests,
  /// preview) must not surface an unhandled error for a theme tap.
  Future<void> _persistThemeMode(String mode) async {
    try {
      await hiyoriChannel.invokeMethod<void>('setThemeMode', {'mode': mode});
    } on Exception {
      return;
    }
  }

  Future<void> setFullscreenPlayer(bool enabled) async {
    if (fullscreenPlayer == enabled) return;
    if (!enabled) pipMode = false;
    fullscreenPlayer = enabled;
    // Every visit starts upright, also after leaving from landscape.
    if (enabled) playerOrientation = 'portrait';
    notifyListeners();
    try {
      await hiyoriSystemChannel.invokeMethod<void>('setFullscreen', {
        'enabled': enabled,
      });
    } on Exception {
      // Immersive mode is cosmetic: a host without the channel (widget tests,
      // older activity) must never block playback.
    }
    // Library follows the sensor.
    await _requestOrientation(fullscreenPlayer ? playerOrientation : 'auto');
  }

  Future<void> setPreferredOrientation(String mode) async {
    playerOrientation = mode;
    notifyListeners();
    await _requestOrientation(mode);
  }

  Future<void> _requestOrientation(String mode) async {
    try {
      await hiyoriSystemChannel.invokeMethod<void>('setPreferredOrientation', {
        'mode': mode,
      });
    } on Exception {
      // Orientation is a hint; hosts without the channel keep the sensor.
    }
  }

  /// Opens the Android floating window (Picture-in-Picture). Reports whether
  /// the platform accepted it so the HUD can fall back to landscape immersion.
  Future<bool> enterPipMode() async {
    if (!fullscreenPlayer || mediaUri == null || pipMode) return false;
    try {
      final accepted =
          await hiyoriSystemChannel.invokeMethod<bool>('enterPipMode') ?? false;
      if (accepted && fullscreenPlayer && !pipMode) {
        pipMode = true;
        notifyListeners();
      }
      return accepted;
    } on Exception {
      return false;
    }
  }

  SubtitleCue? get currentCue =>
      currentCueIndex >= 0 && currentCueIndex < cues.length
      ? cues[currentCueIndex]
      : null;

  /// [again] reloads everything after a restore, without reopening a shared video.
  Future<void> bootstrap({bool again = false}) async {
    if (_bootstrapped && !again) return;
    try {
      final result = await hiyoriChannel.invokeMapMethod<Object?, Object?>(
        'bootstrap',
      );
      final map = result ?? const <Object?, Object?>{};
      language = StudyLanguage.fromNative(map['language']?.toString());
      pauseOnLookup = map['pauseOnLookup'] == true;
      subtitleOffsetMs = (map['subtitleOffsetMs'] as num?)?.toInt() ?? 0;
      subtitleScale = ((map['subtitleScale'] as num?)?.toDouble() ?? 1).clamp(
        0.75,
        2,
      );
      subtitleBottomPadding =
          ((map['subtitleBottomPadding'] as num?)?.toDouble() ?? 0.08).clamp(
            0.02,
            0.45,
          );
      playbackSpeed = (map['playbackSpeed'] as num?)?.toDouble() ?? 1;
      playerVolume = (map['playerVolume'] as num?)?.toDouble() ?? 1;
      seekIntervalMs = (map['seekIntervalMs'] as num?)?.toInt() ?? 10000;
      cards = _mapList(map['cards'])
          .map(MiningCard.fromMap)
          .toList(growable: false);
      sources = LibrarySource.listFrom(map['sources']);
      vocabulary = _vocabularyList(map['vocabulary']);
      readerFontScale = ((map['readerFontScale'] as num?)?.toDouble() ?? 1)
          .clamp(0.85, 1.6);
      rubyScale = ((map['rubyScale'] as num?)?.toDouble() ?? 0.68).clamp(
        0.5,
        0.9,
      );
      furiganaVisible = map['furiganaVisible'] as bool? ?? true;
      hideKnownReadings = map['hideKnownReadings'] as bool? ?? true;
      pitchVisible = map['pitchVisible'] as bool? ?? true;
      autoTranslate = map['autoTranslate'] != false;
      final display = map['subtitleDisplay'];
      if (display is Map) {
        subtitleLanguages = display['subtitleLanguages']?.toString() ?? 'ja';
        subtitlePlacement = display['subtitlePlacement']?.toString() ?? 'bottom';
        blurTranslation = display['blurTranslation'] == true;
      }
      themeMode = HiyoriThemeMode.fromName(map['themeMode']?.toString());
      themeModeListenable.value = themeMode;
      ankiMapping = AnkiMapping.fromJson(map['ankiMapping']?.toString());
      ankiStatus = AnkiStatus.fromName(map['ankiStatus']?.toString());
      // A video shared into Hiyori while the app was cold lands here instead of
      // on the event channel: `MainActivity` builds the bridge with the intent
      // URI before Dart is listening.
      final Object? external = map['externalVideo'];
      if (external is Map<Object?, Object?> && !again) {
        _pendingExternalVideo = external;
      }
      try {
        final settings = await hiyoriChannel
            .invokeMapMethod<Object?, Object?>('getSubtitleSourceSettings');
        if (settings != null) _applySubtitleSourceSettings(settings);
      } on Exception {
        // Older hosts without the channel keep the defaults.
      }
      _bootstrapped = true;
      shellRevision.value++;
    } on PlatformException catch (error) {
      errorMessage = 'Gagal memulai Hiyori: ${error.message ?? error.code}';
      _bootstrapped = true;
      shellRevision.value++;
    }
    notifyListeners();
    // Open after the first frame: the player route needs a mounted navigator.
    final Object? pending = _pendingExternalVideo;
    _pendingExternalVideo = null;
    if (pending != null) await applyExternalVideo(pending);
    unawaited(syncAnki(quiet: true));
    await loadScanSettings();
    if (scanSettings?['enabled'] == true) unawaited(scanMedia(quiet: true));
  }

  void _applySubtitlePayload(Map<Object?, Object?> result) {
    _meter.newTrack();
    cueTranslations.clear();
    _explanations.clear();
    revealedCues.clear();
    stopTranslation();
    subtitleId = result['id']?.toString() ?? '';
    lookupCue = null;
    aiExplanation = null;
    selectedLookup = null;
    selectedToken = null;
    _lookupEpoch++;
    subtitleUri = result['uri']?.toString();
    subtitleName = result['name']?.toString();
    subtitleMimeType = result['mimeType']?.toString();
    subtitleLanguage = result['language']?.toString();
    cues = _mapList(result['cues'])
        .map(SubtitleCue.fromMap)
        .where((cue) => cue.text.isNotEmpty)
        .toList(growable: false);
    currentCueIndex = findActiveCueIndex(cues,positionNotifier.value,subtitleOffsetMs);
    activeCueNotifier.value = currentCueIndex;
    unawaited(translateSubtitles(auto: true));
  }

  Future<void> openSubtitle() async {
    try {
      final result = await hiyoriChannel.invokeMapMethod<Object?, Object?>(
        'pickSubtitle',
        {
          'language': language.nativeCode,
          if (mediaUri != null) 'videoUri': mediaUri,
        },
      );
      if (result == null) return;
      _applySubtitlePayload(result);
      notice = '${cues.length} baris ${subtitleName ?? 'subtitle'} dimuat.';
      await refreshSources();
    } on PlatformException catch (error) {
      errorMessage = error.message ?? 'Gagal membuka subtitle.';
    }
    notifyListeners();
  }

  static const int tokenCacheLimit = 96;
  final Map<String, List<WordToken>> _tokenCache = <String, List<WordToken>>{};
  final Map<String, Future<List<WordToken>>> _tokenInFlight =
      <String, Future<List<WordToken>>>{};

  /// Tokenizes [text] through the native tagger, reusing a bounded LRU cache so
  /// scrolling a long subtitle track never re-queues the same sentence.
  Future<List<WordToken>> tokenize(String text) {
    final key = '${language.nativeCode}\u0000$text';
    final cached = _tokenCache[key];
    if (cached != null) return Future<List<WordToken>>.value(cached);
    final pending = _tokenInFlight[key];
    if (pending != null) return pending;
    final future = _tokenizeRemote(text, key);
    _tokenInFlight[key] = future;
    return future;
  }

  Future<List<WordToken>> _tokenizeRemote(String text, String key) async {
    List<WordToken> tokens;
    var failed = false;
    try {
      final result = await hiyoriChannel.invokeListMethod<Object?>('tokenize', {
        'text': text,
        'language': language.nativeCode,
      });
      tokens = (result ?? const <Object?>[])
          .whereType<Map<Object?, Object?>>()
          .map(WordToken.fromMap)
          .where((token) => token.surface.isNotEmpty)
          .toList(growable: false);
    } on PlatformException catch (error) {
      failed = true;
      errorMessage = error.message ?? 'Tokenisasi gagal.';
      notifyListeners();
      tokens = text.characters
          .map((char) => WordToken(surface: char))
          .toList(growable: false);
    }
    _tokenInFlight.remove(key);
    if (!failed && tokens.isNotEmpty) {
      _tokenCache[key] = tokens;
      while (_tokenCache.length > tokenCacheLimit) {
        _tokenCache.remove(_tokenCache.keys.first);
      }
    }
    return tokens;
  }

  int _lookupEpoch = 0;

  /// Opens the offline dictionary for [token]. Rapid taps are latest-wins: a
  /// slow earlier lookup can never overwrite the sheet of a newer selection.
  SubtitleCue? lookupCue;
  Future<void> lookup(WordToken token, {SubtitleCue? cue}) async {
    lookupCue = cue ?? currentCue;
    final line = lookupCue;
    final known = line == null ? null : translationForCue(cues.indexOf(line));
    aiExplanation =
        _explanations[line?.text] ??
        (known == null
            ? null
            : AiExplanation(
                translation: known,
                nuance: '',
                grammar: const [],
                cached: false,
              ));
    aiError = null;
    final epoch = ++_lookupEpoch;
    lookupLoading = true;
    selectedToken = token;
    // The tokenizer already knows the word; only the definitions take a moment.
    final offline = LookupResult(
      surface: token.surface,
      reading: token.reading,
      baseForm: token.baseForm,
      partOfSpeech: token.partOfSpeech,
      pitchAccent: token.pitchAccent,
    );
    selectedLookup = offline;
    notifyListeners();
    var resolved = offline;
    try {
      final result = await hiyoriChannel.invokeMapMethod<Object?, Object?>(
        'lookup',
        {
          'surface': token.surface,
          'partOfSpeech': token.partOfSpeech,
          'baseForm': token.baseForm,
        },
      );
      final found = result == null ? offline : LookupResult.fromMap(result);
      if (!found.isEmpty) resolved = found;
    } on PlatformException catch (error) {
      if (epoch == _lookupEpoch) {
        errorMessage = error.message ?? 'Kamus offline gagal dijalankan.';
      }
    }
    if (epoch != _lookupEpoch) return;
    selectedLookup = resolved;
    lookupLoading = false;
    notifyListeners();
    // Decides whether the sheet offers the download or reports a missing word.
    if (resolved.isEmpty && dictionaries.isEmpty) await refreshDictionaries();
  }

  /// Warms the native dictionary (installs bundled assets on first launch).
  Future<void> warmDictionary() async {
    try {
      await hiyoriChannel.invokeMethod<Object?>('warmDictionary');
    } on PlatformException catch (error) {
      errorMessage = error.message ?? 'Kamus offline gagal dipasang.';
    }
  }

  // --- AI Explain / Translate (BYOK Gemini or OpenAI-compatible) -----------

  AiExplanation? aiExplanation;
  bool aiLoading = false;
  String? aiError;

  /// Explains [sentence] in context (cached-first, so repeats stay offline).
  Future<void> explainSentence({
    required String sentence,
    String surface = '',
    String reading = '',
  }) async {
    if (sentence.trim().isEmpty || aiLoading) return;
    final track = cues;
    final target = lookupCue?.text == sentence ? lookupCue : currentCue;
    final index = target?.text == sentence ? track.indexOf(target!) : track.indexWhere((c)=>c.text==sentence);
    bool shown() => identical(track, cues) && (lookupCue ?? currentCue)?.text == sentence;
    aiLoading = true;
    aiError = null;
    notifyListeners();
    try {
      final result = await hiyoriChannel.invokeMapMethod<Object?, Object?>(
        'explainSentence',
        {'sentence': sentence, 'surface': surface, 'reading': reading},
      );
      if (identical(track,cues)) {
        final parsed = result == null ? null : AiExplanation.fromMap(result);
        if (parsed != null) _explanations[sentence] = parsed;
        if (shown()) aiExplanation = parsed;
        final translation = parsed?.translation.trim() ?? '';
        if (translation.isNotEmpty && index >= 0) cueTranslations[index] = translation;
      }
    } on PlatformException catch (error) {
      if (shown()) {
        aiError = error.message ?? 'Permintaan AI gagal.';
        aiExplanation = null;
      }
    }
    aiLoading = false;
    notifyListeners();
  }

  Future<void> setAutoTranslate(bool enabled) async {
    autoTranslate = enabled;
    notifyListeners();
    await hiyoriChannel.invokeMethod<void>('setAutoTranslate', {
      'enabled': enabled,
    });
    if (enabled) await translateSubtitles();
  }

  void stopTranslation() {
    _translationRun++;
    translating = false;
  }

  void reveal(int cueIndex) {
    revealedCues.add(cueIndex);
    notifyListeners();
  }

  Future<void> setSubtitleDisplay({
    String? languages,
    String? placement,
    bool? blur,
  }) async {
    subtitleLanguages = languages ?? subtitleLanguages;
    subtitlePlacement = placement ?? subtitlePlacement;
    blurTranslation = blur ?? blurTranslation;
    revealedCues.clear();
    notifyListeners();
    // Asking for the translation is asking to have one.
    if (subtitleLanguages != 'ja' && cueTranslations.isEmpty && !translating) {
      unawaited(translateSubtitles());
    }
    try {
      await hiyoriChannel.invokeMethod<void>('setSubtitlePreferences', {
        'languages': ?languages,
        'placement': ?placement,
        'blur': ?blur,
      });
    } on PlatformException {
      // The choice still holds for this session.
    }
  }

  Future<void> exportSubtitle({required bool bilingual}) async {
    final base = (subtitleName ?? sourceTitle)
        .replaceFirst(RegExp(r'^[0-9a-f]{1,8}_'), '') // storage prefix
        .replaceFirst(RegExp(r'\.[A-Za-z0-9]{2,4}$'), '');
    try {
      final saved = await hiyoriChannel.invokeMethod<Object?>(
        'exportSubtitle',
        {
          'name': '$base${bilingual ? '.ja-id' : '.id'}.srt',
          'text': buildSrt(
            cues,
            cueTranslations,
            bilingual: bilingual,
            offsetMs: subtitleOffsetMs,
          ),
        },
      );
      if (saved == true) showNotice('Subtitle disimpan.');
    } on PlatformException catch (error) {
      showNotice(error.message ?? 'Subtitle gagal disimpan.');
    }
  }

  /// Translates every line that has no translation yet, nearest to playback first.
  ///
  /// [auto] runs follow the setting and stay silent when no AI platform exists. Finished lines
  /// are cached natively, so reopening the subtitle or resuming a stopped run costs nothing twice.
  Future<void> translateSubtitles({bool auto = false}) async {
    final track = cues;
    if (track.isEmpty || language != StudyLanguage.japanese) return;
    stopTranslation();
    final run = _translationRun;
    bool stale() => run != _translationRun || !identical(track, cues);
    Future<void> ask(List<int> rows, {bool cacheOnly = false}) async {
      final first = rows.first;
      final result = await hiyoriChannel
          .invokeListMethod<Object?>('translateSubtitles', {
            'subtitleId': subtitleId,
            'rows': rows,
            'lines': [for (final row in rows) track[row].text],
            'context': [
              for (var i = first < 3 ? 0 : first - 3; i < first; i++) track[i].text,
            ],
            'title': sourceTitle,
            'cacheOnly': cacheOnly,
          });
      if (!identical(track, cues) || result == null) return;
      for (var i = 0; i < rows.length && i < result.length; i++) {
        final text = result[i]?.toString().trim() ?? '';
        if (text.isNotEmpty) cueTranslations.putIfAbsent(rows[i], () => text);
      }
      notifyListeners();
    }

    PlatformException? failure;
    try {
      await ask(List.generate(track.length, (i) => i), cacheOnly: true);
      if (stale() || (auto && !autoTranslate)) return;
      final start = currentCueIndex < 0 ? 0 : currentCueIndex;
      final rows = [
        for (var i = 0; i < track.length; i++)
          if (!cueTranslations.containsKey((start + i) % track.length))
            (start + i) % track.length,
      ];
      if (rows.isEmpty) return;
      final queue = [
        for (var i = 0; i < rows.length; i += 30) rows.skip(i).take(30).toList(),
      ];
      translating = true;
      notifyListeners();
      var retries = 3;
      Future<void> work() async {
        while (queue.isNotEmpty && !stale()) {
          final batch = queue.removeAt(0);
          try {
            await ask(batch);
          } on PlatformException catch (error) {
            if (error.code == 'AI_NOT_CONFIGURED' || retries-- <= 0) {
              failure = error;
              queue.clear();
            } else {
              queue.add(batch);
            }
          }
        }
      }

      await Future.wait([work(), work()]);
    } on PlatformException catch (error) {
      failure = error;
    } on MissingPluginException {
      return; // Hosts without the handler keep per-line translation.
    }
    if (stale()) return;
    translating = false;
    if (failure != null && !(auto && failure!.code == 'AI_NOT_CONFIGURED')) {
      showNotice(failure!.message ?? 'Terjemahan subtitle berhenti.');
    }
    notifyListeners();
  }

  /// AI config in Settings: provider, key, model, endpoint, target language.
  Future<Map<Object?, Object?>?> loadAiConfig() => hiyoriChannel
      .invokeMethod<Object?>('aiConfig')
      .then((value) => value as Map<Object?, Object?>?)
      .catchError((Object error) => null);

  Future<void> saveAiConfig(Map<Object?, Object?> config) async {
    try {
      await hiyoriChannel.invokeMethod<Object?>('saveAiConfig', config);
    } on PlatformException catch (error) {
      errorMessage = error.message ?? 'Konfigurasi AI gagal disimpan.';
    }
  }

  /// Ordered multi-platform AI profiles (Phase 6); null when unavailable.
  Future<Map<Object?, Object?>?> loadAiProfiles() => hiyoriChannel
      .invokeMethod<Object?>('aiProfiles')
      .then((value) => value as Map<Object?, Object?>?)
      .catchError((Object error) => null);

  /// Persists profiles + target language; returns the saved payload.
  Future<Map<Object?, Object?>?> saveAiProfiles(
    List<Map<Object?, Object?>> profiles,
    String targetLanguage,
  ) =>
      hiyoriChannel
          .invokeMapMethod<Object?, Object?>('saveAiProfiles', <Object?, Object?>{
        'profiles': profiles,
        'targetLanguage': targetLanguage,
      })
          .catchError((Object error) => null);

  /// "Tes Respons": real request against one platform profile.
  Future<Map<Object?, Object?>?> testAiProfile(Map<Object?, Object?> profile) =>
      hiyoriChannel
          .invokeMapMethod<Object?, Object?>('testAiProfile', profile)
          .catchError((Object error) => <Object?,Object?>{
            'ok':false,
            'error':error is PlatformException ? error.message : 'Tidak dapat menguji profil.',
          });

  /// Empties the on-device AI explanation cache (SQLite, `noBackupFilesDir`).
  ///
  /// Returns the number of rows the native side reported clearing, or null when
  /// the call failed; the Settings card shows the result either way.
  Future<int?> clearAiCache() async {
    try {
      await hiyoriChannel.invokeMethod<void>('clearAiCache');
      notice = 'Cache terjemahan AI dibersihkan.';
      notifyListeners();
      return 0;
    } on PlatformException catch (error) {
      errorMessage = error.message ?? 'Gagal membersihkan cache AI.';
      notifyListeners();
      return null;
    } on MissingPluginException {
      // Older hosts without the handler: nothing to clear, no error banner.
      return null;
    }
  }

  void _applySubtitleSourceSettings(Map<Object?, Object?> map) {
    jimakuApiKeySet = map['jimakuApiKeySet'] == true;
    ajattEnabled = map['ajattEnabled'] != false;
    jimakuEnabled = map['jimakuEnabled'] != false;
  }

  /// Loads the online subtitle source settings (Jimaku key presence, switches).
  Future<Map<Object?, Object?>?> loadSubtitleSourceSettings() async {
    try {
      final map = await hiyoriChannel
          .invokeMapMethod<Object?, Object?>('getSubtitleSourceSettings');
      if (map == null) return null;
      _applySubtitleSourceSettings(map);
      notifyListeners();
      return map;
    } on Exception {
      return null;
    }
  }

  /// Persists the Jimaku API key (when non-empty) and the source switches.
  Future<bool> saveSubtitleSourceSettings({
    String jimakuApiKey = '',
    bool clearJimakuApiKey = false,
    bool? ajattEnabled,
    bool? jimakuEnabled,
  }) async {
    try {
      final map = await hiyoriChannel
          .invokeMapMethod<Object?, Object?>('saveSubtitleSourceSettings', {
        'jimakuApiKey': jimakuApiKey,
        'clearJimakuApiKey': clearJimakuApiKey,
        'ajattEnabled': ajattEnabled ?? this.ajattEnabled,
        'jimakuEnabled': jimakuEnabled ?? this.jimakuEnabled,
      });
      if (map != null) _applySubtitleSourceSettings(map);
      notifyListeners();
      return true;
    } on PlatformException catch (error) {
      errorMessage = error.message ?? 'Pengaturan subtitle gagal disimpan.';
      notifyListeners();
      return false;
    }
  }

  /// Cues active at [positionMs]; concurrent `.ass` lines stack in the overlay.
  List<SubtitleCue> activeCuesFor(int positionMs) {
    if (cues.isEmpty) return const <SubtitleCue>[];
    final subtitleTime = positionMs - subtitleOffsetMs;
    var low = 0;
    var high = cues.length - 1;
    var candidate = -1;
    while (low <= high) {
      final middle = (low + high) >> 1;
      if (cues[middle].startMs <= subtitleTime) {
        candidate = middle;
        low = middle + 1;
      } else {
        high = middle - 1;
      }
    }
    if (candidate < 0) return const <SubtitleCue>[];
    final active = <SubtitleCue>[];
    for (var i = candidate; i >= 0 && active.length < 6 && candidate - i < 12; i--) {
      final cue = cues[i];
      if (subtitleTime >= cue.startMs && subtitleTime < cue.endMs) {
        active.add(cue);
      }
    }
    return active.reversed.toList(growable: false);
  }

  List<SubtitleCue> get activeCues => activeCuesFor(positionNotifier.value);

  String? translationForCue(int cueIndex) => cueTranslations[cueIndex];

  void updateSheetExtent(double pixels) {
    final next = pixels <= 0 ? 0.0 : pixels;
    if ((sheetExtent - next).abs() < 1) return;
    sheetExtent = next;
    notifyListeners();
  }

  /// Settings toggle: include cue audio clip and frame snapshot when mining.
  bool ankiMediaEnabled = true;

  /// Result text of the last mine-to-AnkiDroid call, shown as a notice.
  String? ankiMineNotice;

  Future<void> saveSelectedCard() async {
    final LookupResult? entry = selectedLookup;
    if (entry == null) return;
    final SubtitleCue? cue = lookupCue ?? currentCue;
    final VocabularyEntry card = VocabularyEntry(
      expression: entry.baseForm.isEmpty ? entry.surface : entry.baseForm,
      // Without a dictionary hit the reading belongs to the inflected form (待っ), not to 待つ.
      reading:
          entry.isEmpty &&
              entry.baseForm.isNotEmpty &&
              entry.baseForm != entry.surface
          ? ''
          : entry.reading,
      pitchAccent: entry.pitchAccent,
      meaning: entry.entries
          .expand((group) => group.meanings)
          .take(3)
          .join('; '),
      sentence: cue?.text ?? '',
      sourceTitle: sourceTitle,
      // Video time, so the clip and picture match a subtitle that was shifted to fit.
      startMs: cue == null ? 0 : max(0, cue.startMs + subtitleOffsetMs),
      endMs: cue == null ? 0 : max(0, cue.endMs + subtitleOffsetMs),
      language: language.nativeCode,
      aiTranslation: aiExplanation?.translation ?? (cue == null ? null : translationForCue(cues.indexOf(cue))) ?? '',
    );
    await _saveVocabulary(card);
    if (errorMessage != null) return;
    closeDictionary();
    await mineCardToAnki(card);
  }

  /// Mines [card] into AnkiDroid with the current mapping: cue audio, frame
  /// snapshot and (when present) the AI translation travel with the note.
  Future<void> mineCardToAnki(VocabularyEntry card) async {
    try {
      final result = await _askAnki('mineToAnki', <String, Object?>{
        ...card.toMap(),
        'mapping': ankiMapping.toJson(),
        'withMedia': ankiMediaEnabled,
        // `mineToAnki` clips audio/frame from this URI; without it the native
        // side only knew about videos shared in from another app.
        if (mediaUri != null) 'videoUri': mediaUri,
      });
      if (result == null) return;
      final String status = result['status']?.toString() ?? 'error';
      ankiMineNotice = switch (status) {
        'ready' => <String>[
          'Kartu masuk ke deck ${result['deckName'] ?? 'Anki'}',
          if (result['audio'] != null) 'audio',
          if (result['image'] != null) 'gambar',
        ].join(' + '),
        'duplicate' => 'Kartu ini sudah ada di Anki.',
        'permissionMissing' =>
          'Kartu tersimpan di Hiyori. Izin AnkiDroid belum diberikan.',
        'notInstalled' => 'Kartu tersimpan di Hiyori.',
        _ => 'AnkiDroid belum siap; kartu tetap tersimpan di Hiyori.',
      };
      showNotice(ankiMineNotice!);
    } on PlatformException catch (error) {
      ankiMineNotice =
          'Kartu tersimpan di Hiyori. AnkiDroid: ${error.message ?? 'tidak menjawab'}';
      showNotice(ankiMineNotice!);
    }
  }

  /// Edits a saved word in place; the id above zero makes `saveCard` an update.
  Future<void> updateVocabulary(VocabularyEntry entry) => _saveVocabulary(
    entry,
    message: 'Kata ${entry.expression} diperbarui.',
  );

  Future<void> _saveVocabulary(VocabularyEntry entry, {String? message}) async {
    try {
      final Map<Object?, Object?>? result = await hiyoriChannel
          .invokeMapMethod<Object?, Object?>('saveCard', entry.toMap());
      vocabulary = _vocabularyList(result?['vocabulary']);
      notice = message ?? 'Kata ${entry.expression} disimpan ke kosakata.';
      errorMessage = null;
    } on PlatformException catch (error) {
      errorMessage = error.message ?? 'Gagal menyimpan kata.';
    }
    notifyListeners();
  }

  Future<void> deleteVocabulary(VocabularyEntry entry) async {
    try {
      final List<Object?>? result = await hiyoriChannel
          .invokeListMethod<Object?>('deleteVocabulary', {'id': entry.id});
      vocabulary = _vocabularyList(result);
      notice = 'Kata ${entry.expression} dihapus.';
      errorMessage = null;
    } on PlatformException catch (error) {
      errorMessage = error.message ?? 'Gagal menghapus kata.';
    }
    notifyListeners();
  }

  Future<void> setVocabularyState(
    VocabularyEntry entry,
    LearningState state,
  ) async {
    try {
      final List<Object?>? result = await hiyoriChannel
          .invokeListMethod<Object?>('setVocabularyState', {
            'id': entry.id,
            'state': state.value,
          });
      vocabulary = _vocabularyList(result);
      errorMessage = null;
    } on PlatformException catch (error) {
      errorMessage = error.message ?? 'Gagal mengubah status kata.';
    }
    notifyListeners();
  }

  Future<void> exportVocabularyBackup() =>
      _runPicker('exportVocabularyBackup', 'Backup kosakata tersimpan.');

  Future<void> importVocabularyBackup() =>
      _runPicker('importVocabularyBackup', 'Backup kosakata dipulihkan.');

  Future<void> shareVocabularyCsv() async {
    try {
      await hiyoriChannel.invokeMethod<void>(
        'shareVocabularyCsv',
        {'mapping': ankiMapping.toJson()},
      );
    } on PlatformException catch (error) {
      errorMessage = error.message ?? 'Gagal membagikan deck kosakata.';
      notifyListeners();
    }
  }

  /// Reader typography preferences; each change is live across reader and player.
  /// [quiet] skips the app-wide notify for mid-drag slider ticks — the card
  /// already repaints its own preview, so only the native write is needed.
  Future<void> setReaderPreferences({
    double? fontScale,
    double? rubyScale,
    bool? furigana,
    bool? pitch,
    bool? hideKnown,
    bool quiet = false,
  }) async {
    final double nextFont = (fontScale ?? readerFontScale).clamp(0.85, 1.6);
    final double nextRuby = (rubyScale ?? this.rubyScale).clamp(0.5, 0.9);
    final bool nextFurigana = furigana ?? furiganaVisible;
    final bool nextPitch = pitch ?? pitchVisible;
    if (nextFont == readerFontScale &&
        nextRuby == this.rubyScale &&
        nextFurigana == furiganaVisible &&
        (hideKnown ?? hideKnownReadings) == hideKnownReadings &&
        nextPitch == pitchVisible) {
      return;
    }
    readerFontScale = nextFont;
    this.rubyScale = nextRuby;
    furiganaVisible = nextFurigana;
    pitchVisible = nextPitch;
    hideKnownReadings = hideKnown ?? hideKnownReadings;
    if (!quiet) notifyListeners();
    try {
      await hiyoriChannel.invokeMethod<void>('setReaderPreferences', {
        'fontScale': readerFontScale,
        'rubyScale': this.rubyScale,
        'furiganaVisible': furiganaVisible,
        'pitchVisible': pitchVisible,
        'hideKnown': hideKnownReadings,
      });
    } on PlatformException catch (error) {
      errorMessage = error.message ?? 'Gagal menyimpan preferensi baca.';
      notifyListeners();
    }
  }

  Future<void> refreshDictionaries() async {
    try {
      final List<Object?>? result = await hiyoriChannel
          .invokeListMethod<Object?>('dictionaries');
      dictionaries = _dictionaryList(result);
      errorMessage = null;
    } on PlatformException catch (error) {
      errorMessage = error.message ?? 'Gagal memuat daftar kamus.';
    }
    notifyListeners();
  }

  Future<void> setDictionaryEnabled(DictionaryInfo info, bool enabled) async {
    dictionaries = dictionaries
        .map(
          (entry) =>
              entry.id == info.id ? entry.copyWith(enabled: enabled) : entry,
        )
        .toList(growable: false);
    notifyListeners();
    try {
      final List<Object?>? result = await hiyoriChannel
          .invokeListMethod<Object?>('setDictionaryEnabled', {
            'id': info.id,
            'enabled': enabled,
          });
      dictionaries = _dictionaryList(result);
      errorMessage = null;
    } on PlatformException catch (error) {
      errorMessage = error.message ?? 'Gagal mengubah status kamus.';
      await refreshDictionaries();
    }
    notifyListeners();
  }

  /// Removes an installed dictionary from the device and swaps in the list the
  /// native side returns, so the Settings row disappears in the same frame.
  Future<void> deleteDictionary(DictionaryInfo info) async {
    try {
      final List<Object?>? result = await hiyoriChannel
          .invokeListMethod<Object?>('deleteDictionary', <String, Object?>{
            'id': info.id,
          });
      dictionaries = _dictionaryList(result);
      errorMessage = null;
      notice = 'Kamus ${info.title} dihapus.';
    } on PlatformException catch (error) {
      errorMessage = error.message ?? 'Gagal menghapus kamus.';
    }
    notifyListeners();
  }

  bool get dictionaryMissing => !dictionaries.any((entry) => entry.enabled);

  /// Installs JMdict, then looks the open word up again so its meaning appears.
  Future<void> downloadDictionary() async {
    if (dictionaryImport != null) return;
    dictionaryImport = const DictionaryImportProgress(
      operation: 'import',
      fraction: 0,
    );
    notifyListeners();
    try {
      await hiyoriChannel.invokeMethod<Object?>('downloadDictionary');
      notice = 'Kamus JMdict siap dipakai.';
      await refreshDictionaries();
    } on PlatformException catch (error) {
      showNotice(error.message ?? 'Kamus gagal diunduh.');
    } finally {
      dictionaryImport = null;
    }
    notifyListeners();
    final token = selectedToken;
    if (token != null && !dictionaryMissing) await lookup(token, cue: lookupCue);
  }

  Future<void> importDictionary() async {
    dictionaryImport = const DictionaryImportProgress(
      operation: 'import',
      fraction: 0,
    );
    notifyListeners();
    try {
      final Object? result = await hiyoriChannel.invokeMethod<Object?>(
        'importDictionary',
      );
      if (result != null) {
        notice = 'Kamus diimpor dan siap dicari.';
      }
      await refreshDictionaries();
    } on PlatformException catch (error) {
      errorMessage = error.message ?? 'Gagal mengimpor kamus Yomichan.';
    } finally {
      dictionaryImport = null;
    }
    notifyListeners();
  }

  /// Loads AnkiDroid availability plus deck and note-type choices.
  Future<void> refreshAnki() async {
    try {
      final Map<Object?, Object?>? result = await hiyoriChannel
          .invokeMapMethod<Object?, Object?>('ankiDecks');
      ankiStatus = AnkiStatus.fromName(result?['status']?.toString());
      ankiDecks = AnkiCollectionEntry.listFrom(result?['decks']);
      ankiModels = AnkiCollectionEntry.listFrom(result?['models']);
      errorMessage = null;
    } on PlatformException catch (error) {
      ankiStatus = AnkiStatus.error;
      errorMessage = error.message ?? 'AnkiDroid tidak menjawab.';
    }
    notifyListeners();
  }

  /// Calls AnkiDroid; when only the permission is missing, asks for it and tries once more.
  Future<Map<Object?, Object?>?> _askAnki(
    String method,
    Map<String, Object?> arguments,
  ) async {
    Future<Map<Object?, Object?>?> call() =>
        hiyoriChannel.invokeMapMethod<Object?, Object?>(method, arguments);
    final result = await call();
    if (result?['status'] != 'permissionMissing') return result;
    await requestAnkiPermission();
    return ankiStatus == AnkiStatus.ready ? call() : result;
  }

  Future<void> requestAnkiPermission() async {
    try {
      final String? status = await hiyoriChannel.invokeMethod<String>(
        'ankiRequestPermission',
      );
      ankiStatus = AnkiStatus.fromName(status);
    } on PlatformException catch (error) {
      errorMessage = error.message ?? 'Izin AnkiDroid ditolak.';
    }
    notifyListeners();
  }

  Future<void> saveAnkiMapping(AnkiMapping mapping) async {
    ankiMapping = mapping;
    notifyListeners();
    try {
      await hiyoriChannel.invokeMethod<void>('setAnkiMapping', {
        'mapping': mapping.toJson(),
      });
    } on PlatformException catch (error) {
      errorMessage = error.message ?? 'Gagal menyimpan pengaturan Anki.';
      notifyListeners();
    }
  }

  /// Sends [entries] to AnkiDroid, or shares them as CSV when it is not installed.
  Future<AnkiExportResult?> exportToAnki({List<VocabularyEntry>? entries}) async {
    final List<VocabularyEntry> selected = entries ?? vocabulary;
    if (selected.isEmpty) {
      showNotice('Belum ada kata untuk diekspor.');
      return null;
    }
    try {
      final result = await _askAnki('ankiExport', {
        'mapping': ankiMapping.toJson(),
        'withMedia': ankiMediaEnabled,
        'ids': selected.map((entry) => entry.id).toList(growable: false),
      });
      final AnkiExportResult export = AnkiExportResult.fromMap(
        result ?? const <Object?, Object?>{},
      );
      ankiStatus = AnkiStatus.fromName(export.status);
      if (ankiStatus == AnkiStatus.notInstalled) await shareVocabularyCsv();
      notifyListeners();
      return export;
    } on PlatformException catch (error) {
      ankiStatus = AnkiStatus.error;
      notifyListeners();
      return AnkiExportResult(
        status: 'error',
        total: selected.length,
        error: error.message ?? 'tidak menjawab',
      );
    }
  }

  Future<void> _runPicker(String method, String success) async {
    try {
      final Map<Object?, Object?>? result = await hiyoriChannel
          .invokeMapMethod<Object?, Object?>(method);
      if (result == null) return;
      vocabulary = _vocabularyList(result['vocabulary']);
      final int count = (result['count'] as num?)?.toInt() ?? vocabulary.length;
      notice = '$success $count kata.';
      errorMessage = null;
    } on PlatformException catch (error) {
      errorMessage = error.message ?? 'Operasi backup kosakata gagal.';
    }
    notifyListeners();
  }

  List<VocabularyEntry> _vocabularyList(Object? value) =>
      (value as List<Object?>? ?? const <Object?>[])
          .whereType<Map<Object?, Object?>>()
          .map(VocabularyEntry.fromMap)
          .toList(growable: false);

  List<DictionaryInfo> _dictionaryList(Object? value) =>
      (value as List<Object?>? ?? const <Object?>[])
          .whereType<Map<Object?, Object?>>()
          .map(DictionaryInfo.fromMap)
          .toList(growable: false);

  Future<void> shareCard(MiningCard card) async {
    try {
      await hiyoriChannel.invokeMethod<void>('shareCard', card.toMap());
    } on PlatformException catch (error) {
      errorMessage = error.message ?? 'Gagal membagikan kartu.';
      notifyListeners();
    }
  }

  Future<void> importCards() async {
    try {
      final result = await hiyoriChannel.invokeMapMethod<Object?, Object?>(
        'importCards',
      );
      if (result == null) return;
      cards = _mapList(result['cards'])
          .map(MiningCard.fromMap)
          .toList(growable: false);
      final imported = (result['imported'] as num?)?.toInt() ?? 0;
      final duplicates = (result['duplicates'] as num?)?.toInt() ?? 0;
      final skipped = (result['skipped'] as num?)?.toInt() ?? 0;
      notice =
          '$imported kartu diimpor · $duplicates duplikat · $skipped dilewati.';
    } on PlatformException catch (error) {
      errorMessage = error.message ?? 'Gagal mengimpor kartu.';
    }
    notifyListeners();
  }

  Future<void> exportCardsJson() => _exportCards('exportCardsJson', 'JSON');
  Future<void> exportCardsCsv() => _exportCards('exportCardsCsv', 'CSV');

  Future<void> _exportCards(String method, String label) async {
    try {
      final result = await hiyoriChannel.invokeMapMethod<Object?, Object?>(
        method,
      );
      if (result == null) return;
      final exported = (result['exported'] as num?)?.toInt() ?? 0;
      notice = '$exported kartu diekspor sebagai $label.';
    } on PlatformException catch (error) {
      errorMessage = error.message ?? 'Gagal mengekspor kartu.';
    }
    notifyListeners();
  }

  Future<void> openSubtitleSearch(String source) async {
    try {
      await hiyoriChannel.invokeMethod<void>('openSubtitleSearch', {
        'source': source,
        'query': sourceTitle,
      });
    } on PlatformException catch (error) {
      errorMessage = error.message ?? 'Tidak dapat membuka pencarian subtitle.';
      notifyListeners();
    }
  }

  // Online subtitle search: one request per enabled provider.

  SubtitleSearchPhase subtitleSearchPhase = SubtitleSearchPhase.idle;
  List<SubtitleHit> subtitleResults = const <SubtitleHit>[];
  String subtitleSearchQuery = '';
  String? subtitleSearchError;
  String? downloadingSubtitleUrl;
  String? expandedTitleUrl;
  List<SubtitleHit> expandedFiles = const [];
  bool expandedLoading = false;
  int _searchId = 0;
  int _folderId = 0;
  int? subtitleEpisode;
  final pendingProviders = <String>{};

  void _resetSubtitleSearch() {
    _searchId++;
    _folderId++;
    pendingProviders.clear();
    subtitleSearchPhase = SubtitleSearchPhase.idle;
    subtitleSearchError = null;
    subtitleResults = const [];
    expandedTitleUrl = null;
    expandedFiles = const [];
    expandedLoading = false;
  }

  Future<void> searchSubtitles(String rawQuery) async {
    final query = rawQuery.trim();
    _resetSubtitleSearch();
    final id = _searchId;
    final providers = subtitleProviders;
    if (query.isEmpty || providers.isEmpty) {
      subtitleSearchError = providers.isEmpty
          ? 'Aktifkan sumber di Pengaturan atau impor berkas lokal.'
          : 'Masukkan judul terlebih dahulu.';
      notifyListeners();
      return;
    }
    subtitleSearchQuery = query;
    subtitleSearchPhase = SubtitleSearchPhase.loading;
    pendingProviders.addAll(providers);
    notifyListeners();
    final batches = <String, List<SubtitleHit>>{};
    final errors = <String, String>{};
    await Future.wait(
      providers.map((source) async {
        try {
          final result = await hiyoriChannel.invokeListMethod<Object?>(
            'searchSubtitles',
            {'query': query, 'source': source, 'episode': subtitleEpisode},
          );
          if (id != _searchId) return;
          batches[source] = _mapList(result).map(SubtitleHit.fromMap).toList();
        } on PlatformException catch (e) {
          if (id != _searchId) return;
          errors[source] = '$source: ${e.message ?? e.code}';
        }
        if (id != _searchId) return;
        pendingProviders.remove(source);
        subtitleResults = [
          for (final provider in providers) ...?batches[provider],
        ];
        if (errors.isNotEmpty) subtitleSearchError = errors.values.join(' · ');
        subtitleSearchPhase = subtitleResults.isNotEmpty
            ? SubtitleSearchPhase.results
            : pendingProviders.isNotEmpty
            ? SubtitleSearchPhase.loading
            : errors.isNotEmpty
            ? SubtitleSearchPhase.error
            : SubtitleSearchPhase.empty;
        notifyListeners();
      }),
    );
  }

  Future<void> loadSubtitleFiles(SubtitleHit hit) async {
    final id = ++_folderId;
    final collapse = expandedTitleUrl == hit.url;
    expandedTitleUrl = collapse ? null : hit.url;
    expandedLoading = !collapse;
    expandedFiles = const [];
    subtitleSearchError = null;
    notifyListeners();
    if (collapse) return;
    try {
      final result = await hiyoriChannel.invokeListMethod<Object?>(
        'subtitleFiles',
        hit.toMap(),
      );
      if (id != _folderId) return;
      expandedFiles = _mapList(result).map(SubtitleHit.fromMap).toList();
      if (expandedFiles.isEmpty) {
        subtitleSearchError = 'Tidak ada berkas subtitle yang didukung.';
      }
    } on PlatformException catch (error) {
      if (id != _folderId) return;
      subtitleSearchError = error.message ?? 'Gagal membuka judul.';
      expandedTitleUrl = null;
    } finally {
      if (id == _folderId) {
        expandedLoading = false;
        notifyListeners();
      }
    }
  }

  /// Downloads [hit], saves it under filesDir/subtitles, links it to
  /// [linkTo] in the library, and loads it into the active player session.
  Future<bool> downloadSubtitle(
    SubtitleHit hit, {
    LibrarySource? linkTo,
  }) async {
    if (downloadingSubtitleUrl != null) return false;
    final targetUri = linkTo?.uri ?? mediaUri;
    downloadingSubtitleUrl = hit.url;
    subtitleSearchError = null;
    notifyListeners();
    try {
      var result = await hiyoriChannel.invokeMapMethod<Object?, Object?>(
        'downloadSubtitle',
        {
          ...hit.toMap(),
          'videoUri': ?targetUri,
          'language': language.nativeCode,
        },
      );
      final archive = result?['archiveId'];
      if (archive is String) {
        final choices = (result?['choices'] as List).cast<String>();
        final indices = [for (var i = 0; i < choices.length; i++)
          if (subtitleEpisode == null || episodeIn(choices[i]) == subtitleEpisode) i];
        if (indices.isEmpty) subtitleSearchError = 'Episode tidak ada di ZIP. Kosongkan Ep. untuk melihat semua.';
        final context = navigatorKey.currentContext;
        final index =
            indices.isEmpty || context == null || !context.mounted ||
                (linkTo == null && targetUri != mediaUri)
            ? null
            : await showModalBottomSheet<int>(
                context: context,
                useSafeArea: true,
                builder: (context) => Column(
                  children: [
                    ListTile(
                      title: const Text('Pilih berkas subtitle'),
                      trailing: IconButton(
                        icon: const Icon(Icons.close),
                        onPressed: () => Navigator.pop(context),
                      ),
                    ),
                    Expanded(
                      child: ListView.builder(
                        itemCount: indices.length,
                        itemBuilder: (context, i) => ListTile(
                          title: Text(choices[indices[i]]),
                          onTap: () => Navigator.pop(context, indices[i]),
                        ),
                      ),
                    ),
                  ],
                ),
              );
        result = await hiyoriChannel.invokeMapMethod<Object?, Object?>(
          'selectSubtitleFile',
          {'archiveId': archive, 'index': index},
        );
      }
      if (result == null) return false;
      if (targetUri == mediaUri) {
        _applySubtitlePayload(result);
      }
      notice = 'Subtitle terpasang · ${_mapList(result['cues']).length} baris';
      await refreshSources();
      return true;
    } on PlatformException catch (error) {
      subtitleSearchError = error.message ?? 'Gagal mengunduh subtitle.';
      return false;
    } finally {
      downloadingSubtitleUrl = null;
      notifyListeners();
    }
  }

  /// Opens the online search sheet for [forSource] (or the active video), in place: searching
  /// from Library never opens the player.
  Future<void> showSubtitleSearchSheet({LibrarySource? forSource}) async {
    final BuildContext? context = navigatorKey.currentContext;
    if (context == null) return;
    _resetSubtitleSearch();
    final title = forSource?.title ?? sourceTitle;
    subtitleEpisode = episodeIn(title);
    subtitleSearchQuery = forSource == null && mediaUri == null
        ? ''
        : subtitleTitle(title);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (BuildContext sheetContext) => AnimatedBuilder(
        animation: this,
        builder: (BuildContext context, _) => SubtitleSearchPanel(
          phase: subtitleSearchPhase,
          results: subtitleResults,
          query: subtitleSearchQuery,
          error: subtitleSearchError,
          downloadingUrl: downloadingSubtitleUrl,
          expandedUrl: expandedTitleUrl,
          expandedFiles: expandedFiles,
          expandedLoading: expandedLoading,
          videoTitle: forSource?.title ?? sourceTitle,
          providers: subtitleProviders,
          pending: pendingProviders.toList(),
          onEpisode: (episode) {
            subtitleEpisode = episode;
            notifyListeners();
          },
          episode: subtitleEpisode,
          onLocal: () {
            Navigator.of(sheetContext).pop();
            unawaited(
              forSource == null ? openSubtitle() : relinkSubtitle(forSource),
            );
          },
          onSettings: () async {
            Navigator.of(sheetContext).pop();
            await setFullscreenPlayer(false);
            open(Destination.settings);
          },
          onSearch: searchSubtitles,
          onDownload: (SubtitleHit hit) async {
            final ok = await downloadSubtitle(hit, linkTo: forSource);
            if (ok &&
                sheetContext.mounted &&
                ModalRoute.of(sheetContext)?.isCurrent == true) {
              Navigator.of(sheetContext).pop();
            }
          },
          onLoadFiles: loadSubtitleFiles,
          onClose: () => Navigator.of(sheetContext).pop(),
        ),
      ),
    );
    _resetSubtitleSearch();
  }

  void seekToCue(SubtitleCue cue) {
    final target = (cue.startMs + subtitleOffsetMs).clamp(0, 1 << 53);
    currentCueIndex = cues.indexOf(cue);
    activeCueNotifier.value = currentCueIndex;
    positionNotifier.value = target;
    seekHandler?.call(target);
    notifyListeners();
  }

  Future<void> setLanguage(StudyLanguage next) async {
    language = next;
    currentCueIndex = 0;
    if (subtitleUri == null) {
      cues = const <SubtitleCue>[];
      currentCueIndex = 0;
      notifyListeners();
    } else {
      try {
        final result = await hiyoriChannel.invokeMapMethod<Object?, Object?>(
          'parseSubtitle',
          {'uri': subtitleUri, 'language': next.nativeCode},
        );
        if (result != null) {
          subtitleLanguage = result['language']?.toString();
          cues = _mapList(result['cues'])
              .map(SubtitleCue.fromMap)
              .where((cue) => cue.text.isNotEmpty)
              .toList(growable: false);
          notice = '${cues.length} baris ${next.nativeLabel} aktif.';
        }
      } on PlatformException catch (error) {
        errorMessage = error.message ?? 'Track bahasa tidak ditemukan.';
      }
      notifyListeners();
    }
    await hiyoriChannel.invokeMethod<void>('setLanguage', {
      'language': next.nativeCode,
    });
  }

  Future<void> setPauseOnLookup(bool enabled) async {
    pauseOnLookup = enabled;
    notifyListeners();
    await hiyoriChannel.invokeMethod<void>('setPauseOnLookup', {
      'enabled': enabled,
    });
  }

  /// [save] is off while a drag is still moving.
  Future<void> setSubtitleOffset(int offsetMs, {bool save = true}) async {
    subtitleOffsetMs = offsetMs.clamp(-10000, 10000);
    currentCueIndex = findActiveCueIndex(cues, positionNotifier.value, subtitleOffsetMs);
    activeCueNotifier.value = currentCueIndex;
    notifyListeners();
    if (!save) return;
    await hiyoriChannel.invokeMethod<void>('setSubtitleOffset', {
      'offsetMs': subtitleOffsetMs,
    });
  }

  Future<void> setSubtitlePreferences({
    double? scale,
    double? bottomPadding,
    bool quiet = false,
  }) async {
    if (scale != null) subtitleScale = scale.clamp(0.75, 2).toDouble();
    if (bottomPadding != null) {
      subtitleBottomPadding = bottomPadding.clamp(0.02, 0.45).toDouble();
    }
    if (!quiet) notifyListeners();
    try {
      await hiyoriChannel.invokeMethod<void>('setSubtitlePreferences', {
        if (scale != null) 'scale': subtitleScale,
        if (bottomPadding != null) 'bottomPadding': subtitleBottomPadding,
      });
    } on PlatformException {
      // Host without the channel (widget tests) keeps the in-memory value.
    }
  }

  void updateCueForPosition(int positionMs) {
    final index = findActiveCueIndex(cues, positionMs, subtitleOffsetMs);
    activeCueNotifier.value = index;
    if (index != currentCueIndex) {
      currentCueIndex = index;
      notifyListeners();
    }
  }

  void seekCue(int index, HiyoriPlayerController controller) {
    if (cues.isEmpty) return;
    final safe = index.clamp(0, cues.length - 1);
    currentCueIndex = safe;
    activeCueNotifier.value = safe;
    controller.seekTo(cues[safe].startMs + subtitleOffsetMs);
    notifyListeners();
  }

  Future<void> setPlayerPreferences({
    double? speed,
    double? volume,
    int? seekInterval,
  }) async {
    if (speed != null) playbackSpeed = speed.clamp(0.25, 3).toDouble();
    if (volume != null) playerVolume = volume.clamp(0, 1).toDouble();
    if (seekInterval != null) {
      seekIntervalMs = seekInterval.clamp(5000, 30000).toInt();
    }
    notifyListeners();
    await hiyoriChannel.invokeMethod<void>('setPlayerPreferences', {
      if (speed != null) 'speed': playbackSpeed,
      if (volume != null) 'volume': playerVolume,
      if (seekInterval != null) 'seekIntervalMs': seekIntervalMs,
    });
  }

  Future<void> persistPlaybackPosition(
    int positionMs, {
    int durationMs = 0,
  }) async {
    final uri = mediaUri;
    if (uri == null) return;
    await hiyoriChannel.invokeMethod<void>('savePlaybackPosition', {
      'uri': uri,
      'positionMs': positionMs,
      if (durationMs > 0) 'durationMs': durationMs,
    });
  }

  /// Hands the decoded frame size to the activity so PiP never letterboxes.
  Future<void> updatePipAspectRatio(int width, int height) async {
    if (width <= 0 || height <= 0) return;
    try {
      await hiyoriSystemChannel.invokeMethod<void>('updatePipAspectRatio', {
        'width': width,
        'height': height,
      });
    } on Exception {
      // PiP aspect is an enhancement; missing channel just keeps the default.
    }
  }

  bool get sheetOpen => selectedToken != null && selectedLookup != null;

  void closeDictionary() {
    _lookupEpoch++;
    lookupLoading = false;
    lookupCue = null;
    selectedLookup = null;
    selectedToken = null;
    sheetExtent = 0;
    notifyListeners();
  }

  void consumeMessages() {
    errorMessage = null;
    notice = null;
  }

  @override
  void dispose() {
    _resetSubtitleSearch();
    hiyoriChannel.setMethodCallHandler(null);
    positionNotifier.dispose();
    activeCueNotifier.dispose();
    themeModeListenable.dispose();
    shellRevision.dispose();
    _tokenCache.clear();
    _tokenInFlight.clear();
    super.dispose();
  }
}

class HiyoriPlayerController {
  HiyoriPlayerController(int id)
    : _channel = MethodChannel('dev.rizurinn.hiyori/player/$id') {
    _channel.setMethodCallHandler(_onNativeCall);
  }

  final MethodChannel _channel;

  /// ExoPlayer's own state, pushed by [HiyoriPlayerView] instead of inferred from polling.
  void Function(bool isPlaying, double speed)? onPlaybackChanged;
  void Function(int positionMs, int durationMs)? onPlaybackProgress;
  void Function(String message)? onPlayerError;

  /// Decoded frame size, pushed when Media3 learns it (PiP ratio + viewport box).
  void Function(int width, int height)? onVideoSizeChanged;

  Future<Object?> _onNativeCall(MethodCall call) async {
    final Object? args = call.arguments;
    final Map<Object?, Object?> map = args is Map<Object?, Object?>
        ? args
        : const <Object?, Object?>{};
    switch (call.method) {
      case 'playbackStateChanged':
        onPlaybackChanged?.call(
          map['isPlaying'] == true,
          (map['speed'] as num?)?.toDouble() ?? 1,
        );
      case 'playbackProgress':
        onPlaybackProgress?.call(
          (map['positionMs'] as num?)?.toInt() ?? 0,
          (map['durationMs'] as num?)?.toInt() ?? 0,
        );
      case 'videoSizeChanged':
        onVideoSizeChanged?.call(
          (map['width'] as num?)?.toInt() ?? 0,
          (map['height'] as num?)?.toInt() ?? 0,
        );
      case 'playerError':
        onPlayerError?.call(
          map['message']?.toString() ?? 'Video tidak dapat diputar.',
        );
    }
    return null;
  }

  void dispose() {
    _channel.setMethodCallHandler(null);
    onPlaybackChanged = null;
    onPlaybackProgress = null;
    onPlayerError = null;
    onVideoSizeChanged = null;
  }

  Future<void> setMedia(String uri, int resumeMs) => _channel
      .invokeMethod<void>('setMedia', {'uri': uri, 'resumeMs': resumeMs});
  Future<void> setExternalSubtitle({
    required String uri,
    required String mimeType,
    required String language,
    required String label,
  }) => _channel.invokeMethod<void>('setExternalSubtitle', {
    'uri': uri,
    'mimeType': mimeType,
    'language': language,
    'label': label,
  });
  Future<void> play() => _channel.invokeMethod<void>('play');
  Future<void> pause() => _channel.invokeMethod<void>('pause');
  Future<void> togglePlayPause() =>
      _channel.invokeMethod<void>('togglePlayPause');
  Future<void> seekTo(int positionMs) =>
      _channel.invokeMethod<void>('seekTo', {'positionMs': positionMs});
  Future<void> seekBy(int deltaMs) =>
      _channel.invokeMethod<void>('seekBy', {'deltaMs': deltaMs});
  Future<void> setSpeed(double speed) =>
      _channel.invokeMethod<void>('setPlaybackSpeed', {'speed': speed});
  Future<void> setVolume(double volume) =>
      _channel.invokeMethod<void>('setVolume', {'volume': volume});
  Future<String?> cycleResizeMode() =>
      _channel.invokeMethod<String>('cycleResizeMode');
  Future<void> setResizeMode(String mode) =>
      _channel.invokeMethod<void>('setResizeMode', {'mode': mode});
  Future<void> selectTextTrack(TextTrackInfo track) =>
      _channel.invokeMethod<void>('selectTextTrack', {
        'groupIndex': track.groupIndex,
        'trackIndex': track.trackIndex,
      });
  Future<void> disableTextTracks() =>
      _channel.invokeMethod<void>('disableTextTracks');
  Future<void> setShowBuffering(bool enabled) =>
      _channel.invokeMethod<void>('setShowBuffering', {'enabled': enabled});
  Future<void> setSubtitleViewEnabled(bool enabled) => _channel
      .invokeMethod<void>('setSubtitleViewEnabled', {'enabled': enabled});
  Future<void> setSubtitleStyle({
    required double scale,
    required double bottomPadding,
  }) => _channel.invokeMethod<void>('setSubtitleStyle', {
    'scale': scale,
    'bottomPadding': bottomPadding,
  });

  Future<PlayerSnapshot> getState() async {
    final result = await _channel.invokeMapMethod<Object?, Object?>('getState');
    return PlayerSnapshot.fromMap(result);
  }
}

class HiyoriApp extends StatefulWidget {
  const HiyoriApp({super.key});

  /// Theme-only shell for widget tests and previews: no bootstrap, no native
  /// channels, [child] rendered inside the Hiyori theme.
  static Widget preview({required Widget child}) {
    return MaterialApp(
      theme: HiyoriTheme.light(),
      darkTheme: HiyoriTheme.dark(),
      home: Scaffold(body: child),
    );
  }

  @override
  State<HiyoriApp> createState() => _HiyoriAppState();
}

class _HiyoriAppState extends State<HiyoriApp> {
  final state = AppState();

  // Built once. HiyoriTheme.light()/dark() allocate a full ThemeData; calling
  // them inside the old AnimatedBuilder(state) rebuilt ThemeData + MaterialApp
  // on every notifyListeners(), which is what made settings sliders and
  // scrolling stutter.
  final ThemeData _lightTheme = HiyoriTheme.light();
  final ThemeData _darkTheme = HiyoriTheme.dark();

  /// Coming back from AnkiDroid usually means new reviews.
  late final AppLifecycleListener _lifecycle = AppLifecycleListener(
    onResume: () => unawaited(state.syncAnki(quiet: true)),
  );

  @override
  void initState() {
    super.initState();
    _lifecycle;
    state.bootstrap();
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    state.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Only the theme selection rebuilds MaterialApp; the shell listens to the
    // state itself for destination / player changes.
    return ValueListenableBuilder<HiyoriThemeMode>(
      valueListenable: state.themeModeListenable,
      builder: (BuildContext context, HiyoriThemeMode mode, Widget? _) =>
          MaterialApp(
            title: 'Hiyori',
            debugShowCheckedModeBanner: false,
            navigatorKey: state.navigatorKey,
            theme: _lightTheme,
            darkTheme: _darkTheme,
            themeMode: mode.mode,
            builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
              value: HiyoriSystemBars.of(Theme.of(context).brightness),
              child: child ?? const SizedBox.shrink(),
            ),
            home: HiyoriShell(state: state),
          ),
    );
  }
}

class HiyoriShell extends StatefulWidget {
  const HiyoriShell({super.key, required this.state});

  final AppState state;

  @override
  State<HiyoriShell> createState() => _HiyoriShellState();
}

class _HiyoriShellState extends State<HiyoriShell>
    with SingleTickerProviderStateMixin {
  String? _lastMessage;

  /// Pages are built on their first visit and kept from then on.
  final Set<Destination> _visited = <Destination>{};
  late Destination _shown;
  late final AnimationController _entrance = AnimationController(
    vsync: this,
    duration: HiyoriMotion.layout,
    value: 1,
  );

  @override
  void initState() {
    super.initState();
    _shown = widget.state.destination;
    widget.state.addListener(_showMessages);
    widget.state.shellRevision.addListener(_onShellChanged);
  }

  void _onShellChanged() {
    final Destination next = widget.state.destination;
    if (next == _shown) return;
    _shown = next;
    FocusManager.instance.primaryFocus?.unfocus();
    // Cards may have been added or deleted meanwhile.
    if (next == Destination.library) unawaited(widget.state.refreshImmersion());
    if (MediaQuery.maybeDisableAnimationsOf(context) != true) {
      _entrance.forward(from: 0);
    }
  }

  @override
  void didUpdateWidget(covariant HiyoriShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.state, widget.state)) {
      oldWidget.state.removeListener(_showMessages);
      oldWidget.state.shellRevision.removeListener(_onShellChanged);
      widget.state.addListener(_showMessages);
      widget.state.shellRevision.addListener(_onShellChanged);
    }
    _showMessages();
  }

  @override
  void dispose() {
    widget.state.removeListener(_showMessages);
    widget.state.shellRevision.removeListener(_onShellChanged);
    _entrance.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _showMessages();
  }

  void _showMessages() {
    final text = widget.state.errorMessage ?? widget.state.notice;
    if (text == null || text == _lastMessage) return;
    final isError = widget.state.errorMessage != null;
    _lastMessage = text;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (text != _lastMessage) return;
      final screen = MediaQuery.sizeOf(context);
      final compact = widget.state.fullscreenPlayer || screen.width > screen.height;
      final messenger = ScaffoldMessenger.of(context);
      messenger.clearSnackBars();
      if (!widget.state.pipMode) {
        messenger.showSnackBar(
          compact
              ? SnackBar(
                  behavior: SnackBarBehavior.floating,
                  width: (screen.width - 32).clamp(1.0, 340.0),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  duration: Duration(milliseconds: isError ? 3500 : 1500),
                  content: Text(
                    text,
                    textAlign: TextAlign.center,
                    maxLines: isError ? 3 : 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 13),
                  ),
                )
              : SnackBar(content: Text(text)),
        );
      }
      if ((widget.state.errorMessage ?? widget.state.notice) == text) {
        widget.state.consumeMessages();
      }
      _lastMessage = null;
    });
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<int>(
    valueListenable: widget.state.shellRevision,
    builder: (BuildContext context, int _, Widget? child) => _buildShell(context),
  );

  Widget _buildShell(BuildContext context) {
    if (!widget.state.bootstrapped) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    if (widget.state.fullscreenPlayer) {
      return PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) {
            final exit = widget.state.fullscreenExitHandler;
            unawaited(
              exit != null ? exit() : widget.state.setFullscreenPlayer(false),
            );
          }
        },
        child: Scaffold(
          body: PlayerCard(state: widget.state, fullscreen: true),
        ),
      );
    }

    _visited.add(widget.state.destination);
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: FadeTransition(
          key: const Key('tab-entrance'),
          opacity: _entrance,
          child: SlideTransition(
            position: _entrance.drive(
              Tween<Offset>(begin: const Offset(0, 0.015), end: Offset.zero),
            ),
            // Pages stay alive, so scroll position and half-typed settings survive a switch.
            child: Stack(
              fit: StackFit.expand,
              children: <Widget>[
                for (final Destination page in Destination.values)
                  if (_visited.contains(page))
                    Offstage(
                      key: ValueKey<Destination>(page),
                      offstage: page != widget.state.destination,
                      child: TickerMode(
                        enabled: page == widget.state.destination,
                        child: switch (page) {
                          Destination.library => LibraryPage(state: widget.state),
                          Destination.cards => CardsPage(state: widget.state),
                          Destination.settings => SettingsPage(state: widget.state),
                        },
                      ),
                    ),
              ],
            ),
          ),
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: widget.state.destination.index,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        onDestinationSelected: (index) =>
            widget.state.open(Destination.values[index]),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.video_library_outlined),
            selectedIcon: Icon(Icons.video_library),
            label: 'Library',
          ),
          NavigationDestination(
            icon: Icon(Icons.menu_book_outlined),
            selectedIcon: Icon(Icons.menu_book),
            label: 'Cards',
          ),
          NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            selectedIcon: Icon(Icons.settings),
            label: 'Settings',
          ),
        ],
      ),
    );
  }
}

class RelinkPromptCard extends StatelessWidget {
  const RelinkPromptCard({super.key, required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    final RelinkPrompt? prompt = state.relinkPrompt;
    if (prompt == null) return const SizedBox.shrink();
    final HiyoriTokens tokens = HiyoriTokens.of(context);
    final HiyoriPalette palette = tokens.palette;
    return Container(
      key: const Key('relink-prompt'),
      margin: const EdgeInsets.only(bottom: HiyoriSpace.md),
      padding: const EdgeInsets.all(HiyoriSpace.md),
      decoration: BoxDecoration(
        color: palette.warningSoft,
        borderRadius: HiyoriRadius.cardAll,
        border: Border.all(color: palette.warningBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(Icons.link_off_rounded, size: 20, color: palette.warning),
              const SizedBox(width: HiyoriSpace.xs),
              Expanded(
                child: Text(
                  prompt.title,
                  style: tokens.text.titleSmall?.copyWith(
                    color: palette.textPrimary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: HiyoriSpace.xs),
          Text(
            prompt.message,
            style: tokens.text.bodyMedium?.copyWith(
              color: palette.textSecondary,
            ),
          ),
          const SizedBox(height: HiyoriSpace.sm),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: <Widget>[
              TextButton(
                key: const Key('relink-dismiss'),
                onPressed: state.dismissRelinkPrompt,
                child: const Text('Tutup'),
              ),
              const SizedBox(width: HiyoriSpace.xs),
              FilledButton.icon(
                key: const Key('relink-action'),
                onPressed: () => prompt.isVideo
                    ? state.relinkSource(prompt.source)
                    : state.relinkSubtitle(prompt.source),
                icon: const Icon(Icons.folder_open_rounded, size: 18),
                label: Text(prompt.actionLabel),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Scan settings in a sheet; the only way videos enter the library from inside the app.
Future<void> _showMediaScan(BuildContext context, AppState state) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => SingleChildScrollView(
        padding: const EdgeInsets.all(HiyoriSpace.md),
        child: MediaScanCard(state: state),
      ),
    );

class LanguageSelector extends StatelessWidget {
  const LanguageSelector({super.key, required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    return SectionCard(
      title: 'Study language',
      child: SegmentedButton<StudyLanguage>(
        segments: <ButtonSegment<StudyLanguage>>[
          for (final StudyLanguage language in StudyLanguage.values)
            ButtonSegment<StudyLanguage>(
              value: language,
              label: Text('${language.nativeLabel} · ${language.label}'),
            ),
        ],
        selected: <StudyLanguage>{state.language},
        showSelectedIcon: false,
        onSelectionChanged: (Set<StudyLanguage> choice) =>
            state.setLanguage(choice.first),
      ),
    );
  }
}

int? repeatSeekTarget(int positionMs, int? repeatStartMs, int? repeatEndMs) {
  if (repeatStartMs == null || repeatEndMs == null) return null;
  if (repeatEndMs <= repeatStartMs) return null;
  return positionMs >= repeatEndMs ? repeatStartMs : null;
}

class PageHeader extends StatelessWidget {
  const PageHeader({super.key, required this.eyebrow, required this.title});

  final String eyebrow;
  final String title;

  @override
  Widget build(BuildContext context) {
    final HiyoriTokens tokens = HiyoriTokens.of(context);
    final HiyoriPalette palette = tokens.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          eyebrow.toUpperCase(),
          style: (tokens.text.labelSmall ?? const TextStyle()).copyWith(
            color: palette.accent,
            letterSpacing: 1.4,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: HiyoriSpace.xxs),
        Text(
          title,
          style: tokens.text.displaySmall?.copyWith(
            fontWeight: FontWeight.w900,
          ),
        ),
      ],
    );
  }
}

class SectionCard extends StatelessWidget {
  const SectionCard({super.key, required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return HiyoriSectionCard(title: title, child: child);
  }
}

/// The open subtitle as `.srt`, with untranslated lines left out unless [bilingual].
String buildSrt(
  List<SubtitleCue> cues,
  Map<int, String> translations, {
  required bool bilingual,
  int offsetMs = 0,
}) {
  String time(int ms) {
    final t = max(0, ms + offsetMs);
    String two(int value) => value.toString().padLeft(2, '0');
    return '${two(t ~/ 3600000)}:${two(t ~/ 60000 % 60)}:${two(t ~/ 1000 % 60)}'
        ',${(t % 1000).toString().padLeft(3, '0')}';
  }

  final out = StringBuffer();
  var number = 0;
  for (final (index, cue) in cues.indexed) {
    final translation = translations[index];
    if (translation == null && !bilingual) continue;
    out.write(
      '${++number}\n${time(cue.startMs)} --> ${time(cue.endMs)}\n'
      '${[if (bilingual) cue.text, ?translation].join('\n')}\n\n',
    );
  }
  return out.toString();
}

int findActiveCueIndex(
  List<SubtitleCue> cues,
  int positionMs, [
  int subtitleOffsetMs = 0,
]) {
  if (cues.isEmpty) return -1;
  final subtitleTime = positionMs - subtitleOffsetMs;
  var low = 0;
  var high = cues.length - 1;
  var candidate = -1;
  while (low <= high) {
    final middle = (low + high) >> 1;
    if (cues[middle].startMs <= subtitleTime) {
      candidate = middle;
      low = middle + 1;
    } else {
      high = middle - 1;
    }
  }
  // When a shorter overlapping ASS line ends, resume the longer active line.
  for (var i=candidate;i>=0 && candidate-i<12;i--) {
    if (subtitleTime<cues[i].endMs) return i;
  }
  return -1;
}

String formatTime(int ms) {
  final totalSeconds = ms.clamp(0, 1 << 53) ~/ 1000;
  final minutes = totalSeconds ~/ 60;
  final seconds = totalSeconds % 60;
  return '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
}

List<Map<Object?, Object?>> _mapList(Object? value) => value is List
    ? value.whereType<Map<Object?, Object?>>().toList(growable: false)
    : const [];
