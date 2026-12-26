/// Vocabulary mining, dictionary manager and Anki export models.
///
/// Every class here mirrors a payload produced by `HiyoriNativeBridge`
/// (`VocabularyCodec`, `DictionaryInfo`, `ankiPayload`, `ankiExport`), so the
/// UI never invents a field the native store does not persist.
library;

import 'dart:convert';

/// Learning state of a mined word, matching `LearningState` in Kotlin.
enum LearningState {
  fresh(0, 'Baru'),
  learning(1, 'Belajar'),
  known(2, 'Hafal');

  const LearningState(this.value, this.label);

  final int value;
  final String label;

  static LearningState fromValue(Object? value) {
    final int raw = (value as num?)?.toInt() ?? 0;
    return LearningState.values.firstWhere(
      (LearningState state) => state.value == raw,
      orElse: () => LearningState.fresh,
    );
  }

  LearningState get next => switch (this) {
    LearningState.fresh => LearningState.learning,
    LearningState.learning => LearningState.known,
    LearningState.known => LearningState.fresh,
  };
}

/// One saved word with the sentence and media position it came from.
class VocabularyEntry {
  const VocabularyEntry({
    this.id = 0,
    required this.expression,
    this.reading = '',
    this.pitchAccent = const <int>[],
    this.meaning = '',
    this.sentence = '',
    this.sourceTitle = '',
    this.startMs = 0,
    this.endMs = 0,
    this.language = 'japanese',
    this.learningState = LearningState.fresh,
    this.createdAt = 0,
    this.updatedAt = 0,
    this.aiTranslation = '',
  });

  final int id;
  final String expression;
  final String reading;
  final List<int> pitchAccent;
  final String meaning;
  final String sentence;
  final String sourceTitle;
  final int startMs;
  final int endMs;
  final String language;
  final LearningState learningState;
  final int createdAt;
  final int updatedAt;

  /// Optional cached AI contextual translation attached at mining time.
  final String aiTranslation;

  bool get hasTimestamp => endMs > startMs;

  factory VocabularyEntry.fromMap(Map<Object?, Object?> map) => VocabularyEntry(
    id: (map['id'] as num?)?.toInt() ?? 0,
    expression: map['expression']?.toString() ?? '',
    reading: map['reading']?.toString() ?? '',
    pitchAccent: _ints(map['pitchAccent']),
    meaning: map['meaning']?.toString() ?? '',
    sentence: map['sentence']?.toString() ?? '',
    sourceTitle: map['sourceTitle']?.toString() ?? '',
    startMs: (map['startMs'] as num?)?.toInt() ?? 0,
    endMs: (map['endMs'] as num?)?.toInt() ?? 0,
    language: map['language']?.toString() ?? 'japanese',
    learningState: LearningState.fromValue(map['learningState']),
    createdAt: (map['createdAt'] as num?)?.toInt() ?? 0,
    updatedAt: (map['updatedAt'] as num?)?.toInt() ?? 0,
    aiTranslation: map['aiTranslation']?.toString() ?? '',
  );

  /// Payload accepted by `saveCard`: an id above zero updates in place.
  Map<String, Object?> toMap() => <String, Object?>{
    'id': id,
    'expression': expression,
    'reading': reading,
    'pitchAccent': pitchAccent,
    'meaning': meaning,
    'sentence': sentence,
    'sourceTitle': sourceTitle,
    'startMs': startMs,
    'endMs': endMs,
    'language': language,
    'learningState': learningState.value,
    'aiTranslation': aiTranslation,
  };

  VocabularyEntry copyWith({
    String? expression,
    String? reading,
    String? meaning,
    String? sentence,
    LearningState? learningState,
  }) => VocabularyEntry(
    id: id,
    expression: expression ?? this.expression,
    reading: reading ?? this.reading,
    pitchAccent: pitchAccent,
    meaning: meaning ?? this.meaning,
    sentence: sentence ?? this.sentence,
    sourceTitle: sourceTitle,
    startMs: startMs,
    endMs: endMs,
    language: language,
    learningState: learningState ?? this.learningState,
    createdAt: createdAt,
    updatedAt: updatedAt,
    aiTranslation: aiTranslation,
  );
}

/// Filter chips on the Saved Vocabulary screen.
enum VocabularyFilter {
  all('Semua'),
  fresh('Baru'),
  learning('Belajar'),
  known('Hafal');

  const VocabularyFilter(this.label);

  final String label;

  bool matches(VocabularyEntry entry) => switch (this) {
    VocabularyFilter.all => true,
    VocabularyFilter.fresh => entry.learningState == LearningState.fresh,
    VocabularyFilter.learning => entry.learningState == LearningState.learning,
    VocabularyFilter.known => entry.learningState == LearningState.known,
  };
}

/// Search across word, reading, meaning and source sentence, then by state.
List<VocabularyEntry> filterVocabulary(
  List<VocabularyEntry> entries, {
  String query = '',
  VocabularyFilter filter = VocabularyFilter.all,
}) {
  final String needle = query.trim().toLowerCase();
  return entries
      .where(filter.matches)
      .where(
        (VocabularyEntry entry) =>
            needle.isEmpty ||
            entry.expression.toLowerCase().contains(needle) ||
            entry.reading.toLowerCase().contains(needle) ||
            entry.meaning.toLowerCase().contains(needle) ||
            entry.sentence.toLowerCase().contains(needle),
      )
      .toList(growable: false);
}

/// One deck or note type AnkiDroid reports.
class AnkiCollectionEntry {
  const AnkiCollectionEntry({required this.id, required this.name});

  final int id;
  final String name;

