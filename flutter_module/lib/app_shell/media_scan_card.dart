part of '../app_shell.dart';

/// Where Hiyori looks for videos and what it leaves out. Every change is saved and scanned at once.
class MediaScanCard extends StatefulWidget {
  const MediaScanCard({super.key, required this.state});

  final AppState state;

  @override
  State<MediaScanCard> createState() => _MediaScanCardState();
}

class _MediaScanCardState extends State<MediaScanCard> {
  final TextEditingController _keyword = TextEditingController();

  /// Storage access is granted on a system page outside the app.
  late final AppLifecycleListener _lifecycle = AppLifecycleListener(
    onResume: _onResume,
  );

  AppState get state => widget.state;

  @override
  void initState() {
    super.initState();
    _lifecycle;
    state.addListener(_onStateChanged);
    if (state.scanSettings == null) unawaited(state.loadScanSettings());
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    state.removeListener(_onStateChanged);
    _keyword.dispose();
    super.dispose();
  }

  void _onStateChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _onResume() async {
    final Object? before = state.scanSettings?['allFiles'];
    await state.loadScanSettings();
    final Map<Object?, Object?>? now = state.scanSettings;
    if (now != null && now['allFiles'] != before && now['enabled'] == true) {
      await state.scanMedia();
    }
  }

  Future<void> _save(Map<String, Object?> change) =>
      state.changeScan('saveScanSettings', change);

  /// `primary:Anime/Show` as a person would say it.
  static String _folderName(String path) {
    if (path == 'primary:') return 'Penyimpanan internal';
    return path.replaceFirst('primary:', '').replaceFirst(':', ' › ');
  }

  void _addKeyword(List<String> keywords) {
    final String word = _keyword.text.trim();
    if (word.isEmpty) return;
    _keyword.clear();
    if (keywords.any((String k) => k.toLowerCase() == word.toLowerCase())) return;
    _save({'keywords': [...keywords, word]});
  }

