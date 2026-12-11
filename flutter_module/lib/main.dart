import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'library/library_source.dart';
import 'theme/hiyori.dart';

void main() => runApp(const HiyoriApp());

@visibleForTesting
const hiyoriChannel = MethodChannel('dev.rizurinn.hiyori/app');
const hiyoriSystemChannel = MethodChannel('dev.rizurinn.hiyori/system');

const _inkRaised = Color(0xFF181D27);
const _plum = Color(0xFFB89AF7);
const _mint = Color(0xFF7EDFC4);
const _muted = Color(0xFFAFA9B8);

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

enum Destination { home, library, cards, settings }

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
    this.shortMeaning = '',
  });

  final String surface;
  final String reading;
  final String shortMeaning;

  factory WordToken.fromMap(Map<Object?, Object?> map) => WordToken(
    surface: map['surface']?.toString() ?? '',
    reading: map['reading']?.toString() ?? '',
    shortMeaning: map['shortMeaning']?.toString() ?? '',
  );
}

@immutable
class DictionaryEntry {
  const DictionaryEntry({
    required this.surface,
    this.reading = '',
    this.meanings = const [],
    this.tags = const [],
    this.note = '',
  });

  final String surface;
  final String reading;
  final List<String> meanings;
  final List<String> tags;
  final String note;

