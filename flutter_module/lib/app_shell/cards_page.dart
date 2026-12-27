part of '../app_shell.dart';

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
  void initState() {
    super.initState();
    state.addListener(_onStateChanged);
  }

  void _onStateChanged() {
    // A page behind another tab catches up when its tab is opened.
    if (mounted && TickerMode.valuesOf(context).enabled) setState(() {});
  }

  @override
  void didUpdateWidget(covariant CardsPage oldWidget) {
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
        content: Text(result?.message ?? 'Belum ada kata untuk dikirim.'),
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
    final bool ankiReady = state.ankiStatus == AnkiStatus.ready;
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        HiyoriSpace.md,
        HiyoriSpace.lg,
        HiyoriSpace.md,
        HiyoriSpace.xl,
      ),
      children: <Widget>[
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Expanded(
              child: PageHeader(
                title: 'Kartu kata',
                subtitle: state.vocabulary.isEmpty
                    ? null
                    : '${state.vocabulary.length} kata · '
                          '${state.vocabularyCount(LearningState.known)} hafal',
              ),
            ),
            PopupMenuButton<VoidCallback>(
              key: const Key('cards-menu'),
              tooltip: 'Impor dan ekspor',
              icon: const Icon(Icons.more_vert_rounded),
              onSelected: (VoidCallback action) => action(),
              itemBuilder: (_) => <PopupMenuEntry<VoidCallback>>[
                PopupMenuItem<VoidCallback>(
                  value: state.importVocabularyBackup,
                  child: const Text('Impor cadangan'),
                ),
                PopupMenuItem<VoidCallback>(
                  value: state.exportVocabularyBackup,
                  child: const Text('Cadangan JSON'),
                ),
                PopupMenuItem<VoidCallback>(
                  value: state.shareVocabularyCsv,
                  child: const Text('Bagikan CSV'),
                ),
              ],
            ),
          ],
        ),
        if (state.vocabulary.isNotEmpty) ...<Widget>[
          const SizedBox(height: HiyoriSpace.md),
          Row(
            spacing: HiyoriSpace.xs,
            children: <Widget>[
              Expanded(
                child: FilledButton.icon(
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
                      : const Icon(Icons.style_outlined, size: 18),
                  label: Text(
                    _exporting
                        ? 'Mengirim…'
                        : 'Kirim ${entries.length} kata ke Anki',
                  ),
                ),
              ),
              IconButton.outlined(
                key: const Key('anki-sync'),
                tooltip: 'Ambil progres Anki',
                onPressed: state.syncAnki,
                icon: const Icon(Icons.sync_rounded),
              ),
            ],
          ),
          if (!ankiReady)
            Padding(
              padding: const EdgeInsets.only(top: HiyoriSpace.xs),
              child: Text(
                state.ankiStatus.label,
                style: HiyoriTokens.of(context).text.labelMedium,
              ),
            ),
          const SizedBox(height: HiyoriSpace.md),
          TextField(
            key: const Key('vocabulary-search'),
            controller: _search,
            textInputAction: TextInputAction.search,
            onChanged: state.setVocabularyQuery,
            decoration: InputDecoration(
              hintText: 'Cari kata, arti, atau kalimat',
              isDense: true,
              prefixIcon: const Icon(Icons.search_rounded, size: 20),
              suffixIcon: state.vocabularyQuery.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Hapus pencarian',
                      icon: const Icon(Icons.close_rounded, size: 18),
                      onPressed: () {
                        _search.clear();
                        state.setVocabularyQuery('');
                      },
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
                for (final VocabularyFilter filter in VocabularyFilter.values)
                  ChoiceChip(
                    key: Key('vocabulary-filter-${filter.name}'),
                    label: Text(
                      filter == VocabularyFilter.all
                          ? '${filter.label} (${state.vocabulary.length})'
                          : '${filter.label} (${state.vocabularyCount(LearningState.values[filter.index - 1])})',
                    ),
                    selected: state.vocabularyFilter == filter,
                    onSelected: (_) => state.setVocabularyFilter(filter),
                  ),
              ],
            ),
          ),
          const SizedBox(height: HiyoriSpace.sm),
        ],
        if (!state.bootstrapped)
          const HiyoriSkeletonList(rows: 4)
        else if (state.errorMessage != null)
          HiyoriErrorState(
            message: state.errorMessage!,
            onRetry: state.bootstrap,
          )
        else if (state.vocabulary.isEmpty)
          HiyoriEmptyState(
            title: 'Belum ada kata tersimpan',
            message:
                'Ketuk kata di subtitle atau transcript, lalu tekan Simpan di '
                'kartu kamus. Kata muncul di sini dengan kalimat sumbernya.',
            actionLabel: 'Buka beranda',
            onAction: () => state.open(Destination.library),
          )
        else if (entries.isEmpty)
          HiyoriEmptyState(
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
              padding: const EdgeInsets.only(bottom: HiyoriSpace.xs),
              child: _VocabularyCard(
                key: ValueKey<int>(entry.id),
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
        content: Text(result?.message ?? 'Belum ada kata untuk dikirim.'),
      ),
    );
  }
}

