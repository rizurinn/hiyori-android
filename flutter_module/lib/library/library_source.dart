/// Library model for opened immersion media.
///
/// The native layer persists one entry per video the learner opened
/// (`MediaSourceStore` in `app/src/main/java/dev/rizurinn/hiyori/data`), and
/// sends them through the `bootstrap` and `refreshSources` payloads. This file
/// keeps the parsing and the search/filter rules free of widgets so they can be
/// unit tested on their own.
library;

/// Status buckets the library can be filtered by.
enum LibraryFilter { all, inProgress, completed, noSubtitle }

extension LibraryFilterLabel on LibraryFilter {
  String get label => switch (this) {
    LibraryFilter.all => 'Semua',
    LibraryFilter.inProgress => 'Berjalan',
    LibraryFilter.completed => 'Selesai',
    LibraryFilter.noSubtitle => 'Tanpa subtitle',
  };
}

/// What a saved entry needs before it can play again.
enum RelinkKind { video, subtitle }

/// Prompt shown when a saved media or subtitle grant is gone.
class RelinkPrompt {
  const RelinkPrompt({
    required this.source,
    required this.kind,
    required this.message,
  });

  final LibrarySource source;
  final RelinkKind kind;
  final String message;

  String get title => kind == RelinkKind.video
      ? 'Video tidak dapat dibaca'
      : 'Subtitle tidak dapat dibaca';

  String get actionLabel =>
      kind == RelinkKind.video ? 'Relink video' : 'Pilih subtitle';

  bool get isVideo => kind == RelinkKind.video;
}

class LibrarySource {
  const LibrarySource({
    required this.uri,
    required this.title,
    this.subtitleName,
    this.positionMs = 0,
    this.durationMs = 0,
    this.progress = 0,
    this.updatedAtMs = 0,
    this.folder = '',
  });

  final String uri;
  final String title;
  final String? subtitleName;
  final int positionMs;
  final int durationMs;

  /// Fraction of the video already watched, clamped to 0..1.
  final double progress;

  /// Milliseconds since epoch of the last time the item was opened or watched.
  final int updatedAtMs;

  /// Folder a media scan found the video in; empty for picked files.
  final String folder;

  bool get hasSubtitle {
    final name = subtitleName;
    if (name == null) return false;
    final trimmed = name.trim();
    // Persisted JSON nulls can surface as the literal string "null".
    return trimmed.isNotEmpty && trimmed.toLowerCase() != 'null';
  }

  bool get isCompleted => progress >= 0.98;

  bool get isInProgress => !isCompleted && positionMs > 0;

  String get kindLabel => hasSubtitle ? 'Video + subtitle' : 'Video';

  String get statusLabel {
    if (isCompleted) return 'Selesai';
    if (isInProgress) return 'Berjalan';
    return 'Baru';
  }

  String get progressLabel => '${(progress * 100).round()}%';

  String get subtitleLabel => hasSubtitle ? subtitleName!.trim() : 'Belum ada subtitle';

  /// Title shown in relink prompts; subtitle failures must not say 'null'.
  String get subtitleTitle => hasSubtitle ? subtitleName!.trim() : 'subtitle';

  /// Compact "3 hari lalu" style stamp; falls back to a date for old items.
  String updatedLabel(DateTime now) {
    if (updatedAtMs <= 0) return 'Belum pernah dibuka';
    final then = DateTime.fromMillisecondsSinceEpoch(updatedAtMs);
    final difference = now.difference(then);
    if (difference.isNegative || difference.inMinutes < 1) return 'Baru saja';
    if (difference.inMinutes < 60) return '${difference.inMinutes} menit lalu';
    if (difference.inHours < 24) return '${difference.inHours} jam lalu';
    if (difference.inDays < 7) return '${difference.inDays} hari lalu';
    final day = then.day.toString().padLeft(2, '0');
    final month = then.month.toString().padLeft(2, '0');
    return '$day/$month/${then.year}';
  }

  bool matches(String query) {
    final tokens = query
        .toLowerCase()
        .split(RegExp(r'\s+'))
        .where((token) => token.isNotEmpty);
    if (tokens.isEmpty) return true;
    final haystack = '${title.toLowerCase()} ${(subtitleName ?? '').toLowerCase()} ${folder.toLowerCase()} ${uri.toLowerCase()}';
    return tokens.every(haystack.contains);
  }

  bool matchesFilter(LibraryFilter filter) => switch (filter) {
    LibraryFilter.all => true,
    LibraryFilter.inProgress => isInProgress,
    LibraryFilter.completed => isCompleted,
    LibraryFilter.noSubtitle => !hasSubtitle,
  };

  static LibrarySource? fromMap(Map<Object?, Object?> map) {
    final uri = map['uri']?.toString().trim() ?? '';
    if (uri.isEmpty) return null;
    final durationMs = (map['durationMs'] as num?)?.toInt() ?? 0;
    final positionMs = (map['positionMs'] as num?)?.toInt() ?? 0;
    final reported = (map['progress'] as num?)?.toDouble() ?? 0;
    final derived = durationMs > 0
        ? (positionMs / durationMs).clamp(0.0, 1.0)
        : 0.0;
    final title = map['title']?.toString().trim() ?? '';
    final subtitleRaw = map['subtitleName']?.toString().trim() ?? '';
    final subtitleIsReal =
        subtitleRaw.isNotEmpty && subtitleRaw.toLowerCase() != 'null';
    return LibrarySource(
      uri: uri,
      title: title.isEmpty ? _fileName(uri) : title,
      subtitleName: subtitleIsReal ? subtitleRaw : null,
      positionMs: positionMs < 0 ? 0 : positionMs,
      durationMs: durationMs < 0 ? 0 : durationMs,
      progress: reported.clamp(0.0, 1.0) > 0 ? reported.clamp(0.0, 1.0) : derived,
      updatedAtMs: (map['updatedAt'] as num?)?.toInt() ?? 0,
      folder: map['folder']?.toString() ?? '',
    );
  }

  static List<LibrarySource> listFrom(Object? raw) {
    if (raw is! List) return const <LibrarySource>[];
    final items = <LibrarySource>[];
    for (final entry in raw) {
      if (entry is! Map) continue;
      final source = fromMap(entry);
      if (source != null) items.add(source);
    }
    return List<LibrarySource>.unmodifiable(items);
  }

  static List<LibrarySource> filter(
    List<LibrarySource> items, {
    String query = '',
    LibraryFilter filter = LibraryFilter.all,
  }) {
    final trimmed = query.trim();
    return items
        .where((item) => item.matchesFilter(filter) && item.matches(trimmed))
        .toList(growable: false);
  }

  static String _fileName(String uri) {
    final segment = uri.split('/').where((part) => part.isNotEmpty);
    return segment.isEmpty ? uri : segment.last;
  }
}
