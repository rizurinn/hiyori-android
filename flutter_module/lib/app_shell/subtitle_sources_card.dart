part of '../app_shell.dart';

/// Online subtitle source configuration: switches and the Jimaku API key (BYOK).
class SubtitleSourcesCard extends StatefulWidget {
  const SubtitleSourcesCard({super.key, required this.state});

  final AppState state;

  @override
  State<SubtitleSourcesCard> createState() => _SubtitleSourcesCardState();
}

class _SubtitleSourcesCardState extends State<SubtitleSourcesCard> {
  final TextEditingController _jimakuKey = TextEditingController();
  bool _jimakuKeySet = false;
  bool _saving = false;
  bool _ajatt = true;
  bool _jimaku = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    await widget.state.loadSubtitleSourceSettings();
    if (!mounted) return;
    setState(() {
      _ajatt = widget.state.ajattEnabled;
      _jimaku = widget.state.jimakuEnabled;
      _jimakuKeySet = widget.state.jimakuApiKeySet;
    });
  }

  @override
  void dispose() {
    _jimakuKey.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);
    final key = _jimakuKey.text.trim();
    final ok = await widget.state.saveSubtitleSourceSettings(
      jimakuApiKey: key,
      ajattEnabled: _ajatt,
      jimakuEnabled: _jimaku,
    );
    if (!mounted) return;
    setState(() {
      _saving = false;
      _jimakuKeySet = widget.state.jimakuApiKeySet;
      _jimakuKey.clear();
    });
    if (ok) {
      await showDialog<void>(
        context: context,
        builder: (BuildContext dialogContext) => AlertDialog(
          key: const Key('subtitle-sources-save-confirm'),
          title: const Text('Pengaturan subtitle online berhasil disimpan'),
          content: const Text(
            'Pencarian online akan memakai konfigurasi ini pada pencarian berikutnya.',
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('OK'),
            ),
          ],
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = HiyoriTokens.of(context);
    return SectionCard(
      title: 'Sumber Subtitle Online',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SwitchListTile(
            key: const Key('subtitle-ajatt-enabled'),
            contentPadding: EdgeInsets.zero,
            title: const Text('AJATT'),
            subtitle: const Text(
              'Anime Jepang tanpa akun. Katalog disimpan 6 jam.',
            ),
            value: _ajatt,
            onChanged: _saving ? null : (v) => setState(() => _ajatt = v),
          ),
          SwitchListTile(
            key: const Key('subtitle-jimaku-enabled'),
            contentPadding: EdgeInsets.zero,
            title: const Text('Jimaku'),
            subtitle: const Text('Digunakan jika API key tersedia.'),
            value: _jimaku,
            onChanged: _saving ? null : (v) => setState(() => _jimaku = v),
          ),
          TextField(
            key: const Key('jimaku-api-key-field'),
            controller: _jimakuKey,
            obscureText: true,
            enableSuggestions: false,
            autocorrect: false,
            decoration: InputDecoration(
              labelText: 'Jimaku API Key',
              hintText: _jimakuKeySet
                  ? 'Tersimpan — isi untuk mengganti'
                  : 'Tempel API key dari jimaku.cc',
              helperText: _jimakuKeySet
                  ? 'API key tersimpan. Kosongkan untuk mempertahankan key lama.'
                  : 'Dapatkan API key gratis di jimaku.cc (Settings → API Key).',
              helperMaxLines: 2,
            ),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => widget.state.openSubtitleSearch('nekomoe'),
              icon: const Icon(Icons.open_in_new_rounded, size: 18),
              label: const Text('Buka Nekomoe JPSC di browser'),
            ),
          ),
          const SizedBox(height: HiyoriSpace.xs),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Subtitle dari berkas sendiri tetap bisa dipakai tanpa koneksi.',
                  style: palette.text.labelMedium,
                ),
              ),
              const SizedBox(width: HiyoriSpace.sm),
              FilledButton.icon(
                key: const Key('subtitle-sources-save'),
                onPressed: _saving ? null : _save,
                icon: const Icon(Icons.save_outlined, size: 18),
                label: Text(_saving ? 'Menyimpan…' : 'Simpan'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
