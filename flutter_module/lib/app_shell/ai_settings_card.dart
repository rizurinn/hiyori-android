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
    required this.savedKeyScope,
  });

  factory _AiProfileRow.fromMap(Map<Object?, Object?> map) => _AiProfileRow(
    id: map['id']?.toString() ?? '',
    name: map['name']?.toString() ?? 'Platform',
    provider: map['provider']?.toString() ?? 'gemini',
    apiKey: '',
    model: map['model']?.toString() ?? '',
    baseUrl: map['baseUrl']?.toString() ?? '',
    enabled: map['enabled'] != false,
    savedKeyScope: map['apiKeySet'] == true
        ? (map['provider']?.toString() ?? 'gemini', _base(map['baseUrl']))
        : null,
  );

  String id;
  String name;
  String provider;
  String apiKey;
  String model;
  String baseUrl;
  bool enabled;
  final (String, String)? savedKeyScope;
  static String _base(Object? url) =>
      (url?.toString() ?? '').trim().replaceFirst(RegExp(r'/+$'), '');
  bool get apiKeySet => savedKeyScope == (provider, _base(baseUrl));
  bool get isComplete =>
      model.trim().isNotEmpty && (apiKey.trim().isNotEmpty || apiKeySet);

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

  /// Every change is written at once: leaving Settings disposes this card.
  Future<void> _save({bool confirm = true}) async {
    for (int index = 0; index < _profiles.length; index++) {
      final _AiProfileRow profile = _profiles[index];
      if (profile.enabled && !profile.isComplete) {
        await _showDialog(
          key: 'ai-validation-error',
          title: 'Data belum lengkap',
          body:
              'Platform "${profile.name}" butuh API key dan model sebelum '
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
    if (saved == null) {
      await _showDialog(
        key: 'ai-save-error',
        title: 'Pengaturan AI gagal disimpan',
        body: 'Periksa profil dan coba lagi. Perubahan belum tersimpan.',
      );
      return;
    }
    if (!confirm) return _load();
    final List<String> priority =
        (saved['profiles'] as List<Object?>? ?? <Object?>[])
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
  }) => showDialog<void>(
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
        state: widget.state,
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
    await _save();
  }

  void _move(int index, int to) {
    setState(() => _profiles.insert(to, _profiles.removeAt(index)));
    _save(confirm: false);
  }

  Future<void> _delete(int index) async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        key: const Key('ai-delete-confirm'),
        title: Text('Hapus ${_profiles[index].name}?'),
        content: const Text('API key platform ini ikut dihapus dari perangkat.'),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            key: const Key('ai-delete-accept'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _profiles.removeAt(index));
    await _save(confirm: false);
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

  Future<void> _test(int index) => _runAiTest(context, widget.state, {
    ..._profiles[index].toSaveMap(),
    'targetLanguage': _targetLanguage.text.trim(),
  });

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
                  onChanged: (String value) => widget.state.saveAiProfiles(
                    _saveMaps,
                    value.trim(),
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Bahasa tujuan',
                    helperText:
                        'Semua platform memakai bahasa ini untuk terjemahan.',
                  ),
                ),
                SwitchListTile(
                  key: const Key('ai-auto-translate'),
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Terjemahkan subtitle otomatis'),
                  subtitle: const Text(
                    'Memakai kuota API Anda sekali per subtitle, lalu tersimpan offline.',
                  ),
                  value: widget.state.autoTranslate,
                  onChanged: (bool value) =>
                      setState(() => widget.state.setAutoTranslate(value)),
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
                    icon: const Icon(
                      Icons.cleaning_services_outlined,
                      size: 16,
                    ),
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
                onChanged: (bool value) {
                  if (value && !profile.isComplete) {
                    _openEditor(index: index);
                    return;
                  }
                  setState(() => profile.enabled = value);
                  _save(confirm: false);
                },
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
                    : () => _move(index, index - 1),
              ),
              IconButton(
                key: Key('ai-down-$index'),
                tooltip: 'Turunkan prioritas',
                icon: const Icon(Icons.arrow_downward, size: 18),
                onPressed: index == _profiles.length - 1
                    ? null
                    : () => _move(index, index + 1),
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
                onPressed: () => _delete(index),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// A modal above either entry point blocks edits, repeated taps and Back while testing.
Future<void> _runAiTest(
  BuildContext context,
  AppState state,
  Map<Object?, Object?> profile,
) async {
  FocusScope.of(context).unfocus();
  final request = state
      .testAiProfile(profile)
      .timeout(const Duration(seconds: 65));
  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (dialog) => FutureBuilder<Map<Object?, Object?>?>(
      future: request,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const PopScope(
            canPop: false,
            child: AlertDialog(
              key: Key('ai-test-loading'),
              title: Text('Menguji respons…'),
              content: LinearProgressIndicator(),
            ),
          );
        }
        final result = snapshot.data ?? const <Object?, Object?>{};
        final ok = result['ok'] == true;
        final code = result['httpStatus'];
        final status = code is int && code > 0
            ? 'HTTP $code'
            : 'Tanpa respons HTTP';
        final error = snapshot.error is TimeoutException
            ? 'Waktu permintaan habis.'
            : result['error'] ?? 'Tidak dapat menghubungi penyedia AI.';
        return AlertDialog(
          key: const Key('ai-test-result'),
          scrollable: true,
          title: Text(ok ? 'Tes Respons berhasil' : 'Tes Respons gagal'),
          content: Text(
            '$status · ${result['latencyMs'] ?? '–'} ms\n'
            'Model: ${result['model'] ?? profile['model']}\n'
            'Endpoint: ${result['baseUrl'] ?? '–'}\n\n'
            '${ok ? 'Terjemahan: ${result['translation'] ?? '-'}' : error}',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialog).pop(),
              child: const Text('OK'),
            ),
          ],
        );
      },
    ),
  );
}

