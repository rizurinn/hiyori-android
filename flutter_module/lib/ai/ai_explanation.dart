import 'package:material_ui/material_ui.dart';

import '../theme/hiyori.dart';

/// One AI sentence explanation (native `AiTranslationClient` + `AiCacheDb`).
@immutable
class AiExplanation {
  const AiExplanation({
    required this.translation,
    required this.nuance,
    required this.grammar,
    required this.cached,
    this.platform = '',
  });

  factory AiExplanation.fromMap(Map<Object?, Object?> map) => AiExplanation(
        translation: map['translation']?.toString() ?? '',
        nuance: map['nuance']?.toString() ?? '',
        grammar: (map['grammar'] as List<Object?>?)
                ?.map((point) => point?.toString() ?? '')
                .where((point) => point.isNotEmpty)
                .toList(growable: false) ??
            const <String>[],
        cached: map['cached'] == true,
        platform: map['platform']?.toString() ?? '',
      );

  final String translation;
  final String nuance;
  final List<String> grammar;

  /// True when the explanation came from the offline SQLite cache.
  final bool cached;

  /// Name of the AI platform that produced this answer (fallback chain).
  final String platform;
}

/// "AI Explain" section inside the tap-to-lookup dictionary sheet.
///
/// Shows the contextual translation of the active subtitle line, a nuance
/// note, and a concise grammar breakdown. A cached answer carries a small
/// "offline cache" chip; a live answer costs API tokens only once.
class AiExplainSection extends StatelessWidget {
  const AiExplainSection({
    super.key,
    required this.sentence,
    this.surface = '',
    this.reading = '',
    this.explanation,
    this.loading = false,
    this.error,
    required this.onExplain,
  });

  final String sentence;
  final String surface;
  final String reading;
  final AiExplanation? explanation;
  final bool loading;
  final String? error;
  final VoidCallback onExplain;

  @override
  Widget build(BuildContext context) {
    final HiyoriPalette palette = HiyoriTokens.of(context).palette;
    if (sentence.trim().isEmpty) return const SizedBox.shrink();

    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(HiyoriSpace.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(Icons.auto_awesome_rounded, size: 18, color: palette.accent),
                const SizedBox(width: HiyoriSpace.sm),
                Expanded(
                  child: Text(
                    'AI Explain',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                if ((explanation?.platform ?? '').isNotEmpty)
                  Tooltip(
                    message: 'Dijawab oleh platform ini',
                    child: Chip(
                      label: Text(explanation!.platform,
                          style: const TextStyle(fontSize: 11)),
                      visualDensity: VisualDensity.compact,
                      backgroundColor: palette.surfaceSunken,
                    ),
                  ),
                if (explanation?.cached ?? false)
                  Tooltip(
                    message: 'Jawaban tersimpan; dimuat offline tanpa API.',
                    child: Chip(
                      label: const Text('cache', style: TextStyle(fontSize: 11)),
                      visualDensity: VisualDensity.compact,
                      backgroundColor: palette.surfaceSunken,
                    ),
                  ),
                IconButton(
                  tooltip: 'Jelaskan kalimat ini',
                  onPressed: loading ? null : onExplain,
                  icon: const Icon(Icons.refresh_rounded),
                ),
              ],
            ),
            // The answer first: at the sheet's opening height only the top of this card shows.
            _body(palette),
            const SizedBox(height: HiyoriSpace.sm),
            Text(
              sentence,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: palette.textMuted,
                    fontStyle: FontStyle.italic,
                  ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _body(HiyoriPalette palette) {
    if (loading) {
      return const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          HiyoriSkeleton(width: 260, height: 16),
          SizedBox(height: HiyoriSpace.sm),
          HiyoriSkeletonList(rows: 2),
        ],
      );
    }
    final String? message = error;
    if (message != null) {
      return Row(
        children: <Widget>[
          Icon(Icons.cloud_off_rounded, size: 18, color: palette.danger),
          const SizedBox(width: HiyoriSpace.sm),
          Expanded(
            child: Text(
              message,
              style: TextStyle(color: palette.danger, fontSize: 13),
            ),
          ),
        ],
      );
    }
    final AiExplanation? data = explanation;
    if (data == null || data.translation.isEmpty) {
      return Text(
        'Minta terjemahan kontekstual + poin tata bahasa untuk kalimat ini.',
        style: TextStyle(color: palette.textMuted, fontSize: 13),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(data.translation, style: const TextStyle(fontSize: 15, height: 1.4)),
        if (data.nuance.isEmpty && data.grammar.isEmpty)
          TextButton.icon(
            key: const Key('ai-explain-details'),
            style: TextButton.styleFrom(padding: EdgeInsets.zero),
            onPressed: onExplain,
            icon: const Icon(Icons.school_outlined, size: 18),
            label: const Text('Jelaskan nuansa dan tata bahasa'),
          ),
        if (data.nuance.isNotEmpty) ...<Widget>[
          const SizedBox(height: HiyoriSpace.sm),
          Text(
            data.nuance,
            style: TextStyle(color: palette.textMuted, fontSize: 13, height: 1.35),
          ),
        ],
        if (data.grammar.isNotEmpty) ...<Widget>[
          const SizedBox(height: HiyoriSpace.sm),
          for (final String point in data.grammar)
            Padding(
              padding: const EdgeInsets.only(top: HiyoriSpace.xs),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  const Text('• '),
                  Expanded(
                    child: Text(point, style: const TextStyle(fontSize: 13, height: 1.35)),
                  ),
                ],
              ),
            ),
        ],
      ],
    );
  }
}
