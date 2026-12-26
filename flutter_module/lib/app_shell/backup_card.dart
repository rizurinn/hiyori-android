part of '../app_shell.dart';

/// One `.zip` with everything the learner made, to save, share or bring back.
class BackupCard extends StatefulWidget {
  const BackupCard({super.key, required this.state});

  final AppState state;

  @override
  State<BackupCard> createState() => _BackupCardState();
}

class _BackupCardState extends State<BackupCard> {
  bool _includeKeys = false;
  bool _busy = false;

  Future<void> _run(Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final HiyoriTokens tokens = HiyoriTokens.of(context);
    final AppState state = widget.state;
    return SectionCard(
      title: 'Cadangan & pemulihan',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            'Satu berkas .zip berisi kartu dan status hafalan, catatan imersi, cache '
            'terjemahan AI, subtitle terpasang, riwayat video, dan pengaturan. '
            'Berkas video dan kamus tidak ikut.',
            style: tokens.text.labelMedium,
          ),
          SwitchListTile(
            key: const Key('backup-include-keys'),
            contentPadding: EdgeInsets.zero,
            title: const Text('Sertakan kunci API'),
            subtitle: Text(
              _includeKeys
                  ? 'Kunci tersimpan tanpa enkripsi. Siapa pun yang memegang berkas ini bisa memakai kuota Anda.'
                  : 'Kunci tidak ikut. Isi lagi setelah memulihkan di ponsel lain.',
              style: _includeKeys
                  ? TextStyle(color: tokens.palette.danger)
                  : null,
            ),
            value: _includeKeys,
            onChanged: (bool value) => setState(() => _includeKeys = value),
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              FilledButton.icon(
                key: const Key('backup-save'),
                onPressed: _busy
                    ? null
                    : () => _run(
                        () => state.exportBackup(includeKeys: _includeKeys),
                      ),
                icon: const Icon(Icons.save_alt_rounded, size: 18),
                label: const Text('Simpan cadangan'),
              ),
              OutlinedButton.icon(
                key: const Key('backup-share'),
                onPressed: _busy
                    ? null
                    : () => _run(
                        () => state.exportBackup(
                          includeKeys: _includeKeys,
                          share: true,
                        ),
                      ),
                icon: const Icon(Icons.share_outlined, size: 18),
                label: const Text('Bagikan'),
              ),
              OutlinedButton.icon(
                key: const Key('backup-restore'),
                onPressed: _busy ? null : _restore,
                icon: const Icon(Icons.settings_backup_restore_rounded, size: 18),
                label: const Text('Pulihkan'),
              ),
            ],
          ),
          if (_busy) ...const <Widget>[
            SizedBox(height: HiyoriSpace.sm),
            LinearProgressIndicator(),
          ],
        ],
      ),
    );
  }

  Future<void> _restore() async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: const Text('Pulihkan cadangan?'),
        content: const Text(
          'Isi cadangan ditambahkan ke data di ponsel ini. Kartu, terjemahan, dan '
          'kunci API yang sudah ada tidak dihapus, tetapi pengaturan tampilan dan '
          'pemutar diganti dengan isi cadangan.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            key: const Key('backup-restore-accept'),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Pilih berkas'),
          ),
        ],
      ),
    );
    if (confirmed == true) await _run(widget.state.importBackup);
  }
}
