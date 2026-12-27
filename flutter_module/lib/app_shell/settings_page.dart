part of '../app_shell.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key, required this.state});

  final AppState state;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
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
  void didUpdateWidget(covariant SettingsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.state, widget.state)) {
      oldWidget.state.removeListener(_onStateChanged);
      state.addListener(_onStateChanged);
    }
  }

  @override
  void dispose() {
    state.removeListener(_onStateChanged);
    super.dispose();
  }

  /// Open groups. Only what is open gets built, so the page stays light with all its editors.
  final Set<String> _open = <String>{};

  @override
  Widget build(BuildContext context) {
    final HiyoriTokens tokens = HiyoriTokens.of(context);
    Widget card(Widget child) => RepaintBoundary(child: child);
    final List<(IconData, String, String, List<Widget Function()>)> groups =
        <(IconData, String, String, List<Widget Function()>)>[
          (
            Icons.palette_outlined,
            'Tampilan',
            'Tema, bahasa, ukuran teks, furigana',
            <Widget Function()>[
              () => card(_ThemeCard(state: state)),
              () => card(LanguageSelector(state: state)),
              () => card(_ReaderSection(state: state)),
            ],
          ),
          (
            Icons.subtitles_outlined,
            'Pemutar dan subtitle',
            'Jeda otomatis, gaya subtitle, sumber online',
            <Widget Function()>[
              () => card(
                SectionCard(
                  title: 'Saat mencari kata',
                  child: SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Jeda video'),
                    subtitle: const Text(
                      'Video berhenti selama kamus terbuka.',
                    ),
                    value: state.pauseOnLookup,
                    onChanged: state.setPauseOnLookup,
                  ),
                ),
              ),
              () => card(_SubtitleStyleCard(state: state)),
              () => SubtitleSourcesCard(state: state),
            ],
          ),
          (
            Icons.folder_open_rounded,
            'Pindai media',
            'Folder video, galeri, saringan',
            <Widget Function()>[() => MediaScanCard(state: state)],
          ),
          (
            Icons.menu_book_outlined,
            'Kamus',
            'JMdict dan kamus Yomichan',
            <Widget Function()>[() => DictionarySectionCard(state: state)],
          ),
          (
            Icons.translate_rounded,
            'Terjemahan AI',
            'Platform, kunci API, bahasa tujuan',
            <Widget Function()>[() => AiSettingsCard(state: state)],
          ),
          (
            Icons.style_outlined,
            'AnkiDroid',
            'Dek, tipe catatan, pemetaan',
            <Widget Function()>[() => _AnkiSection(state: state)],
          ),
          (
            Icons.shield_outlined,
            'Cadangan',
            'Simpan, bagikan, atau pulihkan data',
            <Widget Function()>[() => BackupCard(state: state)],
          ),
        ];
    // Keyed, so opening one group never rebuilds the editors of another and drops what was typed.
    final List<(String, Widget Function())> rows =
        <(String, Widget Function())>[
          (
            'judul',
            () => const Padding(
              padding: EdgeInsets.only(bottom: HiyoriSpace.sm),
              child: PageHeader(title: 'Pengaturan'),
            ),
          ),
          for (final (icon, title, summary, cards) in groups) ...[
            (
              title,
              () => _GroupTile(
                icon: icon,
                title: title,
                summary: summary,
                open: _open.contains(title),
                onTap: () => setState(
                  () => _open.contains(title)
                      ? _open.remove(title)
                      : _open.add(title),
                ),
              ),
            ),
            if (_open.contains(title))
              for (final (int index, Widget Function() build) in cards.indexed)
                (
                  '$title $index',
                  () => Padding(
                    padding: const EdgeInsets.only(bottom: HiyoriSpace.sm),
                    child: build(),
                  ),
                ),
          ],
          (
            'teru',
            () => Padding(
              padding: const EdgeInsets.only(top: HiyoriSpace.lg),
              child: Column(
                children: <Widget>[
                  const Teru(size: 72),
                  const SizedBox(height: HiyoriSpace.xs),
                  Text(
                    'Hiyori (日和): hari yang cerah',
                    style: tokens.text.labelMedium,
                  ),
                ],
              ),
            ),
          ),
        ];
    return KeyedSubtree(
      key: ValueKey<int>(state.restores),
      child: ListView.builder(
        key: const Key('settings-list'),
        padding: const EdgeInsets.fromLTRB(
          HiyoriSpace.md,
          HiyoriSpace.lg,
          HiyoriSpace.md,
          HiyoriSpace.xl,
        ),
        itemCount: rows.length,
        findChildIndexCallback: (Key key) {
          final int index = rows.indexWhere(
            ((String, Widget Function()) row) =>
                ValueKey<String>(row.$1) == key,
          );
          return index < 0 ? null : index;
        },
        itemBuilder: (BuildContext context, int index) => _RetainedEditor(
          key: ValueKey<String>(rows[index].$1),
          child: rows[index].$2(),
        ),
      ),
    );
  }
}

