/// Payload models for the offline dictionary, mirroring the Kotlin bridge.
library;

/// One dictionary's contribution to a looked-up word.
class LookupEntry {
  const LookupEntry({
    required this.dictionary,
    this.tags = const <String>[],
    this.meanings = const <String>[],
  });

  final String dictionary;
  final List<String> tags;
  final List<String> meanings;

  factory LookupEntry.fromMap(Map<Object?, Object?> map) => LookupEntry(
    dictionary: map['dictionary']?.toString() ?? 'Dictionary',
    tags: _strings(map['tags']),
    meanings: _strings(map['meanings']),
  );
}

/// Full result for a tapped token: reading, pitch contour, POS and definitions.
class LookupResult {
  const LookupResult({
    required this.surface,
    this.reading = '',
    this.baseForm = '',
    this.partOfSpeech = 'other',
    this.pitchAccent = const <int>[],
    this.frequencyRank = 999999,
    this.entries = const <LookupEntry>[],
  });

  final String surface;
  final String reading;
  final String baseForm;
  final String partOfSpeech;
  final List<int> pitchAccent;
  final int frequencyRank;
  final List<LookupEntry> entries;

  bool get isEmpty => entries.isEmpty || entries.every((entry) => entry.meanings.isEmpty);

  factory LookupResult.fromMap(Map<Object?, Object?> map) => LookupResult(
    surface: map['surface']?.toString() ?? '',
    reading: map['reading']?.toString() ?? '',
    baseForm: map['baseForm']?.toString() ?? '',
    partOfSpeech: map['partOfSpeech']?.toString() ?? 'other',
    pitchAccent: _ints(map['pitchAccent']),
    frequencyRank: (map['frequencyRank'] as num?)?.toInt() ?? 999999,
    entries: (map['entries'] as List<Object?>? ?? const <Object?>[])
        .whereType<Map<Object?, Object?>>()
        .map(LookupEntry.fromMap)
        .toList(growable: false),
  );
}

/// One installed dictionary, as the settings screen lists it.
class DictionaryInfo {
  const DictionaryInfo({
    required this.id,
    required this.title,
    this.revision = '',
    this.priority = 0,
    this.enabled = true,
    this.termCount = 0,
  });

  final int id;
  final String title;
  final String revision;
  final int priority;
  final bool enabled;
  final int termCount;

  factory DictionaryInfo.fromMap(Map<Object?, Object?> map) => DictionaryInfo(
    id: (map['id'] as num?)?.toInt() ?? 0,
    title: map['title']?.toString() ?? 'Dictionary',
    revision: map['revision']?.toString() ?? '',
    priority: (map['priority'] as num?)?.toInt() ?? 0,
    enabled: map['enabled'] as bool? ?? true,
    termCount: (map['termCount'] as num?)?.toInt() ?? 0,
  );

  DictionaryInfo copyWith({bool? enabled}) => DictionaryInfo(
    id: id,
    title: title,
    revision: revision,
    priority: priority,
    enabled: enabled ?? this.enabled,
    termCount: termCount,
  );
}

List<String> _strings(Object? value) => (value as List<Object?>? ?? const <Object?>[])
    .whereType<Object>()
    .map((item) => item.toString())
    .where((item) => item.isNotEmpty)
    .toList(growable: false);

List<int> _ints(Object? value) => (value as List<Object?>? ?? const <Object?>[])
    .whereType<num>()
    .map((item) => item.toInt())
    .toList(growable: false);