/// One word. Closed it shows what a glance needs; a tap opens sentence, source and actions.
class _VocabularyCard extends StatefulWidget {
  const _VocabularyCard({
    super.key,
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
  State<_VocabularyCard> createState() => _VocabularyCardState();
}

class _VocabularyCardState extends State<_VocabularyCard> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final HiyoriTokens tokens = HiyoriTokens.of(context);
    final HiyoriPalette palette = tokens.palette;
    final VocabularyEntry entry = widget.entry;
    return Material(
      color: palette.surface,
      shape: RoundedRectangleBorder(
        borderRadius: HiyoriRadius.cardAll,
        side: BorderSide(color: palette.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: Key('vocabulary-card-${entry.id}'),
        onTap: () => setState(() => _open = !_open),
        child: Padding(
          padding: const EdgeInsets.all(HiyoriSpace.md),
          child: AnimatedSize(
            duration: HiyoriMotion.respect(context, HiyoriMotion.state),
            curve: HiyoriMotion.enter,
            alignment: Alignment.topCenter,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Wrap(
                            crossAxisAlignment: WrapCrossAlignment.end,
                            spacing: HiyoriSpace.xs,
                            children: <Widget>[
                              Text(
                                entry.expression,
                                style: TextStyle(
                                  fontSize: 22,
                                  height: 1.3,
                                  fontWeight: FontWeight.w700,
                                  color: palette.textPrimary,
                                ),
                              ),
                              if (entry.reading.isNotEmpty)
                                Text(
                                  entry.reading,
                                  style: TextStyle(
                                    fontSize: 14,
                                    height: 1.7,
                                    color: palette.accent,
                                  ),
                                ),
                            ],
                          ),
                          if (entry.meaning.isNotEmpty)
                            Text(
                              entry.meaning,
                              maxLines: _open ? null : 1,
                              overflow: _open ? null : TextOverflow.ellipsis,
                              style: tokens.text.bodyMedium,
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: HiyoriSpace.xs),
                    _LearningChip(
                      state: entry.learningState,
                      onTap: widget.onCycleState,
                    ),
                  ],
                ),
                if (_open) ...<Widget>[
                  if (entry.pitchAccent.isNotEmpty) ...<Widget>[
                    const SizedBox(height: HiyoriSpace.sm),
                    PitchAccentBlock(
                      positions: entry.pitchAccent,
                      moraCount: _moraCount(
                        entry.reading.isEmpty
                            ? entry.expression
                            : entry.reading,
                      ),
                      showEnglish: false,
                    ),
                  ],
                  if (entry.sentence.isNotEmpty) ...<Widget>[
                    const SizedBox(height: HiyoriSpace.sm),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: palette.surfaceSunken,
                        borderRadius: HiyoriRadius.buttonAll,
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(HiyoriSpace.sm),
                        child: HiyoriJapaneseText(entry.sentence),
                      ),
                    ),
                  ],
                  if (entry.aiTranslation.isNotEmpty) ...<Widget>[
                    const SizedBox(height: HiyoriSpace.xs),
                    Text(entry.aiTranslation, style: tokens.text.bodyMedium),
                  ],
                  if (entry.sourceTitle.isNotEmpty) ...<Widget>[
                    const SizedBox(height: HiyoriSpace.xs),
                    Text(
                      <String>[
                        videoTitle(entry.sourceTitle),
                        if (entry.hasTimestamp) formatTime(entry.startMs),
                      ].join(' · '),
                      style: tokens.text.labelMedium,
                    ),
                  ],
                  const SizedBox(height: HiyoriSpace.xs),
                  Row(
                    children: <Widget>[
                      TextButton.icon(
                        key: Key('vocabulary-anki-${entry.id}'),
                        onPressed: widget.onSendToAnki,
                        icon: const Icon(Icons.style_outlined, size: 18),
                        label: const Text('Kirim ke Anki'),
                      ),
                      const Spacer(),
                      IconButton(
                        key: Key('vocabulary-edit-${entry.id}'),
                        tooltip: 'Edit kata',
                        onPressed: widget.onEdit,
                        icon: const Icon(Icons.edit_outlined),
                      ),
                      IconButton(
                        key: Key('vocabulary-delete-${entry.id}'),
                        tooltip: 'Hapus kata',
                        onPressed: widget.onDelete,
                        icon: const Icon(Icons.delete_outline_rounded),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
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
        borderRadius: HiyoriRadius.pillAll,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: HiyoriRadius.pillAll,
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