  factory DictionaryEntry.fromMap(Map<Object?, Object?> map) => DictionaryEntry(
    surface: map['surface']?.toString() ?? '',
    reading: map['reading']?.toString() ?? '',
    meanings: _stringList(map['meanings']),
    tags: _stringList(map['tags']),
    note: map['note']?.toString() ?? '',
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
  Destination destination = Destination.home;
  StudyLanguage language = StudyLanguage.japanese;
  List<SubtitleCue> cues = _demoJapaneseCues;
  List<MiningCard> cards = const [];
  bool pauseOnLookup = true;
  int subtitleOffsetMs = 0;
  double subtitleScale = 1;
  double subtitleBottomPadding = 0.08;
  double playbackSpeed = 1;
  double playerVolume = 1;
  int seekIntervalMs = 10000;
  bool fullscreenPlayer = false;
  int currentCueIndex = 0;
  String? mediaUri;
  int pendingResumeMs = 0;
  String? subtitleUri;
  String? subtitleName;
  String? subtitleMimeType;
  String? subtitleLanguage;
  void Function(int positionMs)? seekHandler;
  Future<void> Function()? fullscreenExitHandler;
  PlayerHandoff? _playerHandoff;
  String sourceTitle = 'Japanese Daily Scene';
  DictionaryEntry? selectedEntry;
  WordToken? selectedToken;
  String? errorMessage;
  String? notice;
  HiyoriThemeMode themeMode = HiyoriThemeMode.system;
  List<LibrarySource> sources = const <LibrarySource>[];
  String libraryQuery = '';
  LibraryFilter libraryFilter = LibraryFilter.all;
  bool _bootstrapped = false;

  bool get bootstrapped => _bootstrapped;

  List<LibrarySource> get libraryItems =>
      LibrarySource.filter(sources, query: libraryQuery, filter: libraryFilter);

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
    try {
      final result = await hiyoriChannel.invokeMapMethod<Object?, Object?>(
        'openSource',
        <String, Object?>{'uri': source.uri},
      );
      if (result == null) return;
      mediaUri = result['uri']?.toString();
      sourceTitle = result['title']?.toString() ?? source.title;
      final resumeMs = (result['resumeMs'] as num?)?.toInt() ?? 0;
      pendingResumeMs = resumeMs;
      notice = resumeMs > 0
          ? 'Video dimuat. Resume di ${formatTime(resumeMs)}.'
          : 'Video dimuat. Tambahkan subtitle SRT/VTT/ASS.';
      destination = Destination.home;
      await refreshSources();
    } on PlatformException catch (error) {
      errorMessage = error.message ?? 'Gagal membuka video.';
    }
    notifyListeners();
  }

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
  }

  Future<void> setFullscreenPlayer(bool enabled) async {
    if (fullscreenPlayer == enabled) return;
    fullscreenPlayer = enabled;
    notifyListeners();
    await hiyoriSystemChannel.invokeMethod<void>('setFullscreen', {
      'enabled': enabled,
    });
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
      final nativeCues = _mapList(map['sampleCues'])
          .map(SubtitleCue.fromMap)
          .where((cue) => cue.text.isNotEmpty)
          .toList();
      if (nativeCues.isNotEmpty) cues = nativeCues;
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
      if (result == null) return;
      mediaUri = result['uri']?.toString();
      sourceTitle = result['title']?.toString() ?? 'Local video';
      final resumeMs = (result['resumeMs'] as num?)?.toInt() ?? 0;
      pendingResumeMs = resumeMs;
      notice = resumeMs > 0
          ? 'Video dimuat. Resume di ${formatTime(resumeMs)}.'
          : 'Video dimuat. Tambahkan subtitle SRT/VTT/ASS.';
      destination = Destination.home;
    } on PlatformException catch (error) {
      errorMessage = error.message ?? 'Gagal membuka video.';
    }
    notifyListeners();
  }

  Future<void> openSubtitle() async {
    try {
      final result = await hiyoriChannel.invokeMapMethod<Object?, Object?>(
        'pickSubtitle',
        {'language': language.nativeCode},
      );
      if (result == null) return;
      subtitleUri = result['uri']?.toString();
      subtitleName = result['name']?.toString();
      subtitleMimeType = result['mimeType']?.toString();
      subtitleLanguage = result['language']?.toString();
      cues = _mapList(result['cues'])
          .map(SubtitleCue.fromMap)
          .where((cue) => cue.text.isNotEmpty)
          .toList(growable: false);
      currentCueIndex = cues.isEmpty ? -1 : 0;
      notice = '${cues.length} baris ${subtitleName ?? 'subtitle'} dimuat.';
    } on PlatformException catch (error) {
      errorMessage = error.message ?? 'Gagal membuka subtitle.';
    }
    notifyListeners();
  }

  Future<List<WordToken>> tokenize(String text) async {
    try {
      final result = await hiyoriChannel.invokeListMethod<Object?>('tokenize', {
        'text': text,
        'language': language.nativeCode,
      });
      return (result ?? const <Object?>[])
          .whereType<Map<Object?, Object?>>()
          .map(WordToken.fromMap)
          .where((token) => token.surface.isNotEmpty)
          .toList(growable: false);
    } on PlatformException catch (error) {
      errorMessage = error.message ?? 'Tokenisasi gagal.';
      notifyListeners();
      return text.characters
          .map((char) => WordToken(surface: char))
          .toList(growable: false);
    }
  }

  Future<void> lookup(WordToken token) async {
    try {
      final result = await hiyoriChannel.invokeMapMethod<Object?, Object?>(
        'lookup',
        {'surface': token.surface, 'language': language.nativeCode},
      );
      selectedToken = token;
      selectedEntry = result == null
          ? DictionaryEntry(
              surface: token.surface,
              reading: token.reading,
              meanings: const ['Belum ada di kamus offline.'],
            )
          : DictionaryEntry.fromMap(result);
    } on PlatformException catch (error) {
      errorMessage = error.message ?? 'Lookup gagal.';
    }
    notifyListeners();
  }

  Future<void> saveSelectedCard() async {
    final entry = selectedEntry;
    final cue = currentCue;
    if (entry == null || cue == null) return;
    final card = MiningCard(
      expression: entry.surface,
      reading: entry.reading,
      meaning: entry.meanings.join('; '),
      sentence: cue.text,
      language: language,
      sourceTitle: sourceTitle,
      timestampMs: cue.startMs,
    );
    try {
      final result = await hiyoriChannel.invokeMapMethod<Object?, Object?>(
        'saveCard',
        card.toMap(),
      );
      cards = _mapList(result?['cards'])
          .map(MiningCard.fromMap)
          .toList(growable: false);
      selectedEntry = null;
      selectedToken = null;
      notice = 'Kartu ${card.expression} disimpan.';
    } on PlatformException catch (error) {
      errorMessage = error.message ?? 'Gagal menyimpan kartu.';
    }
    notifyListeners();
  }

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

  void seekToCue(SubtitleCue cue) {
    currentCueIndex = cues.indexOf(cue);
    seekHandler?.call((cue.startMs + subtitleOffsetMs).clamp(0, 1 << 53));
    notifyListeners();
  }

  Future<void> setLanguage(StudyLanguage next) async {
    language = next;
    currentCueIndex = 0;
    if (subtitleUri == null) {
      cues = next == StudyLanguage.japanese
          ? _demoJapaneseCues
          : _demoMandarinCues;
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
    if (index != currentCueIndex) {
      currentCueIndex = index;
      notifyListeners();
    }
  }

  void seekCue(int index, HiyoriPlayerController controller) {
    if (cues.isEmpty) return;
    final safe = index.clamp(0, cues.length - 1);
    currentCueIndex = safe;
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
    selectedEntry = null;
    selectedToken = null;
    notifyListeners();
  }

  void consumeMessages() {
    errorMessage = null;
    notice = null;
  }
}