/// A settings group: icon, name and what is inside. A tap opens its cards right below.
class _GroupTile extends StatelessWidget {
  const _GroupTile({
    required this.icon,
    required this.title,
    required this.summary,
    required this.open,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String summary;
  final bool open;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final HiyoriTokens tokens = HiyoriTokens.of(context);
    final HiyoriPalette palette = tokens.palette;
    return Semantics(
      button: true,
      expanded: open,
      child: InkWell(
        key: Key('settings-group-$title'),
        borderRadius: HiyoriRadius.cardAll,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: HiyoriSpace.sm),
          child: Row(
            children: <Widget>[
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: open ? palette.accent : palette.accentSoft,
                  borderRadius: HiyoriRadius.buttonAll,
                ),
                child: Icon(
                  icon,
                  size: 22,
                  color: open ? palette.textOnAccent : palette.accent,
                ),
              ),
              const SizedBox(width: HiyoriSpace.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(title, style: tokens.text.titleMedium),
                    Text(
                      summary,
                      style: TextStyle(fontSize: 13, color: palette.textMuted),
                    ),
                  ],
                ),
              ),
              AnimatedRotation(
                turns: open ? 0.5 : 0,
                duration: HiyoriMotion.respect(context, HiyoriMotion.state),
                child: Icon(
                  Icons.expand_more_rounded,
                  color: palette.textMuted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ThemeCard extends StatelessWidget {
  const _ThemeCard({required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) => SectionCard(
    title: 'Tema',
    child: SegmentedButton<HiyoriThemeMode>(
      segments: <ButtonSegment<HiyoriThemeMode>>[
        for (final HiyoriThemeMode mode in HiyoriThemeMode.values)
          ButtonSegment<HiyoriThemeMode>(
            value: mode,
            label: Text(mode.label),
            icon: Icon(switch (mode) {
              HiyoriThemeMode.system => Icons.brightness_auto,
              HiyoriThemeMode.light => Icons.light_mode_outlined,
              HiyoriThemeMode.dark => Icons.dark_mode_outlined,
            }, size: 18),
          ),
      ],
      selected: <HiyoriThemeMode>{state.themeMode},
      showSelectedIcon: false,
      onSelectionChanged: (Set<HiyoriThemeMode> selection) =>
          state.setThemeMode(selection.first),
    ),
  );
}

/// Build on first scroll into view, retain drafts and loaded (even empty)
/// provider results only for this visit to Settings.
class _RetainedEditor extends StatefulWidget {
  const _RetainedEditor({super.key, required this.child});
  final Widget child;

  @override
  State<_RetainedEditor> createState() => _RetainedEditorState();
}

class _RetainedEditorState extends State<_RetainedEditor>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}

/// Subtitle style card. Owns the drag value locally so a slider tick repaints
/// this card instead of the whole app-wide notifier tree.
class _SubtitleStyleCard extends StatefulWidget {
  const _SubtitleStyleCard({required this.state});

  final AppState state;

  @override
  State<_SubtitleStyleCard> createState() => _SubtitleStyleCardState();
}

class _SubtitleStyleCardState extends State<_SubtitleStyleCard> {
  late double _scale = widget.state.subtitleScale;
  late double _padding = widget.state.subtitleBottomPadding;

  @override
  void didUpdateWidget(covariant _SubtitleStyleCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    // An external change (reset button, bootstrap, player sheet) wins over the
    // last drag value.
    if (widget.state.subtitleScale != _scale) {
      _scale = widget.state.subtitleScale;
    }
    if (widget.state.subtitleBottomPadding != _padding) {
      _padding = widget.state.subtitleBottomPadding;
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppState state = widget.state;
    return SectionCard(
      title: 'Tampilan subtitle',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            height: 150,
            decoration: BoxDecoration(
              color: Colors.black,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Stack(
              children: [
                Positioned(
                  left: 12,
                  right: 12,
                  bottom: 150 * _padding,
                  child: Text(
                    state.language == StudyLanguage.japanese
                        ? '今日はいい日和ですね。'
                        : '今天天气很好。',
                    key: const Key('subtitle-style-preview'),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 20 * _scale,
                      fontWeight: FontWeight.w700,
                      shadows: const [
                        Shadow(color: Colors.black, blurRadius: 6),
                        Shadow(color: Colors.black, offset: Offset(1, 1)),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              const Expanded(child: Text('Ukuran subtitle')),
              Text('${_scale.toStringAsFixed(2)}x'),
            ],
          ),
          Slider(
            key: const Key('subtitle-scale-slider'),
            value: _scale,
            min: 0.75,
            max: 2,
            divisions: 10,
            label: '${_scale.toStringAsFixed(2)}x',
            onChanged: (double value) {
              setState(() => _scale = value);
              state.setSubtitlePreferences(scale: value, quiet: true);
            },
          ),
          Row(
            children: [
              const Expanded(child: Text('Posisi dari bawah')),
              Text('${(_padding * 100).round()}%'),
            ],
          ),
          Slider(
            key: const Key('subtitle-position-slider'),
            value: _padding,
            min: 0.02,
            max: 0.45,
            divisions: 43,
            label: '${(_padding * 100).round()}%',
            onChanged: (double value) {
              setState(() => _padding = value);
              state.setSubtitlePreferences(bottomPadding: value, quiet: true);
            },
          ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              key: const Key('subtitle-style-reset'),
              onPressed: () {
                setState(() {
                  _scale = 1;
                  _padding = 0.08;
                });
                state.setSubtitlePreferences(scale: 1, bottomPadding: 0.08);
              },
              icon: const Icon(Icons.restart_alt),
              label: const Text('Reset subtitle'),
            ),
          ),
          Text(
            'Berlaku untuk overlay ASS/SRT/VTT dan subtitle internal Media3.',
            style: TextStyle(color: _paletteOf(context).textMuted),
          ),
        ],
      ),
    );
  }
}

/// Reader typography: font scale, ruby scale, furigana and pitch toggles.
class _ReaderSection extends StatefulWidget {
  const _ReaderSection({required this.state});

  final AppState state;

  @override
  State<_ReaderSection> createState() => _ReaderSectionState();
}

class _ReaderSectionState extends State<_ReaderSection> {
  late double _font = widget.state.readerFontScale;
  late double _ruby = widget.state.rubyScale;

  @override
  void didUpdateWidget(covariant _ReaderSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.state.readerFontScale != _font) {
      _font = widget.state.readerFontScale;
    }
    if (widget.state.rubyScale != _ruby) _ruby = widget.state.rubyScale;
  }

  @override
  Widget build(BuildContext context) {
    final AppState state = widget.state;
    final HiyoriTokens tokens = HiyoriTokens.of(context);
    final HiyoriPalette palette = tokens.palette;
    return SectionCard(
      title: 'Tampilan pembaca',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(HiyoriSpace.sm),
            decoration: BoxDecoration(
              color: palette.surfaceSunken,
              borderRadius: HiyoriRadius.cardAll,
            ),
            child: HiyoriJapaneseText(
              '今日はいい日和ですね。',
              key: const Key('reader-style-preview'),
              size: HiyoriType.bodySize * _font,
            ),
          ),
          const SizedBox(height: HiyoriSpace.sm),
          Row(
            children: <Widget>[
              const Expanded(child: Text('Ukuran teks Jepang')),
              Text('${(_font * 100).round()}%'),
            ],
          ),
          Slider(
            key: const Key('reader-font-slider'),
            value: _font,
            min: 0.85,
            max: 1.6,
            divisions: 15,
            label: '${(_font * 100).round()}%',
            onChanged: (double value) {
              setState(() => _font = value);
              state.setReaderPreferences(fontScale: value, quiet: true);
            },
          ),
          Row(
            children: <Widget>[
              const Expanded(child: Text('Ukuran furigana')),
              Text('${(_ruby * 100).round()}%'),
            ],
          ),
          Slider(
            key: const Key('reader-ruby-slider'),
            value: _ruby,
            min: 0.5,
            max: 0.9,
            divisions: 8,
            label: '${(_ruby * 100).round()}%',
            onChanged: (double value) {
              setState(() => _ruby = value);
              state.setReaderPreferences(rubyScale: value, quiet: true);
            },
          ),
          SwitchListTile(
            key: const Key('reader-furigana-toggle'),
            contentPadding: EdgeInsets.zero,
            title: const Text('Furigana'),
            subtitle: const Text(
              'Bacaan kecil di atas kanji.',
            ),
            value: state.furiganaVisible,
            onChanged: (bool value) =>
                state.setReaderPreferences(furigana: value),
          ),
          SwitchListTile(
            key: const Key('reader-known-toggle'),
            contentPadding: EdgeInsets.zero,
            title: const Text('Sembunyikan bacaan kata hafal'),
            subtitle: const Text(
              'Kata berstatus Hafal tampil tanpa furigana dan romaji. Ketuk kata untuk melihat bacaannya.',
            ),
            value: state.hideKnownReadings,
            onChanged: (bool value) =>
                state.setReaderPreferences(hideKnown: value),
          ),
          SwitchListTile(
            key: const Key('reader-pitch-toggle'),
            contentPadding: EdgeInsets.zero,
            title: const Text('Pitch accent'),
            subtitle: const Text('Kontur nada pada kartu kamus dan kosakata.'),
            value: state.pitchVisible,
            onChanged: (bool value) => state.setReaderPreferences(pitch: value),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              key: const Key('reader-style-reset'),
              onPressed: () {
                setState(() {
                  _font = 1;
                  _ruby = 0.7;
                });
                state.setReaderPreferences(
                  fontScale: 1,
                  rubyScale: 0.7,
                  furigana: true,
                  pitch: true,
                );
              },
              icon: const Icon(Icons.restart_alt),
              label: const Text('Reset tampilan'),
            ),
          ),
        ],
      ),
    );
  }
}

/// Installed dictionaries: order, enable switches and Yomichan import.
class DictionarySectionCard extends StatefulWidget {
  const DictionarySectionCard({super.key, required this.state});