  factory AnkiCollectionEntry.fromMap(Map<Object?, Object?> map) =>
      AnkiCollectionEntry(
        id: (map['id'] as num?)?.toInt() ?? 0,
        name: map['name']?.toString() ?? '',
      );

  static List<AnkiCollectionEntry> listFrom(Object? value) =>
      (value as List<Object?>? ?? const <Object?>[])
          .whereType<Map<Object?, Object?>>()
          .map(AnkiCollectionEntry.fromMap)
          .where((AnkiCollectionEntry entry) => entry.name.isNotEmpty)
          .toList(growable: false);
}

/// AnkiDroid availability, as `ankiStatusName()` reports it.
enum AnkiStatus {
  ready('Siap'),
  notInstalled('AnkiDroid belum terpasang'),
  permissionMissing('Izin AnkiDroid belum diberikan'),
  error('AnkiDroid bermasalah'),
  unknown('Memeriksa AnkiDroid');

  const AnkiStatus(this.label);

  final String label;

  static AnkiStatus fromName(String? name) => switch (name) {
    'ready' => AnkiStatus.ready,
    'notInstalled' => AnkiStatus.notInstalled,
    'permissionMissing' => AnkiStatus.permissionMissing,
    'error' => AnkiStatus.error,
    _ => AnkiStatus.unknown,
  };
}

/// Deck, note type and per-field header names for AnkiDroid export.
class AnkiMapping {
  const AnkiMapping({
    this.deckName = '',
    this.noteType = '',
    this.fields = const <String, String>{},
  });

  final String deckName;
  final String noteType;

  /// Field key (`word`, `reading`, ...) to the note type's field name.
  final Map<String, String> fields;

  static const AnkiMapping defaults = AnkiMapping();

  factory AnkiMapping.fromJson(String? raw) {
    if (raw == null || raw.trim().isEmpty) return defaults;
    try {
      final Object? decoded = jsonDecode(raw);
      if (decoded is! Map<String, Object?>) return defaults;
      final Object? fields = decoded['fields'];
      return AnkiMapping(
        deckName: decoded['deckName']?.toString() ?? '',
        noteType: decoded['noteType']?.toString() ?? '',
        fields: fields is Map<String, Object?>
            ? fields.map(
                (String key, Object? value) =>
                    MapEntry<String, String>(key, value?.toString() ?? ''),
              )
            : const <String, String>{},
      );
    } on FormatException {
      return defaults;
    }
  }

  String toJson() => jsonEncode(<String, Object?>{
    'deckName': deckName,
    'noteType': noteType,
    'fields': fields,
  });

  AnkiMapping copyWith({
    String? deckName,
    String? noteType,
    Map<String, String>? fields,
  }) => AnkiMapping(
    deckName: deckName ?? this.deckName,
    noteType: noteType ?? this.noteType,
    fields: fields ?? this.fields,
  );
}

/// Result of `ankiExport`.
class AnkiExportResult {
  const AnkiExportResult({
    required this.status,
    this.exported = 0,
    this.completed = 0,
    this.skipped = 0,
    this.bare = 0,
    this.total = 0,
    this.deck = '',
    this.error = '',
  });

  final String status;
  final int exported;

  /// Cards the collection already had, which now received their audio and picture.
  final int completed;

  /// Cards the collection already had.
  final int skipped;

  /// New cards without audio and picture because the video was not found.
  final int bare;
  final int total;
  final String deck;
  final String error;

  factory AnkiExportResult.fromMap(Map<Object?, Object?> map) => AnkiExportResult(
    status: map['status']?.toString() ?? 'unknown',
    exported: (map['exported'] as num?)?.toInt() ?? 0,
    completed: (map['completed'] as num?)?.toInt() ?? 0,
    skipped: (map['skipped'] as num?)?.toInt() ?? 0,
    bare: (map['bare'] as num?)?.toInt() ?? 0,
    total: (map['total'] as num?)?.toInt() ?? 0,
    deck: map['deckName']?.toString() ?? '',
    error: map['error']?.toString() ?? '',
  );

  String get message => switch (AnkiStatus.fromName(status)) {
    AnkiStatus.ready => [
      if (exported > 0 || completed + skipped == 0)
        '$exported kartu masuk ke deck $deck',
      if (completed > 0) '$completed kartu dilengkapi audio dan gambar',
      if (skipped > 0) '$skipped kartu sudah ada di Anki',
      if (bare > 0) '$bare tanpa audio dan gambar (video tidak terbaca)',
    ].join(', '),
    AnkiStatus.notInstalled =>
      'AnkiDroid belum terpasang. $total kata dibagikan sebagai CSV.',
    AnkiStatus.permissionMissing =>
      'Izin AnkiDroid belum diberikan. Aktifkan di Pengaturan Android › Aplikasi › Hiyori › Izin.',
    _ =>
      '$exported dari $total kartu terkirim. AnkiDroid: $error. '
          'Buka AnkiDroid sekali, lalu coba lagi.',
  };
}

/// Progress event emitted while installing or importing a dictionary.
class DictionaryImportProgress {
  const DictionaryImportProgress({
    required this.operation,
    required this.fraction,
  });

  final String operation;
  final double fraction;

  factory DictionaryImportProgress.fromMap(Map<Object?, Object?> map) =>
      DictionaryImportProgress(
        operation: map['operation']?.toString() ?? 'install',
        fraction: ((map['fraction'] as num?)?.toDouble() ?? 0)
            .clamp(0, 1)
            .toDouble(),
      );
}

List<int> _ints(Object? value) => (value as List<Object?>? ?? const <Object?>[])
    .whereType<num>()
    .map((num item) => item.toInt())
    .toList(growable: false);