  @override
  Widget build(BuildContext context) {
    final HiyoriTokens tokens = HiyoriTokens.of(context);
    final Map<Object?, Object?>? settings = state.scanSettings;
    if (settings == null) {
      return const SectionCard(
        title: 'Pemindaian media',
        child: Text('Memuat pengaturan pemindaian…'),
      );
    }
    List<String> strings(String name) =>
        (settings[name] as List<Object?>? ?? const <Object?>[])
            .map((Object? value) => value.toString())
            .toList();
    final List<Map<Object?, Object?>> folders = _mapList(settings['folders']);
    final List<String> excluded = strings('excludedFolders');
    final List<String> keywords = strings('keywords');
    final int minimum = (settings['minDurationMs'] as num?)?.toInt() ?? 60000;
    final int hidden = (settings['hidden'] as num?)?.toInt() ?? 0;
    final bool gallery = settings['gallery'] == true;
    final bool allFiles = settings['allFiles'] == true;
    Widget heading(String text) => Padding(
      padding: const EdgeInsets.only(top: HiyoriSpace.sm),
      child: Text(text, style: tokens.text.titleSmall),
    );
    Widget folderRow({
      required String label,
      required VoidCallback onRemove,
      String? problem,
    }) => ListTile(
      contentPadding: EdgeInsets.zero,
      dense: true,
      leading: const Icon(Icons.folder_outlined),
      title: Text(label),
      subtitle: problem == null
          ? null
          : Text(problem, style: TextStyle(color: tokens.palette.danger)),
      trailing: IconButton(
        tooltip: 'Hapus $label dari daftar',
        icon: const Icon(Icons.close_rounded, size: 18),
        onPressed: onRemove,
      ),
    );
    return SectionCard(
      title: 'Pemindaian media',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SwitchListTile(
            key: const Key('scan-gallery'),
            contentPadding: EdgeInsets.zero,
            title: const Text('Galeri video Android'),
            subtitle: Text(
              gallery && settings['galleryAccess'] == 'none'
                  ? 'Izin video dicabut. Matikan lalu nyalakan lagi.'
                  : gallery && settings['galleryAccess'] == 'partial'
                  ? 'Hanya video yang Anda pilih di dialog izin.'
                  : 'Termasuk video kamera dan rekaman layar.',
            ),
            value: gallery,
            onChanged: state.setGalleryScan,
          ),
          heading('Folder pilihan'),
          for (final Map<Object?, Object?> folder in folders)
            folderRow(
              label: _folderName('${folder['label']}'),
              problem: folder['readable'] == false
                  ? 'Izin hilang. Hapus lalu tambahkan lagi.'
                  : null,
              onRemove: () => _save({'removeFolder': folder['uri']}),
            ),
          TextButton.icon(
            key: const Key('scan-add-folder'),
            onPressed: () => state.changeScan('pickScanFolder'),
            icon: const Icon(Icons.create_new_folder_outlined, size: 18),
            label: const Text('Tambah folder'),
          ),
          Text(
            'Subtitle .srt, .ass, atau .vtt dengan nama serupa di folder yang sama ditautkan otomatis.',
            style: tokens.text.labelMedium,
          ),
          heading('Durasi minimal'),
          const SizedBox(height: HiyoriSpace.xs),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              for (final (int ms, String label) in const <(int, String)>[
                (0, 'Semua'),
                (30000, '30 dtk'),
                (60000, '60 dtk'),
                (180000, '3 mnt'),
                (600000, '10 mnt'),
              ])
                ChoiceChip(
                  key: Key('scan-minimum-$ms'),
                  label: Text(label),
                  selected: minimum == ms,
                  onSelected: (_) => _save({'minDurationMs': ms}),
                ),
            ],
          ),
          heading('Folder dikecualikan'),
          for (final String folder in excluded)
            folderRow(
              label: _folderName(folder),
              onRemove: () => _save({'removeExcluded': folder}),
            ),
          TextButton.icon(
            key: const Key('scan-exclude-folder'),
            onPressed: () =>
                state.changeScan('pickScanFolder', {'exclude': true}),
            icon: const Icon(Icons.folder_off_outlined, size: 18),
            label: const Text('Kecualikan folder'),
          ),
          heading('Kata kunci dikecualikan'),
          TextField(
            key: const Key('scan-keyword'),
            controller: _keyword,
            onSubmitted: (_) => _addKeyword(keywords),
            decoration: InputDecoration(
              hintText: 'Contoh: NCOP, trailer, sample',
              isDense: true,
              suffixIcon: IconButton(
                tooltip: 'Tambah kata kunci',
                icon: const Icon(Icons.add_rounded),
                onPressed: () => _addKeyword(keywords),
              ),
            ),
          ),
          const SizedBox(height: HiyoriSpace.xs),
          Wrap(
            spacing: 8,
            children: <Widget>[
              for (final String word in keywords)
                Chip(
                  label: Text(word),
                  onDeleted: () => _save({
                    'keywords': keywords.where((String k) => k != word).toList(),
                  }),
                ),
            ],
          ),
          heading('Akses seluruh penyimpanan'),
          const SizedBox(height: HiyoriSpace.xxs),
          Text(
            allFiles
                ? 'Aktif. Subtitle di samping video galeri ikut terbaca.'
                : 'Opsional. Diperlukan hanya agar subtitle di samping video galeri terbaca. '
                      'Folder pilihan tidak membutuhkannya.',
            style: tokens.text.labelMedium,
          ),
          if (!allFiles)
            TextButton.icon(
              key: const Key('scan-all-files'),
              onPressed: () =>
                  hiyoriChannel.invokeMethod<void>('openAllFilesAccess'),
              icon: const Icon(Icons.open_in_new_rounded, size: 18),
              label: const Text('Buka pengaturan izin'),
            ),
          const SizedBox(height: HiyoriSpace.sm),
          Wrap(
            spacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              FilledButton.icon(
                key: const Key('scan-now'),
                onPressed: state.scanning || settings['enabled'] != true
                    ? null
                    : state.scanMedia,
                icon: const Icon(Icons.radar_rounded, size: 18),
                label: Text(state.scanning ? 'Memindai…' : 'Pindai sekarang'),
              ),
              Text('${settings['videos'] ?? 0} video'),
              if (hidden > 0)
                TextButton(
                  key: const Key('scan-show-hidden'),
                  onPressed: () => _save({'showHidden': true}),
                  child: Text('Tampilkan lagi $hidden yang dihapus'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