  final AppState state;

  @override
  State<DictionarySectionCard> createState() => _DictionarySectionState();
}

class _DictionarySectionState extends State<DictionarySectionCard> {
  AppState get state => widget.state;

  @override
  void initState() {
    super.initState();
    state.addListener(_onStateChanged);
    if (state.dictionaries.isEmpty) {
      state.refreshDictionaries();
    }
  }

  void _onStateChanged() {
    if (mounted) setState(() {});
  }

  @override
  void didUpdateWidget(covariant DictionarySectionCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.state, widget.state)) {
      oldWidget.state.removeListener(_onStateChanged);
      state.addListener(_onStateChanged);
    }
  }

  @override
  void dispose() {
    state.removeListener(_onStateChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final HiyoriTokens tokens = HiyoriTokens.of(context);
    final DictionaryImportProgress? progress = state.dictionaryImport;
    return SectionCard(
      title: 'Kamus offline',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          if (progress != null) ...<Widget>[
            Text(
              progress.operation == 'import'
                  ? 'Mengimpor kamus… ${(progress.fraction * 100).round()}%'
                  : 'Menyiapkan kamus…',
            ),
            const SizedBox(height: HiyoriSpace.xxs),
            LinearProgressIndicator(value: progress.fraction),
            const SizedBox(height: HiyoriSpace.sm),
          ],
          if (state.dictionaries.isEmpty)
            Text(
              'Belum ada kamus terpasang. JMdict (EDRDG, CC BY-SA) berisi arti '
              'dalam bahasa Inggris, sekitar 10 MB unduhan.',
              style: tokens.text.labelMedium,
            )
          else
            ...state.dictionaries.map(
              (DictionaryInfo info) => Row(
                key: Key('dictionary-row-${info.id}'),
                children: <Widget>[
                  Expanded(
                    child: SwitchListTile(
                      key: Key('dictionary-toggle-${info.id}'),
                      contentPadding: EdgeInsets.zero,
                      title: Text(info.title),
                      subtitle: Text(
                        <String>[
                          if (info.revision.isNotEmpty) info.revision,
                          '${info.termCount} entri',
                          'prioritas ${info.priority}',
                        ].join(' · '),
                      ),
                      value: info.enabled,
                      onChanged: progress != null
                          ? null
                          : (bool value) =>
                                state.setDictionaryEnabled(info, value),
                    ),
                  ),
                  IconButton(
                    key: Key('dictionary-delete-${info.id}'),
                    tooltip: 'Hapus kamus',
                    icon: const Icon(Icons.delete_outline, size: 18),
                    color: tokens.palette.danger,
                    onPressed: progress != null
                        ? null
                        : () => _confirmDelete(info),
                  ),
                ],
              ),
            ),
          const SizedBox(height: HiyoriSpace.xs),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              if (state.dictionaryMissing)
                FilledButton.icon(
                  key: const Key('dictionary-download'),
                  onPressed: progress != null ? null : state.downloadDictionary,
                  icon: const Icon(Icons.download_rounded, size: 18),
                  label: const Text('Unduh JMdict'),
                ),
              OutlinedButton.icon(
                key: const Key('dictionary-refresh'),
                onPressed: state.refreshDictionaries,
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('Muat ulang'),
              ),
              FilledButton.tonalIcon(
                key: const Key('dictionary-import'),
                onPressed: progress != null ? null : state.importDictionary,
                icon: const Icon(Icons.unarchive_outlined, size: 18),
                label: const Text('Impor Yomichan .zip'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// Two-step delete: the row asks once, the dialog confirms, then the native
  /// store drops the dictionary and its terms.
  Future<void> _confirmDelete(DictionaryInfo info) async {
    final HiyoriTokens tokens = HiyoriTokens.of(context);
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        key: const Key('dictionary-delete-confirm'),
        title: const Text('Hapus kamus?'),
        content: Text(
          '${info.title} dan ${info.termCount} entrinya akan dihapus dari '
          'perangkat. Kamus bisa diimpor ulang kapan saja.',
          style: tokens.text.bodyMedium,
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            key: const Key('dictionary-delete-accept'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await state.deleteDictionary(info);
  }
}

/// AnkiDroid status, deck/note type choice and per-field mapping.
class _AnkiSection extends StatefulWidget {
  const _AnkiSection({required this.state});

  final AppState state;

  @override
  State<_AnkiSection> createState() => _AnkiSectionState();
}

class _AnkiSectionState extends State<_AnkiSection> {
  static const List<(String, String)> _fields = <(String, String)>[
    ('word', 'Word'),
    ('reading', 'Reading'),
    ('pitch', 'Pitch Accent'),
    ('meaning', 'Meaning'),
    ('sentence', 'Sentence'),
    ('source', 'Source'),
    ('timestamp', 'Timestamp'),
    ('extra', 'Extra'),
    ('ai_translation', 'AI Translation'),
    ('audio', 'Audio'),
    ('image', 'Image'),
  ];

  late final Map<String, TextEditingController> _controllers = {
    for (final (String key, String header) in _fields)
      key: TextEditingController(
        text: widget.state.ankiMapping.fields[key] ?? header,
      ),
  };
  String _deck = '';
  String _noteType = '';

  AppState get state => widget.state;

  @override
  void initState() {
    super.initState();
    _deck = state.ankiMapping.deckName;
    _noteType = state.ankiMapping.noteType;
    if (state.ankiDecks.isEmpty) {
      state.refreshAnki();
    }
  }

  @override
  void dispose() {
    for (final TextEditingController controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    await state.saveAnkiMapping(
      AnkiMapping(
        deckName: _deck,
        noteType: _noteType,
        fields: <String, String>{
          for (final MapEntry<String, TextEditingController> entry
              in _controllers.entries)
            entry.key: entry.value.text.trim(),
        },
      ),
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Pemetaan field Anki disimpan.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final HiyoriTokens tokens = HiyoriTokens.of(context);
    final HiyoriPalette palette = tokens.palette;
    final List<String> deckNames = state.ankiDecks
        .map((AnkiCollectionEntry entry) => entry.name)
        .toList(growable: false);
    final List<String> modelNames = state.ankiModels
        .map((AnkiCollectionEntry entry) => entry.name)
        .toList(growable: false);
    return SectionCard(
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
              IconButton(
                tooltip: 'Periksa AnkiDroid',
                onPressed: state.refreshAnki,
                icon: const Icon(Icons.refresh_rounded),
              ),
            ],
          ),
          if (state.ankiStatus == AnkiStatus.notInstalled)
            Padding(
              padding: const EdgeInsets.only(top: HiyoriSpace.xs),
              child: Text(
                'Pasang AnkiDroid dari Play Store untuk ekspor langsung. '
                'Tanpa AnkiDroid, Hiyori membagikan dek TSV lewat share sheet.',
                style: tokens.text.labelMedium,
              ),
            ),
          if (state.ankiStatus == AnkiStatus.permissionMissing)
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton.tonalIcon(
                key: const Key('anki-permission'),
                onPressed: state.requestAnkiPermission,
                icon: const Icon(Icons.verified_user_outlined),
                label: const Text('Izinkan akses AnkiDroid'),
              ),
            ),
          const SizedBox(height: HiyoriSpace.sm),
          SwitchListTile(
            key: const Key('anki-media-toggle'),
            contentPadding: EdgeInsets.zero,
            value: state.ankiMediaEnabled,
            title: const Text('Sertakan audio + frame saat mining'),
            subtitle: const Text(
              'Potongan audio cue (.m4a) dan tangkapan frame (.jpg) ikut dikirim ke AnkiDroid.',
            ),
            onChanged: (bool value) =>
                setState(() => state.ankiMediaEnabled = value),
          ),
          DropdownButtonFormField<String>(
            key: const Key('anki-deck-picker'),
            isExpanded: true,
            initialValue: deckNames.contains(_deck) ? _deck : null,
            decoration: const InputDecoration(labelText: 'Deck tujuan'),
            hint: Text(
              state.ankiStatus == AnkiStatus.ready
                  ? 'Otomatis (Hiyori)'
                  : 'Deck tersedia setelah AnkiDroid siap',
            ),
            items: deckNames
                .map(
                  (String name) =>
                      DropdownMenuItem<String>(value: name, child: Text(name)),
                )
                .toList(),
            onChanged: (String? value) => setState(() => _deck = value ?? ''),
          ),
          const SizedBox(height: HiyoriSpace.sm),
          DropdownButtonFormField<String>(
            key: const Key('anki-note-type-picker'),
            isExpanded: true,
            initialValue: modelNames.contains(_noteType) ? _noteType : null,
            decoration: const InputDecoration(labelText: 'Tipe catatan'),
            hint: const Text('Otomatis (Hiyori)'),
            items: modelNames
                .map(
                  (String name) =>
                      DropdownMenuItem<String>(value: name, child: Text(name)),
                )
                .toList(),
            onChanged: (String? value) =>
                setState(() => _noteType = value ?? ''),
          ),
          const SizedBox(height: HiyoriSpace.sm),
          Text('Pemetaan field', style: tokens.text.titleSmall),
          const SizedBox(height: HiyoriSpace.xxs),
          Text(
            'Isi dengan nama field pada tipe catatan Anki. Kosongkan yang tidak '
            'dipakai.',
            style: tokens.text.labelMedium,
          ),
          for (final (String key, String header) in _fields)
            Padding(
              padding: const EdgeInsets.only(top: HiyoriSpace.xs),
              child: TextField(
                key: Key('anki-field-$key'),
                controller: _controllers[key],
                decoration: InputDecoration(labelText: header, isDense: true),
              ),
            ),
          const SizedBox(height: HiyoriSpace.sm),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              FilledButton.icon(
                key: const Key('anki-save-mapping'),
                onPressed: _save,
                icon: const Icon(Icons.save_outlined),
                label: const Text('Simpan pemetaan'),
              ),
              Text(
                '${state.vocabulary.length} kata siap',
                style: TextStyle(color: palette.textMuted),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