class HiyoriPlayerController {
  HiyoriPlayerController(int id)
    : _channel = MethodChannel('dev.rizurinn.hiyori/player/$id');

  final MethodChannel _channel;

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
      _channel.invokeMethod<void>('setSpeed', {'speed': speed});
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
      Destination.home => HomePage(state: widget.state),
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
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home),
            label: 'Home',
          ),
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

class HomePage extends StatelessWidget {
  const HomePage({super.key, required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
      children: [
        const PageHeader(eyebrow: '日和 · IMMERSION', title: 'Hiyori'),
        const SizedBox(height: 18),
        HeroPanel(state: state),
        if (state.lastOpened case final LibrarySource last) ...[
          const SizedBox(height: HiyoriSpace.md),
          SectionCard(
            title: 'Lanjutkan',
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.play_circle_outline_rounded, size: 28),
              title: Text(
                last.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: Text(
                last.durationMs > 0
                    ? '${formatTime(last.positionMs)} / ${formatTime(last.durationMs)} · ${last.subtitleLabel}'
                    : last.subtitleLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: FilledButton.tonal(
                onPressed: () => state.openSource(last),
                child: const Text('Lanjut'),
              ),
            ),
          ),
        ],
        const SizedBox(height: 18),
        LanguageSelector(state: state),
        const SizedBox(height: 18),
        PlayerCard(state: state),
        const SizedBox(height: 18),
        CueTools(state: state),
      ],
    );
  }
}

