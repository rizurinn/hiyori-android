part of '../app_shell.dart';

class AiSettingsCard extends StatefulWidget {
  const AiSettingsCard({super.key, required this.state});

  final AppState state;

  @override
  State<AiSettingsCard> createState() => _AiSettingsCardState();
}

class _AiProfileRow {
  _AiProfileRow({
    required this.id,
    required this.name,
    required this.provider,
    required this.apiKey,
    required this.model,
    required this.baseUrl,
    required this.enabled,
    required this.apiKeySet,
  });

  factory _AiProfileRow.fromMap(Map<Object?, Object?> map) => _AiProfileRow(
        id: map['id']?.toString() ?? '',
        name: map['name']?.toString() ?? 'Platform',
        provider: map['provider']?.toString() ?? 'gemini',
        apiKey: '',
        model: map['model']?.toString() ?? '',
        baseUrl: map['baseUrl']?.toString() ?? '',
        enabled: map['enabled'] != false,
        apiKeySet: map['apiKeySet'] == true,
      );

  String id;
  String name;
  String provider;
  String apiKey;
  String model;
  String baseUrl;
  bool enabled;
  bool apiKeySet;

  Map<Object?, Object?> toSaveMap() => <Object?, Object?>{
        'id': id,
        'name': name,
        'provider': provider,
        'apiKey': apiKey,
        'model': model,
        'baseUrl': baseUrl,
        'enabled': enabled,
      };
}

