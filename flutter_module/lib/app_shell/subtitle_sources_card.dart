part of '../app_shell.dart';

/// Online subtitle source configuration: Jimaku API key (BYOK) and the
/// Kitsunekko base URL / mirror.
class SubtitleSourcesCard extends StatefulWidget {
  const SubtitleSourcesCard({super.key, required this.state});

  final AppState state;

  @override
  State<SubtitleSourcesCard> createState() => _SubtitleSourcesCardState();
}

class _SubtitleSourcesCardState extends State<SubtitleSourcesCard> {
  final TextEditingController _jimakuKey = TextEditingController();
  final TextEditingController _kitsunekkoUrl = TextEditingController(
    text: AppState.defaultKitsunekkoBaseUrl,
  );
  bool _jimakuKeySet = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    await widget.state.loadSubtitleSourceSettings();
    if (!mounted) return;
    setState(() {
      _jimakuKeySet = widget.state.jimakuApiKeySet;
      _kitsunekkoUrl.text = widget.state.kitsunekkoBaseUrl;
    });
  }

  @override
  void dispose() {
    _jimakuKey.dispose();
    _kitsunekkoUrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);
    final key = _jimakuKey.text.trim();
    final ok = await widget.state.saveSubtitleSourceSettings(
      jimakuApiKey: key,
      kitsunekkoBaseUrl: _kitsunekkoUrl.text.trim(),
    );
    if (!mounted) return;
    setState(() {
      _saving = false;
      _jimakuKeySet = widget.state.jimakuApiKeySet;
      _jimakuKey.clear();
      _kitsunekkoUrl.text = widget.state.kitsunekkoBaseUrl;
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
      title: 'Sumber Subtitle Online (Jimaku & Kitsunekko)',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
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
          const SizedBox(height: HiyoriSpace.md),
          TextField(
            key: const Key('kitsunekko-url-field'),
            controller: _kitsunekkoUrl,
            keyboardType: TextInputType.url,
            autocorrect: false,
            decoration: const InputDecoration(
              labelText: 'Kitsunekko Base URL / Mirror',
              helperText:
                  'Default: ${AppState.defaultKitsunekkoBaseUrl}',
              helperMaxLines: 2,
            ),
          ),
          const SizedBox(height: HiyoriSpace.md),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Jika Jimaku API key kosong, pencarian tetap berjalan dan memakai Kitsunekko saja.',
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
