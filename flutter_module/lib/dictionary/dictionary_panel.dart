import 'package:material_ui/material_ui.dart';

import '../reader/dictionary_sheet_host.dart';
import '../reader/pitch_accent.dart';
import '../reader/ruby_text.dart';
import '../theme/hiyori.dart';
import 'dictionary_models.dart';

/// The body of the anchored dictionary sheet.
///
/// It is a plain scrollable column, not a modal: the player mounts it inside a
/// [DraggableScrollableSheet] above the subtitle viewport, so the video keeps
/// playing and the tapped line stays visible. Tapping another word swaps
/// [result] in place; nothing closes and reopens.
class DictionaryPanel extends StatelessWidget {
  const DictionaryPanel({
    super.key,
    required this.result,
    this.loading = false,
    this.error,
    this.onMine,
    this.onDownloadDictionary,
    this.downloadProgress,
    this.onClose,
    this.showFurigana = true,
    this.known = false,
    this.showPitch = true,
    this.aiSection,
  });

  final LookupResult? result;
  final bool loading;
  final String? error;
  final VoidCallback? onMine;

  /// Set while no dictionary is installed: the empty state then offers JMdict.
  final VoidCallback? onDownloadDictionary;
  final double? downloadProgress;
  final VoidCallback? onClose;
  final bool showFurigana;

  /// The word is marked "Hafal", by hand or by its reviews in AnkiDroid.
  final bool known;

  /// Settings › pitch accent display: hides the pill and mora diagram.
  final bool showPitch;

  /// Optional "AI Explain" block rendered under the entry header.
  final Widget? aiSection;

