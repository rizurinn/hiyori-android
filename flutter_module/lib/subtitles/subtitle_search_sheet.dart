import 'package:material_ui/material_ui.dart';

import '../theme/hiyori.dart';

/// One subtitle file found by the online search (native `SubtitleWebClient`).
@immutable
class SubtitleHit {
  const SubtitleHit({
    required this.source,
    required this.entryName,
    required this.fileName,
    required this.url,
    required this.isArchive,
    required this.language,
  });

  final String source;
  final String entryName;
  final String fileName;
  final String url;
  final bool isArchive;
  final String language;

  factory SubtitleHit.fromMap(Map<Object?, Object?> map) => SubtitleHit(
    source: map['source']?.toString() ?? '',
    entryName: map['entryName']?.toString() ?? '',
    fileName: map['fileName']?.toString() ?? '',
    url: map['url']?.toString() ?? '',
    isArchive: map['isArchive'] == true,
    language: map['language']?.toString() ?? '',
  );

  Map<String, Object?> toMap() => <String, Object?>{
    'source': source,
    'entryName': entryName,
    'fileName': fileName,
    'url': url,
    'isArchive': isArchive,
    'language': language,
  };

  /// `.ass`, `.srt`, `.vtt` … without the dot; `zip` for archives.
  String get format => isArchive
      ? 'zip'
      : fileName.contains('.')
      ? fileName.split('.').last.toLowerCase()
      : 'sub';
}

/// Lifecycle of the online subtitle search inside the sheet.
enum SubtitleSearchPhase { idle, loading, empty, results, error }

/// The body of the Online Subtitle Search sheet.
///
/// Stateless on purpose: the shell owns search state (`HiyoriAppState`), the
/// panel renders it and reports taps back. The player mounts it in a modal
/// sheet for the active video; the library opens the same panel per card.
class SubtitleSearchPanel extends StatelessWidget {
  const SubtitleSearchPanel({
    super.key,
    required this.phase,
    required this.results,
    this.query = '',
    this.error,
    this.downloadingUrl,
    this.expandedUrl,
    this.expandedFiles = const <SubtitleHit>[],
    this.expandedLoading = false,
    required this.onSearch,
    required this.onDownload,
    this.onLoadFiles,
    this.onClose,
    this.videoTitle,
    this.jimakuKeyMissing = false,
  });

  final SubtitleSearchPhase phase;
  final List<SubtitleHit> results;
  final String query;
  final String? error;
  final String? downloadingUrl;
  final String? expandedUrl;
  final List<SubtitleHit> expandedFiles;
  final bool expandedLoading;
  final ValueChanged<String> onSearch;
  final ValueChanged<SubtitleHit> onDownload;
  final ValueChanged<SubtitleHit>? onLoadFiles;
  final VoidCallback? onClose;
  final String? videoTitle;
  final bool jimakuKeyMissing;

