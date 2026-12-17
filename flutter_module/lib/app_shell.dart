import 'dart:async';

import 'package:material_ui/material_ui.dart';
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

@visibleForTesting
const hiyoriChannel = MethodChannel('dev.rizurinn.hiyori/app');
const hiyoriSystemChannel = MethodChannel('dev.rizurinn.hiyori/system');

const _inkRaised = Color(0xFF181D27);
const _mint = Color(0xFF7EDFC4);
const _muted = Color(0xFFAFA9B8);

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
    required this.positionMs,
    required this.wasPlaying,
    required this.speed,
    required this.volume,
    required this.resizeMode,
    required this.subtitleMode,
    this.selectedTrack,
    this.repeatStartMs,
    this.repeatEndMs,
  });

  final int positionMs;
  final bool wasPlaying;
  final double speed;
  final double volume;
  final String resizeMode;
  final String subtitleMode;
  final TextTrackInfo? selectedTrack;
  final int? repeatStartMs;
  final int? repeatEndMs;

  factory PlayerHandoff.fromSnapshot(
    PlayerSnapshot snapshot, {
    int? repeatStartMs,
    int? repeatEndMs,
  }) => PlayerHandoff(
    positionMs: snapshot.positionMs,
    wasPlaying: snapshot.isPlaying,
    speed: snapshot.speed,
    volume: snapshot.volume,
    resizeMode: snapshot.resizeMode,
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

  PlayerSnapshot copyWith({
    int? positionMs,
    int? durationMs,
    bool? isPlaying,
    double? speed,
    double? volume,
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
  );
}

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

  /// Native events: dictionary import progress and external media hand-offs.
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
    }
    return null;
  }

  Destination destination = Destination.library;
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
  bool fullscreenPlayer = false;

  /// Player orientation preference: `portrait`, `landscape` or `auto` (Phase 6).
  String playerOrientation = 'portrait';

  /// True while the activity renders in the Android floating window (PiP).
  bool pipMode = false;
  bool _playbackActive = false;
  int currentCueIndex = 0;
  String? mediaUri;
  int pendingResumeMs = 0;
  static const String defaultKitsunekkoBaseUrl =
      'https://kitsunekko.net/dirlist.php?dir=subtitles%2Fjapanese%2F';
  bool jimakuApiKeySet = false;
  String kitsunekkoBaseUrl = defaultKitsunekkoBaseUrl;
  final Map<int, String> cueTranslations = <int, String>{};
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
  List<LibrarySource> sources = const <LibrarySource>[];
  String libraryQuery = '';
  LibraryFilter libraryFilter = LibraryFilter.all;
  List<VocabularyEntry> vocabulary = const <VocabularyEntry>[];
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
        ? 'Video dimuat. Resume di ${formatTime(resumeMs)}.'
        : 'Video dimuat. Tambahkan subtitle SRT/VTT/ASS.';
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

  /// Re-picks the subtitle file of a saved entry.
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
      _applySubtitlePayload(result);
      notice = '${cues.length} baris ${subtitleName ?? 'subtitle'} dimuat.';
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
  PlayerHandoff? takePlayerHandoff() {
    final handoff = _playerHandoff;
    _playerHandoff = null;
    return handoff;
  }

  void capturePlayerHandoff(
    PlayerSnapshot snapshot, {
    int? repeatStartMs,
    int? repeatEndMs,
  }) {
    if (mediaUri == null) return;
    _playerHandoff = PlayerHandoff.fromSnapshot(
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
    fullscreenPlayer = enabled;
    notifyListeners();
    try {
      await hiyoriSystemChannel.invokeMethod<void>('setFullscreen', {
        'enabled': enabled,
      });
    } on Exception {
      // Immersive mode is cosmetic: a host without the channel (widget tests,
      // older activity) must never block playback.
    }
    // Immersive chrome belongs to the landscape immersion player only.
    if (enabled) {
      await setPreferredOrientation(playerOrientation);
    } else {
      await setPreferredOrientation('auto');
    }
  }

  /// Rotates the activity (`portrait`, `landscape`, `auto`) and remembers the
  /// choice so the next fullscreen entry re-applies it.
  Future<void> setPreferredOrientation(String mode) async {
    playerOrientation = mode;
    notifyListeners();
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
    try {
      final accepted =
          await hiyoriSystemChannel.invokeMethod<bool>('enterPipMode') ?? false;
      if (accepted) pipMode = true;
      return accepted;
    } on Exception {
      return false;
    }
  }

  /// Tells the activity whether video is actively playing, driving auto-PiP on
  /// `onUserLeaveHint`.
  Future<void> setPlaybackActive(bool active) async {
    if (_playbackActive == active) return;
    _playbackActive = active;
    try {
      await hiyoriSystemChannel.invokeMethod<void>('setPlaybackActive', {
        'active': active,
      });
    } on Exception {
      // Auto-PiP is an enhancement; missing channel just disables it.
    }
  }

  SubtitleCue? get currentCue =>
      currentCueIndex >= 0 && currentCueIndex < cues.length
      ? cues[currentCueIndex]
      : null;

  Future<void> bootstrap() async {
    if (_bootstrapped) return;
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
      pitchVisible = map['pitchVisible'] as bool? ?? true;
      themeMode = HiyoriThemeMode.fromName(map['themeMode']?.toString());
      ankiMapping = AnkiMapping.fromJson(map['ankiMapping']?.toString());
      ankiStatus = AnkiStatus.fromName(map['ankiStatus']?.toString());
      try {
        final settings = await hiyoriChannel
            .invokeMapMethod<Object?, Object?>('getSubtitleSourceSettings');
        if (settings != null) _applySubtitleSourceSettings(settings);
      } on Exception {
        // Older hosts without the channel keep the defaults.
      }
      _bootstrapped = true;
    } on PlatformException catch (error) {
      errorMessage = 'Gagal memulai Hiyori: ${error.message ?? error.code}';
      _bootstrapped = true;
    }
    notifyListeners();
  }

  Future<void> openVideo() async {
    try {
      final result = await hiyoriChannel.invokeMapMethod<Object?, Object?>(
        'pickVideo',
      );
      // The native side persists the source *before* answering the picker, so a
      // refresh here shows the new entry in "Media tersimpan" on the same frame —
      // previously the list stayed "Belum ada media" until a full app restart.
      await refreshSources();
      if (result == null) return;
      mediaUri = result['uri']?.toString();
      sourceTitle = result['title']?.toString() ?? 'Local video';
      final resumeMs = (result['resumeMs'] as num?)?.toInt() ?? 0;
      pendingResumeMs = resumeMs;
      notice = resumeMs > 0
          ? 'Video dimuat. Resume di ${formatTime(resumeMs)}.'
          : 'Video dimuat. Tambahkan subtitle SRT/VTT/ASS.';
      destination = Destination.library;
      await setFullscreenPlayer(true);
    } on PlatformException catch (error) {
      errorMessage = error.message ?? 'Gagal membuka video.';
    }
    notifyListeners();
  }

  void _applySubtitlePayload(Map<Object?, Object?> result) {
    subtitleUri = result['uri']?.toString();
    subtitleName = result['name']?.toString();
    subtitleMimeType = result['mimeType']?.toString();
    subtitleLanguage = result['language']?.toString();
    cues = _mapList(result['cues'])
        .map(SubtitleCue.fromMap)
        .where((cue) => cue.text.isNotEmpty)
        .toList(growable: false);
    currentCueIndex = cues.isEmpty ? -1 : 0;
    activeCueNotifier.value = currentCueIndex;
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
  Future<void> lookup(WordToken token) async {
    final epoch = ++_lookupEpoch;
    lookupLoading = true;
    selectedToken = token;
    notifyListeners();
    LookupResult? resolved;
    String? failure;
    try {
      final result = await hiyoriChannel.invokeMapMethod<Object?, Object?>(
        'lookup',
        {'surface': token.surface, 'partOfSpeech': token.partOfSpeech},
      );
      resolved = result == null
          ? LookupResult(surface: token.surface, reading: token.reading)
          : LookupResult.fromMap(result);
    } on PlatformException catch (error) {
      failure = error.message ?? 'Kamus offline gagal dijalankan.';
      resolved = LookupResult(surface: token.surface, reading: token.reading);
    }
    if (epoch != _lookupEpoch) return;
    if (failure != null) errorMessage = failure;
    selectedLookup = resolved;
    lookupLoading = false;
    notifyListeners();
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
    aiLoading = true;
    aiError = null;
    notifyListeners();
    try {
      final result = await hiyoriChannel.invokeMapMethod<Object?, Object?>(
        'explainSentence',
        {'sentence': sentence, 'surface': surface, 'reading': reading},
      );
      aiExplanation = result == null
          ? null
          : AiExplanation.fromMap(result);
      final translation = aiExplanation?.translation.trim() ?? '';
      if (translation.isNotEmpty) {
        final activeIndex = cues.indexWhere((cue) => cue.text == sentence);
        if (activeIndex >= 0) cueTranslations[activeIndex] = translation;
      }
    } on PlatformException catch (error) {
      aiError = error.message ?? 'Permintaan AI gagal.';
      aiExplanation = null;
    }
    aiLoading = false;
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
          .catchError((Object error) => null);

  void _applySubtitleSourceSettings(Map<Object?, Object?> map) {
    jimakuApiKeySet = map['jimakuApiKeySet'] == true;
    final raw = map['kitsunekkoBaseUrl']?.toString().trim() ?? '';
    kitsunekkoBaseUrl = raw.isEmpty ? defaultKitsunekkoBaseUrl : raw;
  }

  /// Loads the online subtitle source settings (Jimaku key presence + mirror).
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

  /// Persists the Jimaku API key (when non-empty) and the Kitsunekko mirror.
  Future<bool> saveSubtitleSourceSettings({
    String jimakuApiKey = '',
    bool clearJimakuApiKey = false,
    String? kitsunekkoBaseUrl,
  }) async {
    try {
      final map = await hiyoriChannel
          .invokeMapMethod<Object?, Object?>('saveSubtitleSourceSettings', {
        'jimakuApiKey': jimakuApiKey,
        'clearJimakuApiKey': clearJimakuApiKey,
        'kitsunekkoBaseUrl': kitsunekkoBaseUrl ?? this.kitsunekkoBaseUrl,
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

  /// Nudges subtitle sync by [deltaMs] (the +-50 ms controls in the player).
  Future<void> nudgeSubtitleOffset(int deltaMs) async {
    final next = (subtitleOffsetMs + deltaMs).clamp(-10000, 10000);
    subtitleOffsetMs = next;
    activeCueNotifier.value = findActiveCueIndex(
      cues,
      positionNotifier.value,
      subtitleOffsetMs,
    );
    notifyListeners();
    await hiyoriChannel.invokeMethod<void>('setSubtitleOffset', {'offsetMs': next});
  }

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
    final SubtitleCue? cue = currentCue;
    final VocabularyEntry card = VocabularyEntry(
      expression: entry.baseForm.isEmpty ? entry.surface : entry.baseForm,
      reading: entry.reading,
      pitchAccent: entry.pitchAccent,
      meaning: entry.entries
          .expand((group) => group.meanings)
          .take(3)
          .join('; '),
      sentence: cue?.text ?? '',
      sourceTitle: sourceTitle,
      startMs: cue?.startMs ?? 0,
      endMs: cue?.endMs ?? 0,
      language: language.nativeCode,
      aiTranslation: aiExplanation?.translation ?? '',
    );
    await _saveVocabulary(card);
    if (errorMessage != null) return;
    selectedLookup = null;
    selectedToken = null;
    notifyListeners();
    await mineCardToAnki(card);
  }

  /// Mines [card] into AnkiDroid with the current mapping: cue audio, frame
  /// snapshot and (when present) the AI translation travel with the note.
  Future<void> mineCardToAnki(VocabularyEntry card) async {
    try {
      final Map<Object?, Object?>? result = await hiyoriChannel
          .invokeMapMethod<Object?, Object?>('mineToAnki', <String, Object?>{
            ...card.toMap(),
            'mapping': ankiMapping.toJson(),
            'withMedia': ankiMediaEnabled,
          });
      if (result == null) return;
      final String status = result['status']?.toString() ?? 'error';
      ankiMineNotice = switch (status) {
        'ready' => <String>[
          'Kartu dikirim ke AnkiDroid',
          if (result['audio'] != null) 'audio',
          if (result['image'] != null) 'frame',
        ].join(' + '),
        'noDeck' => 'AnkiDroid: deck atau note type belum dipilih di Pengaturan.',
        'error' =>
          'AnkiDroid menolak kartu: ${result['error'] ?? 'tidak diketahui'}.',
        _ => 'AnkiDroid belum siap; kartu tetap tersimpan di Hiyori.',
      };
      showNotice(ankiMineNotice!);
    } on PlatformException catch (error) {
      ankiMineNotice = error.message ?? 'Mining ke AnkiDroid gagal.';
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
  Future<void> setReaderPreferences({
    double? fontScale,
    double? rubyScale,
    bool? furigana,
    bool? pitch,
  }) async {
    final double nextFont = (fontScale ?? readerFontScale).clamp(0.85, 1.6);
    final double nextRuby = (rubyScale ?? this.rubyScale).clamp(0.5, 0.9);
    final bool nextFurigana = furigana ?? furiganaVisible;
    final bool nextPitch = pitch ?? pitchVisible;
    if (nextFont == readerFontScale &&
        nextRuby == this.rubyScale &&
        nextFurigana == furiganaVisible &&
        nextPitch == pitchVisible) {
      return;
    }
    readerFontScale = nextFont;
    this.rubyScale = nextRuby;
    furiganaVisible = nextFurigana;
    pitchVisible = nextPitch;
    notifyListeners();
    try {
      await hiyoriChannel.invokeMethod<void>('setReaderPreferences', {
        'fontScale': readerFontScale,
        'rubyScale': this.rubyScale,
        'furiganaVisible': furiganaVisible,
        'pitchVisible': pitchVisible,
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

  /// Sends [entries] to AnkiDroid. When it cannot take them, shares a TSV deck
  /// through the system share sheet instead of failing.
  Future<AnkiExportResult?> exportToAnki({List<VocabularyEntry>? entries}) async {
    final List<VocabularyEntry> selected = entries ?? vocabulary;
    if (selected.isEmpty) {
      showNotice('Belum ada kata untuk diekspor.');
      return null;
    }
    try {
      final Map<Object?, Object?>? result = await hiyoriChannel
          .invokeMapMethod<Object?, Object?>('ankiExport', {
            'mapping': ankiMapping.toJson(),
            'ids': selected.map((entry) => entry.id).toList(growable: false),
          });
      final AnkiExportResult export = AnkiExportResult.fromMap(
        result ?? const <Object?, Object?>{},
      );
      if (export.fallback) {
        await shareVocabularyCsv();
        ankiStatus = AnkiStatus.fromName(export.status);
        notice =
            'AnkiDroid tidak menerima ${export.total} kata; deck TSV dibagikan.';
      } else {
        notice = '${export.exported}/${export.total} kata dikirim ke AnkiDroid.';
      }
      return export;
    } on PlatformException catch (error) {
      errorMessage = error.message ?? 'Gagal mengekspor ke AnkiDroid.';
      notifyListeners();
      return null;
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

  /// ---- Online subtitle search (Phase 3) ----

  SubtitleSearchPhase subtitleSearchPhase = SubtitleSearchPhase.idle;
  List<SubtitleHit> subtitleResults = const <SubtitleHit>[];
  String subtitleSearchQuery = '';
  String? subtitleSearchError;
  String? downloadingSubtitleUrl;
  String? expandedKitsunekkoUrl;
  List<SubtitleHit> expandedKitsunekkoFiles = const <SubtitleHit>[];
  bool expandedKitsunekkoLoading = false;

  Future<void> searchSubtitles(String rawQuery) async {
    final String query = rawQuery.trim();
    if (query.isEmpty) return;
    subtitleSearchQuery = query;
    subtitleSearchPhase = SubtitleSearchPhase.loading;
    subtitleSearchError = null;
    expandedKitsunekkoUrl = null;
    expandedKitsunekkoFiles = const <SubtitleHit>[];
    notifyListeners();
    try {
      final result = await hiyoriChannel.invokeListMethod<Object?>(
        'openSubtitleSearch',
        {'query': query},
      );
      subtitleResults = (result ?? const <Object?>[])
          .whereType<Map<Object?, Object?>>()
          .map(SubtitleHit.fromMap)
          .toList(growable: false);
      subtitleSearchPhase = subtitleResults.isEmpty
          ? SubtitleSearchPhase.empty
          : SubtitleSearchPhase.results;
    } on PlatformException catch (error) {
      subtitleSearchPhase = SubtitleSearchPhase.error;
      subtitleSearchError = error.message ?? 'Pencarian subtitle gagal.';
    }
    notifyListeners();
  }

  /// Lists the subtitle files inside a Kitsunekko title directory.
  Future<void> loadKitsunekkoFiles(SubtitleHit hit) async {
    if (expandedKitsunekkoLoading) return;
    if (expandedKitsunekkoUrl == hit.url) {
      expandedKitsunekkoUrl = null;
      expandedKitsunekkoFiles = const <SubtitleHit>[];
      notifyListeners();
      return;
    }
    expandedKitsunekkoUrl = hit.url;
    expandedKitsunekkoLoading = true;
    expandedKitsunekkoFiles = const <SubtitleHit>[];
    notifyListeners();
    try {
      final result = await hiyoriChannel.invokeListMethod<Object?>(
        'kitsunekkoFiles',
        hit.toMap(),
      );
      expandedKitsunekkoFiles = (result ?? const <Object?>[])
          .whereType<Map<Object?, Object?>>()
          .map(SubtitleHit.fromMap)
          .toList(growable: false);
    } on PlatformException catch (error) {
      subtitleSearchError = error.message ?? 'Gagal membuka direktori.';
      expandedKitsunekkoUrl = null;
    } finally {
      expandedKitsunekkoLoading = false;
      notifyListeners();
    }
  }

  /// Downloads [hit], saves it under filesDir/subtitles, links it to
  /// [linkTo] in the library, and loads it into the active player session.
  Future<bool> downloadSubtitle(SubtitleHit hit, {LibrarySource? linkTo}) async {
    if (downloadingSubtitleUrl != null) return false;
    downloadingSubtitleUrl = hit.url;
    subtitleSearchError = null;
    notifyListeners();
    try {
      final result = await hiyoriChannel.invokeMapMethod<Object?, Object?>(
        'downloadSubtitle',
        {
          ...hit.toMap(),
          if (linkTo != null) 'videoUri': linkTo.uri,
        },
      );
      if (result == null) return false;
      if (linkTo == null || linkTo.uri == mediaUri) {
        _applySubtitlePayload(result);
      }
      notice = 'Subtitle terlampir: ${result['name']?.toString() ?? hit.fileName}';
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

  /// Opens the online search sheet for [forSource] (or the active video).
  Future<void> showSubtitleSearchSheet({LibrarySource? forSource}) async {
    final BuildContext? context = navigatorKey.currentContext;
    if (context == null) return;
    if (forSource != null && forSource.uri != mediaUri) {
      await openSource(forSource);
    }
    if (!context.mounted) return;
    subtitleSearchError = null;
    if (subtitleSearchQuery.isEmpty) {
      subtitleSearchQuery = forSource?.title ?? sourceTitle;
    }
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
          expandedUrl: expandedKitsunekkoUrl,
          expandedFiles: expandedKitsunekkoFiles,
          expandedLoading: expandedKitsunekkoLoading,
          videoTitle: forSource?.title ?? sourceTitle,
          jimakuKeyMissing: !jimakuApiKeySet,
          onSearch: searchSubtitles,
          onDownload: (SubtitleHit hit) => downloadSubtitle(hit, linkTo: forSource),
          onLoadFiles: loadKitsunekkoFiles,
          onClose: () => Navigator.of(sheetContext).pop(),
        ),
      ),
    );
  }

  void seekToCue(SubtitleCue cue) {
    currentCueIndex = cues.indexOf(cue);
    seekHandler?.call((cue.startMs + subtitleOffsetMs).clamp(0, 1 << 53));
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

  Future<void> adjustOffset(int deltaMs) =>
      setSubtitleOffset(subtitleOffsetMs + deltaMs);

  Future<void> setSubtitleOffset(int offsetMs) async {
    subtitleOffsetMs = offsetMs.clamp(-10000, 10000);
    notifyListeners();
    await hiyoriChannel.invokeMethod<void>('setSubtitleOffset', {
      'offsetMs': subtitleOffsetMs,
    });
  }

  Future<void> setSubtitlePreferences({
    double? scale,
    double? bottomPadding,
  }) async {
    if (scale != null) subtitleScale = scale.clamp(0.75, 2).toDouble();
    if (bottomPadding != null) {
      subtitleBottomPadding = bottomPadding.clamp(0.02, 0.45).toDouble();
    }
    notifyListeners();
    await hiyoriChannel.invokeMethod<void>('setSubtitlePreferences', {
      if (scale != null) 'scale': subtitleScale,
      if (bottomPadding != null) 'bottomPadding': subtitleBottomPadding,
    });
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

  Future<void> persistPlaybackPosition(int positionMs) async {
    final uri = mediaUri;
    if (uri == null) return;
    await hiyoriChannel.invokeMethod<void>('savePlaybackPosition', {
      'uri': uri,
      'positionMs': positionMs,
    });
  }

  void closeDictionary() {
    selectedLookup = null;
    selectedToken = null;
    notifyListeners();
  }

  void consumeMessages() {
    errorMessage = null;
    notice = null;
  }

  @override
  void dispose() {
    hiyoriChannel.setMethodCallHandler(null);
    positionNotifier.dispose();
    activeCueNotifier.dispose();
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

  @override
  void initState() {
    super.initState();
    state.bootstrap();
  }

  @override
  void dispose() {
    state.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: state,
      builder: (context, _) => MaterialApp(
        title: 'Hiyori',
        debugShowCheckedModeBanner: false,
        navigatorKey: state.navigatorKey,
        theme: HiyoriTheme.light(),
        darkTheme: HiyoriTheme.dark(),
        themeMode: state.themeMode.mode,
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

class _HiyoriShellState extends State<HiyoriShell> {
  @override
  void didUpdateWidget(covariant HiyoriShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    _showMessages();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _showMessages();
  }

  void _showMessages() {
    final text = widget.state.errorMessage ?? widget.state.notice;
    if (text == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
      widget.state.consumeMessages();
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.state.bootstrapped) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    final body = switch (widget.state.destination) {
      Destination.library => LibraryPage(state: widget.state),
      Destination.cards => CardsPage(state: widget.state),
      Destination.settings => SettingsPage(state: widget.state),
    };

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
          backgroundColor: Colors.black,
          body: PlayerCard(state: widget.state, fullscreen: true),
        ),
      );
    }

    final bool reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: AnimatedSwitcher(
          duration: reduceMotion ? Duration.zero : HiyoriMotion.screen,
          switchInCurve: Curves.easeOutCubic,
          switchOutCurve: Curves.easeInCubic,
          transitionBuilder: (Widget child, Animation<double> animation) {
            if (reduceMotion) return child;
            return FadeTransition(
              opacity: animation,
              child: SlideTransition(
                position: Tween<Offset>(
                  begin: const Offset(0, 0.015),
                  end: Offset.zero,
                ).animate(animation),
                child: child,
              ),
            );
          },
          child: KeyedSubtree(
            key: ValueKey<Destination>(widget.state.destination),
            child: body,
          ),
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: widget.state.destination.index,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        onDestinationSelected: (index) => setState(
          () => widget.state.destination = Destination.values[index],
        ),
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

/// Primary entry points of the library: open a local video, or attach a
/// subtitle track to the active one.
class LibraryActions extends StatelessWidget {
  const LibraryActions({super.key, required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: HiyoriSpace.sm,
      runSpacing: HiyoriSpace.sm,
      children: [
        FilledButton.icon(
          onPressed: state.openVideo,
          icon: const Icon(Icons.folder_open, size: 18),
          label: const Text('Open video'),
        ),
        FilledButton.tonalIcon(
          onPressed: state.openSubtitle,
          icon: const Icon(Icons.subtitles, size: 18),
          label: const Text('Load SRT/VTT/ASS'),
        ),
      ],
    );
  }
}

class LanguageSelector extends StatelessWidget {
  const LanguageSelector({super.key, required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    return SectionCard(
      title: 'Study language',
      child: Wrap(
        spacing: 10,
        children: StudyLanguage.values
            .map(
              (language) => ChoiceChip(
                selected: state.language == language,
                label: Text('${language.nativeLabel} · ${language.label}'),
                onSelected: (_) => state.setLanguage(language),
              ),
            )
            .toList(),
      ),
    );
  }
}

int? repeatSeekTarget(int positionMs, int? repeatStartMs, int? repeatEndMs) {
  if (repeatStartMs == null || repeatEndMs == null) return null;
  if (repeatEndMs <= repeatStartMs) return null;
  return positionMs >= repeatEndMs ? repeatStartMs : null;
}

class PlayerCard extends StatefulWidget {
  const PlayerCard({
    super.key,
    required this.state,
    this.fullscreen = false,
    this.surfaceBuilder,
  });

  /// Injectable surface factory for widget tests (the real one builds the
  /// native AndroidView, which needs the Android engine).
  final Widget Function(String uri)? surfaceBuilder;
  final AppState state;
  final bool fullscreen;

  @override
  State<PlayerCard> createState() => _PlayerCardState();
}

class _PlayerCardState extends State<PlayerCard> {
  HiyoriPlayerController? controller;
  Timer? poller;
  Timer? positionPoller;
  PlayerSnapshot snapshot = const PlayerSnapshot();
  final ValueNotifier<bool> isPlayingNotifier = ValueNotifier<bool>(false);
  final ValueNotifier<double> liveSpeed = ValueNotifier<double>(1);
  final HudVisibility hud = HudVisibility();
  String? lastUri;
  String? lastSubtitleUri;
  bool _subtitleRendererExternal = true;
  bool _controlsLocked = false;
  bool _repeatSeekInFlight = false;
  int? _repeatStartMs;
  int? _repeatEndMs;
  PlayerHandoff? _pendingHandoff;

  Widget _persistentSurface(String uri) {
    final builder = widget.surfaceBuilder;
    if (builder != null) return builder(uri);
    return KeyedSubtree(
      key: widget.state.playerSurfaceKey,
      child: AndroidView(
        viewType: 'dev.rizurinn.hiyori/player',
        onPlatformViewCreated: _attachController,
        creationParams: {'uri': uri},
        creationParamsCodec: const StandardMessageCodec(),
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    _pendingHandoff = widget.state.takePlayerHandoff();
    if (widget.fullscreen) {
      widget.state.fullscreenExitHandler = _handleFullscreenBack;
    }
  }

  @override
  void dispose() {
    poller?.cancel();
    positionPoller?.cancel();
    hud.dispose();
    controller?.dispose();
    isPlayingNotifier.dispose();
    liveSpeed.dispose();
    if (widget.fullscreen) widget.state.fullscreenExitHandler = null;
    widget.state.seekHandler = null;
    if (snapshot.positionMs > 0) {
      unawaited(widget.state.persistPlaybackPosition(snapshot.positionMs));
    }
    super.dispose();
  }

  /// Restarts the 3 second hold; called by every control interaction.
  void scheduleHudHide() => hud.interaction();

  bool get isPlaying => isPlayingNotifier.value;

  void toggleHud() => hud.toggle();

  void applyPlaybackState(bool isPlaying, double speed) {
    isPlayingNotifier.value = isPlaying;
    hud.setPlaying(isPlaying);
    liveSpeed.value = speed;
    // Drives Android auto-PiP: only actively playing video drops to the
    // floating window when the user leaves the app.
    widget.state.setPlaybackActive(isPlaying);
  }

  Future<void> togglePlayback() async {
    final next = !isPlayingNotifier.value;
    isPlayingNotifier.value = next;
    hud.setPlaying(next);
    hud.interaction();
    await controller?.togglePlayPause();
  }

  Future<void> _attachController(int id) async {
    final active = HiyoriPlayerController(id);
    controller = active;
    active.onPlaybackChanged = applyPlaybackState;
    active.onPlaybackProgress = _onNativePlaybackProgress;
    active.onPlayerError = (message) {
      if (!mounted) return;
      widget.state.showNotice(message);
      hud.interaction();
    };
    widget.state.seekHandler = active.seekTo;
    await activeApplyStoredPreferences();
    await active.setSubtitleViewEnabled(false);
    await _loadMediaIfNeeded();
    await _loadSubtitleIfNeeded();
    await _restorePlayerHandoff(active);
    poller?.cancel();
    positionPoller?.cancel();
    poller = Timer.periodic(const Duration(milliseconds: 350), (_) => _poll());
    positionPoller = Timer.periodic(const Duration(milliseconds: 100), (_) => _pollPosition());
  }

  Future<void> _restorePlayerHandoff(HiyoriPlayerController active) async {
    final handoff = _pendingHandoff;
    if (handoff == null) return;
    _pendingHandoff = null;
    if (handoff.positionMs > 0) await active.seekTo(handoff.positionMs);
    await active.setSpeed(handoff.speed);
    await active.setVolume(handoff.volume);
    await active.setResizeMode(handoff.resizeMode);
    if (handoff.subtitleMode == 'OFF') {
      await active.disableTextTracks();
      _subtitleRendererExternal = false;
    } else {
      final selected = handoff.selectedTrack;
      if (selected != null) {
        TextTrackInfo? candidate;
        for (var attempt = 0; attempt < 12 && candidate == null; attempt++) {
          final tracks = (await active.getState()).textTracks;
          candidate = _findMatchingTrack(tracks, selected);
          if (candidate == null) {
            await Future<void>.delayed(const Duration(milliseconds: 100));
          }
        }
        if (candidate != null) await active.selectTextTrack(candidate);
      }
      _subtitleRendererExternal = handoff.subtitleMode == 'EXTERNAL';
    }
    _repeatStartMs = handoff.repeatStartMs;
    _repeatEndMs = handoff.repeatEndMs;
    if (handoff.wasPlaying) await active.play();
    await _poll();
  }

  TextTrackInfo? _findMatchingTrack(
    List<TextTrackInfo> tracks,
    TextTrackInfo selected,
  ) {
    return tracks
        .where(
          (track) =>
              track.external == selected.external &&
              ((track.language.isNotEmpty &&
                      selected.language.isNotEmpty &&
                      track.language == selected.language) ||
                  track.label == selected.label ||
                  (track.mimeType.isNotEmpty &&
                      track.mimeType == selected.mimeType)),
        )
        .firstOrNull;
  }

  Future<void> activeApplyStoredPreferences() async {
    final active = controller;
    if (active == null) return;
    await active.setSpeed(widget.state.playbackSpeed);
    await active.setVolume(widget.state.playerVolume);
    await active.setSubtitleStyle(
      scale: widget.state.subtitleScale,
      bottomPadding: widget.state.subtitleBottomPadding,
    );
  }

  Future<void> _setSpeed(double speed) async {
    final clamped = speed.clamp(0.25, 3).toDouble();
    // React first: the chip/button shows the chosen speed even while the channel round trip is
    // still in flight or when no platform view exists (widget tests, first frame).
    liveSpeed.value = clamped;
    setState(() => snapshot = snapshot.copyWith(speed: clamped));
    if (mounted) scheduleHudHide();
    final active = controller;
    await active?.setSpeed(clamped);
    await widget.state.setPlayerPreferences(speed: clamped);
    await _poll();
  }

  Future<void> _setVolume(double volume) async {
    final active = controller;
    if (active == null) return;
    final normalized = volume.clamp(0, 1).toDouble();
    await active.setVolume(normalized);
    await widget.state.setPlayerPreferences(volume: normalized);
    await _poll();
  }

  Future<void> _setSeekInterval(int intervalMs) async {
    await widget.state.setPlayerPreferences(seekInterval: intervalMs);
  }

  Future<void> _setSubtitlePreferences({
    double? scale,
    double? bottomPadding,
  }) async {
    await widget.state.setSubtitlePreferences(
      scale: scale,
      bottomPadding: bottomPadding,
    );
    await controller?.setSubtitleStyle(
      scale: widget.state.subtitleScale,
      bottomPadding: widget.state.subtitleBottomPadding,
    );
  }

  Future<void> _disableTextTracks() async {
    final active = controller;
    if (active == null) return;
    await active.disableTextTracks();
    _subtitleRendererExternal = false;
    widget.state.currentCueIndex = -1;
    await active.setSubtitleViewEnabled(false);
    await _poll();
  }

  Future<void> _selectTextTrack(TextTrackInfo track) async {
    final active = controller;
    if (active == null) return;
    await active.selectTextTrack(track);
    _subtitleRendererExternal = track.external;
    await active.setSubtitleViewEnabled(!track.external);
    if (!track.external) widget.state.currentCueIndex = -1;
    await _poll();
  }

  Future<void> _loadMediaIfNeeded() async {
    final uri = widget.state.mediaUri;
    final active = controller;
    if (uri == null || active == null || uri == lastUri) return;
    lastUri = uri;
    await active.setMedia(uri, widget.state.pendingResumeMs);
    await active.setSpeed(widget.state.playbackSpeed);
    await active.setVolume(widget.state.playerVolume);
    widget.state.pendingResumeMs = 0;
    lastSubtitleUri = null;
    await _loadSubtitleIfNeeded();
  }

  Future<void> _loadSubtitleIfNeeded() async {
    final uri = widget.state.subtitleUri;
    final active = controller;
    if (uri == null || active == null || uri == lastSubtitleUri) return;
    lastSubtitleUri = uri;
    await active.setExternalSubtitle(
      uri: uri,
      mimeType: widget.state.subtitleMimeType ?? 'application/x-subrip',
      language:
          widget.state.subtitleLanguage ?? widget.state.language.nativeCode,
      label: widget.state.subtitleName ?? 'External subtitle',
    );
  }

  /// Native progress ticker push (200 ms): updates the live clock/slider and
  /// subtitle highlights without waiting for the heavier [getState] poll.
  void _onNativePlaybackProgress(int positionMs, int durationMs) {
    if (!mounted) return;
    widget.state.positionNotifier.value = positionMs;
    widget.state.updateCueForPosition(positionMs);
    final effectiveDuration = durationMs > 0 ? durationMs : snapshot.durationMs;
    if (effectiveDuration != snapshot.durationMs) {
      setState(() {
        snapshot = snapshot.copyWith(
          positionMs: positionMs,
          durationMs: effectiveDuration,
        );
      });
    } else {
      snapshot = snapshot.copyWith(positionMs: positionMs);
    }
  }

  /// 100 ms throttled playback position stream. It only writes a [ValueNotifier]
  /// so subtitle rows highlight without rebuilding the whole player subtree.
  Future<void> _pollPosition() async {
    final active = controller;
    if (active == null || !mounted) return;
    try {
      final next = await active.getState();
      if (!mounted) return;
      widget.state.positionNotifier.value = next.positionMs;
      // Cheap: the setter only notifies on an actual change and always refreshes the cue
      // notifier the transcript rows listen to, so 100 ms ticks never rebuild the card.
      widget.state.updateCueForPosition(next.positionMs);
      if (next.durationMs > 0 && next.durationMs != snapshot.durationMs) {
        setState(() {
          snapshot = snapshot.copyWith(
            positionMs: next.positionMs,
            durationMs: next.durationMs,
          );
        });
      } else if (next.positionMs != snapshot.positionMs) {
        snapshot = snapshot.copyWith(positionMs: next.positionMs);
      }
    } on Exception {
      // Transient player errors surface through _poll.
    }
  }

  Future<void> _poll() async {
    final active = controller;
    if (active == null) return;
    try {
      final next = await active.getState();
      widget.state.positionNotifier.value = next.positionMs;
      final selectedTrack = next.textTracks
          .where((track) => track.selected)
          .firstOrNull;
      final rendererExternal =
          next.subtitleMode == 'EXTERNAL' ||
          (selectedTrack != null && selectedTrack.external);
      final rendererInternal =
          next.subtitleMode == 'INTERNAL' ||
          (selectedTrack != null && !selectedTrack.external);
      if (rendererExternal != _subtitleRendererExternal) {
        _subtitleRendererExternal = rendererExternal;
      }
      await active.setSubtitleViewEnabled(rendererInternal);
      final repeatStart = _repeatStartMs;
      final repeatEnd = _repeatEndMs;
      final repeatTarget = repeatSeekTarget(
        next.positionMs,
        repeatStart,
        repeatEnd,
      );
      if (repeatTarget != null && !_repeatSeekInFlight) {
        _repeatSeekInFlight = true;
        try {
          await active.seekTo(repeatTarget);
        } finally {
          _repeatSeekInFlight = false;
        }
      }
      if (!mounted) return;
      final previous = snapshot;
      snapshot = next;
      applyPlaybackState(next.isPlaying, next.speed);
      // Only state the HUD actually renders triggers a rebuild; position comes from the
      // 100 ms notifier, so the card is not rebuilt three times a second for nothing.
      final needsRebuild =
          previous.isPlaying != next.isPlaying ||
          previous.playbackState != next.playbackState ||
          previous.durationMs != next.durationMs ||
          previous.speed != next.speed ||
          previous.volume != next.volume ||
          previous.resizeMode != next.resizeMode ||
          previous.subtitleMode != next.subtitleMode ||
          previous.textTracks.length != next.textTracks.length;
      if (needsRebuild) setState(() {});
      if (rendererExternal) {
        widget.state.updateCueForPosition(next.positionMs);
      } else {
        widget.state.currentCueIndex = -1;
      }
      if (next.positionMs > 0 && next.positionMs % 5000 < 450) {
        unawaited(widget.state.persistPlaybackPosition(next.positionMs));
      }
    } catch (_) {
      // Surface may be rebuilding. The next tick retries.
    }
  }

  Future<void> _handleFullscreenBack() async {
    if (_controlsLocked) {
      setState(() => _controlsLocked = false);
      hud.interaction();
      widget.state.showNotice('Kontrol player dibuka.');
      return;
    }
    await _toggleFullscreen();
  }

  void _toggleControlsLock() {
    if (!widget.fullscreen) return;
    setState(() => _controlsLocked = !_controlsLocked);
    if (_controlsLocked) {
      hud.hide();
    } else {
      hud.interaction();
    }
    widget.state.showNotice(
      _controlsLocked
          ? 'Kontrol dikunci. Tekan tombol kunci untuk membuka.'
          : 'Kontrol player dibuka.',
    );
  }

  void _setRepeatStart() {
    final position = snapshot.positionMs;
    setState(() {
      _repeatStartMs = position;
      if (_repeatEndMs != null && _repeatEndMs! <= position) {
        _repeatEndMs = null;
      }
    });
    widget.state.showNotice('Titik A: ${formatTime(position)}');
  }

  void _setRepeatEnd() {
    final start = _repeatStartMs;
    final position = snapshot.positionMs;
    if (start == null) {
      widget.state.showNotice('Tandai titik A terlebih dahulu.');
      return;
    }
    if (position <= start + 250) {
      widget.state.showNotice('Titik B harus setidaknya 0,25 detik setelah A.');
      return;
    }
    setState(() => _repeatEndMs = position);
    widget.state.showNotice(
      'A-B repeat aktif: ${formatTime(start)}–${formatTime(position)}',
    );
  }

  void _clearRepeatRange() {
    setState(() {
      _repeatStartMs = null;
      _repeatEndMs = null;
    });
    widget.state.showNotice('A-B repeat dihapus.');
  }

  Future<void> _showRepeatSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: _inkRaised,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'A-B repeat',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 8),
              Text(
                _repeatStartMs == null
                    ? 'A belum ditandai'
                    : 'A: ${formatTime(_repeatStartMs!)}',
              ),
              Text(
                _repeatEndMs == null
                    ? 'B belum ditandai'
                    : 'B: ${formatTime(_repeatEndMs!)}',
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.tonalIcon(
                    key: const Key('ab-repeat-set-a'),
                    onPressed: () {
                      _setRepeatStart();
                      Navigator.pop(context);
                    },
                    icon: const Icon(Icons.looks_one_outlined),
                    label: const Text('Tandai A'),
                  ),
                  FilledButton.tonalIcon(
                    key: const Key('ab-repeat-set-b'),
                    onPressed: () {
                      _setRepeatEnd();
                      Navigator.pop(context);
                    },
                    icon: const Icon(Icons.looks_two_outlined),
                    label: const Text('Tandai B'),
                  ),
                  TextButton.icon(
                    key: const Key('ab-repeat-clear'),
                    onPressed: _repeatStartMs == null && _repeatEndMs == null
                        ? null
                        : () {
                            _clearRepeatRange();
                            Navigator.pop(context);
                          },
                    icon: const Icon(Icons.clear),
                    label: const Text('Hapus'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _toggleFullscreen() async {
    final active = controller;
    if (active != null) {
      try {
        final latest = await active.getState();
        snapshot = latest;
        widget.state.capturePlayerHandoff(
          latest,
          repeatStartMs: _repeatStartMs,
          repeatEndMs: _repeatEndMs,
        );
        if (latest.positionMs > 0) {
          await widget.state.persistPlaybackPosition(latest.positionMs);
        }
      } on PlatformException {
        widget.state.capturePlayerHandoff(
          snapshot,
          repeatStartMs: _repeatStartMs,
          repeatEndMs: _repeatEndMs,
        );
      }
    }
    await widget.state.setFullscreenPlayer(!widget.fullscreen);
    // Leaving the immersion player returns to Library; resync so "Media tersimpan"
    // reflects anything the player session changed (attachments, resume point).
    if (widget.fullscreen) await widget.state.refreshSources();
  }

  Future<void> _showTrackSheet() async {
    final active = controller;
    if (active == null) return;
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: _inkRaised,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
          children: [
            const ListTile(
              title: Text('Subtitle tracks'),
              subtitle: Text(
                'External ASS/SRT/VTT dan track internal MKV/MP4 yang dideteksi Media3.',
              ),
            ),
            RadioGroup<int>(
              groupValue:
                  snapshot.textTracks
                      .where((track) => track.selected)
                      .map(
                        (track) =>
                            track.groupIndex * 1000 + track.trackIndex + 1,
                      )
                      .firstOrNull ??
                  -1,
              onChanged: (value) async {
                if (value == -1) {
                  await _disableTextTracks();
                } else {
                  final track = snapshot.textTracks.firstWhere(
                    (candidate) =>
                        candidate.groupIndex * 1000 +
                            candidate.trackIndex +
                            1 ==
                        value,
                  );
                  await _selectTextTrack(track);
                }
                if (context.mounted) Navigator.pop(context);
              },
              child: Column(
                children: [
                  const RadioListTile<int>(value: -1, title: Text('Off')),
                  ...snapshot.textTracks.map(
                    (track) => RadioListTile<int>(
                      value: track.groupIndex * 1000 + track.trackIndex + 1,
                      enabled: track.supported,
                      title: Text(track.label),
                      subtitle: Text(
                        [
                          track.language,
                          track.mimeType,
                        ].where((part) => part.isNotEmpty).join(' · '),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (snapshot.textTracks.isEmpty)
              const ListTile(
                leading: Icon(Icons.info_outline),
                title: Text('Belum ada track subtitle'),
                subtitle: Text(
                  'Muat ASS/SSA/SRT/VTT atau pilih video dengan subtitle internal.',
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// The transcript lives in a sheet rather than under the video so the
  /// fullscreen player stays distraction-free.
  Future<void> _showTranscriptSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: _inkRaised,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.72,
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
            child: CueTools(state: widget.state),
          ),
        ),
      ),
    );
  }

  Future<void> _showPlayerSettingsSheet() async {
    final active = controller;
    if (active == null) return;
    var volume = snapshot.volume;
    var interval = widget.state.seekIntervalMs;
    var subtitleScale = widget.state.subtitleScale;
    var subtitleBottomPadding = widget.state.subtitleBottomPadding;
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: _inkRaised,
      showDragHandle: true,
      builder: (context) => StatefulBuilder(
        builder: (context, setSheetState) => SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Player settings',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.subtitles_outlined),
                  title: const Text('Transcript & offset'),
                  subtitle: const Text('Semua baris subtitle, lompat dan geser waktu'),
                  onTap: () {
                    Navigator.of(context).pop();
                    _showTranscriptSheet();
                  },
                ),
                ListTile(
                  key: const Key('player-subtitle-search'),
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.travel_explore_rounded),
                  title: const Text('Cari subtitle online'),
                  subtitle: const Text('Jimaku & Kitsunekko, lampirkan satu ketukan'),
                  onTap: () {
                    Navigator.of(context).pop();
                    widget.state.showSubtitleSearchSheet();
                  },
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Icon(volume <= 0 ? Icons.volume_off : Icons.volume_up),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Slider(
                        value: volume.clamp(0, 1).toDouble(),
                        onChanged: (value) async {
                          setSheetState(() => volume = value);
                          await _setVolume(value);
                        },
                      ),
                    ),
                    Text('${(volume * 100).round()}%'),
                  ],
                ),
                const SizedBox(height: 8),
                const Text(
                  'Seek interval',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [5000, 10000, 30000]
                      .map(
                        (value) => ChoiceChip(
                          selected: interval == value,
                          label: Text('${value ~/ 1000}s'),
                          onSelected: (_) async {
                            setSheetState(() => interval = value);
                            await _setSeekInterval(value);
                          },
                        ),
                      )
                      .toList(),
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Ukuran subtitle',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                    Text('${subtitleScale.toStringAsFixed(2)}x'),
                  ],
                ),
                Slider(
                  value: subtitleScale,
                  min: 0.75,
                  max: 2,
                  divisions: 10,
                  label: '${subtitleScale.toStringAsFixed(2)}x',
                  onChanged: (value) async {
                    setSheetState(() => subtitleScale = value);
                    await _setSubtitlePreferences(scale: value);
                  },
                ),
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Posisi dari bawah',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                    Text('${(subtitleBottomPadding * 100).round()}%'),
                  ],
                ),
                Slider(
                  value: subtitleBottomPadding,
                  min: 0.02,
                  max: 0.45,
                  divisions: 43,
                  label: '${(subtitleBottomPadding * 100).round()}%',
                  onChanged: (value) async {
                    setSheetState(() => subtitleBottomPadding = value);
                    await _setSubtitlePreferences(bottomPadding: value);
                  },
                ),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton.icon(
                    onPressed: () async {
                      const defaultScale = 1.0;
                      const defaultPadding = 0.08;
                      setSheetState(() {
                        subtitleScale = defaultScale;
                        subtitleBottomPadding = defaultPadding;
                      });
                      await _setSubtitlePreferences(
                        scale: defaultScale,
                        bottomPadding: defaultPadding,
                      );
                    },
                    icon: const Icon(Icons.restart_alt),
                    label: const Text('Reset subtitle'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  bool get sheetOpen =>
      widget.state.selectedToken != null &&
      (widget.state.lookupLoading || widget.state.selectedLookup != null);

  /// Bare video surface without HUD chrome — used by the floating window (PiP)
  /// and the portrait top viewport, where full controls must stay hidden.
  /// Returns the shared persistent surface so the native view survives reparenting.
  Widget _videoSurfaceOnly() {
    final uri = widget.state.mediaUri;
    if (uri == null) {
      return Container(
        color: Colors.black,
        alignment: Alignment.center,
        child: const Text(
          'Open a local video to start immersion.',
          style: TextStyle(color: _muted),
        ),
      );
    }
    return _persistentSurface(uri);
  }

  @override
  Widget build(BuildContext context) {
    final uri = widget.state.mediaUri;
    final activeCue = widget.state.currentCue;
    final activeController = controller;
    unawaited(_loadMediaIfNeeded());
    unawaited(_loadSubtitleIfNeeded());

    final playerSurface = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _controlsLocked ? null : toggleHud,
      onDoubleTapDown: _controlsLocked
          ? null
          : (details) {
              hud.interaction();
              final width = MediaQuery.sizeOf(context).width;
              activeController?.seekBy(
                details.localPosition.dx < width / 2
                    ? -widget.state.seekIntervalMs
                    : widget.state.seekIntervalMs,
              );
            },
      child: LayoutBuilder(
        builder: (context, constraints) => Stack(
          fit: StackFit.expand,
          children: [
            if (uri == null)
              Container(
                color: Colors.black,
                child: const Center(
                  child: Text(
                    'Open a local video to start immersion.',
                    style: TextStyle(color: _muted),
                  ),
                ),
              )
            else
              _persistentSurface(uri),
            if (uri != null)
              Positioned.fill(
                child: PlayerHud(
                  visibility: hud,
                  isPlaying: isPlayingNotifier,
                  onTogglePlay: togglePlayback,
                ),
              ),
            if (_subtitleRendererExternal)
              Positioned(
                left: 14,
                right: 14,
                bottom:
                    constraints.maxHeight * widget.state.subtitleBottomPadding,
                child: IgnorePointer(
                  child: ValueListenableBuilder<int>(
                    valueListenable: widget.state.positionNotifier,
                    builder: (context, positionMs, _) {
                      final cues = widget.state.activeCuesFor(positionMs);
                      if (cues.isEmpty) return const SizedBox.shrink();
                      return Column(
                        key: const Key('subtitle-cue-stack'),
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (final cue in cues)
                            Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: Text(
                                cue.text,
                                textAlign: TextAlign.center,
                                maxLines: 3,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 20 * widget.state.subtitleScale,
                                  fontWeight: FontWeight.w700,
                                  shadows: const [
                                    Shadow(color: Colors.black, blurRadius: 6),
                                    Shadow(
                                      color: Colors.black,
                                      offset: Offset(1, 1),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                ),
              ),
            if (_controlsLocked)
              Positioned.fill(
                child: ColoredBox(
                  color: Colors.transparent,
                  child: Align(
                    alignment: Alignment.topRight,
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: IconButton.filled(
                        key: const Key('player-unlock'),
                        tooltip: 'Buka kontrol',
                        onPressed: _toggleControlsLock,
                        icon: const Icon(Icons.lock),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );

    // HUD-less control stack. The video surface is embedded here only when this
    // PlayerCard is its sole host (landscape immersion / inline card). In fullscreen
    // portrait the top viewport already shows _videoSurfaceOnly(); embedding a second
    // AndroidView here is exactly what produced the ghost frame on rotation.
    final surfaceInControls = widget.fullscreen &&
        !widget.state.pipMode &&
        widget.state.playerOrientation != 'portrait';
    final playerAndControls = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (surfaceInControls) Expanded(child: playerSurface),
        if (!widget.fullscreen)
          AspectRatio(
            aspectRatio: 16 / 9,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: playerSurface,
            ),
          ),
        if (!_controlsLocked) ...[
          const SizedBox(height: 8),
          ValueListenableBuilder<int>(
            valueListenable: widget.state.positionNotifier,
            builder: (context, livePosition, _) {
              final durationMs = snapshot.durationMs;
              final positionMs = livePosition < 0 ? 0 : livePosition;
              return Row(
                children: [
                  Text(
                    formatTime(positionMs),
                    key: const Key('player-position-label'),
                    style: const TextStyle(
                      color: _muted,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                  Expanded(
                    child: Slider(
                      value: durationMs <= 0
                          ? 0
                          : positionMs.clamp(0, durationMs).toDouble(),
                      max: durationMs <= 0 ? 1 : durationMs.toDouble(),
                      onChanged: activeController == null
                          ? null
                          : (value) => activeController.seekTo(value.toInt()),
                    ),
                  ),
                  Text(
                    formatTime(durationMs),
                    key: const Key('player-duration-label'),
                    style: const TextStyle(
                      color: _muted,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              );
            },
          ),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 2,
            children: [
              IconButton(
                tooltip: 'Mundur ${widget.state.seekIntervalMs ~/ 1000} detik',
                onPressed: activeController == null
                    ? null
                    : () =>
                          activeController.seekBy(-widget.state.seekIntervalMs),
                icon: const Icon(Icons.replay_10),
              ),
              IconButton(
                tooltip: 'Subtitle sebelumnya',
                onPressed: activeController == null
                    ? null
                    : () => widget.state.seekCue(
                        widget.state.currentCueIndex - 1,
                        activeController,
                      ),
                icon: const Icon(Icons.skip_previous),
              ),
              IconButton.filledTonal(
                key: const Key('player-play-toggle-row'),
                tooltip: isPlaying ? 'Jeda' : 'Putar',
                onPressed: activeController == null ? null : togglePlayback,
                icon: ValueListenableBuilder<bool>(
                  valueListenable: isPlayingNotifier,
                  builder: (context, playing, _) =>
                      Icon(playing ? Icons.pause : Icons.play_arrow),
                ),
              ),
              IconButton(
                tooltip: 'Ulangi subtitle',
                onPressed: activeController == null
                    ? null
                    : () => widget.state.seekCue(
                        widget.state.currentCueIndex,
                        activeController,
                      ),
                icon: const Icon(Icons.replay),
              ),
              IconButton(
                tooltip: 'Subtitle berikutnya',
                onPressed: activeController == null
                    ? null
                    : () => widget.state.seekCue(
                        widget.state.currentCueIndex + 1,
                        activeController,
                      ),
                icon: const Icon(Icons.skip_next),
              ),
              IconButton(
                tooltip: 'Maju ${widget.state.seekIntervalMs ~/ 1000} detik',
                onPressed: activeController == null
                    ? null
                    : () =>
                          activeController.seekBy(widget.state.seekIntervalMs),
                icon: const Icon(Icons.forward_10),
              ),
            ],
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                PlayerSpeedButton(
                  speed: liveSpeed,
                  enabled: activeController != null,
                  onChanged: _setSpeed,
                ),
                IconButton(
                  tooltip: 'Subtitle tracks',
                  onPressed: activeController == null ? null : _showTrackSheet,
                  icon: const Icon(Icons.subtitles_outlined),
                ),
                IconButton(
                  tooltip: snapshot.volume <= 0 ? 'Unmute' : 'Mute',
                  onPressed: activeController == null
                      ? null
                      : () => _setVolume(
                          snapshot.volume <= 0
                              ? widget.state.playerVolume
                                    .clamp(0.1, 1)
                                    .toDouble()
                              : 0,
                        ),
                  icon: Icon(
                    snapshot.volume <= 0 ? Icons.volume_off : Icons.volume_up,
                  ),
                ),
                IconButton(
                  tooltip: 'Seek ${widget.state.seekIntervalMs ~/ 1000}s',
                  onPressed: activeController == null
                      ? null
                      : _showPlayerSettingsSheet,
                  icon: const Icon(Icons.tune),
                ),
                IconButton(
                  tooltip: 'Aspect ratio ${snapshot.resizeMode}',
                  onPressed: activeController == null
                      ? null
                      : () async {
                          await activeController.cycleResizeMode();
                          await _poll();
                        },
                  icon: const Icon(Icons.aspect_ratio),
                ),
                IconButton(
                  key: const Key('ab-repeat-button'),
                  tooltip: _repeatEndMs == null
                      ? 'Atur A-B repeat'
                      : 'A-B ${formatTime(_repeatStartMs!)}–${formatTime(_repeatEndMs!)}',
                  onPressed: activeController == null ? null : _showRepeatSheet,
                  color: _repeatEndMs == null ? null : _mint,
                  icon: const Icon(Icons.repeat),
                ),
                if (widget.fullscreen)
                  IconButton(
                    key: const Key('player-lock'),
                    tooltip: 'Kunci kontrol',
                    onPressed: _toggleControlsLock,
                    icon: const Icon(Icons.lock_open),
                  ),
                if (widget.fullscreen)
                  IconButton(
                    key: const Key('player-rotate'),
                    tooltip: widget.state.playerOrientation == 'landscape'
                        ? 'Mode potret'
                        : 'Mode lanskap',
                    onPressed: activeController == null
                        ? null
                        : () => widget.state.setPreferredOrientation(
                            widget.state.playerOrientation == 'landscape'
                                ? 'portrait'
                                : 'landscape',
                          ),
                    icon: Icon(
                      widget.state.playerOrientation == 'landscape'
                          ? Icons.screen_rotation_alt
                          : Icons.stay_current_portrait,
                    ),
                  ),
                if (widget.fullscreen)
                  IconButton(
                    key: const Key('player-pip'),
                    tooltip: 'Jendela mengambang',
                    onPressed: activeController == null
                        ? null
                        : () async {
                            final accepted = await widget.state.enterPipMode();
                            if (!accepted && context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    'Jendela mengambang tidak didukung perangkat ini.',
                                  ),
                                ),
                              );
                            }
                          },
                    icon: const Icon(Icons.picture_in_picture_alt),
                  ),
                IconButton(
                  tooltip: widget.fullscreen
                      ? 'Keluar layar penuh'
                      : 'Layar penuh',
                  onPressed: uri == null ? null : _toggleFullscreen,
                  icon: Icon(
                    widget.fullscreen
                        ? Icons.fullscreen_exit
                        : Icons.fullscreen,
                  ),
                ),
              ],
            ),
          ),
        ],
        if (!widget.fullscreen) ...[
          const SizedBox(height: 8),
          if (activeCue == null)
            const Text(
              'Tidak ada subtitle aktif pada posisi ini.',
              style: TextStyle(color: _muted),
            )
          else
            SubtitleTokens(
              key: ValueKey(
                '${activeCue.startMs}-${activeCue.text}-${widget.state.language.nativeCode}',
              ),
              state: widget.state,
              cue: activeCue,
              pausePlayer: () async => await controller?.pause(),
            ),
        ],
      ],
    );

    if (widget.fullscreen) {
      final Size screen = MediaQuery.sizeOf(context);      // Android floating window: no HUD chrome, video + compact active line.
      if (widget.state.pipMode) {
        // Full-bleed PiP: the video surface fills the window edge to edge and a
        // single compact subtitle line sits inside the lower frame edge.
        return ColoredBox(
          color: Colors.black,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Positioned.fill(child: _videoSurfaceOnly()),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: IgnorePointer(
                  child: ValueListenableBuilder<int>(
                    valueListenable: widget.state.positionNotifier,
                    builder: (context, positionMs, _) {
                      final cues = widget.state.activeCuesFor(positionMs);
                      if (cues.isEmpty) return const SizedBox.shrink();
                      return Container(
                        key: const Key('pip-subtitle-overlay'),
                        margin: const EdgeInsets.fromLTRB(8, 0, 8, 6),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.62),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          cues.last.text,
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            height: 1.2,
                            shadows: [
                              Shadow(color: Colors.black, blurRadius: 4),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
            ],
          ),
        );
      }
      // Portrait immersion: 16:9 viewport pinned on top, transcript stacked
      // below so the dictionary sheet never covers the video.
      if (widget.state.playerOrientation == 'portrait') {
        return DictionarySheetHost(
          open: sheetOpen,
          onDismiss: () => widget.state.closeDictionary(),
          onExtentChanged: widget.state.updateSheetExtent,
          panel: DictionaryPanel(
            result: widget.state.selectedLookup,
            loading: widget.state.lookupLoading,
            showFurigana: widget.state.furiganaVisible,
            showPitch: widget.state.pitchVisible,
            onMine: widget.state.saveSelectedCard,
            onClose: () => widget.state.closeDictionary(),
            aiSection: _aiSection(),
          ),
          child: ColoredBox(
            color: Colors.black,
            child: SafeArea(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  // 16:9 across the width, capped so controls + transcript
                  // always keep room on short viewports (landscape phones,
                  // split-screen) without overflowing the Column.
                  final videoHeight = (constraints.maxWidth * 9 / 16).clamp(
                    0.0,
                    constraints.maxHeight * 0.42,
                  );
                  return Column(
                    children: [
                      SizedBox(
                        height: videoHeight,
                        width: double.infinity,
                        child: _videoSurfaceOnly(),
                      ),
                      Container(
                        color: Colors.black,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: playerAndControls,
                      ),
                      Expanded(
                        child: PortraitTranscriptFeed(
                          key: const Key('portrait-transcript-feed'),
                          state: widget.state,
                          onSeek: (positionMs) {
                            activeController?.seekTo(positionMs);
                            widget.state.positionNotifier.value = positionMs;
                            widget.state.updateCueForPosition(positionMs);
                          },
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        );
      }
      // Landscape immersion: video fills the screen, controls overlay it.
      return DictionarySheetHost(
        open: sheetOpen,
        onDismiss: () => widget.state.closeDictionary(),
        onExtentChanged: widget.state.updateSheetExtent,
        panel: DictionaryPanel(
          result: widget.state.selectedLookup,
          loading: widget.state.lookupLoading,
          showFurigana: widget.state.furiganaVisible,
          showPitch: widget.state.pitchVisible,
          onMine: widget.state.saveSelectedCard,
          onClose: () => widget.state.closeDictionary(),
          aiSection: _aiSection(),
        ),
        child: SizedBox(
          height: screen.height,
          child: ColoredBox(
            color: Colors.black,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: playerAndControls,
            ),
          ),
        ),
      );
    }
    return DictionarySheetHost(
      open: sheetOpen,
      onDismiss: () => widget.state.closeDictionary(),
      onExtentChanged: widget.state.updateSheetExtent,
      panel: DictionaryPanel(
        result: widget.state.selectedLookup,
        loading: widget.state.lookupLoading,
        showFurigana: widget.state.furiganaVisible,
        showPitch: widget.state.pitchVisible,
        onMine: widget.state.saveSelectedCard,
        onClose: () => widget.state.closeDictionary(),
        aiSection: _aiSection(),
      ),
      child: SectionCard(
        title: widget.state.sourceTitle,
        child: playerAndControls,
      ),
    );
  }

  /// The "AI Explain" block bound to the active subtitle line, shown inside
  /// the tap-to-lookup dictionary sheet.
  Widget? _aiSection() {
    final SubtitleCue? cue = widget.state.currentCue;
    if (cue == null) return null;
    return AiExplainSection(
      sentence: cue.text,
      surface: widget.state.selectedToken?.surface ?? '',
      reading: widget.state.selectedToken?.reading ?? '',
      explanation: widget.state.aiExplanation,
      loading: widget.state.aiLoading,
      error: widget.state.aiError,
      onExplain: () => widget.state.explainSentence(
        sentence: cue.text,
        surface: widget.state.selectedToken?.surface ?? '',
        reading: widget.state.selectedToken?.reading ?? '',
      ),
    );
  }
}

/// Kana -> Hepburn romaji, enough for a compact pronunciation hint in the
/// portrait transcript (sokuon, long vowels and digraphs included).
String kanaToRomaji(String kana) {
  const String hiragana =
      'きゃきゅきょしゃしゅしょちゃちゅちょにゃにゅにょひゃひゅひょ'
      'みゃみゅみょりゃりゅりょぎゃぎゅぎょじゃじゅじょびゃびゅびょ'
      'ぴゃぴゅぴょ';
  const List<String> digraphRomaji = [
    'kya', 'kyu', 'kyo', 'sha', 'shu', 'sho', 'cha', 'chu', 'cho',
    'nya', 'nyu', 'nyo', 'hya', 'hyu', 'hyo', 'mya', 'myu', 'myo',
    'rya', 'ryu', 'ryo', 'gya', 'gyu', 'gyo', 'ja', 'ju', 'jo',
    'bya', 'byu', 'byo', 'pya', 'pyu', 'pyo',
  ];
  const Map<String, String> table = {
    'あ': 'a', 'い': 'i', 'う': 'u', 'え': 'e', 'お': 'o',
    'か': 'ka', 'き': 'ki', 'く': 'ku', 'け': 'ke', 'こ': 'ko',
    'さ': 'sa', 'し': 'shi', 'す': 'su', 'せ': 'se', 'そ': 'so',
    'た': 'ta', 'ち': 'chi', 'つ': 'tsu', 'て': 'te', 'と': 'to',
    'な': 'na', 'に': 'ni', 'ぬ': 'nu', 'ね': 'ne', 'の': 'no',
    'は': 'ha', 'ひ': 'hi', 'ふ': 'fu', 'へ': 'he', 'ほ': 'ho',
    'ま': 'ma', 'み': 'mi', 'む': 'mu', 'め': 'me', 'も': 'mo',
    'や': 'ya', 'ゆ': 'yu', 'よ': 'yo',
    'ら': 'ra', 'り': 'ri', 'る': 'ru', 'れ': 're', 'ろ': 'ro',
    'わ': 'wa', 'を': 'o', 'ん': 'n',
    'が': 'ga', 'ぎ': 'gi', 'ぐ': 'gu', 'げ': 'ge', 'ご': 'go',
    'ざ': 'za', 'じ': 'ji', 'ず': 'zu', 'ぜ': 'ze', 'ぞ': 'zo',
    'だ': 'da', 'ぢ': 'ji', 'づ': 'zu', 'で': 'de', 'ど': 'do',
    'ば': 'ba', 'び': 'bi', 'ぶ': 'bu', 'べ': 'be', 'ぼ': 'bo',
    'ぱ': 'pa', 'ぴ': 'pi', 'ぷ': 'pu', 'ぺ': 'pe', 'ぽ': 'po',
    'ぁ': 'a', 'ぃ': 'i', 'ぅ': 'u', 'ぇ': 'e', 'ぉ': 'o',
    'ゃ': 'ya', 'ゅ': 'yu', 'ょ': 'yo', 'ー': '',
  };
  String katakanaToHiragana(String value) {
    final buffer = StringBuffer();
    for (final rune in value.runes) {
      if (rune >= 0x30A1 && rune <= 0x30F6) {
        buffer.writeCharCode(rune - 0x60);
      } else {
        buffer.writeCharCode(rune);
      }
    }
    return buffer.toString();
  }

  final String normalized = katakanaToHiragana(kana);
  final buffer = StringBuffer();
  var index = 0;
  var doubleNext = false;
  while (index < normalized.length) {
    final String pair = index + 1 < normalized.length
        ? normalized.substring(index, index + 2)
        : '';
    final int pairIndex = pair.isEmpty ? -1 : hiragana.indexOf(pair);
    String piece = '';
    var consumed = 1;
    if (pairIndex >= 0 && pairIndex.isEven) {
      piece = digraphRomaji[pairIndex ~/ 2];
      consumed = 2;
    } else {
      final String char = normalized[index];
      if (char == 'っ') {
        doubleNext = true;
        index++;
        continue;
      }
      piece = table[char] ?? char;
    }
    if (doubleNext && piece.isNotEmpty) {
      final String first = piece[0];
      if ('aiueoyn'.contains(first)) {
        buffer.write("n'");
      } else {
        buffer.write(first);
      }
      doubleNext = false;
    }
    buffer.write(piece);
    index += consumed;
  }
  return buffer.toString();
}

enum TranscriptReadingMode { furigana, kana, romaji }

/// Synchronized, auto-scrolling transcript under the portrait video viewport.
/// Rows are built lazily by `ListView.builder` so 2 000+ cue files stay smooth.
class PortraitTranscriptFeed extends StatefulWidget {
  const PortraitTranscriptFeed({
    super.key,
    required this.state,
    required this.onSeek,
  });

  final AppState state;
  final ValueChanged<int> onSeek;

  @override
  State<PortraitTranscriptFeed> createState() => _PortraitTranscriptFeedState();
}

class _PortraitTranscriptFeedState extends State<PortraitTranscriptFeed> {
  final ScrollController _scrollController = ScrollController();
  final Map<int, GlobalKey> _rowKeys = <int, GlobalKey>{};
  TranscriptReadingMode _readingMode = TranscriptReadingMode.furigana;
  int _lastActiveIndex = -2;

  @override
  void initState() {
    super.initState();
    _lastActiveIndex = widget.state.activeCueNotifier.value;
    widget.state.activeCueNotifier.addListener(_onActiveCueChanged);
  }

  @override
  void dispose() {
    widget.state.activeCueNotifier.removeListener(_onActiveCueChanged);
    _scrollController.dispose();
    _rowKeys.clear();
    super.dispose();
  }

  void _onActiveCueChanged() {
    final active = widget.state.activeCueNotifier.value;
    if (active == _lastActiveIndex) return;
    _lastActiveIndex = active;
    if (active < 0) return;
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToCue(active));
  }

  void _scrollToCue(int index, {bool retry = true}) {
    if (!mounted || !_scrollController.hasClients) return;
    final position = _scrollController.position;
    if (!position.hasViewportDimension) return;
    final context = _rowKeys[index]?.currentContext;
    if (context != null) {
      Scrollable.ensureVisible(
        context,
        alignment: 0.3,
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOut,
      );
      return;
    }
    if (!retry) return;
    final target = (index * 96.0).clamp(0.0, position.maxScrollExtent);
    _scrollController.jumpTo(target);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _scrollToCue(index, retry: false);
    });
  }

  GlobalKey _keyFor(int index) =>
      _rowKeys.putIfAbsent(index, () => GlobalKey(debugLabel: 'cue-$index'));

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    if (state.cues.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'Belum ada subtitle. Muat file .srt/.ass atau cari online.',
            textAlign: TextAlign.center,
            style: TextStyle(color: _muted),
          ),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 8, 4),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'Transcript · ${state.cues.length} baris',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: _muted,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.2,
                  ),
                ),
              ),
              TextButton.icon(
                key: const Key('transcript-reading-mode'),
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  minimumSize: const Size(0, 36),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                onPressed: () {
                  setState(() {
                    _readingMode =
                        TranscriptReadingMode
                            .values[(TranscriptReadingMode.values.indexOf(_readingMode) + 1) %
                                TranscriptReadingMode.values.length];
                  });
                },
                icon: const Icon(Icons.translate, size: 16),
                label: Text(switch (_readingMode) {
                  TranscriptReadingMode.furigana => 'Furigana',
                  TranscriptReadingMode.kana => 'Kana',
                  TranscriptReadingMode.romaji => 'Romaji',
                }),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView.builder(
            key: const Key('portrait-transcript-list'),
            controller: _scrollController,
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 24),
            itemCount: state.cues.length,
            itemBuilder: (context, index) {
              final cue = state.cues[index];
              return _TranscriptRow(
                key: _keyFor(index),
                state: state,
                cue: cue,
                index: index,
                readingMode: _readingMode,
                onSeek: () => widget.onSeek(cue.startMs),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _TranscriptRow extends StatelessWidget {
  const _TranscriptRow({
    super.key,
    required this.state,
    required this.cue,
    required this.index,
    required this.readingMode,
    required this.onSeek,
  });

  final AppState state;
  final SubtitleCue cue;
  final int index;
  final TranscriptReadingMode readingMode;
  final VoidCallback onSeek;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: state.activeCueNotifier,
      builder: (context, activeIndex, _) {
        final isActive = activeIndex == index;
        final translation = state.translationForCue(index);
        return AnimatedContainer(
          key: Key('transcript-row-$index'),
          duration: const Duration(milliseconds: 160),
          margin: const EdgeInsets.symmetric(vertical: 3),
          decoration: BoxDecoration(
            color: isActive ? _inkRaised : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isActive ? _mint.withValues(alpha: 0.55) : Colors.transparent,
            ),
          ),
          padding: const EdgeInsets.fromLTRB(8, 8, 10, 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              InkWell(
                key: Key('transcript-time-$index'),
                onTap: onSeek,
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: isActive
                        ? _mint.withValues(alpha: 0.18)
                        : Colors.white.withValues(alpha: 0.06),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    formatTime(cue.startMs),
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: isActive ? _mint : _muted,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _TranscriptTokenLine(
                      state: state,
                      cue: cue,
                      readingMode: readingMode,
                    ),
                    if (translation != null && translation.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        translation,
                        key: Key('transcript-translation-$index'),
                        style: const TextStyle(
                          color: _muted,
                          fontSize: 13,
                          height: 1.35,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _TranscriptTokenLine extends StatefulWidget {
  const _TranscriptTokenLine({
    required this.state,
    required this.cue,
    required this.readingMode,
  });

  final AppState state;
  final SubtitleCue cue;
  final TranscriptReadingMode readingMode;

  @override
  State<_TranscriptTokenLine> createState() => _TranscriptTokenLineState();
}

class _TranscriptTokenLineState extends State<_TranscriptTokenLine> {
  late Future<List<WordToken>> tokens = widget.state.tokenize(widget.cue.text);

  @override
  void didUpdateWidget(_TranscriptTokenLine oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.cue.text != widget.cue.text ||
        oldWidget.state.language != widget.state.language) {
      tokens = widget.state.tokenize(widget.cue.text);
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<WordToken>>(
      future: tokens,
      builder: (context, snapshot) {
        final items = snapshot.data;
        if (items == null || items.isEmpty) {
          return Text(
            widget.cue.text,
            style: const TextStyle(fontSize: 17, height: 1.4),
          );
        }
        if (widget.readingMode == TranscriptReadingMode.furigana) {
          return TokenizedCueText(
            tokens: items
                .map((token) => token.toCueToken())
                .toList(growable: false),
            size: 17 * widget.state.readerFontScale,
            rubyScale: widget.state.rubyScale,
            showFurigana: widget.state.furiganaVisible,
            selectedIndex: widget.state.selectedToken?.startOffset,
            onTap: (token) => _lookup(token, items),
          );
        }
        return Wrap(
          spacing: 2,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.end,
          children: [
            for (final token in items)
              _PlainToken(
                token: token,
                mode: widget.readingMode,
                selected: widget.state.selectedToken?.startOffset ==
                    token.startOffset,
                onTap: () => _lookup(token.toCueToken(), items),
              ),
          ],
        );
      },
    );
  }

  Future<void> _lookup(CueToken token, List<WordToken> items) async {
    final match = items.firstWhere(
      (item) => item.startOffset == token.startOffset,
      orElse: () => items.first,
    );
    await widget.state.lookup(match);
  }
}

class _PlainToken extends StatelessWidget {
  const _PlainToken({
    required this.token,
    required this.mode,
    required this.selected,
    required this.onTap,
  });

  final WordToken token;
  final TranscriptReadingMode mode;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final reading = token.reading.isEmpty ? '' : token.reading;
    final hint = switch (mode) {
      TranscriptReadingMode.kana => reading,
      TranscriptReadingMode.romaji => kanaToRomaji(reading),
      TranscriptReadingMode.furigana => reading,
    };
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(4),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 1),
        decoration: selected
            ? BoxDecoration(
                color: _mint.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(4),
              )
            : null,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (hint.isNotEmpty)
              Text(
                hint,
                style: const TextStyle(
                  fontSize: 10,
                  height: 1.1,
                  color: _muted,
                ),
              ),
            Text(
              token.surface,
              style: const TextStyle(fontSize: 17, height: 1.25),
            ),
          ],
        ),
      ),
    );
  }
}

class SubtitleTokens extends StatefulWidget {
  const SubtitleTokens({
    super.key,
    required this.state,
    required this.cue,
    required this.pausePlayer,
  });

  final AppState state;
  final SubtitleCue cue;
  final Future<void> Function() pausePlayer;

  @override
  State<SubtitleTokens> createState() => _SubtitleTokensState();
}

class _SubtitleTokensState extends State<SubtitleTokens> {
  late Future<List<WordToken>> tokens = widget.state.tokenize(widget.cue.text);

  @override
  void didUpdateWidget(SubtitleTokens oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.cue.text != widget.cue.text ||
        oldWidget.state.language != widget.state.language) {
      tokens = widget.state.tokenize(widget.cue.text);
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<WordToken>>(
      future: tokens,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Text(
            widget.cue.text,
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
          );
        }
        final items = snapshot.data ?? const <WordToken>[];
        if (items.isEmpty) {
          return const SizedBox(
            height: 44,
            child: HiyoriSkeleton(width: 320, height: 22),
          );
        }
        return TokenizedCueText(
          tokens: items.map((token) => token.toCueToken()).toList(growable: false),
          size: 22 * widget.state.readerFontScale,
          rubyScale: widget.state.rubyScale,
          showFurigana: widget.state.furiganaVisible,
          selectedIndex: widget.state.selectedToken?.startOffset,
          onTap: (token) async {
            if (widget.state.pauseOnLookup) await widget.pausePlayer();
            await widget.state.lookup(
              WordToken(
                surface: token.surface,
                reading: token.reading,
                baseForm: token.baseForm,
                partOfSpeech: token.partOfSpeech,
                startOffset: token.startOffset,
                endOffset: token.endOffset,
                pitchAccent: token.pitchAccent,
                ruby: token.ruby,
              ),
            );
          },
        );
      },
    );
  }
}

class CueTools extends StatefulWidget {
  const CueTools({super.key, required this.state});

  final AppState state;

  @override
  State<CueTools> createState() => _CueToolsState();
}

class _CueToolsState extends State<CueTools> {
  final searchController = TextEditingController();
  final scrollController = ScrollController();

  @override
  void dispose() {
    searchController.dispose();
    scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final query = searchController.text.trim().toLowerCase();
    final AppState state = widget.state;
    // Materialise the filtered indices once. `where` + `elementAt` on a lazy
    // iterable costs O(n) per row, which makes a 2 000-cue track quadratic.
    final List<int> visible = <int>[];
    for (var i = 0; i < state.cues.length; i++) {
      if (query.isEmpty || state.cues[i].text.toLowerCase().contains(query)) {
        visible.add(i);
      }
    }
    return SectionCard(
      title: 'Transcript · ${state.cues.length} cues',
      child: Column(
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                'Offset ${state.subtitleOffsetMs >= 0 ? '+' : ''}${state.subtitleOffsetMs}ms',
              ),
              OutlinedButton(
                key: const Key('offset-minus-50'),
                onPressed: () => state.nudgeSubtitleOffset(-50),
                child: const Text('-50ms'),
              ),
              OutlinedButton(
                key: const Key('offset-plus-50'),
                onPressed: () => state.nudgeSubtitleOffset(50),
                child: const Text('+50ms'),
              ),
              OutlinedButton(
                onPressed: () => state.adjustOffset(-250),
                child: const Text('-250ms'),
              ),
              OutlinedButton(
                onPressed: () => state.adjustOffset(250),
                child: const Text('+250ms'),
              ),
            ],
          ),
          const SizedBox(height: 10),
          TextField(
            controller: searchController,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.search),
              hintText: 'Cari dialog dalam transkrip',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 8),
          if (visible.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: HiyoriSpace.md),
              child: Text(
                state.cues.isEmpty
                    ? 'Belum ada subtitle dimuat. Buka berkas .srt, .vtt, atau .ass dari pemutar.'
                    : 'Tidak ada baris yang cocok dengan “$query”.',
                style: TextStyle(
                  color: HiyoriTokens.of(context).palette.textMuted,
                ),
              ),
            )
          else
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 360),
              child: AnimatedPadding(
                duration: const Duration(milliseconds: 240),
                curve: Curves.easeOut,
                padding: EdgeInsets.only(bottom: state.sheetExtent),
                child: ListView.builder(
                  controller: scrollController,
                  shrinkWrap: true,
                  itemCount: visible.length,
                  itemBuilder: (context, visibleIndex) {
                    final index = visible[visibleIndex];
                    final cue = state.cues[index];
                    return ValueListenableBuilder<int>(
                      valueListenable: state.activeCueNotifier,
                      builder: (context, activeIndex, _) {
                        return ListTile(
                          dense: true,
                          selected: activeIndex == index,
                          leading: Text(formatTime(cue.startMs)),
                          title: Text(cue.text),
                          trailing: const Icon(Icons.play_arrow, size: 18),
                          onTap: () => state.seekToCue(cue),
                        );
                      },
                    );
                  },
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class LibraryPage extends StatefulWidget {
  const LibraryPage({super.key, required this.state});

  final AppState state;

  @override
  State<LibraryPage> createState() => _LibraryPageState();
}

class _LibraryPageState extends State<LibraryPage> {
  late final TextEditingController _search = TextEditingController(
    text: widget.state.libraryQuery,
  );

  AppState get state => widget.state;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _clearQuery() {
    _search.clear();
    state.setLibraryQuery('');
  }

  @override
  Widget build(BuildContext context) {
    final HiyoriPalette palette = HiyoriTokens.of(context).palette;
    final List<LibrarySource> items = state.libraryItems;
    final DateTime now = DateTime.now();

    return ListView(
      padding: const EdgeInsets.all(HiyoriSpace.lg),
      children: <Widget>[
        const PageHeader(eyebrow: 'Hiyori', title: 'Media tersimpan'),
        const SizedBox(height: HiyoriSpace.md),
        LibraryActions(state: state),
        const SizedBox(height: HiyoriSpace.md),
        TextField(
          controller: _search,
          onChanged: state.setLibraryQuery,
          textInputAction: TextInputAction.search,
          onSubmitted: state.setLibraryQuery,
          decoration: InputDecoration(
            hintText: 'Cari judul, subtitle, atau berkas',
            prefixIcon: const Icon(Icons.search_rounded, size: 20),
            isDense: true,
            filled: true,
            fillColor: palette.surface,
            suffixIcon: state.libraryQuery.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Bersihkan pencarian',
                    icon: const Icon(Icons.close_rounded, size: 18),
                    onPressed: _clearQuery,
                  ),
            border: OutlineInputBorder(
              borderRadius: HiyoriRadius.pillAll,
              borderSide: BorderSide(color: palette.border),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: HiyoriRadius.pillAll,
              borderSide: BorderSide(color: palette.border),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: HiyoriRadius.pillAll,
              borderSide: BorderSide(color: palette.accent, width: 1.6),
            ),
          ),
        ),
        const SizedBox(height: HiyoriSpace.sm),
        Wrap(
          spacing: HiyoriSpace.xs,
          runSpacing: HiyoriSpace.xs,
          children: <Widget>[
            for (final LibraryFilter filter in LibraryFilter.values)
              _LibraryFilterChip(
                label: filter.label,
                count: state.libraryCount(filter),
                selected: state.libraryFilter == filter,
                onSelected: () => state.setLibraryFilter(filter),
              ),
          ],
        ),
        const SizedBox(height: HiyoriSpace.md),
        RelinkPromptCard(state: state),
        if (!state.bootstrapped)
          const HiyoriSkeletonList(rows: 3)
        else if (state.sources.isEmpty && state.errorMessage != null)
          HiyoriErrorState(
            title: 'Library tidak bisa dimuat',
            message: state.errorMessage!,
            onRetry: state.refreshSources,
          )
        else if (state.sources.isEmpty)
          HiyoriEmptyState(
            title: 'Belum ada media',
            message:
                'Video yang kamu buka lewat Hiyori akan muncul di sini bersama posisi terakhir dan subtitle-nya.',
            icon: Icons.video_library_outlined,
            action: FilledButton.tonal(
              onPressed: state.openVideo,
              child: const Text('Buka video'),
            ),
          )
        else if (items.isEmpty)
          HiyoriEmptyState(
            title: 'Tidak ada hasil',
            message: state.libraryQuery.isEmpty
                ? 'Tidak ada media dengan status ${state.libraryFilter.label.toLowerCase()}.'
                : 'Tidak ada media yang cocok dengan "${state.libraryQuery}".',
            icon: Icons.search_off_rounded,
            action: OutlinedButton(
              onPressed: () {
                _clearQuery();
                state.setLibraryFilter(LibraryFilter.all);
              },
              child: const Text('Reset filter'),
            ),
          )
        else
          for (final LibrarySource source in items)
            Padding(
              padding: const EdgeInsets.only(bottom: HiyoriSpace.sm),
              child: _LibraryItemCard(
                source: source,
                now: now,
                onOpen: () => state.openSource(source),
                onRemove: () => _confirmRemove(source),
                onSubtitleSearch: () =>
                    state.showSubtitleSearchSheet(forSource: source),
              ),
            ),
        const SizedBox(height: HiyoriSpace.sm),
        SectionCard(
          title: 'Cari subtitle online',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Buka katalog resmi di browser memakai judul video. Unduh sendiri lalu impor berkas ASS/SSA, SRT, atau VTT ke Hiyori.',
                style: TextStyle(color: palette.textMuted),
              ),
              const SizedBox(height: HiyoriSpace.sm),
              Wrap(
                spacing: HiyoriSpace.xs,
                runSpacing: HiyoriSpace.xs,
                children: [
                  FilledButton.tonal(
                    onPressed: state.showSubtitleSearchSheet,
                    child: const Text('Cari & unduh di aplikasi'),
                  ),
                  OutlinedButton(
                    onPressed: () => state.openSubtitleSearch('nekomoe'),
                    child: const Text('Nekomoe JPSC'),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: HiyoriSpace.sm),
        SectionCard(
          title: 'Sumber aktif',
          child: ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.movie_rounded, color: palette.accent),
            title: Text(state.sourceTitle),
            subtitle: Text(state.mediaUri ?? 'Belum ada video yang dibuka.'),
            trailing: FilledButton.tonal(
              onPressed: state.openVideo,
              child: const Text('Buka'),
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _confirmRemove(LibrarySource source) async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Hapus dari library?'),
        content: Text(
          '${source.title} akan dilepas dari library. Berkas video tidak dihapus.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (confirmed == true) await state.removeSource(source);
  }
}

class _LibraryFilterChip extends StatelessWidget {
  const _LibraryFilterChip({
    required this.label,
    required this.count,
    required this.selected,
    required this.onSelected,
  });

  final String label;
  final int count;
  final bool selected;
  final VoidCallback onSelected;

  @override
  Widget build(BuildContext context) {
    final HiyoriPalette palette = HiyoriTokens.of(context).palette;
    return Semantics(
      button: true,
      selected: selected,
      label: '$label, $count media',
      child: GestureDetector(
        onTap: onSelected,
        behavior: HitTestBehavior.opaque,
        child: AnimatedContainer(
          duration: HiyoriMotion.state,
          padding: const EdgeInsets.symmetric(
            horizontal: HiyoriSpace.sm,
            vertical: HiyoriSpace.xs,
          ),
          decoration: BoxDecoration(
            color: selected ? palette.accentSoft : palette.surface,
            borderRadius: HiyoriRadius.pillAll,
            border: Border.all(
              color: selected ? palette.accent : palette.border,
              width: selected ? 1.4 : 1,
            ),
          ),
          child: Text(
            '$label · $count',
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
              color: selected ? palette.accent : palette.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}

class _LibraryItemCard extends StatelessWidget {
  const _LibraryItemCard({
    required this.source,
    required this.now,
    required this.onOpen,
    required this.onRemove,
    required this.onSubtitleSearch,
  });

  final LibrarySource source;
  final DateTime now;
  final VoidCallback onOpen;
  final VoidCallback onRemove;
  final VoidCallback onSubtitleSearch;

  HiyoriStatus get _status {
    if (source.isCompleted) return HiyoriStatus.ready;
    if (source.isInProgress) return HiyoriStatus.live;
    return HiyoriStatus.neutral;
  }

  @override
  Widget build(BuildContext context) {
    final HiyoriPalette palette = HiyoriTokens.of(context).palette;
    return Material(
      color: palette.surface,
      borderRadius: HiyoriRadius.cardAll,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpen,
        onLongPress: onRemove,
        child: Container(
          padding: const EdgeInsets.all(HiyoriSpace.md),
          decoration: BoxDecoration(
            borderRadius: HiyoriRadius.cardAll,
            border: Border.all(color: palette.border),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: palette.surfaceSunken,
                  borderRadius: HiyoriRadius.tagAll,
                ),
                child: Icon(
                  source.hasSubtitle
                      ? Icons.subtitles_rounded
                      : Icons.movie_outlined,
                  size: 20,
                  color: palette.accent,
                ),
              ),
              const SizedBox(width: HiyoriSpace.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            source.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w700,
                              color: palette.textPrimary,
                              height: 1.35,
                            ),
                          ),
                        ),
                        const SizedBox(width: HiyoriSpace.xs),
                        HiyoriStatusBadge(
                          label: source.statusLabel,
                          status: _status,
                        ),
                      ],
                    ),
                    const SizedBox(height: HiyoriSpace.xxs),
                    Text(
                      '${source.kindLabel} · ${source.subtitleLabel}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: palette.textMuted,
                      ),
                    ),
                    const SizedBox(height: HiyoriSpace.xs),
                    ClipRRect(
                      borderRadius: HiyoriRadius.pillAll,
                      child: LinearProgressIndicator(
                        value: source.progress,
                        minHeight: 5,
                        backgroundColor: palette.surfaceSunken,
                        valueColor: AlwaysStoppedAnimation<Color>(
                          palette.accent,
                        ),
                      ),
                    ),
                    const SizedBox(height: HiyoriSpace.xxs),
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            source.durationMs > 0
                                ? '${formatTime(source.positionMs)} / ${formatTime(source.durationMs)} · ${source.progressLabel}'
                                : 'Posisi ${formatTime(source.positionMs)}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11.5,
                              color: palette.textMuted,
                              fontFeatures: const <FontFeature>[
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ),
                        Text(
                          source.updatedLabel(now),
                          style: TextStyle(
                            fontSize: 11.5,
                            color: palette.textMuted,
                          ),
                        ),
                        IconButton(
                          tooltip: 'Cari subtitle online',
                          visualDensity: VisualDensity.compact,
                          icon: const Icon(Icons.travel_explore_rounded, size: 18),
                          onPressed: onSubtitleSearch,
                        ),
                        IconButton(
                          tooltip: 'Hapus dari library',
                          visualDensity: VisualDensity.compact,
                          icon: const Icon(Icons.more_horiz_rounded, size: 18),
                          onPressed: onRemove,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class CardsPage extends StatefulWidget {
  const CardsPage({super.key, required this.state});

  final AppState state;

  @override
  State<CardsPage> createState() => _CardsPageState();
}

class _CardsPageState extends State<CardsPage> {
  late final TextEditingController _search = TextEditingController(
    text: widget.state.vocabularyQuery,
  );
  bool _exporting = false;

  AppState get state => widget.state;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _exportVisible() async {
    if (_exporting || state.visibleVocabulary.isEmpty) return;
    setState(() => _exporting = true);
    AnkiExportResult? result;
    try {
      result = await state.exportToAnki(entries: state.visibleVocabulary);
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          switch (result) {
            null => 'Ekspor Anki dibatalkan.',
            AnkiExportResult(fallback: true) =>
              'AnkiDroid tidak menerima ${result.total} catatan; cadangan CSV sudah disimpan.',
            AnkiExportResult() =>
              '${result.exported}/${result.total} catatan dikirim ke '
                  '${result.deck.isEmpty ? state.ankiMapping.deckName : result.deck}.',
          },
        ),
      ),
    );
  }

  Future<void> _edit(VocabularyEntry entry) async {
    final VocabularyEntry? edited = await showDialog<VocabularyEntry>(
      context: context,
      builder: (BuildContext context) => _VocabularyEditor(entry: entry),
    );
    if (edited == null) return;
    await state.updateVocabulary(edited);
  }

  Future<void> _delete(VocabularyEntry entry) async {
    final bool confirmed =
        await showDialog<bool>(
          context: context,
          builder: (BuildContext context) => AlertDialog(
            title: const Text('Hapus kata?'),
            content: Text(
              '${entry.expression} beserta kalimat sumbernya akan dihapus '
              'dari perangkat.',
            ),
            actions: <Widget>[
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: const Text('Batal'),
              ),
              FilledButton(
                key: const Key('vocabulary-delete-confirm'),
                onPressed: () => Navigator.of(context).pop(true),
                child: const Text('Hapus'),
              ),
            ],
          ),
        ) ??
        false;
    if (!confirmed || !mounted) return;
    await state.deleteVocabulary(entry);
  }

  @override
  Widget build(BuildContext context) {
    final List<VocabularyEntry> entries = state.visibleVocabulary;
    return ListView(
      padding: const EdgeInsets.all(20),
      children: <Widget>[
        const PageHeader(eyebrow: 'Mining', title: 'Kata tersimpan'),
        const SizedBox(height: 18),
        TextField(
          key: const Key('vocabulary-search'),
          controller: _search,
          textInputAction: TextInputAction.search,
          onChanged: state.setVocabularyQuery,
          decoration: InputDecoration(
            hintText: 'Cari kata, arti, atau kalimat',
            prefixIcon: const Icon(Icons.search_rounded),
            suffixIcon: state.vocabularyQuery.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Hapus pencarian',
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () {
                      _search.clear();
                      state.setVocabularyQuery('');
                    },
                  ),
          ),
        ),
        const SizedBox(height: 12),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: <Widget>[
              for (final VocabularyFilter filter in VocabularyFilter.values)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    key: Key('vocabulary-filter-${filter.name}'),
                    label: Text(
                      filter == VocabularyFilter.all
                          ? '${filter.label} (${state.vocabulary.length})'
                          : '${filter.label} (${state.vocabularyCount(
                              LearningState.values[filter.index - 1],
                            )})',
                    ),
                    selected: state.vocabularyFilter == filter,
                    onSelected: (_) => state.setVocabularyFilter(filter),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        SectionCard(
          title: 'AnkiDroid',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  HiyoriStatusBadge(
                    status: switch (state.ankiStatus) {
                      AnkiStatus.ready => HiyoriStatus.ready,
                      AnkiStatus.notInstalled => HiyoriStatus.offline,
                      AnkiStatus.permissionMissing => HiyoriStatus.pending,
                      AnkiStatus.error => HiyoriStatus.error,
                      AnkiStatus.unknown => HiyoriStatus.neutral,
                    },
                    label: state.ankiStatus.label,
                  ),
                  const Spacer(),
                  Text(
                    '${state.vocabulary.length} kata',
                    style: HiyoriTokens.of(context).text.labelMedium,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: <Widget>[
                  FilledButton.icon(
                    key: const Key('vocabulary-export-anki'),
                    onPressed: _exporting || entries.isEmpty
                        ? null
                        : _exportVisible,
                    icon: _exporting
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.style_outlined),
                    label: Text(
                      _exporting
                          ? 'Mengirim…'
                          : 'Kirim ${entries.length} kata ke Anki',
                    ),
                  ),
                  OutlinedButton.icon(
                    onPressed: state.importVocabularyBackup,
                    icon: const Icon(Icons.file_upload_outlined),
                    label: const Text('Impor cadangan'),
                  ),
                  OutlinedButton.icon(
                    onPressed: state.exportVocabularyBackup,
                    icon: const Icon(Icons.save_alt_rounded),
                    label: const Text('Cadangan JSON'),
                  ),
                  OutlinedButton.icon(
                    onPressed: state.shareVocabularyCsv,
                    icon: const Icon(Icons.table_view_outlined),
                    label: const Text('CSV'),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (!state.bootstrapped)
          const HiyoriSkeletonList(rows: 4)
        else if (state.errorMessage != null)
          HiyoriErrorState(
            message: state.errorMessage!,
            onRetry: state.bootstrap,
          )
        else if (state.vocabulary.isEmpty)
          HiyoriEmptyState(
            icon: Icons.bookmark_add_outlined,
            title: 'Belum ada kata tersimpan',
            message:
                'Ketuk kata di subtitle atau transcript, lalu tekan Simpan di '
                'kartu kamus. Kata muncul di sini dengan kalimat sumbernya.',
            actionLabel: 'Buka library',
            onAction: () => state.open(Destination.library),
          )
        else if (entries.isEmpty)
          HiyoriEmptyState(
            icon: Icons.search_off_rounded,
            title: 'Tidak ada hasil',
            message:
                'Tidak ada kata yang cocok dengan pencarian atau filter ini.',
            actionLabel: 'Reset filter',
            onAction: () {
              _search.clear();
              state.setVocabularyQuery('');
              state.setVocabularyFilter(VocabularyFilter.all);
            },
          )
        else
          ...entries.map(
            (VocabularyEntry entry) => Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _VocabularyCard(
                entry: entry,
                onEdit: () => _edit(entry),
                onDelete: () => _delete(entry),
                onCycleState: () =>
                    state.setVocabularyState(entry, entry.learningState.next),
                onSendToAnki: () => _exportSingle(entry),
              ),
            ),
          ),
      ],
    );
  }

  Future<void> _exportSingle(VocabularyEntry entry) async {
    final AnkiExportResult? result = await state.exportToAnki(
      entries: <VocabularyEntry>[entry],
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          result == null
              ? 'Ekspor Anki dibatalkan.'
              : result.fallback
              ? 'AnkiDroid tidak menerima catatan; cadangan CSV sudah disimpan.'
              : '${entry.expression} dikirim ke '
                    '${result.deck.isEmpty ? state.ankiMapping.deckName : result.deck}.',
        ),
      ),
    );
  }
}

class _VocabularyCard extends StatelessWidget {
  const _VocabularyCard({
    required this.entry,
    required this.onEdit,
    required this.onDelete,
    required this.onCycleState,
    required this.onSendToAnki,
  });

  final VocabularyEntry entry;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final VoidCallback onCycleState;
  final VoidCallback onSendToAnki;

  @override
  Widget build(BuildContext context) {
    final HiyoriTokens tokens = HiyoriTokens.of(context);
    final HiyoriPalette palette = tokens.palette;
    return Container(
      padding: const EdgeInsets.all(HiyoriSpace.md),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: HiyoriRadius.cardAll,
        border: Border.all(color: palette.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      entry.expression,
                      style: tokens.text.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    if (entry.reading.isNotEmpty)
                      Text(
                        entry.reading,
                        style: tokens.text.bodyMedium?.copyWith(
                          color: palette.accent,
                        ),
                      ),
                  ],
                ),
              ),
              PopupMenuButton<String>(
                key: Key('vocabulary-menu-${entry.id}'),
                tooltip: 'Aksi kartu',
                onSelected: (String value) {
                  if (value == 'edit') onEdit();
                  if (value == 'delete') onDelete();
                },
                itemBuilder: (BuildContext context) =>
                    const <PopupMenuEntry<String>>[
                      PopupMenuItem<String>(
                        value: 'edit',
                        child: Text('Edit kata'),
                      ),
                      PopupMenuItem<String>(
                        value: 'delete',
                        child: Text('Hapus kata'),
                      ),
                    ],
              ),
            ],
          ),
          if (entry.pitchAccent.isNotEmpty) ...<Widget>[
            const SizedBox(height: HiyoriSpace.xs),
            PitchAccentBlock(
              positions: entry.pitchAccent,
              moraCount: _moraCount(
                entry.reading.isEmpty ? entry.expression : entry.reading,
              ),
              showEnglish: false,
            ),
          ],
          const SizedBox(height: HiyoriSpace.sm),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              _LearningChip(state: entry.learningState, onTap: onCycleState),
              TextButton.icon(
                key: Key('vocabulary-anki-${entry.id}'),
                onPressed: onSendToAnki,
                icon: const Icon(Icons.style_outlined, size: 18),
                label: const Text('Anki'),
              ),
            ],
          ),
          if (entry.meaning.isNotEmpty) ...<Widget>[
            const SizedBox(height: HiyoriSpace.xs),
            Text(entry.meaning, style: tokens.text.bodyMedium),
          ],
          if (entry.sentence.isNotEmpty) ...<Widget>[
            const SizedBox(height: HiyoriSpace.sm),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(
                horizontal: HiyoriSpace.sm,
                vertical: HiyoriSpace.xs,
              ),
              decoration: BoxDecoration(
                color: palette.surfaceSunken,
                borderRadius: BorderRadius.circular(HiyoriRadius.tag),
                border: Border(left: BorderSide(color: palette.accent, width: 3)),
              ),
              child: HiyoriJapaneseText(
                entry.sentence,
                size: HiyoriType.bodySize,
              ),
            ),
          ],
          const SizedBox(height: HiyoriSpace.sm),
          Row(
            children: <Widget>[
              Icon(
                Icons.perm_media_outlined,
                size: 14,
                color: palette.textMuted,
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  <String>[
                    if (entry.sourceTitle.isNotEmpty) entry.sourceTitle,
                    if (entry.hasTimestamp)
                      '${formatTime(entry.startMs)}–${formatTime(entry.endMs)}',
                  ].join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: tokens.text.labelMedium,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Tap-to-cycle learning state badge (`Baru` → `Belajar` → `Hafal`).
class _LearningChip extends StatelessWidget {
  const _LearningChip({required this.state, required this.onTap});

  final LearningState state;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final HiyoriTokens tokens = HiyoriTokens.of(context);
    final HiyoriPalette palette = tokens.palette;
    final (Color fg, Color bg, Color border) = switch (state) {
      LearningState.fresh => (
        palette.textMuted,
        palette.surfaceSunken,
        palette.border,
      ),
      LearningState.learning => (
        palette.accent,
        palette.accentSoft,
        palette.accent,
      ),
      LearningState.known => (
        palette.success,
        palette.successSoft,
        palette.successBorder,
      ),
    };
    return Semantics(
      button: true,
      label: 'Status belajar ${state.label}. Ketuk untuk mengubah.',
      child: InkWell(
        key: const Key('vocabulary-state-chip'),
        onTap: onTap,
        borderRadius: HiyoriRadius.tagAll,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: HiyoriRadius.tagAll,
            border: Border.all(color: border),
          ),
          child: Text(
            state.label,
            style: (tokens.text.labelMedium ?? const TextStyle()).copyWith(
              color: fg,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }
}

/// Edit sheet for one saved word; pops the edited entry or nothing.
class _VocabularyEditor extends StatefulWidget {
  const _VocabularyEditor({required this.entry});

  final VocabularyEntry entry;

  @override
  State<_VocabularyEditor> createState() => _VocabularyEditorState();
}

class _VocabularyEditorState extends State<_VocabularyEditor> {
  late final TextEditingController _expression = TextEditingController(
    text: widget.entry.expression,
  );
  late final TextEditingController _reading = TextEditingController(
    text: widget.entry.reading,
  );
  late final TextEditingController _meaning = TextEditingController(
    text: widget.entry.meaning,
  );
  late final TextEditingController _sentence = TextEditingController(
    text: widget.entry.sentence,
  );
  late LearningState _state = widget.entry.learningState;

  @override
  void dispose() {
    _expression.dispose();
    _reading.dispose();
    _meaning.dispose();
    _sentence.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Edit kata'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            TextField(
              key: const Key('vocabulary-edit-expression'),
              controller: _expression,
              decoration: const InputDecoration(labelText: 'Kata'),
            ),
            TextField(
              controller: _reading,
              decoration: const InputDecoration(labelText: 'Bacaan'),
            ),
            TextField(
              controller: _meaning,
              decoration: const InputDecoration(labelText: 'Arti'),
              maxLines: 3,
            ),
            TextField(
              controller: _sentence,
              decoration: const InputDecoration(labelText: 'Kalimat sumber'),
              maxLines: 3,
            ),
            const SizedBox(height: 12),
            SegmentedButton<LearningState>(
              segments: LearningState.values
                  .map(
                    (LearningState state) => ButtonSegment<LearningState>(
                      value: state,
                      label: Text(state.label),
                    ),
                  )
                  .toList(),
              selected: <LearningState>{_state},
              showSelectedIcon: false,
              onSelectionChanged: (Set<LearningState> selection) =>
                  setState(() => _state = selection.first),
            ),
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Batal'),
        ),
        FilledButton(
          key: const Key('vocabulary-edit-save'),
          onPressed: () {
            final String expression = _expression.text.trim();
            if (expression.isEmpty) return;
            Navigator.of(context).pop(
              widget.entry.copyWith(
                expression: expression,
                reading: _reading.text.trim(),
                meaning: _meaning.text.trim(),
                sentence: _sentence.text.trim(),
                learningState: _state,
              ),
            );
          },
          child: const Text('Simpan'),
        ),
      ],
    );
  }
}


/// Settings card for the multi-platform BYOK AI assistant (Phase 6): an ordered
/// profile list with per-platform enable/disable, priority reorder, edit, live
/// "Tes Respons" requests, and a save confirmation popup with the priority
/// summary. The pre-Phase-6 single-slot config migrates into profile #1
/// natively, so this list is never empty.
/// Online subtitle source configuration: Jimaku API key (BYOK) and the
/// Kitsunekko base URL / mirror.
class SubtitleSourcesCard extends StatefulWidget {
  const SubtitleSourcesCard({super.key, required this.state});

  final AppState state;

  @override
  State<SubtitleSourcesCard> createState() => _SubtitleSourcesCardState();
}

class _SubtitleSourcesCardState extends State<SubtitleSourcesCard> {
  final TextEditingController _jimakuKey = TextEditingController();
  final TextEditingController _kitsunekkoUrl = TextEditingController(
    text: AppState.defaultKitsunekkoBaseUrl,
  );
  bool _jimakuKeySet = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    await widget.state.loadSubtitleSourceSettings();
    if (!mounted) return;
    setState(() {
      _jimakuKeySet = widget.state.jimakuApiKeySet;
      _kitsunekkoUrl.text = widget.state.kitsunekkoBaseUrl;
    });
  }

  @override
  void dispose() {
    _jimakuKey.dispose();
    _kitsunekkoUrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);
    final key = _jimakuKey.text.trim();
    final ok = await widget.state.saveSubtitleSourceSettings(
      jimakuApiKey: key,
      kitsunekkoBaseUrl: _kitsunekkoUrl.text.trim(),
    );
    if (!mounted) return;
    setState(() {
      _saving = false;
      _jimakuKeySet = widget.state.jimakuApiKeySet;
      _jimakuKey.clear();
      _kitsunekkoUrl.text = widget.state.kitsunekkoBaseUrl;
    });
    if (ok) {
      await showDialog<void>(
        context: context,
        builder: (BuildContext dialogContext) => AlertDialog(
          key: const Key('subtitle-sources-save-confirm'),
          title: const Text('Pengaturan subtitle online berhasil disimpan'),
          content: const Text(
            'Pencarian online akan memakai konfigurasi ini pada pencarian berikutnya.',
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('OK'),
            ),
          ],
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = HiyoriTokens.of(context);
    return SectionCard(
      title: 'Sumber Subtitle Online (Jimaku & Kitsunekko)',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            key: const Key('jimaku-api-key-field'),
            controller: _jimakuKey,
            obscureText: true,
            enableSuggestions: false,
            autocorrect: false,
            decoration: InputDecoration(
              labelText: 'Jimaku API Key',
              hintText: _jimakuKeySet
                  ? 'Tersimpan — isi untuk mengganti'
                  : 'Tempel API key dari jimaku.cc',
              helperText: _jimakuKeySet
                  ? 'API key tersimpan. Kosongkan untuk mempertahankan key lama.'
                  : 'Dapatkan API key gratis di jimaku.cc (Settings → API Key).',
              helperMaxLines: 2,
            ),
          ),
          const SizedBox(height: HiyoriSpace.md),
          TextField(
            key: const Key('kitsunekko-url-field'),
            controller: _kitsunekkoUrl,
            keyboardType: TextInputType.url,
            autocorrect: false,
            decoration: const InputDecoration(
              labelText: 'Kitsunekko Base URL / Mirror',
              helperText:
                  'Default: ${AppState.defaultKitsunekkoBaseUrl}',
              helperMaxLines: 2,
            ),
          ),
          const SizedBox(height: HiyoriSpace.md),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Jika Jimaku API key kosong, pencarian tetap berjalan dan memakai Kitsunekko saja.',
                  style: palette.text.labelMedium,
                ),
              ),
              const SizedBox(width: HiyoriSpace.sm),
              FilledButton.icon(
                key: const Key('subtitle-sources-save'),
                onPressed: _saving ? null : _save,
                icon: const Icon(Icons.save_outlined, size: 18),
                label: Text(_saving ? 'Menyimpan…' : 'Simpan'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class AiSettingsCard extends StatefulWidget {
  const AiSettingsCard({super.key, required this.state});

  final AppState state;

  @override
  State<AiSettingsCard> createState() => _AiSettingsCardState();
}

class _AiProfileRow {
  _AiProfileRow({
    required this.id,
    required this.name,
    required this.provider,
    required this.apiKey,
    required this.model,
    required this.baseUrl,
    required this.enabled,
    required this.apiKeySet,
  });

  factory _AiProfileRow.fromMap(Map<Object?, Object?> map) => _AiProfileRow(
        id: map['id']?.toString() ?? '',
        name: map['name']?.toString() ?? 'Platform',
        provider: map['provider']?.toString() ?? 'gemini',
        apiKey: '',
        model: map['model']?.toString() ?? '',
        baseUrl: map['baseUrl']?.toString() ?? '',
        enabled: map['enabled'] != false,
        apiKeySet: map['apiKeySet'] == true,
      );

  String id;
  String name;
  String provider;
  String apiKey;
  String model;
  String baseUrl;
  bool enabled;
  bool apiKeySet;

  Map<Object?, Object?> toSaveMap() => <Object?, Object?>{
        'id': id,
        'name': name,
        'provider': provider,
        'apiKey': apiKey,
        'model': model,
        'baseUrl': baseUrl,
        'enabled': enabled,
      };
}

class _AiSettingsCardState extends State<AiSettingsCard> {
  final TextEditingController _targetLanguage = TextEditingController(
    text: 'Bahasa Indonesia',
  );
  List<_AiProfileRow> _profiles = <_AiProfileRow>[];
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final Map<Object?, Object?>? payload = await widget.state.loadAiProfiles();
    if (!mounted) return;
    final List<Object?>? raw = payload?['profiles'] as List<Object?>?;
    setState(() {
      _profiles = (raw ?? <Object?>[])
          .whereType<Map<Object?, Object?>>()
          .map(_AiProfileRow.fromMap)
          .toList();
      _targetLanguage.text =
          payload?['targetLanguage']?.toString() ?? 'Bahasa Indonesia';
      _loaded = true;
    });
  }

  @override
  void dispose() {
    _targetLanguage.dispose();
    super.dispose();
  }

  List<Map<Object?, Object?>> get _saveMaps =>
      _profiles.map((_AiProfileRow p) => p.toSaveMap()).toList();

  Future<void> _save() async {
    for (int index = 0; index < _profiles.length; index++) {
      final _AiProfileRow profile = _profiles[index];
      if (!profile.enabled) continue;
      if (profile.model.trim().isEmpty ||
          (profile.apiKey.trim().isEmpty && !profile.apiKeySet)) {
        await _showDialog(
          key: 'ai-validation-error',
          title: 'Data belum lengkap',
          body: 'Platform "${profile.name}" butuh API key dan model sebelum '
              'bisa diaktifkan.',
        );
        return;
      }
    }
    final Map<Object?, Object?>? saved = await widget.state.saveAiProfiles(
      _saveMaps,
      _targetLanguage.text.trim(),
    );
    if (!mounted) return;
    final List<String> priority = (saved?['profiles'] as List<Object?>? ?? <Object?>[])
        .whereType<Map<Object?, Object?>>()
        .where((Map<Object?, Object?> p) => p['enabled'] == true)
        .map((Map<Object?, Object?> p) => p['name']?.toString() ?? '?')
        .toList();
    await _showDialog(
      key: 'ai-save-confirm',
      title: 'Pengaturan AI berhasil disimpan',
      body: priority.isEmpty
          ? 'Tidak ada platform aktif — explain akan memakai cache offline saja.'
          : 'Urutan prioritas: ${priority.asMap().entries.map((MapEntry<int, String> e) => '${e.key + 1}. ${e.value}').join('  →  ')}',
    );
    await _load();
  }

  Future<void> _showDialog({
    required String key,
    required String title,
    required String body,
  }) =>
      showDialog<void>(
        context: context,
        builder: (BuildContext dialogContext) => AlertDialog(
          key: Key(key),
          title: Text(title),
          content: Text(body),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('OK'),
            ),
          ],
        ),
      );

  Future<void> _openEditor({int? index}) async {
    final _AiProfileRow? existing = index == null ? null : _profiles[index];
    final _AiProfileRow? result = await showModalBottomSheet<_AiProfileRow>(
      context: context,
      isScrollControlled: true,
      builder: (BuildContext sheetContext) => _AiPlatformEditorSheet(
        initial: existing,
        targetLanguage: _targetLanguage.text.trim(),
      ),
    );
    if (result == null || !mounted) return;
    setState(() {
      if (index == null) {
        _profiles.add(result);
      } else {
        _profiles[index] = result;
      }
    });
  }

  Future<void> _test(int index) async {
    final _AiProfileRow profile = _profiles[index];
    final Map<Object?, Object?>? result = await widget.state.testAiProfile(
      profile.toSaveMap(),
    );
    if (!mounted || result == null) return;
    final bool ok = result['ok'] == true;
    await _showDialog(
      key: 'ai-test-result',
      title: ok ? 'Tes Respons berhasil' : 'Tes Respons gagal',
      body: 'HTTP ${result['httpStatus'] ?? '?'} · ${result['latencyMs'] ?? '?'} ms\n'
          'Model: ${result['model'] ?? '?'}\n'
          'Endpoint: ${result['baseUrl'] ?? '?'}\n\n'
          '${ok ? 'Terjemahan: ${result['translation'] ?? '-'}' : 'Error: ${result['error'] ?? 'tidak diketahui'}'}',
    );
  }

  @override
  Widget build(BuildContext context) {
    return SectionCard(
      title: 'AI Explain (multi-platform)',
      child: _loaded
          ? Column(
              key: const Key('ai-profiles-list'),
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                TextField(
                  key: const Key('ai-target-language'),
                  controller: _targetLanguage,
                  decoration: const InputDecoration(
                    labelText: 'Bahasa tujuan',
                    helperText:
                        'Semua platform memakai bahasa ini untuk terjemahan.',
                  ),
                ),
                const SizedBox(height: 12),
                for (int index = 0; index < _profiles.length; index++)
                  _profileTile(index),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  key: const Key('ai-add-platform'),
                  onPressed: () => _openEditor(),
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('Tambah platform'),
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  key: const Key('ai-save'),
                  onPressed: _save,
                  icon: const Icon(Icons.save_outlined, size: 18),
                  label: const Text('Simpan AI'),
                ),
              ],
            )
          : const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Center(child: CircularProgressIndicator()),
            ),
    );
  }

  Widget _profileTile(int index) {
    final _AiProfileRow profile = _profiles[index];
    return Container(
      key: Key('ai-profile-$index'),
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Theme.of(context).dividerColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  '${index + 1}. ${profile.name}',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
              ),
              Text(
                profile.provider == 'gemini' ? 'Gemini' : 'OpenAI',
                style: Theme.of(context).textTheme.labelSmall,
              ),
              const SizedBox(width: 8),
              Switch(
                key: Key('ai-enabled-$index'),
                value: profile.enabled,
                onChanged: (bool value) =>
                    setState(() => _profiles[index].enabled = value),
              ),
            ],
          ),
          Text(
            '${profile.model.isEmpty ? 'model belum diisi' : profile.model}'
            '${profile.apiKeySet || profile.apiKey.isNotEmpty ? '' : ' · API key kosong'}',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          Row(
            children: <Widget>[
              IconButton(
                key: Key('ai-up-$index'),
                tooltip: 'Naikkan prioritas',
                icon: const Icon(Icons.arrow_upward, size: 18),
                onPressed: index == 0
                    ? null
                    : () => setState(() {
                          final _AiProfileRow moved = _profiles.removeAt(index);
                          _profiles.insert(index - 1, moved);
                        }),
              ),
              IconButton(
                key: Key('ai-down-$index'),
                tooltip: 'Turunkan prioritas',
                icon: const Icon(Icons.arrow_downward, size: 18),
                onPressed: index == _profiles.length - 1
                    ? null
                    : () => setState(() {
                          final _AiProfileRow moved = _profiles.removeAt(index);
                          _profiles.insert(index + 1, moved);
                        }),
              ),
              IconButton(
                key: Key('ai-test-$index'),
                tooltip: 'Tes Respons',
                icon: const Icon(Icons.bolt, size: 18),
                onPressed: () => _test(index),
              ),
              IconButton(
                key: Key('ai-edit-$index'),
                tooltip: 'Edit',
                icon: const Icon(Icons.edit_outlined, size: 18),
                onPressed: () => _openEditor(index: index),
              ),
              IconButton(
                key: Key('ai-delete-$index'),
                tooltip: 'Hapus',
                icon: const Icon(Icons.delete_outline, size: 18),
                onPressed: () => setState(() => _profiles.removeAt(index)),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Add/edit modal for one AI platform profile, with its own Tes Respons button
/// so a new key/endpoint/model combination can be verified before saving.
class _AiPlatformEditorSheet extends StatefulWidget {
  const _AiPlatformEditorSheet({
    this.initial,
    required this.targetLanguage,
  });

  final _AiProfileRow? initial;
  final String targetLanguage;

  @override
  State<_AiPlatformEditorSheet> createState() => _AiPlatformEditorSheetState();
}

class _AiPlatformEditorSheetState extends State<_AiPlatformEditorSheet> {
  late final TextEditingController _name =
      TextEditingController(text: widget.initial?.name ?? '');
  late final TextEditingController _apiKey =
      TextEditingController(text: widget.initial?.apiKey ?? '');
  late final TextEditingController _model =
      TextEditingController(text: widget.initial?.model ?? '');
  late final TextEditingController _baseUrl =
      TextEditingController(text: widget.initial?.baseUrl ?? '');
  late String _provider = widget.initial?.provider ?? 'gemini';
  bool _testing = false;

  AppState get _state =>
      (context.findAncestorStateOfType<_AiSettingsCardState>())!.widget.state;

  @override
  void dispose() {
    _name.dispose();
    _apiKey.dispose();
    _model.dispose();
    _baseUrl.dispose();
    super.dispose();
  }

  Future<void> _test() async {
    setState(() => _testing = true);
    final Map<Object?, Object?>? result = await _state.testAiProfile(
      <Object?, Object?>{
        'id': widget.initial?.id ?? 'editor',
        'name': _name.text.trim(),
        'provider': _provider,
        'apiKey': _apiKey.text.trim(),
        'model': _model.text.trim(),
        'baseUrl': _baseUrl.text.trim(),
        'enabled': true,
      },
    );
    if (!mounted) return;
    setState(() => _testing = false);
    if (result == null) return;
    final bool ok = result['ok'] == true;
    await showDialog<void>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        key: const Key('ai-test-result'),
        title: Text(ok ? 'Tes Respons berhasil' : 'Tes Respons gagal'),
        content: Text(
          'HTTP ${result['httpStatus'] ?? '?'} · ${result['latencyMs'] ?? '?'} ms\n'
          'Model: ${result['model'] ?? '?'}\n'
          'Endpoint: ${result['baseUrl'] ?? '?'}\n\n'
          '${ok ? 'Terjemahan: ${result['translation'] ?? '-'}' : 'Error: ${result['error'] ?? 'tidak diketahui'}'}',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        20,
        20,
        20 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          key: const Key('ai-platform-editor'),
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              widget.initial == null ? 'Tambah platform' : 'Edit platform',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('ai-platform-name'),
              controller: _name,
              decoration: const InputDecoration(
                labelText: 'Nama platform',
                hintText: 'mis. Gemini Flash / OpenRouter',
              ),
            ),
            const SizedBox(height: 8),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment<String>(value: 'gemini', label: Text('Gemini')),
                ButtonSegment<String>(value: 'openai', label: Text('OpenAI')),
              ],
              selected: <String>{_provider},
              showSelectedIcon: false,
              onSelectionChanged: (Set<String> selection) =>
                  setState(() => _provider = selection.first),
            ),
            const SizedBox(height: 8),
            TextField(
              key: const Key('ai-api-key'),
              controller: _apiKey,
              obscureText: true,
              decoration: InputDecoration(
                labelText: 'API key',
                helperText: widget.initial?.apiKeySet == true
                    ? 'Kosongkan untuk memakai key yang sudah tersimpan.'
                    : 'Disimpan di perangkat, hanya dikirim ke penyedia ini.',
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              key: const Key('ai-model'),
              controller: _model,
              decoration: InputDecoration(
                labelText: 'Model',
                hintText: _provider == 'gemini'
                    ? 'gemini-2.0-flash'
                    : 'gpt-4o-mini atau model kompatibel',
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              key: const Key('ai-endpoint'),
              controller: _baseUrl,
              decoration: InputDecoration(
                labelText: 'Custom Base URL (opsional)',
                hintText: _provider == 'gemini'
                    ? 'https://generativelanguage.googleapis.com'
                    : 'https://…/v1 (OpenRouter, DeepSeek, Groq, Ollama…)',
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: <Widget>[
                OutlinedButton.icon(
                  key: const Key('ai-editor-test'),
                  onPressed: _testing ? null : _test,
                  icon: _testing
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.bolt, size: 18),
                  label: const Text('Tes Respons'),
                ),
                const Spacer(),
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Batal'),
                ),
                FilledButton(
                  key: const Key('ai-editor-save'),
                  onPressed: () {
                    if (_model.text.trim().isEmpty) return;
                    Navigator.of(context).pop(_AiProfileRow(
                      id: widget.initial?.id ?? '',
                      name: _name.text.trim().isEmpty
                          ? (_provider == 'gemini' ? 'Gemini' : 'OpenAI')
                          : _name.text.trim(),
                      provider: _provider,
                      apiKey: _apiKey.text.trim(),
                      model: _model.text.trim(),
                      baseUrl: _baseUrl.text.trim(),
                      enabled: widget.initial?.enabled ?? true,
                      apiKeySet: widget.initial?.apiKeySet == true ||
                          _apiKey.text.trim().isNotEmpty,
                    ));
                  },
                  child: const Text('Selesai'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key, required this.state});  final AppState state;

  @override
  Widget build(BuildContext context) {
    // Phase 6 (Galaxy A05s scroll lag): build lazily and repaint per card so a
    // slider drag inside one section never repaints the whole settings tree.
    Widget card(Widget child) => RepaintBoundary(child: child);
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const PageHeader(eyebrow: 'Settings', title: 'Hybrid controls'),
        const SizedBox(height: 18),
        card(SectionCard(
          title: 'Tema',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SegmentedButton<HiyoriThemeMode>(
                segments: HiyoriThemeMode.values
                    .map(
                      (HiyoriThemeMode mode) => ButtonSegment<HiyoriThemeMode>(
                        value: mode,
                        label: Text(mode.label),
                        icon: Icon(switch (mode) {
                          HiyoriThemeMode.system => Icons.brightness_auto,
                          HiyoriThemeMode.light => Icons.light_mode_outlined,
                          HiyoriThemeMode.dark => Icons.dark_mode_outlined,
                        }, size: 18),
                      ),
                    )
                    .toList(),
                selected: <HiyoriThemeMode>{state.themeMode},
                showSelectedIcon: false,
                onSelectionChanged: (Set<HiyoriThemeMode> selection) =>
                    state.setThemeMode(selection.first),
              ),
              const SizedBox(height: HiyoriSpace.xs),
              Text(
                'Pilihan tema langsung berlaku dan tersimpan di setelan native, '
                'jadi tetap sama setelah aplikasi dibuka ulang.',
                style: HiyoriTokens.of(context).text.labelMedium,
              ),
            ],
          ),
        )),
        const SizedBox(height: 12),
        card(SectionCard(
          title: 'Playback',
          child: SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Pause on lookup'),
            subtitle: const Text(
              'Video berhenti saat dictionary sheet terbuka.',
            ),
            value: state.pauseOnLookup,
            onChanged: state.setPauseOnLookup,
          ),
        )),
        const SizedBox(height: 12),
        card(SectionCard(
          title: 'Tampilan subtitle',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                height: 150,
                decoration: BoxDecoration(
                  color: Colors.black,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Stack(
                  children: [
                    Positioned(
                      left: 12,
                      right: 12,
                      bottom: 150 * state.subtitleBottomPadding,
                      child: Text(
                        state.language == StudyLanguage.japanese
                            ? '今日はいい日和ですね。'
                            : '今天天气很好。',
                        key: const Key('subtitle-style-preview'),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 20 * state.subtitleScale,
                          fontWeight: FontWeight.w700,
                          shadows: const [
                            Shadow(color: Colors.black, blurRadius: 6),
                            Shadow(color: Colors.black, offset: Offset(1, 1)),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  const Expanded(child: Text('Ukuran subtitle')),
                  Text('${state.subtitleScale.toStringAsFixed(2)}x'),
                ],
              ),
              Slider(
                key: const Key('subtitle-scale-slider'),
                value: state.subtitleScale,
                min: 0.75,
                max: 2,
                divisions: 10,
                label: '${state.subtitleScale.toStringAsFixed(2)}x',
                onChanged: (value) =>
                    state.setSubtitlePreferences(scale: value),
              ),
              Row(
                children: [
                  const Expanded(child: Text('Posisi dari bawah')),
                  Text('${(state.subtitleBottomPadding * 100).round()}%'),
                ],
              ),
              Slider(
                key: const Key('subtitle-position-slider'),
                value: state.subtitleBottomPadding,
                min: 0.02,
                max: 0.45,
                divisions: 43,
                label: '${(state.subtitleBottomPadding * 100).round()}%',
                onChanged: (value) =>
                    state.setSubtitlePreferences(bottomPadding: value),
              ),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  key: const Key('subtitle-style-reset'),
                  onPressed: () => state.setSubtitlePreferences(
                    scale: 1,
                    bottomPadding: 0.08,
                  ),
                  icon: const Icon(Icons.restart_alt),
                  label: const Text('Reset subtitle'),
                ),
              ),
              const Text(
                'Berlaku untuk overlay ASS/SRT/VTT dan subtitle internal Media3.',
                style: TextStyle(color: _muted),
              ),
            ],
          ),
        )),
        const SizedBox(height: 12),
        card(_ReaderSection(state: state)),
        const SizedBox(height: 12),
        card(_DictionarySection(state: state)),
        const SizedBox(height: 12),
        card(_AnkiSection(state: state)),
        const SizedBox(height: 12),
        card(SectionCard(
          title: 'Player gestures',
          child: Text(
            'Ketuk video untuk menampilkan kontrol. Ketuk dua kali sisi kiri/kanan untuk mundur atau maju ${state.seekIntervalMs ~/ 1000} detik. Gunakan tombol rotasi untuk mode potret/lanskap dan tombol jendela mengambang untuk PiP.',
            style: const TextStyle(color: _muted),
          ),
        )),
        const SizedBox(height: 12),
        card(LanguageSelector(state: state)),
        const SizedBox(height: 12),
        card(SubtitleSourcesCard(state: state)),
        const SizedBox(height: 12),
        AiSettingsCard(state: state),
      ],
    );
  }
}

/// Reader typography: font scale, ruby scale, furigana and pitch toggles.
class _ReaderSection extends StatelessWidget {
  const _ReaderSection({required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    final HiyoriTokens tokens = HiyoriTokens.of(context);
    final HiyoriPalette palette = tokens.palette;
    return SectionCard(
      title: 'Tampilan pembaca',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(HiyoriSpace.sm),
            decoration: BoxDecoration(
              color: palette.surfaceSunken,
              borderRadius: HiyoriRadius.cardAll,
            ),
            child: HiyoriJapaneseText(
              '今日はいい日和ですね。',
              key: const Key('reader-style-preview'),
              size: HiyoriType.bodySize * state.readerFontScale,
            ),
          ),
          const SizedBox(height: HiyoriSpace.sm),
          Row(
            children: <Widget>[
              const Expanded(child: Text('Ukuran teks Jepang')),
              Text('${(state.readerFontScale * 100).round()}%'),
            ],
          ),
          Slider(
            key: const Key('reader-font-slider'),
            value: state.readerFontScale,
            min: 0.85,
            max: 1.6,
            divisions: 15,
            label: '${(state.readerFontScale * 100).round()}%',
            onChanged: (double value) =>
                state.setReaderPreferences(fontScale: value),
          ),
          Row(
            children: <Widget>[
              const Expanded(child: Text('Ukuran furigana')),
              Text('${(state.rubyScale * 100).round()}%'),
            ],
          ),
          Slider(
            key: const Key('reader-ruby-slider'),
            value: state.rubyScale,
            min: 0.5,
            max: 0.9,
            divisions: 8,
            label: '${(state.rubyScale * 100).round()}%',
            onChanged: (double value) =>
                state.setReaderPreferences(rubyScale: value),
          ),
          SwitchListTile(
            key: const Key('reader-furigana-toggle'),
            contentPadding: EdgeInsets.zero,
            title: const Text('Furigana'),
            subtitle: const Text('Ruby di atas kanji pada subtitle dan reader.'),
            value: state.furiganaVisible,
            onChanged: (bool value) =>
                state.setReaderPreferences(furigana: value),
          ),
          SwitchListTile(
            key: const Key('reader-pitch-toggle'),
            contentPadding: EdgeInsets.zero,
            title: const Text('Pitch accent'),
            subtitle: const Text('Kontur nada pada kartu kamus dan kosakata.'),
            value: state.pitchVisible,
            onChanged: (bool value) => state.setReaderPreferences(pitch: value),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              key: const Key('reader-style-reset'),
              onPressed: () => state.setReaderPreferences(
                fontScale: 1,
                rubyScale: 0.7,
                furigana: true,
                pitch: true,
              ),
              icon: const Icon(Icons.restart_alt),
              label: const Text('Reset tampilan'),
            ),
          ),
        ],
      ),
    );
  }
}

/// Installed dictionaries: order, enable switches and Yomichan import.
class _DictionarySection extends StatefulWidget {
  const _DictionarySection({required this.state});

  final AppState state;

  @override
  State<_DictionarySection> createState() => _DictionarySectionState();
}

class _DictionarySectionState extends State<_DictionarySection> {
  AppState get state => widget.state;

  @override
  void initState() {
    super.initState();
    if (state.dictionaries.isEmpty) {
      state.refreshDictionaries();
    }
  }

  @override
  Widget build(BuildContext context) {
    final HiyoriTokens tokens = HiyoriTokens.of(context);
    final DictionaryImportProgress? progress = state.dictionaryImport;
    return SectionCard(
      title: 'Kamus offline',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          if (progress != null) ...<Widget>[
            Text(progress.operation == 'import'
                ? 'Mengimpor kamus… ${(progress.fraction * 100).round()}%'
                : 'Menyiapkan kamus…'),
            const SizedBox(height: HiyoriSpace.xxs),
            LinearProgressIndicator(value: progress.fraction),
            const SizedBox(height: HiyoriSpace.sm),
          ],
          if (state.dictionaries.isEmpty)
            Text(
              'Belum ada kamus terpasang. Kamus bawaan dipasang saat aplikasi '
              'pertama kali dibuka.',
              style: tokens.text.labelMedium,
            )
          else
            ...state.dictionaries.map(
              (DictionaryInfo info) => SwitchListTile(
                key: Key('dictionary-toggle-${info.id}'),
                contentPadding: EdgeInsets.zero,
                title: Text(info.title),
                subtitle: Text(
                  <String>[
                    if (info.revision.isNotEmpty) info.revision,
                    '${info.termCount} entri',
                    'prioritas ${info.priority}',
                  ].join(' · '),
                ),
                value: info.enabled,
                onChanged: progress != null
                    ? null
                    : (bool value) => state.setDictionaryEnabled(info, value),
              ),
            ),
          const SizedBox(height: HiyoriSpace.xs),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              OutlinedButton.icon(
                key: const Key('dictionary-refresh'),
                onPressed: state.refreshDictionaries,
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Muat ulang'),
              ),
              FilledButton.tonalIcon(
                key: const Key('dictionary-import'),
                onPressed: progress != null ? null : state.importDictionary,
                icon: const Icon(Icons.unarchive_outlined),
                label: const Text('Impor Yomichan .zip'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// AnkiDroid status, deck/note type choice and per-field mapping.
class _AnkiSection extends StatefulWidget {
  const _AnkiSection({required this.state});

  final AppState state;

  @override
  State<_AnkiSection> createState() => _AnkiSectionState();
}

class _AnkiSectionState extends State<_AnkiSection> {
  static const List<(String, String)> _fields = <(String, String)>[
    ('word', 'Word'),
    ('reading', 'Reading'),
    ('pitch', 'Pitch Accent'),
    ('meaning', 'Meaning'),
    ('sentence', 'Sentence'),
    ('source', 'Source'),
    ('timestamp', 'Timestamp'),
    ('extra', 'Extra'),
    ('ai_translation', 'AI Translation'),
    ('audio', 'Audio'),
    ('image', 'Image'),
  ];

  late final Map<String, TextEditingController> _controllers = {
    for (final (String key, String header) in _fields)
      key: TextEditingController(
        text: widget.state.ankiMapping.fields[key] ?? header,
      ),
  };
  String _deck = '';
  String _noteType = '';

  AppState get state => widget.state;

  @override
  void initState() {
    super.initState();
    _deck = state.ankiMapping.deckName;
    _noteType = state.ankiMapping.noteType;
    if (state.ankiDecks.isEmpty) {
      state.refreshAnki();
    }
  }

  @override
  void dispose() {
    for (final TextEditingController controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    await state.saveAnkiMapping(
      AnkiMapping(
        deckName: _deck,
        noteType: _noteType,
        fields: <String, String>{
          for (final MapEntry<String, TextEditingController> entry
              in _controllers.entries)
            entry.key: entry.value.text.trim(),
        },
      ),
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Pemetaan field Anki disimpan.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final HiyoriTokens tokens = HiyoriTokens.of(context);
    final HiyoriPalette palette = tokens.palette;
    final List<String> deckNames = state.ankiDecks
        .map((AnkiCollectionEntry entry) => entry.name)
        .toList(growable: false);
    final List<String> modelNames = state.ankiModels
        .map((AnkiCollectionEntry entry) => entry.name)
        .toList(growable: false);
    return SectionCard(
      title: 'AnkiDroid',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              HiyoriStatusBadge(
                status: switch (state.ankiStatus) {
                  AnkiStatus.ready => HiyoriStatus.ready,
                  AnkiStatus.notInstalled => HiyoriStatus.offline,
                  AnkiStatus.permissionMissing => HiyoriStatus.pending,
                  AnkiStatus.error => HiyoriStatus.error,
                  AnkiStatus.unknown => HiyoriStatus.neutral,
                },
                label: state.ankiStatus.label,
              ),
              const Spacer(),
              IconButton(
                tooltip: 'Periksa AnkiDroid',
                onPressed: state.refreshAnki,
                icon: const Icon(Icons.refresh_rounded),
              ),
            ],
          ),
          if (state.ankiStatus == AnkiStatus.notInstalled)
            Padding(
              padding: const EdgeInsets.only(top: HiyoriSpace.xs),
              child: Text(
                'Pasang AnkiDroid dari Play Store untuk ekspor langsung. '
                'Tanpa AnkiDroid, Hiyori membagikan dek TSV lewat share sheet.',
                style: tokens.text.labelMedium,
              ),
            ),
          if (state.ankiStatus == AnkiStatus.permissionMissing)
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton.tonalIcon(
                key: const Key('anki-permission'),
                onPressed: state.requestAnkiPermission,
                icon: const Icon(Icons.verified_user_outlined),
                label: const Text('Izinkan akses AnkiDroid'),
              ),
            ),
          const SizedBox(height: HiyoriSpace.sm),
          SwitchListTile(
            key: const Key('anki-media-toggle'),
            contentPadding: EdgeInsets.zero,
            value: state.ankiMediaEnabled,
            title: const Text('Sertakan audio + frame saat mining'),
            subtitle: const Text(
              'Potongan audio cue (.m4a) dan tangkapan frame (.jpg) ikut dikirim ke AnkiDroid.',
            ),
            onChanged: (bool value) =>
                setState(() => state.ankiMediaEnabled = value),
          ),
          DropdownButtonFormField<String>(
            key: const Key('anki-deck-picker'),
            isExpanded: true,
            initialValue: deckNames.contains(_deck) ? _deck : null,
            decoration: const InputDecoration(labelText: 'Deck tujuan'),
            hint: Text(state.ankiStatus == AnkiStatus.ready
                ? 'Pilih deck'
                : 'Deck tersedia setelah AnkiDroid siap'),
            items: deckNames
                .map(
                  (String name) => DropdownMenuItem<String>(
                    value: name,
                    child: Text(name),
                  ),
                )
                .toList(),
            onChanged: (String? value) => setState(() => _deck = value ?? ''),
          ),
          const SizedBox(height: HiyoriSpace.sm),
          DropdownButtonFormField<String>(
            key: const Key('anki-note-type-picker'),
            isExpanded: true,
            initialValue: modelNames.contains(_noteType) ? _noteType : null,
            decoration: const InputDecoration(labelText: 'Tipe catatan'),
            hint: const Text('Pilih tipe catatan'),
            items: modelNames
                .map(
                  (String name) => DropdownMenuItem<String>(
                    value: name,
                    child: Text(name),
                  ),
                )
                .toList(),
            onChanged: (String? value) =>
                setState(() => _noteType = value ?? ''),
          ),
          const SizedBox(height: HiyoriSpace.sm),
          Text('Pemetaan field', style: tokens.text.titleSmall),
          const SizedBox(height: HiyoriSpace.xxs),
          Text(
            'Isi dengan nama field pada tipe catatan Anki. Kosongkan yang tidak '
            'dipakai.',
            style: tokens.text.labelMedium,
          ),
          for (final (String key, String header) in _fields)
            Padding(
              padding: const EdgeInsets.only(top: HiyoriSpace.xs),
              child: TextField(
                key: Key('anki-field-$key'),
                controller: _controllers[key],
                decoration: InputDecoration(
                  labelText: header,
                  isDense: true,
                ),
              ),
            ),
          const SizedBox(height: HiyoriSpace.sm),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              FilledButton.icon(
                key: const Key('anki-save-mapping'),
                onPressed: _save,
                icon: const Icon(Icons.save_outlined),
                label: const Text('Simpan pemetaan'),
              ),
              Text(
                '${state.vocabulary.length} kata siap',
                style: TextStyle(color: palette.textMuted),
              ),
            ],
          ),
        ],
      ),
    );
  }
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
  return candidate >= 0 && subtitleTime < cues[candidate].endMs
      ? candidate
      : -1;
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