class _AiSettingsCardState extends State<AiSettingsCard> {
  final TextEditingController _targetLanguage = TextEditingController(
    text: 'Bahasa Indonesia',
  );
  List<_AiProfileRow> _profiles = <_AiProfileRow>[];
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final Map<Object?, Object?>? payload = await widget.state.loadAiProfiles();
    if (!mounted) return;
    final List<Object?>? raw = payload?['profiles'] as List<Object?>?;
    setState(() {
      _profiles = (raw ?? <Object?>[])
          .whereType<Map<Object?, Object?>>()
          .map(_AiProfileRow.fromMap)
          .toList();
      _targetLanguage.text =
          payload?['targetLanguage']?.toString() ?? 'Bahasa Indonesia';
      _loaded = true;
    });
  }

  @override
  void dispose() {
    _targetLanguage.dispose();
    super.dispose();
  }

  List<Map<Object?, Object?>> get _saveMaps =>
      _profiles.map((_AiProfileRow p) => p.toSaveMap()).toList();

  Future<void> _save() async {
    for (int index = 0; index < _profiles.length; index++) {
      final _AiProfileRow profile = _profiles[index];
      if (!profile.enabled) continue;
      if (profile.model.trim().isEmpty ||
          (profile.apiKey.trim().isEmpty && !profile.apiKeySet)) {
        await _showDialog(
          key: 'ai-validation-error',
          title: 'Data belum lengkap',
          body: 'Platform "${profile.name}" butuh API key dan model sebelum '
              'bisa diaktifkan.',
        );
        return;
      }
    }
    final Map<Object?, Object?>? saved = await widget.state.saveAiProfiles(
      _saveMaps,
      _targetLanguage.text.trim(),
    );
    if (!mounted) return;
    final List<String> priority = (saved?['profiles'] as List<Object?>? ?? <Object?>[])
        .whereType<Map<Object?, Object?>>()
        .where((Map<Object?, Object?> p) => p['enabled'] == true)
        .map((Map<Object?, Object?> p) => p['name']?.toString() ?? '?')
        .toList();
    await _showDialog(
      key: 'ai-save-confirm',
      title: 'Pengaturan AI berhasil disimpan',
      body: priority.isEmpty
          ? 'Tidak ada platform aktif — explain akan memakai cache offline saja.'
          : 'Urutan prioritas: ${priority.asMap().entries.map((MapEntry<int, String> e) => '${e.key + 1}. ${e.value}').join('  →  ')}',
    );
    await _load();
  }

  Future<void> _showDialog({
    required String key,
    required String title,
    required String body,
  }) =>
      showDialog<void>(
        context: context,
        builder: (BuildContext dialogContext) => AlertDialog(
          key: Key(key),
          title: Text(title),
          content: Text(body),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('OK'),
            ),
          ],
        ),
      );

  Future<void> _openEditor({int? index}) async {
    final _AiProfileRow? existing = index == null ? null : _profiles[index];
    final _AiProfileRow? result = await showModalBottomSheet<_AiProfileRow>(
      context: context,
      isScrollControlled: true,
      builder: (BuildContext sheetContext) => _AiPlatformEditorSheet(
        initial: existing,
        targetLanguage: _targetLanguage.text.trim(),
      ),
    );
    if (result == null || !mounted) return;
    setState(() {
      if (index == null) {
        _profiles.add(result);
      } else {
        _profiles[index] = result;
      }
    });
  }

  Future<void> _clearCache() async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        key: const Key('ai-cache-confirm'),
        title: const Text('Bersihkan cache AI?'),
        content: const Text(
          'Jawaban terjemahan yang tersimpan di perangkat akan dihapus. '
          'Permintaan berikutnya memakai kuota API lagi.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            key: const Key('ai-cache-accept'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Bersihkan'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await widget.state.clearAiCache();
  }

  Future<void> _test(int index) async {
    final _AiProfileRow profile = _profiles[index];
    final Map<Object?, Object?>? result = await widget.state.testAiProfile(
      profile.toSaveMap(),
    );
    if (!mounted || result == null) return;
    final bool ok = result['ok'] == true;
    await _showDialog(
      key: 'ai-test-result',
      title: ok ? 'Tes Respons berhasil' : 'Tes Respons gagal',
      body: 'HTTP ${result['httpStatus'] ?? '?'} · ${result['latencyMs'] ?? '?'} ms\n'
          'Model: ${result['model'] ?? '?'}\n'
          'Endpoint: ${result['baseUrl'] ?? '?'}\n\n'
          '${ok ? 'Terjemahan: ${result['translation'] ?? '-'}' : 'Error: ${result['error'] ?? 'tidak diketahui'}'}',
    );
  }

  @override
  Widget build(BuildContext context) {
    return SectionCard(
      title: 'AI Explain (multi-platform)',
      child: _loaded
          ? Column(
              key: const Key('ai-profiles-list'),
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                TextField(
                  key: const Key('ai-target-language'),
                  controller: _targetLanguage,
                  decoration: const InputDecoration(
                    labelText: 'Bahasa tujuan',
                    helperText:
                        'Semua platform memakai bahasa ini untuk terjemahan.',
                  ),
                ),
                const SizedBox(height: 12),
                for (int index = 0; index < _profiles.length; index++)
                  _profileTile(index),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  key: const Key('ai-add-platform'),
                  onPressed: () => _openEditor(),
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('Tambah platform'),
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  key: const Key('ai-save'),
                  onPressed: _save,
                  icon: const Icon(Icons.save_outlined, size: 18),
                  label: const Text('Simpan AI'),
                ),
                const SizedBox(height: HiyoriSpace.xs),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    key: const Key('ai-cache-clear'),
                    onPressed: _clearCache,
                    icon: const Icon(Icons.cleaning_services_outlined, size: 16),
                    label: const Text('Bersihkan cache terjemahan'),
                  ),
                ),
              ],
            )
          : const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Center(child: CircularProgressIndicator()),
            ),
    );
  }

  Widget _profileTile(int index) {
    final _AiProfileRow profile = _profiles[index];
    return Container(
      key: Key('ai-profile-$index'),
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Theme.of(context).dividerColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  '${index + 1}. ${profile.name}',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
              ),
              Text(
                profile.provider == 'gemini' ? 'Gemini' : 'OpenAI',
                style: Theme.of(context).textTheme.labelSmall,
              ),
              const SizedBox(width: 8),
              Switch(
                key: Key('ai-enabled-$index'),
                value: profile.enabled,
                onChanged: (bool value) =>
                    setState(() => _profiles[index].enabled = value),
              ),
            ],
          ),
          Text(
            '${profile.model.isEmpty ? 'model belum diisi' : profile.model}'
            '${profile.apiKeySet || profile.apiKey.isNotEmpty ? '' : ' · API key kosong'}',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          Row(
            children: <Widget>[
              IconButton(
                key: Key('ai-up-$index'),
                tooltip: 'Naikkan prioritas',
                icon: const Icon(Icons.arrow_upward, size: 18),
                onPressed: index == 0
                    ? null
                    : () => setState(() {
                          final _AiProfileRow moved = _profiles.removeAt(index);
                          _profiles.insert(index - 1, moved);
                        }),
              ),
              IconButton(
                key: Key('ai-down-$index'),
                tooltip: 'Turunkan prioritas',
                icon: const Icon(Icons.arrow_downward, size: 18),
                onPressed: index == _profiles.length - 1
                    ? null
                    : () => setState(() {
                          final _AiProfileRow moved = _profiles.removeAt(index);
                          _profiles.insert(index + 1, moved);
                        }),
              ),
              IconButton(
                key: Key('ai-test-$index'),
                tooltip: 'Tes Respons',
                icon: const Icon(Icons.bolt, size: 18),
                onPressed: () => _test(index),
              ),
              IconButton(
                key: Key('ai-edit-$index'),
                tooltip: 'Edit',
                icon: const Icon(Icons.edit_outlined, size: 18),
                onPressed: () => _openEditor(index: index),
              ),
              IconButton(
                key: Key('ai-delete-$index'),
                tooltip: 'Hapus',
                icon: const Icon(Icons.delete_outline, size: 18),
                onPressed: () => setState(() => _profiles.removeAt(index)),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Add/edit modal for one AI platform profile, with its own Tes Respons button
/// so a new key/endpoint/model combination can be verified before saving.
class _AiPlatformEditorSheet extends StatefulWidget {
  const _AiPlatformEditorSheet({
    this.initial,
    required this.targetLanguage,
  });

  final _AiProfileRow? initial;
  final String targetLanguage;

  @override
  State<_AiPlatformEditorSheet> createState() => _AiPlatformEditorSheetState();
}

class _AiPlatformEditorSheetState extends State<_AiPlatformEditorSheet> {
  late final TextEditingController _name =
      TextEditingController(text: widget.initial?.name ?? '');
  late final TextEditingController _apiKey =
      TextEditingController(text: widget.initial?.apiKey ?? '');
  late final TextEditingController _model =
      TextEditingController(text: widget.initial?.model ?? '');
  late final TextEditingController _baseUrl =
      TextEditingController(text: widget.initial?.baseUrl ?? '');
  late String _provider = widget.initial?.provider ?? 'gemini';
  bool _testing = false;

  AppState get _state =>
      (context.findAncestorStateOfType<_AiSettingsCardState>())!.widget.state;

  @override
  void dispose() {
    _name.dispose();
    _apiKey.dispose();
    _model.dispose();
    _baseUrl.dispose();
    super.dispose();
  }

  Future<void> _test() async {
    setState(() => _testing = true);
    final Map<Object?, Object?>? result = await _state.testAiProfile(
      <Object?, Object?>{
        'id': widget.initial?.id ?? 'editor',
        'name': _name.text.trim(),
        'provider': _provider,
        'apiKey': _apiKey.text.trim(),
        'model': _model.text.trim(),
        'baseUrl': _baseUrl.text.trim(),
        'enabled': true,
      },
    );
    if (!mounted) return;
    setState(() => _testing = false);
    if (result == null) return;
    final bool ok = result['ok'] == true;
    await showDialog<void>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        key: const Key('ai-test-result'),
        title: Text(ok ? 'Tes Respons berhasil' : 'Tes Respons gagal'),
        content: Text(
          'HTTP ${result['httpStatus'] ?? '?'} · ${result['latencyMs'] ?? '?'} ms\n'
          'Model: ${result['model'] ?? '?'}\n'
          'Endpoint: ${result['baseUrl'] ?? '?'}\n\n'
          '${ok ? 'Terjemahan: ${result['translation'] ?? '-'}' : 'Error: ${result['error'] ?? 'tidak diketahui'}'}',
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

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        20,
        20,
        20 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          key: const Key('ai-platform-editor'),
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              widget.initial == null ? 'Tambah platform' : 'Edit platform',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('ai-platform-name'),
              controller: _name,
              decoration: const InputDecoration(
                labelText: 'Nama platform',
                hintText: 'mis. Gemini Flash / OpenRouter',
              ),
            ),
            const SizedBox(height: 8),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment<String>(value: 'gemini', label: Text('Gemini')),
                ButtonSegment<String>(value: 'openai', label: Text('OpenAI')),
              ],
              selected: <String>{_provider},
              showSelectedIcon: false,
              onSelectionChanged: (Set<String> selection) =>
                  setState(() => _provider = selection.first),
            ),
            const SizedBox(height: 8),
            TextField(
              key: const Key('ai-api-key'),
              controller: _apiKey,
              obscureText: true,
              decoration: InputDecoration(
                labelText: 'API key',
                helperText: widget.initial?.apiKeySet == true
                    ? 'Kosongkan untuk memakai key yang sudah tersimpan.'
                    : 'Disimpan di perangkat, hanya dikirim ke penyedia ini.',
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              key: const Key('ai-model'),
              controller: _model,
              decoration: InputDecoration(
                labelText: 'Model',
                hintText: _provider == 'gemini'
                    ? 'gemini-2.0-flash'
                    : 'gpt-4o-mini atau model kompatibel',
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              key: const Key('ai-endpoint'),
              controller: _baseUrl,
              decoration: InputDecoration(
                labelText: 'Custom Base URL (opsional)',
                hintText: _provider == 'gemini'
                    ? 'https://generativelanguage.googleapis.com'
                    : 'https://…/v1 (OpenRouter, DeepSeek, Groq, Ollama…)',
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: <Widget>[
                OutlinedButton.icon(
                  key: const Key('ai-editor-test'),
                  onPressed: _testing ? null : _test,
                  icon: _testing
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.bolt, size: 18),
                  label: const Text('Tes Respons'),
                ),
                const Spacer(),
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Batal'),
                ),
                FilledButton(
                  key: const Key('ai-editor-save'),
                  onPressed: () {
                    if (_model.text.trim().isEmpty) return;
                    Navigator.of(context).pop(_AiProfileRow(
                      id: widget.initial?.id ?? '',
                      name: _name.text.trim().isEmpty
                          ? (_provider == 'gemini' ? 'Gemini' : 'OpenAI')
                          : _name.text.trim(),
                      provider: _provider,
                      apiKey: _apiKey.text.trim(),
                      model: _model.text.trim(),
                      baseUrl: _baseUrl.text.trim(),
                      enabled: widget.initial?.enabled ?? true,
                      apiKeySet: widget.initial?.apiKeySet == true ||
                          _apiKey.text.trim().isNotEmpty,
                    ));
                  },
                  child: const Text('Selesai'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
