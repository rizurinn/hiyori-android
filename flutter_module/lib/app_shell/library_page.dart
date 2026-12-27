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
    final LibrarySource? last = state.lastOpened;
    final bool browsing =
        state.libraryQuery.isEmpty && state.libraryFilter == LibraryFilter.all;
    // Only an unfinished video is worth continuing, and only while not searching for another.
    final LibrarySource? next = browsing && last != null && last.isInProgress
        ? last
        : null;

    return ListView(
      controller: _scroll,
      padding: const EdgeInsets.only(bottom: HiyoriSpace.xl),
      children: <Widget>[
        _HomeSky(
          now: now,
          child: next == null
              ? null
              : _ContinueCard(
                  source: next,
                  onOpen: () => state.openSource(next),
                  menu: _menu(next),
                ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            HiyoriSpace.md,
            HiyoriSpace.md,
            HiyoriSpace.md,
            0,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              ImmersionNote(weeks: state.immersionWeeks),
              RelinkPromptCard(state: state),
              if (state.sources.isNotEmpty) ...<Widget>[
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        'Video Anda',
                        style: HiyoriTokens.of(context).text.headlineSmall,
                      ),
                    ),
                    TextButton.icon(
                      key: const Key('library-scan'),
                      onPressed: () => _showMediaScan(context, state),
                      icon: state.scanning
                          ? const SizedBox.square(
                              dimension: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.folder_open_rounded, size: 18),
                      label: const Text('Pindai media'),
                    ),
                  ],
                ),
                const SizedBox(height: HiyoriSpace.xs),
                TextField(
                  controller: _search,
                  onChanged: state.setLibraryQuery,
                  textInputAction: TextInputAction.search,
                  onSubmitted: state.setLibraryQuery,
                  decoration: InputDecoration(
                    hintText: 'Cari judul atau folder',
                    prefixIcon: const Icon(Icons.search_rounded, size: 20),
                    isDense: true,
                    suffixIcon: state.libraryQuery.isEmpty
                        ? null
                        : IconButton(
                            tooltip: 'Bersihkan pencarian',
                            icon: const Icon(Icons.close_rounded, size: 18),
                            onPressed: _clearQuery,
                          ),
                  ),
                ),
                const SizedBox(height: HiyoriSpace.sm),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  clipBehavior: Clip.none,
                  child: Row(
                    spacing: HiyoriSpace.xs,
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
                ),
                const SizedBox(height: HiyoriSpace.sm),
              ],
              if (!state.bootstrapped)
                const HiyoriSkeletonList(rows: 3)
              else if (state.sources.isEmpty && state.errorMessage != null)
                HiyoriErrorState(
                  title: 'Video tidak bisa dimuat',
                  message: state.errorMessage!,
                  onRetry: state.refreshSources,
                )
              else if (state.sources.isEmpty)
                HiyoriEmptyState(
                  picture: false,
                  title: 'Belum ada media',
                  message: 'Pilih folder anime Anda. Video dan subtitle di dalamnya muncul di sini otomatis, juga saat ada episode baru.',
                  action: FilledButton.icon(
                    key: const Key('library-scan'),
                    onPressed: () => _showMediaScan(context, state),
                    icon: const Icon(Icons.folder_open_rounded, size: 18),
                    label: const Text('Pilih folder'),
                  ),
                )
              else if (items.isEmpty)
                HiyoriEmptyState(
                  picture: false,
                  title: 'Tidak ada hasil',
                  message: state.libraryQuery.isEmpty
                      ? 'Tidak ada media dengan status ${state.libraryFilter.label.toLowerCase()}.'
                      : 'Tidak ada media yang cocok dengan "${state.libraryQuery}".',
                  action: OutlinedButton(
                    onPressed: () {
                      _clearQuery();
                      state.setLibraryFilter(LibraryFilter.all);
                    },
                    child: const Text('Reset filter'),
                  ),
                ),
            ],
          ),
        ),
        for (final LibrarySource source in items)
          // The video to go on with already leads the page.
          if (!identical(source, next))
            _LibraryItemCard(
              key: ValueKey<String>(source.uri),
              source: source,
              now: now,
              palette: palette,
              onOpen: () => state.openSource(source),
              onRemove: () => _confirmRemove(source),
              menu: _menu(source),
            ),
      ],
    );
  }

  Widget _menu(LibrarySource source) => PopupMenuButton<VoidCallback>(
    tooltip: 'Menu video',
    icon: const Icon(Icons.more_vert_rounded, size: 20),
    onSelected: (VoidCallback action) => action(),
    itemBuilder: (_) => <PopupMenuEntry<VoidCallback>>[
      PopupMenuItem<VoidCallback>(
        value: () => state.showSubtitleSearchSheet(forSource: source),
        child: const Text('Cari subtitle online'),
      ),
      PopupMenuItem<VoidCallback>(
        value: () => _confirmRemove(source),
        child: const Text('Hapus dari beranda'),
      ),
    ],
  );

  Future<void> _confirmRemove(LibrarySource source) async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Hapus dari beranda?'),
        content: Text(
          '${videoTitle(source.title)} tidak lagi ditampilkan. Berkas videonya tidak dihapus.',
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

/// The sky over the home page, with Teru and the video to go on with.
class _HomeSky extends StatelessWidget {
  const _HomeSky({required this.now, this.child});

  final DateTime now;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final HiyoriSky time = HiyoriSky.at(now);
    final HiyoriSky sky = Theme.of(context).brightness == Brightness.dark
        ? HiyoriSky.night
        : time;
    return ClipRRect(
      borderRadius: const BorderRadius.vertical(
        bottom: Radius.circular(HiyoriRadius.sheet),
      ),
      child: CustomPaint(
        painter: HiyoriSkyPainter(sky),
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            HiyoriSpace.md,
            MediaQuery.viewPaddingOf(context).top,
            HiyoriSpace.md,
            HiyoriSpace.md,
          ),
          child: Column(
            children: <Widget>[
              Row(
                children: <Widget>[
                  const Teru(size: 104),
                  const SizedBox(width: HiyoriSpace.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          time.greeting,
                          style: HiyoriTokens.of(context).text.displaySmall
                              ?.copyWith(color: sky.ink),
                        ),
                        Text(
                          child == null
                              ? 'Mau menonton apa hari ini?'
                              : 'Lanjut menonton?',
                          style: TextStyle(fontSize: 15, color: sky.ink),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (child != null) ...<Widget>[
                const SizedBox(height: HiyoriSpace.sm),
                // Its own node, or screen readers read greeting and video as one button.
                Semantics(container: true, child: child),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _ContinueCard extends StatelessWidget {
  const _ContinueCard({
    required this.source,
    required this.onOpen,
    required this.menu,
  });

  final LibrarySource source;
  final VoidCallback onOpen;
  final Widget menu;

  @override
  Widget build(BuildContext context) {
    final HiyoriPalette palette = _paletteOf(context);
    final int left = source.durationMs - source.positionMs;
    return Material(
      color: palette.surface,
      borderRadius: HiyoriRadius.cardAll,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: const Key('home-continue'),
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.all(HiyoriSpace.sm),
          child: Row(
            children: <Widget>[
              VideoThumb(source: source, width: 112),
              const SizedBox(width: HiyoriSpace.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      // The number stays with its word when the title wraps.
                      videoTitle(source.title)
                          .replaceAll('Episode ', 'Episode\u00A0'),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 15,
                        height: 1.25,
                        fontWeight: FontWeight.w700,
                        color: palette.textPrimary,
                      ),
                    ),
                    const SizedBox(height: HiyoriSpace.xs),
                    _Progress(value: source.progress),
                    const SizedBox(height: HiyoriSpace.xxs),
                    Text(
                      source.durationMs > 0
                          ? 'Sisa ${max(1, left ~/ 60000)} menit'
                          : 'Di ${formatTime(source.positionMs)}',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: palette.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              menu,
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: palette.sun,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.play_arrow_rounded,
                  size: 30,
                  semanticLabel: 'Lanjutkan',
                  color: palette.onSun,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Progress extends StatelessWidget {
  const _Progress({required this.value});

  final double value;

  @override
  Widget build(BuildContext context) {
    final HiyoriPalette palette = _paletteOf(context);
    return ClipRRect(
      borderRadius: HiyoriRadius.pillAll,
      child: LinearProgressIndicator(
        value: value,
        minHeight: 6,
        backgroundColor: palette.border,
        valueColor: AlwaysStoppedAnimation<Color>(palette.accent),
      ),
    );
  }
}

class _LibraryItemCard extends StatelessWidget {
  const _LibraryItemCard({
    super.key,
    required this.source,
    required this.now,
    required this.palette,
    required this.onOpen,
    required this.onRemove,
    required this.menu,
  });

  final LibrarySource source;
  final DateTime now;
  final HiyoriPalette palette;
  final VoidCallback onOpen;
  final VoidCallback onRemove;
  final Widget menu;

  @override
  Widget build(BuildContext context) {
    final TextStyle muted = TextStyle(fontSize: 12.5, color: palette.textMuted);
    return InkWell(
      onTap: onOpen,
      onLongPress: onRemove,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          HiyoriSpace.md,
          10,
          HiyoriSpace.xxs,
          10,
        ),
        child: Row(
          children: <Widget>[
            VideoThumb(source: source, width: 112),
            const SizedBox(width: HiyoriSpace.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    videoTitle(source.title),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 15,
                      height: 1.25,
                      fontWeight: FontWeight.w700,
                      color: palette.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Row(
                    children: <Widget>[
                      Icon(
                        source.hasSubtitle
                            ? Icons.subtitles_rounded
                            : Icons.subtitles_off_outlined,
                        size: 15,
                        color: source.hasSubtitle
                            ? palette.accent
                            : palette.textMuted,
                      ),
                      const SizedBox(width: HiyoriSpace.xxs),
                      Flexible(
                        child: Text(
                          <String>[
                            if (!source.hasSubtitle)
                              'Tanpa subtitle'
                            else if (source.folder.isNotEmpty)
                              source.folder
                            else
                              source.subtitleLabel,
                            if (source.durationMs > 0)
                              formatTime(source.durationMs),
                          ].join(' · '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: muted,
                        ),
                      ),
                    ],
                  ),
                  if (source.isInProgress) ...<Widget>[
                    const SizedBox(height: 6),
                    _Progress(value: source.progress),
                  ] else ...<Widget>[
                    const SizedBox(height: 3),
                    Text(
                      source.isCompleted
                          ? 'Selesai · ${source.updatedLabel(now)}'
                          : source.statusLabel,
                      style: muted.copyWith(
                        color: source.isCompleted
                            ? palette.success
                            : palette.textMuted,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            menu,
          ],
        ),
      ),
    );
  }
}