/// Add/edit modal for one AI platform profile, with its own Tes Respons button
/// so a new key/endpoint/model combination can be verified before saving.
class _AiPlatformEditorSheet extends StatefulWidget {
  const _AiPlatformEditorSheet({
    this.initial,
    required this.state,
    required this.targetLanguage,
  });

  final AppState state;
  final _AiProfileRow? initial;
  final String targetLanguage;

  @override
  State<_AiPlatformEditorSheet> createState() => _AiPlatformEditorSheetState();
}

class _AiPlatformEditorSheetState extends State<_AiPlatformEditorSheet> {
  late final TextEditingController _name = TextEditingController(
    text: widget.initial?.name ?? '',
  );
  late final TextEditingController _apiKey = TextEditingController(
    text: widget.initial?.apiKey ?? '',
  );
  late final TextEditingController _model = TextEditingController(
    text: widget.initial?.model ?? '',
  );
  late final TextEditingController _baseUrl = TextEditingController(
    text: widget.initial?.baseUrl ?? '',
  );
  late String _provider = widget.initial?.provider ?? 'gemini';
  bool _showErrors = false;

  _AiProfileRow get _row => _AiProfileRow(
    id: widget.initial?.id ?? '',
    name: _name.text.trim().isEmpty
        ? (_provider == 'gemini' ? 'Gemini' : 'OpenAI')
        : _name.text.trim(),
    provider: _provider,
    apiKey: _apiKey.text.trim(),
    model: _model.text.trim(),
    baseUrl: _baseUrl.text.trim(),
    // Filling in a platform that could not run yet turns it on.
    enabled:
        widget.initial == null ||
        widget.initial!.enabled ||
        !widget.initial!.isComplete,
    savedKeyScope: widget.initial?.savedKeyScope,
  );

  @override
  void dispose() {
    _name.dispose();
    _apiKey.dispose();
    _model.dispose();
    _baseUrl.dispose();
    super.dispose();
  }

  Future<void> _test() => _runAiTest(context, widget.state, {
    'id': widget.initial?.id ?? 'editor',
    'name': _name.text.trim(),
    'provider': _provider,
    'apiKey': _apiKey.text.trim(),
    'model': _model.text.trim(),
    'baseUrl': _baseUrl.text.trim(),
    'targetLanguage': widget.targetLanguage,
  });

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
                errorText:
                    _showErrors && _row.apiKey.isEmpty && !_row.apiKeySet
                    ? 'Isi API key untuk penyedia dan URL ini.'
                    : null,
                helperText: widget.initial?.apiKeySet == true
                    ? 'Key lama hanya berlaku untuk penyedia dan URL yang sama.'
                    : 'Disimpan di perangkat, hanya dikirim ke penyedia ini.',
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              key: const Key('ai-model'),
              controller: _model,
              decoration: InputDecoration(
                labelText: 'Model',
                errorText: _showErrors && _row.model.isEmpty
                    ? 'Isi nama model.'
                    : null,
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
            Wrap(
              alignment: WrapAlignment.end,
              spacing: 6,
              children: <Widget>[
                OutlinedButton.icon(
                  key: const Key('ai-editor-test'),
                  onPressed: _test,
                  icon: const Icon(Icons.bolt, size: 18),
                  label: const Text('Tes Respons'),
                ),
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Batal'),
                ),
                FilledButton(
                  key: const Key('ai-editor-save'),
                  onPressed: () {
                    final _AiProfileRow row = _row;
                    if (row.isComplete) {
                      Navigator.of(context).pop(row);
                    } else {
                      setState(() => _showErrors = true);
                    }
                  },
                  child: const Text('Simpan'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
