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
    if (mounted) setState(() {});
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
        content: Text(
          switch (result) {
            null => 'Ekspor Anki dibatalkan.',
            AnkiExportResult(fallback: true) =>
              'AnkiDroid tidak menerima ${result.total} catatan; cadangan CSV sudah disimpan.',
            AnkiExportResult() =>
              '${result.exported}/${result.total} catatan dikirim ke '
                  '${result.deck.isEmpty ? state.ankiMapping.deckName : result.deck}.',
          },
        ),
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
    return ListView(
      padding: const EdgeInsets.all(20),
      children: <Widget>[
        const PageHeader(eyebrow: 'Mining', title: 'Kata tersimpan'),
        const SizedBox(height: 18),
        TextField(
          key: const Key('vocabulary-search'),
          controller: _search,
          textInputAction: TextInputAction.search,
          onChanged: state.setVocabularyQuery,
          decoration: InputDecoration(
            hintText: 'Cari kata, arti, atau kalimat',
            prefixIcon: const Icon(Icons.search_rounded),
            suffixIcon: state.vocabularyQuery.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Hapus pencarian',
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () {
                      _search.clear();
                      state.setVocabularyQuery('');
                    },
                  ),
          ),
        ),
        const SizedBox(height: 12),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: <Widget>[
              for (final VocabularyFilter filter in VocabularyFilter.values)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    key: Key('vocabulary-filter-${filter.name}'),
                    label: Text(
                      filter == VocabularyFilter.all
                          ? '${filter.label} (${state.vocabulary.length})'
                          : '${filter.label} (${state.vocabularyCount(
                              LearningState.values[filter.index - 1],
                            )})',
                    ),
                    selected: state.vocabularyFilter == filter,
                    onSelected: (_) => state.setVocabularyFilter(filter),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        SectionCard(
          title: 'AnkiDroid',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  HiyoriStatusBadge(
                    status: switch (state.ankiStatus) {
                      AnkiStatus.ready => HiyoriStatus.ready,
                      AnkiStatus.notInstalled => HiyoriStatus.offline,
                      AnkiStatus.permissionMissing => HiyoriStatus.pending,
                      AnkiStatus.error => HiyoriStatus.error,
                      AnkiStatus.unknown => HiyoriStatus.neutral,
                    },
                    label: state.ankiStatus.label,
                  ),
                  const Spacer(),
                  Text(
                    '${state.vocabulary.length} kata',
                    style: HiyoriTokens.of(context).text.labelMedium,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: <Widget>[
                  FilledButton.icon(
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
                        : const Icon(Icons.style_outlined),
                    label: Text(
                      _exporting
                          ? 'Mengirim…'
                          : 'Kirim ${entries.length} kata ke Anki',
                    ),
                  ),
                  OutlinedButton.icon(
                    onPressed: state.importVocabularyBackup,
                    icon: const Icon(Icons.file_upload_outlined),
                    label: const Text('Impor cadangan'),
                  ),
                  OutlinedButton.icon(
                    onPressed: state.exportVocabularyBackup,
                    icon: const Icon(Icons.save_alt_rounded),
                    label: const Text('Cadangan JSON'),
                  ),
                  OutlinedButton.icon(
                    onPressed: state.shareVocabularyCsv,
                    icon: const Icon(Icons.table_view_outlined),
                    label: const Text('CSV'),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (!state.bootstrapped)
          const HiyoriSkeletonList(rows: 4)
        else if (state.errorMessage != null)
          HiyoriErrorState(
            message: state.errorMessage!,
            onRetry: state.bootstrap,
          )
        else if (state.vocabulary.isEmpty)
          HiyoriEmptyState(
            icon: Icons.bookmark_add_outlined,
            title: 'Belum ada kata tersimpan',
            message:
                'Ketuk kata di subtitle atau transcript, lalu tekan Simpan di '
                'kartu kamus. Kata muncul di sini dengan kalimat sumbernya.',
            actionLabel: 'Buka library',
            onAction: () => state.open(Destination.library),
          )
        else if (entries.isEmpty)
          HiyoriEmptyState(
            icon: Icons.search_off_rounded,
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
              padding: const EdgeInsets.only(bottom: 12),
              child: _VocabularyCard(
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
        content: Text(
          result == null
              ? 'Ekspor Anki dibatalkan.'
              : result.fallback
              ? 'AnkiDroid tidak menerima catatan; cadangan CSV sudah disimpan.'
              : '${entry.expression} dikirim ke '
                    '${result.deck.isEmpty ? state.ankiMapping.deckName : result.deck}.',
        ),
      ),
    );
  }
}

class _VocabularyCard extends StatelessWidget {
  const _VocabularyCard({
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
  Widget build(BuildContext context) {
    final HiyoriTokens tokens = HiyoriTokens.of(context);
    final HiyoriPalette palette = tokens.palette;
    return Container(
      padding: const EdgeInsets.all(HiyoriSpace.md),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: HiyoriRadius.cardAll,
        border: Border.all(color: palette.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      entry.expression,
                      style: tokens.text.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    if (entry.reading.isNotEmpty)
                      Text(
                        entry.reading,
                        style: tokens.text.bodyMedium?.copyWith(
                          color: palette.accent,
                        ),
                      ),
                  ],
                ),
              ),
              PopupMenuButton<String>(
                key: Key('vocabulary-menu-${entry.id}'),
                tooltip: 'Aksi kartu',
                onSelected: (String value) {
                  if (value == 'edit') onEdit();
                  if (value == 'delete') onDelete();
                },
                itemBuilder: (BuildContext context) =>
                    const <PopupMenuEntry<String>>[
                      PopupMenuItem<String>(
                        value: 'edit',
                        child: Text('Edit kata'),
                      ),
                      PopupMenuItem<String>(
                        value: 'delete',
                        child: Text('Hapus kata'),
                      ),
                    ],
              ),
            ],
          ),
          if (entry.pitchAccent.isNotEmpty) ...<Widget>[
            const SizedBox(height: HiyoriSpace.xs),
            PitchAccentBlock(
              positions: entry.pitchAccent,
              moraCount: _moraCount(
                entry.reading.isEmpty ? entry.expression : entry.reading,
              ),
              showEnglish: false,
            ),
          ],
          const SizedBox(height: HiyoriSpace.sm),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              _LearningChip(state: entry.learningState, onTap: onCycleState),
              TextButton.icon(
                key: Key('vocabulary-anki-${entry.id}'),
                onPressed: onSendToAnki,
                icon: const Icon(Icons.style_outlined, size: 18),
                label: const Text('Anki'),
              ),
            ],
          ),
          if (entry.meaning.isNotEmpty) ...<Widget>[
            const SizedBox(height: HiyoriSpace.xs),
            Text(entry.meaning, style: tokens.text.bodyMedium),
          ],
          if (entry.sentence.isNotEmpty) ...<Widget>[
            const SizedBox(height: HiyoriSpace.sm),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(
                horizontal: HiyoriSpace.sm,
                vertical: HiyoriSpace.xs,
              ),
              decoration: BoxDecoration(
                color: palette.surfaceSunken,
                borderRadius: BorderRadius.circular(HiyoriRadius.tag),
                border: Border(left: BorderSide(color: palette.accent, width: 3)),
              ),
              child: HiyoriJapaneseText(
                entry.sentence,
                size: HiyoriType.bodySize,
              ),
            ),
          ],
          const SizedBox(height: HiyoriSpace.sm),
          Row(
            children: <Widget>[
              Icon(
                Icons.perm_media_outlined,
                size: 14,
                color: palette.textMuted,
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  <String>[
                    if (entry.sourceTitle.isNotEmpty) entry.sourceTitle,
                    if (entry.hasTimestamp)
                      '${formatTime(entry.startMs)}–${formatTime(entry.endMs)}',
                  ].join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: tokens.text.labelMedium,
                ),
              ),
            ],
          ),
        ],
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
        borderRadius: HiyoriRadius.tagAll,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: HiyoriRadius.tagAll,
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
