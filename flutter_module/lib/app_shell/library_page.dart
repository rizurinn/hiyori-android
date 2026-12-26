part of '../app_shell.dart';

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
  late final ScrollController _scroll = ScrollController(
    initialScrollOffset: state.libraryScroll,
  )..addListener(() => state.libraryScroll = _scroll.offset);

  AppState get state => widget.state;

  @override
  void initState() {
    super.initState();
    state.addListener(_onStateChanged);
    unawaited(state.refreshImmersion());
  }

  void _onStateChanged() {
    // A page behind another tab catches up when its tab is opened.
    if (mounted && TickerMode.valuesOf(context).enabled) setState(() {});
  }

  @override
  void didUpdateWidget(covariant LibraryPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.state, widget.state)) {
      oldWidget.state.removeListener(_onStateChanged);
      state.addListener(_onStateChanged);
    }
  }


  @override
  void dispose() {
    state.removeListener(_onStateChanged);
    _search.dispose();
    _scroll.dispose();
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
      controller: _scroll,
      padding: const EdgeInsets.all(HiyoriSpace.lg),
      children: <Widget>[
        const PageHeader(eyebrow: 'Hiyori', title: 'Media tersimpan'),
        const SizedBox(height: HiyoriSpace.md),
        ImmersionNote(weeks: state.immersionWeeks),
        if (state.sources.isNotEmpty) ...<Widget>[
          OutlinedButton.icon(
            key: const Key('library-scan'),
            onPressed: () => _showMediaScan(context, state),
            icon: state.scanning
                ? const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.radar_rounded, size: 18),
            label: const Text('Pindai media'),
          ),
          const SizedBox(height: HiyoriSpace.md),
        ],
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
                'Pilih folder anime Anda. Video dan subtitle di dalamnya muncul di sini otomatis, juga saat ada episode baru.',
            icon: Icons.video_library_outlined,
            action: FilledButton.tonal(
              key: const Key('library-scan'),
              onPressed: () => _showMediaScan(context, state),
              child: const Text('Pilih folder'),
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
                'Cari judul dan pilih episode langsung di Hiyori. AJATT bisa digunakan tanpa API key.',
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
                      '${source.folder.isEmpty ? source.kindLabel : source.folder} · '
                      '${source.subtitleLabel}',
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