  @override
  Widget build(BuildContext context) {
    final HiyoriTokens tokens = HiyoriTokens.of(context);
    final HiyoriPalette palette = tokens.palette;
    final DictionarySheetScope? sheet = DictionarySheetScope.maybeOf(context);

    return DecoratedBox(
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(HiyoriRadius.sheet),
        ),
        border: Border(top: BorderSide(color: palette.border)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _SheetHeader(onClose: onClose, onDrag: sheet?.onDrag),
          Expanded(
            child: Scrollbar(
              controller: sheet?.scrollController,
              child: ListView(
                controller: sheet?.scrollController,
                padding: const EdgeInsets.fromLTRB(
                  HiyoriSpace.lg,
                  0,
                  HiyoriSpace.lg,
                  HiyoriSpace.xl,
                ),
                children: _body(context, tokens, palette),
              ),
            ),
          ),
          // A card needs only the word and its line, so it works without a dictionary.
          if (result != null) _MineBar(onMine: onMine),
        ],
      ),
    );
  }

  List<Widget> _body(BuildContext context, HiyoriTokens tokens, HiyoriPalette palette) {
    final LookupResult? result = this.result;
    if (loading && result == null) {
      return <Widget>[
        HiyoriSkeleton(height: 30, width: 180),
        const SizedBox(height: HiyoriSpace.sm),
        HiyoriSkeleton(height: 16, width: 240),
        const SizedBox(height: HiyoriSpace.sm),
        HiyoriSkeleton(height: 16, width: 200),
        const SizedBox(height: HiyoriSpace.lg),
        const HiyoriSkeletonList(rows: 2),
      ];
    }

    final String? message = error;
    if (message != null) {
      return <Widget>[
        HiyoriErrorState(
          title: 'Dictionary unavailable',
          message: message,
          onRetry: null,
        ),
      ];
    }

    if (result == null) {
      return <Widget>[
        const HiyoriEmptyState(
          title: 'Tap a word',
          message: 'Every word in the line is tappable. Definitions come from the offline dictionary.',
        ),
      ];
    }

    final bool hasPitch = result.pitchAccent.isNotEmpty;
    final List<RubyRun> runs = _runsFor(result);
    return <Widget>[
      // The tapped word leads: at the default height it must be what changes on the next tap.
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                RubyWord(
                  surface: result.surface,
                  runs: runs,
                  size: 34,
                  showFurigana: showFurigana,
                ),
                if (result.reading.isNotEmpty &&
                    result.reading != result.surface &&
                    (runs.isEmpty || !showFurigana))
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      result.reading,
                      style: (tokens.text.titleMedium ?? const TextStyle())
                          .copyWith(color: palette.textSecondary),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: HiyoriSpace.sm),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            spacing: HiyoriSpace.xxs,
            children: <Widget>[
              if (known) const HiyoriStatusBadge(label: 'Hafal', status: HiyoriStatus.ready),
              if (!result.isEmpty) _FrequencyBadge(rank: result.frequencyRank),
              HiyoriStatusBadge(label: _posLabel(result.partOfSpeech), status: HiyoriStatus.neutral),
              if (result.baseForm.isNotEmpty && result.baseForm != result.surface)
                HiyoriStatusBadge(label: 'lemma ${result.baseForm}', status: HiyoriStatus.ready),
            ],
          ),
        ],
      ),
      if (hasPitch && showPitch) ...<Widget>[
        const SizedBox(height: HiyoriSpace.sm),
        PitchAccentBlock(
          positions: result.pitchAccent,
          moraCount: result.reading.characters.length,
        ),
      ],
      const SizedBox(height: HiyoriSpace.sm),
      if (aiSection != null) ...<Widget>[
        aiSection!,
        const SizedBox(height: HiyoriSpace.md),
      ],
      if (downloadProgress != null) ...<Widget>[
        Text('Memasang kamus… ${(downloadProgress! * 100).round()}%'),
        const SizedBox(height: HiyoriSpace.xs),
        LinearProgressIndicator(value: downloadProgress),
      ] else if (result.isEmpty && loading)
        const HiyoriSkeletonList(rows: 2)
      else if (result.isEmpty && onDownloadDictionary != null) ...<Widget>[
        Text(
          'Kamus belum terpasang. JMdict (arti dalam bahasa Inggris) sekitar 10 MB, '
          'cukup diunduh sekali lalu bisa dipakai offline.',
          style: (tokens.text.bodyMedium ?? const TextStyle()).copyWith(
            color: palette.textSecondary,
          ),
        ),
        const SizedBox(height: HiyoriSpace.sm),
        OutlinedButton.icon(
          key: const Key('dictionary-download'),
          onPressed: onDownloadDictionary,
          icon: const Icon(Icons.download_rounded, size: 18),
          label: const Text('Unduh kamus JMdict'),
        ),
      ] else if (result.isEmpty)
        const HiyoriEmptyState(
          title: 'Tidak ada di kamus',
          message: 'Kata ini tetap bisa disimpan sebagai kartu bersama kalimatnya.',
        )
      else
        ...result.entries.map(
          (entry) => _DictionaryGroup(entry: entry),
        ),
    ];
  }

  List<RubyRun> _runsFor(LookupResult result) {
    if (result.reading.isEmpty) return const <RubyRun>[];
    final List<RubyRun> runs = RubyAlignerBridge.align(result.surface, result.reading);
    return runs;
  }

  String _posLabel(String pos) => switch (pos) {
    'noun' => 'noun',
    'verb' => 'verb',
    'i-adj' => 'i-adjective',
    'na-adj' => 'na-adjective',
    'adverb' => 'adverb',
    'particle' => 'particle',
    'auxiliary' => 'auxiliary',
    'expression' => 'expression',
    'prefix' => 'prefix',
    'suffix' => 'suffix',
    'counter' => 'counter',
    'numeral' => 'numeral',
    'symbol' => 'symbol',
    _ => 'word',
  };
}

/// Dart mirror of the Kotlin [RubyAligner]: splits a reading over kanji runs so
/// the sheet's headline word carries furigana even before the token payload
/// arrives (for example after a dictionary import).
abstract final class RubyAlignerBridge {
  static List<RubyRun> align(String surface, String reading) {
    if (surface.isEmpty || reading.isEmpty) return const <RubyRun>[];
    if (!surface.runes.any(_isKanji)) return const <RubyRun>[];
    if (surface.runes.every(_isKanji)) {
      return <RubyRun>[RubyRun(text: surface, reading: reading)];
    }
    final List<String> parts = _split(surface);
    final List<RubyRun> runs = <RubyRun>[];
    var cursor = 0;
    for (var i = 0; i < parts.length; i++) {
      final String part = parts[i];
      if (!part.runes.any(_isKanji)) {
        final int match = reading.indexOf(part, cursor);
        cursor = match >= 0 ? match + part.length : (cursor + part.length).clamp(0, reading.length);
        runs.add(RubyRun(text: part, reading: ''));
        continue;
      }
      final String nextKana = parts.skip(i + 1).firstWhere(
        (candidate) => !candidate.runes.any(_isKanji),
        orElse: () => '',
      );
      int boundary = reading.length;
      if (nextKana.isNotEmpty) {
        final int match = reading.indexOf(nextKana, cursor);
        if (match >= 0) boundary = match;
      }
      runs.add(RubyRun(text: part, reading: reading.substring(cursor, boundary.clamp(cursor, reading.length))));
      cursor = boundary.clamp(cursor, reading.length);
    }
    return runs;
  }