  @override
  Widget build(BuildContext context) {
    final HiyoriPalette palette = HiyoriTokens.of(context).palette;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(HiyoriRadius.sheet),
        ),
        border: Border(top: BorderSide(color: palette.border)),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: MediaQuery.sizeOf(context).height * 0.82,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  HiyoriSpace.lg,
                  HiyoriSpace.md,
                  HiyoriSpace.sm,
                  0,
                ),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            'Cari subtitle online',
                            style: Theme.of(context).textTheme.titleMedium
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                          if (videoTitle != null && videoTitle!.isNotEmpty)
                            Text(
                              'untuk $videoTitle',
                              style: TextStyle(
                                color: palette.textMuted,
                                fontSize: 12,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Tutup',
                      onPressed: onClose,
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  HiyoriSpace.lg,
                  HiyoriSpace.sm,
                  HiyoriSpace.lg,
                  HiyoriSpace.sm,
                ),
                child: _SearchField(
                  initialText: query,
                  palette: palette,
                  onSubmit: onSearch,
                ),
              ),
              if (jimakuKeyMissing)
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    HiyoriSpace.lg,
                    0,
                    HiyoriSpace.lg,
                    HiyoriSpace.sm,
                  ),
                  child: _JimakuHintCard(palette: palette),
                ),
              if (error != null)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: HiyoriSpace.lg,
                  ),
                  child: _ErrorCard(message: error!, palette: palette),
                ),
              Expanded(child: _buildBody(palette)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBody(HiyoriPalette palette) {
    switch (phase) {
      case SubtitleSearchPhase.idle:
        return _HintCard(
          icon: Icons.travel_explore_rounded,
          title: 'Cari berdasarkan judul anime',
          message:
              'Hiyori mencari di Jimaku (butuh API key di Pengaturan) dan '
              'Kitsunekko, lalu melampirkan berkas .ass/.srt ke video aktif.',
          palette: palette,
        );
      case SubtitleSearchPhase.loading:
        return const Center(child: CircularProgressIndicator());
      case SubtitleSearchPhase.empty:
        return _HintCard(
          icon: Icons.search_off_rounded,
          title: 'Tidak ada hasil',
          message: 'Coba judul Jepang atau romaji lain, lalu cari lagi.',
          palette: palette,
        );
      case SubtitleSearchPhase.error:
        return _HintCard(
          icon: Icons.cloud_off_rounded,
          title: 'Pencarian gagal',
          message: 'Periksa koneksi internet lalu coba lagi.',
          palette: palette,
        );
      case SubtitleSearchPhase.results:
        return ListView.builder(
          padding: const EdgeInsets.only(bottom: HiyoriSpace.lg),
          itemCount: results.length,
          itemBuilder: (BuildContext context, int index) {
            final SubtitleHit hit = results[index];
            return _ResultTile(
              hit: hit,
              palette: palette,
              downloading: downloadingUrl == hit.url,
              expanded: expandedUrl == hit.url,
              expandedFiles: expandedUrl == hit.url ? expandedFiles : null,
              expandedLoading: expandedUrl == hit.url && expandedLoading,
              onDownload: () => onDownload(hit),
              onLoadFiles: onLoadFiles == null ? null : () => onLoadFiles!(hit),
            );
          },
        );
    }
  }
}

class _SearchField extends StatefulWidget {
  const _SearchField({required this.initialText, required this.palette, required this.onSubmit});

  final String initialText;
  final HiyoriPalette palette;
  final ValueChanged<String> onSubmit;

  @override
  State<_SearchField> createState() => _SearchFieldState();
}

class _SearchFieldState extends State<_SearchField> {
  late final TextEditingController controller = TextEditingController(
    text: widget.initialText,
  );

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TextField(
      key: const Key('subtitle-search-field'),
      controller: controller,
      textInputAction: TextInputAction.search,
      onSubmitted: widget.onSubmit,
      decoration: InputDecoration(
        hintText: 'mis. Spy x Family',
        prefixIcon: const Icon(Icons.search_rounded),
        suffixIcon: IconButton(
          key: const Key('subtitle-search-submit'),
          tooltip: 'Cari',
          icon: const Icon(Icons.arrow_forward_rounded),
          onPressed: () => widget.onSubmit(controller.text),
        ),
        border: const OutlineInputBorder(
          borderRadius: BorderRadius.all(Radius.circular(14)),
        ),
        isDense: true,
      ),
    );
  }
}

class _ResultTile extends StatelessWidget {
  const _ResultTile({
    required this.hit,
    required this.palette,
    required this.downloading,
    required this.expanded,
    required this.expandedLoading,
    required this.onDownload,
    this.expandedFiles,
    this.onLoadFiles,
  });

  final SubtitleHit hit;
  final HiyoriPalette palette;
  final bool downloading;
  final bool expanded;
  final bool expandedLoading;
  final List<SubtitleHit>? expandedFiles;
  final VoidCallback onDownload;
  final VoidCallback? onLoadFiles;

