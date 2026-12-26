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
    if (mounted) setState(() {});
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

  @override
  Widget build(BuildContext context) {
    // Lazy sections. The page carries ~14 cards, several of them stateful
    // editors; building the whole list on every state change was the settings
    // scroll stutter. ListView.builder only builds what sits near the viewport
    // and wraps each item in its own RepaintBoundary.
    Widget card(Widget child) => RepaintBoundary(child: child);
    final List<Widget Function()> sections = <Widget Function()>[
      () => const PageHeader(eyebrow: 'Settings', title: 'Hybrid controls'),
      () => const SizedBox(height: 18),
      () => card(SectionCard(
            title: 'Tema',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SegmentedButton<HiyoriThemeMode>(
                  segments: HiyoriThemeMode.values
                      .map(
                        (HiyoriThemeMode mode) => ButtonSegment<HiyoriThemeMode>(
                          value: mode,
                          label: Text(mode.label),
                          icon: Icon(switch (mode) {
                            HiyoriThemeMode.system => Icons.brightness_auto,
                            HiyoriThemeMode.light => Icons.light_mode_outlined,
                            HiyoriThemeMode.dark => Icons.dark_mode_outlined,
                          }, size: 18),
                        ),
                      )
                      .toList(),
                  selected: <HiyoriThemeMode>{state.themeMode},
                  showSelectedIcon: false,
                  onSelectionChanged: (Set<HiyoriThemeMode> selection) =>
                      state.setThemeMode(selection.first),
                ),
                const SizedBox(height: HiyoriSpace.xs),
                Text(
                  'Pilihan tema langsung berlaku dan tersimpan di setelan native, '
                  'jadi tetap sama setelah aplikasi dibuka ulang.',
                  style: HiyoriTokens.of(context).text.labelMedium,
                ),
              ],
            ),
          )),
      () => const SizedBox(height: 12),
      () => card(SectionCard(
            title: 'Playback',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Pause on lookup'),
                  subtitle: const Text(
                    'Video berhenti saat dictionary sheet terbuka.',
                  ),
                  value: state.pauseOnLookup,
                  onChanged: state.setPauseOnLookup,
                ),
                const SizedBox(height: HiyoriSpace.xs),
                const Text(
                  'Rasio video',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: HiyoriSpace.xs),
                Wrap(
                  key: const Key('settings-video-aspect'),
                  spacing: 8,
                  runSpacing: 8,
                  children: <String>['auto', ...videoAspectPresets.keys]
                      .map(
                        (String mode) => ChoiceChip(
                          key: Key('settings-aspect-$mode'),
                          selected: state.videoAspectMode == mode,
                          label: Text(mode == 'auto' ? 'Auto' : mode),
                          onSelected: (_) => state.setVideoAspectMode(mode),
                        ),
                      )
                      .toList(),
                ),
                const SizedBox(height: HiyoriSpace.xs),
                Text(
                  'Auto mengikuti ukuran frame video; preset memaksa kotak video '
                  'memakai rasio itu di mode potret.',
                  style: TextStyle(color: _paletteOf(context).textMuted),
                ),
              ],
            ),
          )),
      () => const SizedBox(height: 12),
      () => card(_SubtitleStyleCard(state: state)),
      () => const SizedBox(height: 12),
      () => card(_ReaderSection(state: state)),
      () => const SizedBox(height: 12),
      () => _RetainedEditor(child: DictionarySectionCard(state: state)),
      () => const SizedBox(height: 12),
      () => _RetainedEditor(child: _AnkiSection(state: state)),
      () => const SizedBox(height: 12),
      () => card(SectionCard(
            title: 'Player gestures',
            child: Text(
              'Ketuk video untuk menampilkan kontrol. Ketuk dua kali sisi kiri/kanan untuk mundur atau maju ${state.seekIntervalMs ~/ 1000} detik. Gunakan tombol rotasi untuk mode potret/lanskap dan tombol jendela mengambang untuk PiP.',
              style: TextStyle(color: _paletteOf(context).textMuted),
            ),
          )),
      () => const SizedBox(height: 12),
      () => card(LanguageSelector(state: state)),
      () => const SizedBox(height: 12),
      () => _RetainedEditor(child: SubtitleSourcesCard(state: state)),
      () => const SizedBox(height: 12),
      () => _RetainedEditor(child: AiSettingsCard(state: state)),
    ];
    return ListView.builder(
      key: const Key('settings-list'),
      padding: const EdgeInsets.all(20),
      itemCount: sections.length,
      itemBuilder: (BuildContext context, int index) => sections[index](),
    );
  }
}

/// Build on first scroll into view, retain drafts and loaded (even empty)
/// provider results only for this visit to Settings.
class _RetainedEditor extends StatefulWidget {
  const _RetainedEditor({required this.child});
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
    if (widget.state.subtitleScale != _scale) _scale = widget.state.subtitleScale;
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
    if (widget.state.readerFontScale != _font) _font = widget.state.readerFontScale;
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
            subtitle: const Text('Ruby di atas kanji pada subtitle dan reader.'),
            value: state.furiganaVisible,
            onChanged: (bool value) =>
                state.setReaderPreferences(furigana: value),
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
            Text(progress.operation == 'import'
                ? 'Mengimpor kamus… ${(progress.fraction * 100).round()}%'
                : 'Menyiapkan kamus…'),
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
            hint: Text(state.ankiStatus == AnkiStatus.ready
                ? 'Otomatis (Hiyori)'
                : 'Deck tersedia setelah AnkiDroid siap'),
            items: deckNames
                .map(
                  (String name) => DropdownMenuItem<String>(
                    value: name,
                    child: Text(name),
                  ),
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
                  (String name) => DropdownMenuItem<String>(
                    value: name,
                    child: Text(name),
                  ),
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
                decoration: InputDecoration(
                  labelText: header,
                  isDense: true,
                ),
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