class HeroPanel extends StatelessWidget {
  const HeroPanel({super.key, required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    final HiyoriTokens tokens = HiyoriTokens.of(context);
    final HiyoriPalette palette = tokens.palette;
    final bool isDark = palette.brightness == Brightness.dark;
    return AnimatedContainer(
      duration: HiyoriMotion.respect(context, HiyoriMotion.layout),
      curve: HiyoriMotion.enter,
      padding: const EdgeInsets.all(HiyoriSpace.lg),
      decoration: BoxDecoration(
        borderRadius: HiyoriRadius.sheetTop,
        border: Border.all(color: palette.border),
        boxShadow: palette.shellShadow,
        gradient: LinearGradient(
          colors: isDark
              ? <Color>[
                  palette.surfaceOverlay,
                  Color.alphaBlend(
                    palette.accent.withValues(alpha: 0.16),
                    palette.surfaceOverlay,
                  ),
                  Color.alphaBlend(
                    palette.accentWarm.withValues(alpha: 0.12),
                    palette.surfaceOverlay,
                  ),
                ]
              : <Color>[palette.surface, palette.accentSoft],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Android immersion player',
            style: (tokens.text.labelLarge ?? const TextStyle()).copyWith(
              color: isDark ? palette.textOnAccent : palette.accent,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: HiyoriSpace.xs),
          Text(
            'Tonton, cari kata, lalu mining tanpa meninggalkan video.',
            style: tokens.text.headlineSmall?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: HiyoriSpace.xs),
          Text(
            'Buka video lokal, muat subtitle, tap kata Jepang atau Mandarin, lalu simpan kartu tanpa keluar dari player.',
            style: tokens.text.bodyMedium?.copyWith(
              color: palette.textSecondary,
            ),
          ),
          const SizedBox(height: HiyoriSpace.md),
          Wrap(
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
          ),
        ],
      ),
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
  const PlayerCard({super.key, required this.state, this.fullscreen = false});

  final AppState state;
  final bool fullscreen;

  @override
  State<PlayerCard> createState() => _PlayerCardState();
}

class _PlayerCardState extends State<PlayerCard> {
  HiyoriPlayerController? controller;
  Timer? poller;
  PlayerSnapshot snapshot = const PlayerSnapshot();
  String? lastUri;
  String? lastSubtitleUri;
  bool controlsVisible = true;
  bool _subtitleRendererExternal = true;
  bool _controlsLocked = false;
  bool _repeatSeekInFlight = false;
  int? _repeatStartMs;
  int? _repeatEndMs;
  PlayerHandoff? _pendingHandoff;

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
    if (widget.fullscreen) widget.state.fullscreenExitHandler = null;
    widget.state.seekHandler = null;
    if (snapshot.positionMs > 0) {
      unawaited(widget.state.persistPlaybackPosition(snapshot.positionMs));
    }
    super.dispose();
  }

  Future<void> _attachController(int id) async {
    final active = HiyoriPlayerController(id);
    controller = active;
    widget.state.seekHandler = active.seekTo;
    await activeApplyStoredPreferences();
    await active.setSubtitleViewEnabled(false);
    await _loadMediaIfNeeded();
    await _loadSubtitleIfNeeded();
    await _restorePlayerHandoff(active);
    poller?.cancel();
    poller = Timer.periodic(const Duration(milliseconds: 350), (_) => _poll());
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
    final active = controller;
    if (active == null) return;
    await active.setSpeed(speed);
    await widget.state.setPlayerPreferences(speed: speed);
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

  Future<void> _poll() async {
    final active = controller;
    if (active == null) return;
    try {
      final next = await active.getState();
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
      setState(() => snapshot = next);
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
      setState(() {
        _controlsLocked = false;
        controlsVisible = true;
      });
      widget.state.showNotice('Kontrol player dibuka.');
      return;
    }
    await _toggleFullscreen();
  }

  void _toggleControlsLock() {
    if (!widget.fullscreen) return;
    setState(() {
      _controlsLocked = !_controlsLocked;
      controlsVisible = !_controlsLocked;
    });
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
  }

  Future<void> _showSpeedSheet() async {
    final active = controller;
    if (active == null) return;
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: _inkRaised,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [0.5, 0.75, 1.0, 1.25, 1.5, 2.0]
                .map(
                  (speed) => ChoiceChip(
                    selected: (snapshot.speed - speed).abs() < 0.01,
                    label: Text('${speed}x'),
                    onSelected: (_) async {
                      await _setSpeed(speed);
                      if (context.mounted) Navigator.pop(context);
                    },
                  ),
                )
                .toList(),
          ),
        ),
      ),
    );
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