  @override
  Widget build(BuildContext context) {
    final bool isDirectory = hit.source == 'kitsunekko' && hit.format == 'sub';
    return Card(
      margin: const EdgeInsets.symmetric(
        horizontal: HiyoriSpace.lg,
        vertical: HiyoriSpace.xs,
      ),
      child: ListTile(
        onTap: isDirectory ? onLoadFiles : null,
        title: Text(
          hit.fileName,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            if (hit.entryName.isNotEmpty && hit.entryName != hit.fileName)
              Text(
                hit.entryName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            const SizedBox(height: HiyoriSpace.xs),
            Wrap(
              spacing: HiyoriSpace.xs,
              runSpacing: HiyoriSpace.xs,
              children: <Widget>[
                _Badge(
                  label: hit.source,
                  palette: palette,
                  emphasized: true,
                ),
                _Badge(label: hit.format.toUpperCase(), palette: palette),
                if (hit.isArchive) _Badge(label: 'ARSIP', palette: palette),
                if (hit.language.startsWith('ja'))
                  _Badge(label: 'JA', palette: palette),
              ],
            ),
            if (expanded && expandedLoading)
              const Padding(
                padding: EdgeInsets.only(top: HiyoriSpace.sm),
                child: LinearProgressIndicator(),
              ),
            if (expanded && expandedFiles != null && expandedFiles!.isNotEmpty)
              for (final SubtitleHit file in expandedFiles!.take(12))
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  leading: const Icon(Icons.subtitles_rounded, size: 20),
                  title: Text(
                    file.fileName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: downloading
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : IconButton(
                          tooltip: 'Unduh & lampirkan',
                          icon: const Icon(Icons.download_rounded),
                          onPressed: onDownload,
                        ),
                  onTap: onDownload,
                ),
          ],
        ),
        trailing: isDirectory
            ? Icon(
                expanded
                    ? Icons.expand_less_rounded
                    : Icons.expand_more_rounded,
              )
            : downloading
            ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : IconButton(
                key: Key('subtitle-attach-${hit.fileName}'),
                tooltip: 'Unduh & lampirkan',
                icon: const Icon(Icons.download_rounded),
                onPressed: onDownload,
              ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.label, required this.palette, this.emphasized = false});

  final String label;
  final HiyoriPalette palette;
  final bool emphasized;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: emphasized ? palette.accent.withValues(alpha: 0.16) : null,
        border: Border.all(
          color: emphasized ? palette.accent : palette.border,
        ),
        borderRadius: const BorderRadius.all(Radius.circular(999)),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.4,
          color: emphasized ? palette.accent : palette.textMuted,
        ),
      ),
    );
  }
}

class _HintCard extends StatelessWidget {
  const _HintCard({
    required this.icon,
    required this.title,
    required this.message,
    required this.palette,
  });

  final IconData icon;
  final String title;
  final String message;
  final HiyoriPalette palette;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(HiyoriSpace.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(icon, size: 36, color: palette.textMuted),
            const SizedBox(height: HiyoriSpace.sm),
            Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: HiyoriSpace.xs),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(color: palette.textMuted, fontSize: 13),
            ),
          ],
        ),
      ),
    );
  }
}

class _JimakuHintCard extends StatelessWidget {
  const _JimakuHintCard({required this.palette});

  final HiyoriPalette palette;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const Key('subtitle-jimaku-hint'),
      padding: const EdgeInsets.all(HiyoriSpace.sm),
      decoration: BoxDecoration(
        color: palette.warningSoft,
        border: Border.all(color: palette.warningBorder),
        borderRadius: const BorderRadius.all(Radius.circular(12)),
      ),
      child: Row(
        children: <Widget>[
          Icon(Icons.info_outline_rounded, color: palette.warning, size: 20),
          const SizedBox(width: HiyoriSpace.sm),
          Expanded(
            child: Text(
              'Jimaku API key belum diatur — pencarian tetap berjalan lewat '
              'Kitsunekko. Atur key di Pengaturan › Sumber Subtitle Online.',
              style: TextStyle(color: palette.textPrimary, fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }
}

class _ErrorCard extends StatelessWidget {
  const _ErrorCard({required this.message, required this.palette});

  final String message;
  final HiyoriPalette palette;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(HiyoriSpace.sm),
      decoration: BoxDecoration(
        color: palette.danger.withValues(alpha: 0.12),
        border: Border.all(color: palette.danger.withValues(alpha: 0.5)),
        borderRadius: const BorderRadius.all(Radius.circular(12)),
      ),
      child: Row(
        children: <Widget>[
          Icon(Icons.cloud_off_rounded, color: palette.danger, size: 20),
          const SizedBox(width: HiyoriSpace.sm),
          Expanded(
            child: Text(
              message,
              style: TextStyle(color: palette.danger, fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }
}