  static List<String> _split(String surface) {
    final List<String> parts = <String>[];
    final StringBuffer buffer = StringBuffer();
    bool? kanji;
    for (final int rune in surface.runes) {
      final bool current = _isKanji(rune);
      if (kanji != null && current != kanji) {
        parts.add(buffer.toString());
        buffer.clear();
      }
      buffer.writeCharCode(rune);
      kanji = current;
    }
    if (buffer.isNotEmpty) parts.add(buffer.toString());
    return parts;
  }

  static bool _isKanji(int rune) =>
      (rune >= 0x4E00 && rune <= 0x9FFF) ||
      (rune >= 0x3400 && rune <= 0x4DBF) ||
      rune == 0x3005 ||
      rune == 0x3007;
}

class _SheetHeader extends StatelessWidget {
  const _SheetHeader({this.onClose, this.onDrag});

  final VoidCallback? onClose;
  final ValueChanged<double>? onDrag;

  @override
  Widget build(BuildContext context) {
    final HiyoriPalette palette = HiyoriTokens.of(context).palette;
    return GestureDetector(
      key: const Key('dictionary-resize'),
      behavior: HitTestBehavior.opaque,
      onVerticalDragUpdate: onDrag == null
          ? null
          : (details) => onDrag!(details.delta.dy),
      child: SizedBox(
        height: HiyoriSpace.touchTarget,
        child: Stack(
          alignment: Alignment.center,
          children: <Widget>[
            Semantics(
              label: 'Tarik untuk mengubah tinggi panel',
              child: Container(
                width: 44,
                height: 5,
                decoration: BoxDecoration(
                  color: palette.borderStrong,
                  borderRadius: BorderRadius.circular(HiyoriRadius.pill),
                ),
              ),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: IconButton(
                key: const Key('dictionary-close'),
                tooltip: 'Tutup',
                onPressed: onClose,
                icon: const Icon(Icons.close),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FrequencyBadge extends StatelessWidget {
  const _FrequencyBadge({required this.rank});

  final int rank;

  @override
  Widget build(BuildContext context) {
    final (String label, HiyoriStatus status) = switch (rank) {
      <= 3 => ('top $rank', HiyoriStatus.live),
      <= 100 => ('common', HiyoriStatus.ready),
      >= 999999 => ('rare', HiyoriStatus.neutral),
      _ => ('#${rank ~/ 100 * 100}', HiyoriStatus.neutral),
    };
    return HiyoriStatusBadge(label: label, status: status);
  }
}

class _DictionaryGroup extends StatelessWidget {
  const _DictionaryGroup({required this.entry});

  final LookupEntry entry;

  @override
  Widget build(BuildContext context) {
    final HiyoriTokens tokens = HiyoriTokens.of(context);
    final HiyoriPalette palette = tokens.palette;
    return Padding(
      padding: const EdgeInsets.only(bottom: HiyoriSpace.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            entry.dictionary,
            style: (tokens.text.labelSmall ?? const TextStyle()).copyWith(
              color: palette.textMuted,
              letterSpacing: 0.6,
            ),
          ),
          const SizedBox(height: HiyoriSpace.xxs),
          ...entry.meanings.asMap().entries.map(
            (item) => Padding(
              padding: const EdgeInsets.only(bottom: 2),
              child: Text(
                '${item.key + 1}. ${item.value}',
                style: (tokens.text.bodyMedium ?? const TextStyle()).copyWith(
                  color: palette.textPrimary,
                  height: 1.4,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MineBar extends StatelessWidget {
  const _MineBar({this.onMine});

  final VoidCallback? onMine;

  @override
  Widget build(BuildContext context) {
    final HiyoriPalette palette = HiyoriTokens.of(context).palette;
    return Container(
      padding: const EdgeInsets.fromLTRB(
        HiyoriSpace.lg,
        HiyoriSpace.sm,
        HiyoriSpace.lg,
        HiyoriSpace.md,
      ),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: palette.border)),
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: FilledButton.icon(
              key: const Key('dictionary-mine'),
              onPressed: onMine,
              icon: const Icon(Icons.add_card),
              label: const Text('Simpan kata ke kartu'),
            ),
          ),
        ],
      ),
    );
  }
}