  @override
  Widget build(BuildContext context) {
    final uri = widget.state.mediaUri;
    final activeCue = widget.state.currentCue;
    final activeController = controller;
    unawaited(_loadMediaIfNeeded());
    unawaited(_loadSubtitleIfNeeded());

    final playerSurface = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _controlsLocked
          ? null
          : () => setState(() => controlsVisible = !controlsVisible),
      onDoubleTapDown: _controlsLocked
          ? null
          : (details) {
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
              AndroidView(
                viewType: 'dev.rizurinn.hiyori/player',
                onPlatformViewCreated: _attachController,
                creationParams: {'uri': uri},
                creationParamsCodec: const StandardMessageCodec(),
              ),
            if (controlsVisible && uri != null)
              Positioned.fill(
                child: IgnorePointer(child: Container(color: Colors.black26)),
              ),
            if (controlsVisible && uri != null)
              Center(
                child: IconButton.filled(
                  tooltip: snapshot.isPlaying ? 'Pause' : 'Play',
                  iconSize: 38,
                  onPressed: () => activeController?.togglePlayPause(),
                  icon: Icon(
                    snapshot.isPlaying ? Icons.pause : Icons.play_arrow,
                  ),
                ),
              ),
            if (_subtitleRendererExternal && activeCue != null)
              Positioned(
                left: 14,
                right: 14,
                bottom:
                    constraints.maxHeight * widget.state.subtitleBottomPadding,
                child: IgnorePointer(
                  child: Text(
                    activeCue.text,
                    textAlign: TextAlign.center,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 20 * widget.state.subtitleScale,
                      fontWeight: FontWeight.w700,
                      shadows: const [
                        Shadow(color: Colors.black, blurRadius: 6),
                        Shadow(color: Colors.black, offset: Offset(1, 1)),
                      ],
                    ),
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

    final playerAndControls = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.fullscreen) Expanded(child: playerSurface),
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
          Row(
            children: [
              Text(
                formatTime(snapshot.positionMs),
                style: const TextStyle(color: _muted),
              ),
              Expanded(
                child: Slider(
                  value: snapshot.durationMs <= 0
                      ? 0
                      : snapshot.positionMs
                            .clamp(0, snapshot.durationMs)
                            .toDouble(),
                  max: snapshot.durationMs <= 0
                      ? 1
                      : snapshot.durationMs.toDouble(),
                  onChanged: activeController == null
                      ? null
                      : (value) => activeController.seekTo(value.toInt()),
                ),
              ),
              Text(
                formatTime(snapshot.durationMs),
                style: const TextStyle(color: _muted),
              ),
            ],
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
                tooltip: snapshot.isPlaying ? 'Pause' : 'Play',
                onPressed: activeController?.togglePlayPause,
                icon: Icon(snapshot.isPlaying ? Icons.pause : Icons.play_arrow),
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
                TextButton(
                  onPressed: activeController == null ? null : _showSpeedSheet,
                  child: Text(
                    '${snapshot.speed.toStringAsFixed(snapshot.speed % 1 == 0 ? 0 : 2)}x',
                  ),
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
              pausePlayer: () => controller?.pause(),
            ),
        ],
      ],
    );

    if (widget.fullscreen) {
      return SizedBox(
        height: MediaQuery.sizeOf(context).height,
        child: ColoredBox(
          color: Colors.black,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: playerAndControls,
          ),
        ),
      );
    }
    return SectionCard(
      title: widget.state.sourceTitle,
      child: playerAndControls,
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
  final Future<void>? Function() pausePlayer;

  @override
  State<SubtitleTokens> createState() => _SubtitleTokensState();
}

class _SubtitleTokensState extends State<SubtitleTokens> {
  late Future<List<WordToken>> tokens = widget.state.tokenize(widget.cue.text);

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<WordToken>>(
      future: tokens,
      builder: (context, snapshot) {
        final items = snapshot.data ?? const <WordToken>[];
        if (items.isEmpty) {
          return Text(
            widget.cue.text,
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
          );
        }
        return Wrap(
          spacing: 8,
          runSpacing: 8,
          children: items
              .map(
                (token) => ActionChip(
                  label: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        token.surface,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (token.reading.isNotEmpty)
                        Text(
                          token.reading,
                          style: const TextStyle(fontSize: 11, color: _muted),
                        ),
                    ],
                  ),
                  onPressed: () async {
                    if (widget.state.pauseOnLookup) await widget.pausePlayer();
                    await widget.state.lookup(token);
                    if (!context.mounted) return;
                    await showModalBottomSheet<void>(
                      context: context,
                      backgroundColor: _inkRaised,
                      showDragHandle: true,
                      builder: (_) => DictionarySheet(state: widget.state),
                    );
                    widget.state.closeDictionary();
                  },
                ),
              )
              .toList(),
        );
      },
    );
  }
}

class DictionarySheet extends StatelessWidget {
  const DictionarySheet({super.key, required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    final entry = state.selectedEntry;
    if (entry == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            entry.surface,
            style: Theme.of(context).textTheme.headlineMedium
                ?.copyWith(fontWeight: FontWeight.w800),
          ),
          if (entry.reading.isNotEmpty)
            Text(
              entry.reading,
              style: const TextStyle(color: _plum, fontSize: 18),
            ),
          const SizedBox(height: 10),
          ...entry.meanings.map(
            (meaning) =>
                Text('• $meaning', style: const TextStyle(fontSize: 16)),
          ),
          if (entry.tags.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              children: entry.tags
                  .map((tag) => Chip(label: Text(tag)))
                  .toList(),
            ),
          ],
          if (state.currentCue != null) ...[
            const SizedBox(height: 12),
            Text(state.currentCue!.text, style: const TextStyle(color: _muted)),
          ],
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: state.saveSelectedCard,
                  icon: const Icon(Icons.add),
                  label: const Text('Save card'),
                ),
              ),
              const SizedBox(width: 10),
              IconButton.filledTonal(
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close),
              ),
            ],
          ),
        ],
      ),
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

  @override
  void dispose() {
    searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final query = searchController.text.trim().toLowerCase();
    final indexed = widget.state.cues.indexed.where(
      (entry) => query.isEmpty || entry.$2.text.toLowerCase().contains(query),
    );
    return SectionCard(
      title: 'Transcript · ${widget.state.cues.length} cues',
      child: Column(
        children: [
          Row(
            children: [
              Text(
                'Offset ${widget.state.subtitleOffsetMs >= 0 ? '+' : ''}${widget.state.subtitleOffsetMs}ms',
              ),
              const Spacer(),
              OutlinedButton(
                onPressed: () => widget.state.adjustOffset(-250),
                child: const Text('-250ms'),
              ),
              const SizedBox(width: 8),
              OutlinedButton(
                onPressed: () => widget.state.adjustOffset(250),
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
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 360),
            child: ListView.builder(
              shrinkWrap: true,
              itemCount: indexed.length,
              itemBuilder: (context, visibleIndex) {
                final entry = indexed.elementAt(visibleIndex);
                final index = entry.$1;
                final cue = entry.$2;
                return ListTile(
                  dense: true,
                  selected: widget.state.currentCueIndex == index,
                  leading: Text(formatTime(cue.startMs)),
                  title: Text(cue.text),
                  trailing: const Icon(Icons.play_arrow, size: 18),
                  onTap: () => widget.state.seekToCue(cue),
                );
              },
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
        const PageHeader(eyebrow: 'Library', title: 'Media tersimpan'),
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
                    onPressed: () => state.openSubtitleSearch('nekomoe'),
                    child: const Text('Nekomoe JPSC'),
                  ),
                  OutlinedButton(
                    onPressed: () => state.openSubtitleSearch('jimaku'),
                    child: const Text('Jimaku'),
                  ),
                  OutlinedButton(
                    onPressed: () => state.openSubtitleSearch('kitsunekko'),
                    child: const Text('Kitsunekko'),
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
  });

  final LibrarySource source;
  final DateTime now;
  final VoidCallback onOpen;
  final VoidCallback onRemove;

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

class CardsPage extends StatelessWidget {
  const CardsPage({super.key, required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const PageHeader(eyebrow: 'Mining', title: 'Saved cards'),
        const SizedBox(height: 18),
        SectionCard(
          title: 'Portable deck',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${state.cards.length} kartu tersimpan secara lokal.',
                style: const TextStyle(color: _muted),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.tonalIcon(
                    onPressed: state.importCards,
                    icon: const Icon(Icons.file_upload_outlined),
                    label: const Text('Import'),
                  ),
                  OutlinedButton.icon(
                    onPressed: state.exportCardsJson,
                    icon: const Icon(Icons.data_object),
                    label: const Text('Export JSON'),
                  ),
                  OutlinedButton.icon(
                    onPressed: state.exportCardsCsv,
                    icon: const Icon(Icons.table_view_outlined),
                    label: const Text('Export CSV'),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (state.cards.isEmpty)
          const SectionCard(
            title: 'No cards yet',
            child: Text(
              'Tap a subtitle token and save it here.',
              style: TextStyle(color: _muted),
            ),
          )
        else
          ...state.cards.map(
            (card) => Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: SectionCard(
                title: card.expression,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (card.reading.isNotEmpty)
                      Text(card.reading, style: const TextStyle(color: _plum)),
                    Text(card.meaning),
                    const SizedBox(height: 8),
                    Text(card.sentence, style: const TextStyle(color: _muted)),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Text(
                          '${card.language.nativeLabel} · ${formatTime(card.timestampMs)}',
                          style: const TextStyle(color: _muted),
                        ),
                        const Spacer(),
                        TextButton.icon(
                          onPressed: () => state.shareCard(card),
                          icon: const Icon(Icons.share),
                          label: const Text('Share'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key, required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const PageHeader(eyebrow: 'Settings', title: 'Hybrid controls'),
        const SizedBox(height: 18),
        SectionCard(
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
                'Pilihan tema berlaku untuk sesi ini; pengaturan tema tersimpan '
                'ikut pindah ke store pengaturan di Milestone 4.',
                style: HiyoriTokens.of(context).text.labelMedium,
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        SectionCard(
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
        ),
        const SizedBox(height: 12),
        SectionCard(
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
        ),
        const SizedBox(height: 12),
        SectionCard(
          title: 'Player gestures',
          child: Text(
            'Ketuk video untuk menampilkan kontrol. Ketuk dua kali sisi kiri/kanan untuk mundur atau maju ${state.seekIntervalMs ~/ 1000} detik. Fullscreen mengunci tampilan landscape sampai ditutup.',
            style: const TextStyle(color: _muted),
          ),
        ),
        const SizedBox(height: 12),
        const SectionCard(
          title: 'Local-first alpha',
          child: Text(
            'Video, subtitle, kartu, dan progress diproses di perangkat. Pencarian subtitle hanya membuka situs pilihan di browser, tanpa mengunduh atau mendistribusikan ulang berkas.',
            style: TextStyle(color: _muted),
          ),
        ),
      ],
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

List<String> _stringList(Object? value) => value is List
    ? value.map((item) => item.toString()).toList(growable: false)
    : const [];
List<Map<Object?, Object?>> _mapList(Object? value) => value is List
    ? value.whereType<Map<Object?, Object?>>().toList(growable: false)
    : const [];

const _demoJapaneseCues = [
  SubtitleCue(index: 1, startMs: 0, endMs: 2600, text: '今日の天気はいいですね。'),
  SubtitleCue(index: 2, startMs: 2700, endMs: 5500, text: '一緒に日本語を勉強しましょう。'),
  SubtitleCue(index: 3, startMs: 5600, endMs: 8800, text: '字幕をタップして言葉を調べます。'),
];

const _demoMandarinCues = [
  SubtitleCue(index: 1, startMs: 0, endMs: 2400, text: '今天天气很好。'),
  SubtitleCue(index: 2, startMs: 2500, endMs: 5300, text: '我们一起学习中文。'),
  SubtitleCue(index: 3, startMs: 5400, endMs: 8700, text: '点击字幕里的词语查看意思。'),
];
