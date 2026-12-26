part of '../app_shell.dart';

class PlayerCard extends StatefulWidget {
  const PlayerCard({
    super.key,
    required this.state,
    this.fullscreen = false,
    this.surfaceBuilder,
  });

  /// Injectable surface factory for widget tests (the real one builds the
  /// native AndroidView, which needs the Android engine).
  final Widget Function(String uri)? surfaceBuilder;
  final AppState state;
  final bool fullscreen;

  @override
  State<PlayerCard> createState() => _PlayerCardState();
}

class _PlayerCardState extends State<PlayerCard> {
  HiyoriPlayerController? controller;
  Timer? poller;
  Timer? positionPoller;
  PlayerSnapshot snapshot = const PlayerSnapshot();
  final ValueNotifier<bool> isPlayingNotifier = ValueNotifier<bool>(false);
  final ValueNotifier<double> liveSpeed = ValueNotifier<double>(1);
  final HudVisibility hud = HudVisibility();
  String? lastUri;
  String? lastSubtitleUri;
  bool _subtitleRendererExternal = true;
  bool _hiddenTracks = false;
  bool get _hasFile => widget.state.subtitleUri != null && widget.state.cues.isNotEmpty;
  String get _fileLabel => (widget.state.subtitleName ?? widget.state.subtitleUri?.split('/').last ?? 'Subtitle')
      .replaceFirst(RegExp(r'^[0-9a-fA-F]{1,8}_'), '');
  bool _controlsLocked = false;
  bool _unlockVisible = false;
  Timer? _unlockTimer;
  bool _repeatSeekInFlight = false;
  int? _repeatStartMs;
  int? _repeatEndMs;
  PlayerHandoff? _pendingHandoff;

  Widget _persistentSurface(String uri) {
    final builder = widget.surfaceBuilder;
    if (builder != null) return builder(uri);
    return KeyedSubtree(
      key: widget.state.playerSurfaceKey,
      child: AndroidView(
        viewType: 'dev.rizurinn.hiyori/player',
        onPlatformViewCreated: _attachController,
        creationParams: {'uri': uri},
        creationParamsCodec: const StandardMessageCodec(),
      ),
    );
  }

  void _onAppStateChanged() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    widget.state.addListener(_onAppStateChanged);
    _pendingHandoff = widget.state.takePlayerHandoff();
    if (widget.fullscreen) {
      widget.state.fullscreenExitHandler = _handleFullscreenBack;
    }
  }

  @override
  void didUpdateWidget(covariant PlayerCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.state, widget.state)) {
      oldWidget.state.removeListener(_onAppStateChanged);
      widget.state.addListener(_onAppStateChanged);
    }
  }

  @override
  void dispose() {
    widget.state.removeListener(_onAppStateChanged);
    poller?.cancel();
    positionPoller?.cancel();
    _unlockTimer?.cancel();
    hud.dispose();
    controller?.dispose();
    isPlayingNotifier.dispose();
    liveSpeed.dispose();
    if (widget.fullscreen) widget.state.fullscreenExitHandler = null;
    widget.state.seekHandler = null;
    if (snapshot.positionMs > 0) {
      unawaited(widget.state.persistPlaybackPosition(snapshot.positionMs));
    }
    super.dispose();
  }

  /// Restarts the 3 second hold; called by every control interaction.
  void scheduleHudHide() => hud.interaction();

  bool get isPlaying => isPlayingNotifier.value;

  void toggleHud() => hud.toggle();

  void applyPlaybackState(bool isPlaying, double speed) {
    isPlayingNotifier.value = isPlaying;
    hud.setPlaying(isPlaying);
    liveSpeed.value = speed;
  }

  Future<void> togglePlayback() async {
    final next = !isPlayingNotifier.value;
    isPlayingNotifier.value = next;
    hud.setPlaying(next);
    hud.interaction();
    await controller?.togglePlayPause();
  }

  Future<void> _attachController(int id) async {
    final active = HiyoriPlayerController(id);
    controller = active;
    active.onPlaybackChanged = applyPlaybackState;
    active.onPlaybackProgress = _onNativePlaybackProgress;
    active.onVideoSizeChanged = _onNativeVideoSize;
    active.onPlayerError = (message) {
      if (!mounted) return;
      widget.state.showNotice(message);
      hud.interaction();
    };
    widget.state.seekHandler = active.seekTo;
    await activeApplyStoredPreferences();
    await active.setSubtitleViewEnabled(false);
    await _loadMediaIfNeeded();
    await _loadSubtitleIfNeeded();
    await _restorePlayerHandoff(active);
    if (!mounted || controller != active) return;
    await _poll();
    if (!mounted || controller != active) return;
    poller?.cancel();
    positionPoller?.cancel();
    poller = Timer.periodic(const Duration(milliseconds: 350), (_) => _poll());
    positionPoller = Timer.periodic(const Duration(milliseconds: 100), (_) => _pollPosition());
  }

  Future<void> _restorePlayerHandoff(HiyoriPlayerController active) async {
    final handoff = _pendingHandoff;
    if (handoff == null) return;
    _pendingHandoff = null;
    if (handoff.positionMs > 0) await active.seekTo(handoff.positionMs);
    await active.setSpeed(handoff.speed);
    await active.setVolume(handoff.volume);
    await active.setResizeMode(handoff.resizeMode);
    if (_hasFile) {
      // A new player attaches its parsed file, regardless of old Media3 selection.
      _subtitleRendererExternal = true;
    } else if (handoff.subtitleMode == 'OFF') {
      await active.disableTextTracks();
      _subtitleRendererExternal = false;
    } else {
      final selected = handoff.selectedTrack;
      if (selected != null) {
        TextTrackInfo? candidate;
        for (var attempt = 0; attempt < 12 && candidate == null; attempt++) {
          final tracks = (await active.getState()).textTracks;
          candidate = _findMatchingTrack(tracks, selected);
          if (candidate == null) {
            await Future<void>.delayed(const Duration(milliseconds: 100));
          }
        }
        if (candidate != null) await active.selectTextTrack(candidate);
      }
      _subtitleRendererExternal = handoff.subtitleMode != 'INTERNAL';
    }
    _repeatStartMs = handoff.repeatStartMs;
    _repeatEndMs = handoff.repeatEndMs;
    if (handoff.wasPlaying) await active.play();
    await _poll();
  }

  TextTrackInfo? _findMatchingTrack(
    List<TextTrackInfo> tracks,
    TextTrackInfo selected,
  ) {
    return tracks
        .where(
          (track) =>
              track.external == selected.external &&
              ((track.language.isNotEmpty &&
                      selected.language.isNotEmpty &&
                      track.language == selected.language) ||
                  track.label == selected.label ||
                  (track.mimeType.isNotEmpty &&
                      track.mimeType == selected.mimeType)),
        )
        .firstOrNull;
  }

  Future<void> activeApplyStoredPreferences() async {
    final active = controller;
    if (active == null) return;
    await active.setSpeed(widget.state.playbackSpeed);
    await active.setVolume(widget.state.playerVolume);
    await active.setSubtitleStyle(
      scale: widget.state.subtitleScale,
      bottomPadding: widget.state.subtitleBottomPadding,
    );
  }

  Future<void> _setSpeed(double speed) async {
    final clamped = speed.clamp(0.25, 3).toDouble();
    // React first: the chip/button shows the chosen speed even while the channel round trip is
    // still in flight or when no platform view exists (widget tests, first frame).
    liveSpeed.value = clamped;
    setState(() => snapshot = snapshot.copyWith(speed: clamped));
    if (mounted) scheduleHudHide();
    final active = controller;
    await active?.setSpeed(clamped);
    await widget.state.setPlayerPreferences(speed: clamped);
    await _poll();
  }

  Future<void> _setVolume(double volume) async {
    final active = controller;
    if (active == null) return;
    final normalized = volume.clamp(0, 1).toDouble();
    await active.setVolume(normalized);
    await widget.state.setPlayerPreferences(volume: normalized);
    await _poll();
  }

  Future<void> _setSeekInterval(int intervalMs) async {
    await widget.state.setPlayerPreferences(seekInterval: intervalMs);
  }

  Future<void> _setSubtitlePreferences({
    double? scale,
    double? bottomPadding,
  }) async {
    await widget.state.setSubtitlePreferences(
      scale: scale,
      bottomPadding: bottomPadding,
    );
    await controller?.setSubtitleStyle(
      scale: widget.state.subtitleScale,
      bottomPadding: widget.state.subtitleBottomPadding,
    );
  }

  Future<void> _chooseTrack(TextTrackInfo? internal, {bool off = false}) async {
    if (internal == null) {
      await controller?.disableTextTracks();
    } else {
      await controller?.selectTextTrack(internal);
    }
    if (!mounted) return;
    setState(() {
      _hiddenTracks = off;
      _subtitleRendererExternal = !off && internal == null;
    });
    await _poll();
  }

  Future<void> _loadMediaIfNeeded() async {
    final uri = widget.state.mediaUri;
    final active = controller;
    if (uri == null || active == null || uri == lastUri) return;
    lastUri = uri;
    await active.setMedia(uri, widget.state.pendingResumeMs);
    await active.setSpeed(widget.state.playbackSpeed);
    await active.setVolume(widget.state.playerVolume);
    widget.state.pendingResumeMs = 0;
    lastSubtitleUri = null;
    await _loadSubtitleIfNeeded();
  }

  Future<void> _loadSubtitleIfNeeded() async {
    final uri = widget.state.subtitleUri;
    if (uri == null || uri == lastSubtitleUri) return;
    lastSubtitleUri = uri;
    _hiddenTracks = false;
    _subtitleRendererExternal = true;
    // Parsed files are Flutter tracks. Don't reload the media or let Media3's
    // conversion to x-media3-cues hide an imported ASS/SRT track.
    await controller?.disableTextTracks();
  }

  /// Native progress ticker push (200 ms): updates the live clock/slider and
  /// subtitle highlights without waiting for the heavier [getState] poll.
  void _onNativePlaybackProgress(int positionMs, int durationMs) {
    if (!mounted) return;
    widget.state.positionNotifier.value = positionMs;
    widget.state.updateCueForPosition(positionMs);
    final effectiveDuration = durationMs > 0 ? durationMs : snapshot.durationMs;
    if (effectiveDuration != snapshot.durationMs) {
      setState(() {
        snapshot = snapshot.copyWith(
          positionMs: positionMs,
          durationMs: effectiveDuration,
        );
      });
    } else {
      snapshot = snapshot.copyWith(positionMs: positionMs);
    }
  }

  /// Decoded frame size push: drives the portrait video box (`auto` ratio) and
  /// hands the activity its PiP aspect ratio, which nothing called before.
  void _onNativeVideoSize(int width, int height) {
    if (width <= 0 || height <= 0) return;
    unawaited(widget.state.updatePipAspectRatio(width, height));
    if (!mounted) return;
    if (snapshot.videoWidth == width && snapshot.videoHeight == height) return;
    setState(() {
      snapshot = snapshot.copyWith(videoWidth: width, videoHeight: height);
    });
  }

  /// 100 ms throttled playback position stream. It only writes a [ValueNotifier]
  /// so subtitle rows highlight without rebuilding the whole player subtree.
  Future<void> _pollPosition() async {
    final active = controller;
    if (active == null || !mounted) return;
    try {
      final next = await active.getState();
      if (!mounted) return;
      widget.state.positionNotifier.value = next.positionMs;
      // Cheap: the setter only notifies on an actual change and always refreshes the cue
      // notifier the transcript rows listen to, so 100 ms ticks never rebuild the card.
      widget.state.updateCueForPosition(next.positionMs);
      if (next.durationMs > 0 && next.durationMs != snapshot.durationMs) {
        setState(() {
          snapshot = snapshot.copyWith(
            positionMs: next.positionMs,
            durationMs: next.durationMs,
          );
        });
      } else if (next.positionMs != snapshot.positionMs) {
        snapshot = snapshot.copyWith(positionMs: next.positionMs);
      }
    } on Exception {
      // Transient player errors surface through _poll.
    }
  }

  Future<void> _poll() async {
    final active = controller;
    if (active == null || !mounted) return;
    try {
      final next = await active.getState();
      if (!mounted || active != controller) return;
      widget.state.positionNotifier.value = next.positionMs;
      // A missing Media3 text group is normal for an imported Flutter track.
      final repeatStart = _repeatStartMs;
      final repeatEnd = _repeatEndMs;
      final repeatTarget = repeatSeekTarget(
        next.positionMs,
        repeatStart,
        repeatEnd,
      );
      if (repeatTarget != null && !_repeatSeekInFlight) {
        _repeatSeekInFlight = true;
        try {
          await active.seekTo(repeatTarget);
        } finally {
          _repeatSeekInFlight = false;
        }
      }
      if (!mounted) return;
      final previous = snapshot;
      snapshot = next;
      applyPlaybackState(next.isPlaying, next.speed);
      // Only state the HUD actually renders triggers a rebuild; position comes from the
      // 100 ms notifier, so the card is not rebuilt three times a second for nothing.
      final needsRebuild =
          previous.isPlaying != next.isPlaying ||
          previous.playbackState != next.playbackState ||
          previous.durationMs != next.durationMs ||
          previous.speed != next.speed ||
          previous.volume != next.volume ||
          previous.resizeMode != next.resizeMode ||
          previous.videoWidth != next.videoWidth ||
          previous.videoHeight != next.videoHeight ||
          previous.subtitleMode != next.subtitleMode ||
          previous.textTracks.length != next.textTracks.length;
      if (needsRebuild) setState(() {});
      widget.state.updateCueForPosition(next.positionMs);
      if (next.positionMs > 0 && next.positionMs % 5000 < 450) {
        unawaited(widget.state.persistPlaybackPosition(next.positionMs));
      }
    } catch (_) {
      // Surface may be rebuilding. The next tick retries.
    }
  }

  Future<void> _handleFullscreenBack() async {
    if (_controlsLocked) {
      _toggleControlsLock();
      return;
    }
    await _toggleFullscreen();
  }

  void _toggleControlsLock() {
    if (!widget.fullscreen) return;
    if (_controlsLocked) {
      _unlockTimer?.cancel();
      setState(() {
        _controlsLocked = false;
        _unlockVisible = false;
      });
      hud.interaction();
    } else {
      hud.hide();
      _controlsLocked = true;
      _revealUnlock();
    }
  }

  void _revealUnlock() {
    _unlockTimer?.cancel();
    setState(() => _unlockVisible = true);
    _unlockTimer = Timer(kHudHoldDuration, () {
      if (mounted) setState(() => _unlockVisible = false);
    });
  }

  // Keep the video subtree mounted. A hidden lock still has a fixed tap target;
  // the first tap reveals it, the second unlocks. Back always works as well.
  Widget _lockOverlay(Widget child) => Stack(
    fit: StackFit.expand,
    children: [
      AbsorbPointer(absorbing: _controlsLocked, child: child),
      if (_controlsLocked)
        SafeArea(
          child: Align(
            alignment: Alignment.topRight,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: SizedBox.square(
                dimension: 48,
                child: _unlockVisible
                    ? IconButton.filled(
                        key: const Key('player-unlock'),
                        tooltip: 'Buka kontrol',
                        color: _paletteOf(context).textOnAccent,
                        onPressed: _toggleControlsLock,
                        icon: const Icon(Icons.lock),
                      )
                    : Semantics(
                        button: true,
                        label: 'Tampilkan tombol kunci',
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: _revealUnlock,
                        ),
                      ),
              ),
            ),
          ),
        ),
    ],
  );

  void _setRepeatStart() {
    final position = snapshot.positionMs;
    setState(() {
      _repeatStartMs = position;
      if (_repeatEndMs != null && _repeatEndMs! <= position) {
        _repeatEndMs = null;
      }
    });
    widget.state.showNotice('Titik A: ${formatTime(position)}');
  }

  void _setRepeatEnd() {
    final start = _repeatStartMs;
    final position = snapshot.positionMs;
    if (start == null) {
      widget.state.showNotice('Tandai titik A terlebih dahulu.');
      return;
    }
    if (position <= start + 250) {
      widget.state.showNotice('Titik B harus setidaknya 0,25 detik setelah A.');
      return;
    }
    setState(() => _repeatEndMs = position);
    widget.state.showNotice(
      'A-B repeat aktif: ${formatTime(start)}–${formatTime(position)}',
    );
  }

  void _clearRepeatRange() {
    setState(() {
      _repeatStartMs = null;
      _repeatEndMs = null;
    });
    widget.state.showNotice('A-B repeat dihapus.');
  }

  Future<void> _showRepeatSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'A-B repeat',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 8),
              Text(
                _repeatStartMs == null
                    ? 'A belum ditandai'
                    : 'A: ${formatTime(_repeatStartMs!)}',
              ),
              Text(
                _repeatEndMs == null
                    ? 'B belum ditandai'
                    : 'B: ${formatTime(_repeatEndMs!)}',
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.tonalIcon(
                    key: const Key('ab-repeat-set-a'),
                    onPressed: () {
                      _setRepeatStart();
                      Navigator.pop(context);
                    },
                    icon: const Icon(Icons.looks_one_outlined),
                    label: const Text('Tandai A'),
                  ),
                  FilledButton.tonalIcon(
                    key: const Key('ab-repeat-set-b'),
                    onPressed: () {
                      _setRepeatEnd();
                      Navigator.pop(context);
                    },
                    icon: const Icon(Icons.looks_two_outlined),
                    label: const Text('Tandai B'),
                  ),
                  TextButton.icon(
                    key: const Key('ab-repeat-clear'),
                    onPressed: _repeatStartMs == null && _repeatEndMs == null
                        ? null
                        : () {
                            _clearRepeatRange();
                            Navigator.pop(context);
                          },
                    icon: const Icon(Icons.clear),
                    label: const Text('Hapus'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _toggleFullscreen() async {
    final active = controller;
    if (active != null) {
      try {
        final latest = await active.getState();
        snapshot = latest;
        widget.state.capturePlayerHandoff(
          latest,
          repeatStartMs: _repeatStartMs,
          repeatEndMs: _repeatEndMs,
        );
        if (latest.positionMs > 0) {
          await widget.state.persistPlaybackPosition(latest.positionMs);
        }
      } on PlatformException {
        widget.state.capturePlayerHandoff(
          snapshot,
          repeatStartMs: _repeatStartMs,
          repeatEndMs: _repeatEndMs,
        );
      }
    }
    await widget.state.setFullscreenPlayer(!widget.fullscreen);
    // Leaving the immersion player returns to Library; resync so "Media tersimpan"
    // reflects anything the player session changed (attachments, resume point).
    if (widget.fullscreen) await widget.state.refreshSources();
  }

  Future<void> _showTrackSheet() async {
    final active = controller;
    if (active != null) await _poll();
    if (!mounted) return;
    final tracks = snapshot.textTracks.where((track) => !track.external).toList();
    final current = tracks.indexWhere((track) => track.selected);
    final selected = _hiddenTracks ? -1 : _hasFile && _subtitleRendererExternal ? -2 : current;
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
          children: [
            const ListTile(title: Text('Subtitle tracks')),
            RadioGroup<int>(
              groupValue: selected,
              onChanged: (value) async {
                if (value == null) return;
                await _chooseTrack(value >= 0 ? tracks[value] : null, off: value == -1);
                if (context.mounted) Navigator.pop(context);
              },
              child: Column(children: [
                const RadioListTile<int>(value: -1, title: Text('Off')),
                if (_hasFile) RadioListTile<int>(
                  value: -2,
                  title: Text(_fileLabel),
                  subtitle: Text('Eksternal · ${_fileLabel.split('.').last.toUpperCase()} · ${widget.state.cues.length} baris'),
                ),
                for (var i = 0; i < tracks.length; i++) RadioListTile<int>(
                  value: i,
                  enabled: tracks[i].supported,
                  title: Text(tracks[i].label),
                  subtitle: Text(['Internal', tracks[i].language].where((s)=>s.isNotEmpty).join(' · ')),
                ),
              ]),
            ),
            if (!_hasFile && tracks.isEmpty)
              const ListTile(title:Text('Belum ada track subtitle')),
            ListTile(leading: const Icon(Icons.folder_open),title:const Text('Impor lokal'),onTap:(){
              Navigator.pop(context);widget.state.openSubtitle();
            }),
            ListTile(leading: const Icon(Icons.search), title:const Text('Cari subtitle online'),onTap:(){
              Navigator.pop(context);widget.state.showSubtitleSearchSheet();
            }),
            if (widget.state.cueTranslations.isNotEmpty)
              for (final bilingual in [false, true])
                ListTile(
                  key: Key('subtitle-export-${bilingual ? 'dual' : 'id'}'),
                  leading: const Icon(Icons.save_alt),
                  title: Text(
                    bilingual
                        ? 'Ekspor dwibahasa (.srt)'
                        : 'Ekspor terjemahan (.srt)',
                  ),
                  onTap: () {
                    Navigator.pop(context);
                    widget.state.exportSubtitle(bilingual: bilingual);
                  },
                ),
          ],
        ),
      ),
    );
  }

  /// The transcript lives in a sheet rather than under the video so the
  /// fullscreen player stays distraction-free.
  Future<void> _showTranscriptSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.72,
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
            child: CueTools(state: widget.state),
          ),
        ),
      ),
    );
  }

  Future<void> _showPlayerSettingsSheet() async {
    final active = controller;
    if (active == null) return;
    var volume = snapshot.volume;
    var interval = widget.state.seekIntervalMs;
    var subtitleScale = widget.state.subtitleScale;
    var subtitleBottomPadding = widget.state.subtitleBottomPadding;
    var aspectMode = widget.state.videoAspectMode;
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => StatefulBuilder(
        builder: (context, setSheetState) => SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Player settings',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.subtitles_outlined),
                  title: const Text('Transcript & offset'),
                  subtitle: const Text('Semua baris subtitle, lompat dan geser waktu'),
                  onTap: () {
                    Navigator.of(context).pop();
                    _showTranscriptSheet();
                  },
                ),
                ListTile(
                  key: const Key('player-subtitle-search'),
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.travel_explore_rounded),
                  title: const Text('Cari subtitle online'),
                  subtitle: const Text('Cari judul dan pilih episode'),
                  onTap: () {
                    Navigator.of(context).pop();
                    widget.state.showSubtitleSearchSheet();
                  },
                ),
                for (final (title, current, options, pick) in [
                  (
                    'Bahasa subtitle (lanskap)',
                    widget.state.subtitleLanguages,
                    const {'ja': 'Jepang', 'dual': 'Dwibahasa', 'id': 'Terjemahan'},
                    (String value) =>
                        widget.state.setSubtitleDisplay(languages: value),
                  ),
                  (
                    'Tempat subtitle',
                    widget.state.subtitlePlacement,
                    const {
                      'bottom': 'Bawah',
                      'top': 'Atas',
                      'split': 'Jepang atas, arti bawah',
                    },
                    (String value) =>
                        widget.state.setSubtitleDisplay(placement: value),
                  ),
                ]) ...[
                  const SizedBox(height: 16),
                  Text(
                    title,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final MapEntry(:key, :value) in options.entries)
                        ChoiceChip(
                          key: Key('subtitle-display-$key'),
                          selected: current == key,
                          label: Text(value),
                          onSelected: (_) {
                            pick(key);
                            setSheetState(() {});
                          },
                        ),
                    ],
                  ),
                ],
                SwitchListTile(
                  key: const Key('subtitle-blur'),
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Buramkan terjemahan'),
                  subtitle: const Text('Ketuk sebuah baris untuk melihat artinya.'),
                  value: widget.state.blurTranslation,
                  onChanged: (value) {
                    widget.state.setSubtitleDisplay(blur: value);
                    setSheetState(() {});
                  },
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Icon(volume <= 0 ? Icons.volume_off : Icons.volume_up),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Slider(
                        value: volume.clamp(0, 1).toDouble(),
                        onChanged: (value) async {
                          setSheetState(() => volume = value);
                          await _setVolume(value);
                        },
                      ),
                    ),
                    Text('${(volume * 100).round()}%'),
                  ],
                ),
                const SizedBox(height: 8),
                const Text(
                  'Seek interval',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [5000, 10000, 30000]
                      .map(
                        (value) => ChoiceChip(
                          selected: interval == value,
                          label: Text('${value ~/ 1000}s'),
                          onSelected: (_) async {
                            setSheetState(() => interval = value);
                            await _setSeekInterval(value);
                          },
                        ),
                      )
                      .toList(),
                ),
                const SizedBox(height: 16),
                const Text(
                  'Rasio video (mode potret)',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                Wrap(
                  key: const Key('player-aspect-presets'),
                  spacing: 8,
                  runSpacing: 8,
                  children: <String>['auto', ...videoAspectPresets.keys]
                      .map(
                        (String mode) => ChoiceChip(
                          key: Key('player-aspect-$mode'),
                          selected: aspectMode == mode,
                          label: Text(mode == 'auto' ? 'Auto' : mode),
                          onSelected: (_) async {
                            setSheetState(() => aspectMode = mode);
                            await widget.state.setVideoAspectMode(mode);
                          },
                        ),
                      )
                      .toList(),
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Ukuran subtitle',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                    Text('${subtitleScale.toStringAsFixed(2)}x'),
                  ],
                ),
                Slider(
                  value: subtitleScale,
                  min: 0.75,
                  max: 2,
                  divisions: 10,
                  label: '${subtitleScale.toStringAsFixed(2)}x',
                  onChanged: (value) async {
                    setSheetState(() => subtitleScale = value);
                    await _setSubtitlePreferences(scale: value);
                  },
                ),
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Jarak dari tepi',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                    Text('${(subtitleBottomPadding * 100).round()}%'),
                  ],
                ),
                Slider(
                  value: subtitleBottomPadding,
                  min: 0.02,
                  max: 0.45,
                  divisions: 43,
                  label: '${(subtitleBottomPadding * 100).round()}%',
                  onChanged: (value) async {
                    setSheetState(() => subtitleBottomPadding = value);
                    await _setSubtitlePreferences(bottomPadding: value);
                  },
                ),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton.icon(
                    onPressed: () async {
                      const defaultScale = 1.0;
                      const defaultPadding = 0.08;
                      setSheetState(() {
                        subtitleScale = defaultScale;
                        subtitleBottomPadding = defaultPadding;
                      });
                      await _setSubtitlePreferences(
                        scale: defaultScale,
                        bottomPadding: defaultPadding,
                      );
                    },
                    icon: const Icon(Icons.restart_alt),
                    label: const Text('Reset subtitle'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  bool get sheetOpen => widget.state.sheetOpen;

  /// Controls on the picture stay light in both app themes. Built once: ThemeData is expensive.
  static final ThemeData _overVideoTheme = () {
    final base = HiyoriTheme.dark();
    final white = WidgetStateProperty.resolveWith<Color>(
      (states) => states.contains(WidgetState.disabled)
          ? Colors.white38
          : Colors.white,
    );
    return base.copyWith(
      iconButtonTheme: IconButtonThemeData(
        style: base.iconButtonTheme.style?.copyWith(foregroundColor: white),
      ),
      textButtonTheme: TextButtonThemeData(
        style: base.textButtonTheme.style?.copyWith(foregroundColor: white),
      ),
    );
  }();

  /// Seek buttons sit on the bare picture, so they bring their own backdrop.
  Widget _onPicture(Widget button) => DecoratedBox(
    decoration: const BoxDecoration(
      color: Color(0x73000000),
      shape: BoxShape.circle,
    ),
    child: button,
  );

  Widget _titleBar() {
    final title = widget.state.sourceTitle;
    final episode = episodeIn(title);
    return Row(
      children: [
        IconButton(
          key: const Key('player-back'),
          tooltip: 'Kembali',
          onPressed: _handleFullscreenBack,
          icon: const Icon(Icons.arrow_back),
        ),
        Expanded(
          child: Text(
            [
              subtitleTitle(title),
              if (episode != null) 'Episode $episode',
            ].join(' · '),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 16,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        TextButton.icon(
          key: const Key('player-resize'),
          onPressed: controller == null
              ? null
              : () async {
                  await controller?.cycleResizeMode();
                  await _poll();
                },
          icon: const Icon(Icons.fit_screen_outlined, size: 20),
          label: Text(switch (snapshot.resizeMode) {
            'ZOOM' => 'Penuh',
            'FILL' => 'Regang',
            _ => 'Utuh',
          }),
        ),
      ],
    );
  }

  /// Bare video surface for PiP.
  /// Returns the shared persistent surface so the native view survives reparenting.
  Widget _videoSurfaceOnly() {
    final uri = widget.state.mediaUri;
    if (uri == null) {
      return Container(
        color: Colors.black,
        alignment: Alignment.center,
        child: const Text(
          'Open a local video to start immersion.',
          style: TextStyle(color: Colors.white70),
        ),
      );
    }
    return _persistentSurface(uri);
  }

  @override
  Widget build(BuildContext context) {
    final palette = _paletteOf(context);
    final uri = widget.state.mediaUri;
    final activeCue = widget.state.currentCue;
    final activeController = controller;
    unawaited(_loadMediaIfNeeded());
    unawaited(_loadSubtitleIfNeeded());

    final portrait =
        widget.fullscreen && widget.state.playerOrientation == 'portrait';
    final landscape =
        widget.fullscreen && !portrait && !widget.state.pipMode;

    final playerSurface = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _controlsLocked
          ? null
          : sheetOpen
          ? widget.state.closeDictionary
          : toggleHud,
      onDoubleTapDown: _controlsLocked
          ? null
          : (details) {
              hud.interaction();
              final width = MediaQuery.sizeOf(context).width;
              activeController?.seekBy(
                details.localPosition.dx < width / 2
                    ? -widget.state.seekIntervalMs
                    : widget.state.seekIntervalMs,
              );
            },
      // Letterbox bars stay black in both themes.
      child: ColoredBox(color: Colors.black, child: LayoutBuilder(
        builder: (context, constraints) => Stack(
          fit: StackFit.expand,
          children: [
            if (uri == null)
              const Center(
                  child: Text(
                    'Open a local video to start immersion.',
                    style: TextStyle(color: Colors.white70),
                  ),
              )
            else
              _persistentSurface(uri),
            if (uri != null && !_controlsLocked && !widget.fullscreen)
              Positioned.fill(
                child: PlayerHud(
                  visibility: hud,
                  isPlaying: isPlayingNotifier,
                  onTogglePlay: togglePlayback,
                ),
              ),
            // Portrait shows every line in the transcript below, so the picture stays clear.
            if (_subtitleRendererExternal && !portrait)
              ListenableBuilder(
                listenable: hud,
                builder: (context, _) {
                  final bars = landscape && hud.visible && !_controlsLocked;
                  return SubtitleOverlay(
                    state: widget.state,
                    topInset: bars ? 52 : 0,
                    bottomInset: bars ? 100 : 0,
                  );
                },
              ),
          ],
        ),
      )),
    );

    final seekBar = ValueListenableBuilder<int>(
            valueListenable: widget.state.positionNotifier,
            builder: (context, livePosition, _) {
              final muted = landscape
                  ? Colors.white
                  : _paletteOf(context).textMuted;
              final durationMs = snapshot.durationMs;
              final positionMs = livePosition < 0 ? 0 : livePosition;
              return Row(
                children: [
                  Text(
                    formatTime(positionMs),
                    key: const Key('player-position-label'),
                    style: TextStyle(
                      color: muted,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  Expanded(
                    child: Slider(
                      value: durationMs <= 0
                          ? 0
                          : positionMs.clamp(0, durationMs).toDouble(),
                      max: durationMs <= 0 ? 1 : durationMs.toDouble(),
                      onChanged: activeController == null
                          ? null
                          : (value) => activeController.seekTo(value.toInt()),
                    ),
                  ),
                  Text(
                    formatTime(durationMs),
                    key: const Key('player-duration-label'),
                    style: TextStyle(
                      color: muted,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              );
            },
          );
    final transport = <Widget>[
              IconButton(
                tooltip: 'Mundur ${widget.state.seekIntervalMs ~/ 1000} detik',
                onPressed: activeController == null
                    ? null
                    : () =>
                          activeController.seekBy(-widget.state.seekIntervalMs),
                icon: const Icon(Icons.replay_10),
              ),
              IconButton(
                tooltip: 'Subtitle sebelumnya',
                onPressed: activeController == null
                    ? null
                    : () => widget.state.seekCue(
                        widget.state.currentCueIndex - 1,
                        activeController,
                      ),
                icon: const Icon(Icons.skip_previous),
              ),
              IconButton.filledTonal(
                key: const Key('player-play-toggle-row'),
                tooltip: isPlaying ? 'Jeda' : 'Putar',
                onPressed: activeController == null ? null : togglePlayback,
                icon: ValueListenableBuilder<bool>(
                  valueListenable: isPlayingNotifier,
                  builder: (context, playing, _) =>
                      Icon(playing ? Icons.pause : Icons.play_arrow),
                ),
              ),
              IconButton(
                tooltip: 'Ulangi subtitle',
                onPressed: activeController == null
                    ? null
                    : () => widget.state.seekCue(
                        widget.state.currentCueIndex,
                        activeController,
                      ),
                icon: const Icon(Icons.replay),
              ),
              IconButton(
                tooltip: 'Subtitle berikutnya',
                onPressed: activeController == null
                    ? null
                    : () => widget.state.seekCue(
                        widget.state.currentCueIndex + 1,
                        activeController,
                      ),
                icon: const Icon(Icons.skip_next),
              ),
              IconButton(
                tooltip: 'Maju ${widget.state.seekIntervalMs ~/ 1000} detik',
                onPressed: activeController == null
                    ? null
                    : () =>
                          activeController.seekBy(widget.state.seekIntervalMs),
                icon: const Icon(Icons.forward_10),
              ),
    ];
    final utility = <Widget>[
                PlayerSpeedButton(
                  speed: liveSpeed,
                  enabled: activeController != null,
                  onChanged: _setSpeed,
                ),
                if (landscape)
                  TextButton(
                    key: const Key('subtitle-languages'),
                    onPressed: () => widget.state.setSubtitleDisplay(
                      languages: switch (widget.state.subtitleLanguages) {
                        'ja' => 'dual',
                        'dual' => 'id',
                        _ => 'ja',
                      },
                    ),
                    child: Text(switch (widget.state.subtitleLanguages) {
                      'dual' => 'JP + Arti',
                      'id' => 'Arti',
                      _ => 'JP',
                    }),
                  ),
                IconButton(
                  tooltip: 'Subtitle tracks',
                  onPressed: _showTrackSheet,
                  icon: const Icon(Icons.subtitles_outlined),
                ),
                IconButton(
                  tooltip: snapshot.volume <= 0 ? 'Unmute' : 'Mute',
                  onPressed: activeController == null
                      ? null
                      : () => _setVolume(
                          snapshot.volume <= 0
                              ? widget.state.playerVolume
                                    .clamp(0.1, 1)
                                    .toDouble()
                              : 0,
                        ),
                  icon: Icon(
                    snapshot.volume <= 0 ? Icons.volume_off : Icons.volume_up,
                  ),
                ),
                IconButton(
                  tooltip: 'Seek ${widget.state.seekIntervalMs ~/ 1000}s',
                  onPressed: activeController == null
                      ? null
                      : _showPlayerSettingsSheet,
                  icon: const Icon(Icons.tune),
                ),
                IconButton(
                  key: const Key('ab-repeat-button'),
                  tooltip: _repeatEndMs == null
                      ? 'Atur A-B repeat'
                      : 'A-B ${formatTime(_repeatStartMs!)}–${formatTime(_repeatEndMs!)}',
                  onPressed: activeController == null ? null : _showRepeatSheet,
                  color: _repeatEndMs == null ? null : palette.accent,
                  icon: const Icon(Icons.repeat),
                ),
                if (widget.fullscreen)
                  IconButton(
                    key: const Key('player-lock'),
                    tooltip: 'Kunci kontrol',
                    onPressed: _toggleControlsLock,
                    icon: const Icon(Icons.lock_open),
                  ),
                if (widget.fullscreen)
                  IconButton(
                    key: const Key('player-rotate'),
                    tooltip: widget.state.playerOrientation == 'landscape'
                        ? 'Mode potret'
                        : 'Mode lanskap',
                    onPressed: activeController == null
                        ? null
                        : () => widget.state.setPreferredOrientation(
                            widget.state.playerOrientation == 'landscape'
                                ? 'portrait'
                                : 'landscape',
                          ),
                    icon: Icon(
                      widget.state.playerOrientation == 'landscape'
                          ? Icons.screen_rotation_alt
                          : Icons.stay_current_portrait,
                    ),
                  ),
                if (widget.fullscreen)
                  IconButton(
                    key: const Key('player-pip'),
                    tooltip: 'Jendela mengambang',
                    onPressed: activeController == null
                        ? null
                        : () async {
                            final accepted = await widget.state.enterPipMode();
                            if (!accepted && context.mounted) {
                              widget.state.showNotice('PiP tidak tersedia.');
                            }
                          },
                    icon: const Icon(Icons.picture_in_picture_alt),
                  ),
                if (!landscape) IconButton(
                  tooltip: widget.fullscreen
                      ? 'Keluar layar penuh'
                      : 'Layar penuh',
                  onPressed: uri == null ? null : _toggleFullscreen,
                  icon: Icon(
                    widget.fullscreen
                        ? Icons.fullscreen_exit
                        : Icons.fullscreen,
                  ),
                ),
    ];
    final playerAndControls = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!widget.fullscreen)
          AspectRatio(
            aspectRatio: effectiveVideoAspect(
              widget.state.videoAspectMode,
              videoWidth: snapshot.videoWidth,
              videoHeight: snapshot.videoHeight,
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: playerSurface,
            ),
          ),
        if (!_controlsLocked) ...[
          const SizedBox(height: 8),
          seekBar,
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 2,
            children: transport,
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(children: utility),
          ),
        ],
        if (!widget.fullscreen) ...[
          const SizedBox(height: 8),
          if (activeCue == null)
            Text(
              'Tidak ada subtitle aktif pada posisi ini.',
              style: TextStyle(color: palette.textMuted),
            )
          else
            SubtitleTokens(
              key: ValueKey(
                '${activeCue.startMs}-${activeCue.text}-${widget.state.language.nativeCode}',
              ),
              state: widget.state,
              cue: activeCue,
              pausePlayer: () async => await controller?.pause(),
            ),
        ],
      ],
    );

    if (widget.fullscreen) {
      final Size screen = MediaQuery.sizeOf(context);      // Android floating window: no HUD chrome, video + compact active line.
      if (widget.state.pipMode) {
        // Full-bleed PiP: the video surface fills the window edge to edge and a
        // single compact subtitle line sits inside the lower frame edge.
        return ColoredBox(
          color: Colors.black,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Positioned.fill(child: _videoSurfaceOnly()),
              if (_subtitleRendererExternal) Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: IgnorePointer(
                  child: ValueListenableBuilder<int>(
                    valueListenable: widget.state.positionNotifier,
                    builder: (context, positionMs, _) {
                      final cues = widget.state.activeCuesFor(positionMs);
                      if (cues.isEmpty) return const SizedBox.shrink();
                      return Container(
                        key: const Key('pip-subtitle-overlay'),
                        margin: const EdgeInsets.fromLTRB(8, 0, 8, 6),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.62),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          (widget.state.subtitleLanguages == 'id'
                                  ? widget.state.translationForCue(
                                      widget.state.cues.indexOf(cues.last),
                                    )
                                  : null) ??
                              cues.last.text,
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            height: 1.2,
                            shadows: [
                              Shadow(color: Colors.black, blurRadius: 4),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
            ],
          ),
        );
      }
      // Portrait immersion: 16:9 viewport pinned on top, transcript stacked
      // below so the dictionary sheet never covers the video.
      if (widget.state.playerOrientation == 'portrait') {
        return DictionarySheetHost(
          open: sheetOpen,
          onDismiss: () => widget.state.closeDictionary(),
          onExtentChanged: widget.state.updateSheetExtent,
          panel: DictionaryPanel(
            result: widget.state.selectedLookup,
            loading: widget.state.lookupLoading,
            showFurigana: widget.state.furiganaVisible,
            showPitch: widget.state.pitchVisible,
            onMine: widget.state.saveSelectedCard,
            onDownloadDictionary: widget.state.dictionaryMissing
                ? widget.state.downloadDictionary
                : null,
            downloadProgress: widget.state.dictionaryImport?.fraction,
            onClose: () => widget.state.closeDictionary(),
            aiSection: _aiSection(),
          ),
          child: ColoredBox(
            color: palette.canvas,
            child: _lockOverlay(
              SafeArea(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    // The box follows the chosen ratio: `auto` uses the decoded
                    // frame size (4:3 anime stays 4:3, a 9:16 clip is not forced
                    // into 16:9), presets override it. Height stays capped so
                    // controls + transcript keep room on short viewports.
                    final double aspect = effectiveVideoAspect(
                      widget.state.videoAspectMode,
                      videoWidth: snapshot.videoWidth,
                      videoHeight: snapshot.videoHeight,
                    );
                    final double heightCap = constraints.maxHeight *
                        (aspect < 1 ? 0.55 : 0.42);
                    final double videoHeight = (constraints.maxWidth / aspect)
                        .clamp(0.0, heightCap);
                    return Column(
                      children: [
                        SizedBox(
                          key: const Key('portrait-video-viewport'),
                          height: videoHeight,
                          width: double.infinity,
                          child: playerSurface,
                        ),
                        const SizedBox(height: 4),
                        Expanded(
                          child: PortraitTranscriptFeed(
                            key: const Key('portrait-transcript-feed'),
                            state: widget.state,
                            onSeek: (positionMs) {
                              activeController?.seekTo(positionMs);
                              widget.state.positionNotifier.value = positionMs;
                              widget.state.updateCueForPosition(positionMs);
                            },
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          child: playerAndControls,
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        );
      }
      // Landscape immersion: video fills the screen, controls overlay it.
      return DictionarySheetHost(
        open: sheetOpen,
        onDismiss: () => widget.state.closeDictionary(),
        onExtentChanged: widget.state.updateSheetExtent,
        panel: DictionaryPanel(
          result: widget.state.selectedLookup,
          loading: widget.state.lookupLoading,
          showFurigana: widget.state.furiganaVisible,
          showPitch: widget.state.pitchVisible,
          onMine: widget.state.saveSelectedCard,
          onDownloadDictionary: widget.state.dictionaryMissing
              ? widget.state.downloadDictionary
              : null,
          downloadProgress: widget.state.dictionaryImport?.fraction,
          onClose: () => widget.state.closeDictionary(),
          aiSection: _aiSection(),
        ),
        child: SizedBox(
          height: screen.height,
          child: ColoredBox(
            color: Colors.black,
            child: _lockOverlay(
              Stack(
                fit: StackFit.expand,
                children: [
                  playerSurface,
                  // Beside the video's gesture detector, whose double tap would delay every button.
                  if (!_controlsLocked)
                    Theme(
                      data: _overVideoTheme,
                      child: PlayerHud(
                        visibility: hud,
                        isPlaying: isPlayingNotifier,
                        onTogglePlay: togglePlayback,
                        leading: transport.sublist(0, 2).map(_onPicture).toList(),
                        trailing: transport.sublist(4).map(_onPicture).toList(),
                        top: _titleBar(),
                        bottom: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            seekBar,
                            LayoutBuilder(
                              builder: (context, box) => SingleChildScrollView(
                                scrollDirection: Axis.horizontal,
                                child: ConstrainedBox(
                                  constraints: BoxConstraints(
                                    minWidth: box.maxWidth,
                                  ),
                                  child: Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [transport[3], ...utility],
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      );
    }
    return DictionarySheetHost(
      open: sheetOpen,
      onDismiss: () => widget.state.closeDictionary(),
      onExtentChanged: widget.state.updateSheetExtent,
      panel: DictionaryPanel(
        result: widget.state.selectedLookup,
        loading: widget.state.lookupLoading,
        showFurigana: widget.state.furiganaVisible,
        showPitch: widget.state.pitchVisible,
        onMine: widget.state.saveSelectedCard,
        onDownloadDictionary: widget.state.dictionaryMissing
            ? widget.state.downloadDictionary
            : null,
        downloadProgress: widget.state.dictionaryImport?.fraction,
        onClose: () => widget.state.closeDictionary(),
        aiSection: _aiSection(),
      ),
      child: SectionCard(
        title: widget.state.sourceTitle,
        child: playerAndControls,
      ),
    );
  }

  /// The "AI Explain" block bound to the active subtitle line, shown inside
  /// the tap-to-lookup dictionary sheet.
  Widget? _aiSection() {
    final SubtitleCue? cue = widget.state.lookupCue ?? widget.state.currentCue;
    if (cue == null) return null;
    return AiExplainSection(
      sentence: cue.text,
      surface: widget.state.selectedToken?.surface ?? '',
      reading: widget.state.selectedToken?.reading ?? '',
      explanation: widget.state.aiExplanation,
      loading: widget.state.aiLoading,
      error: widget.state.aiError,
      onExplain: () => widget.state.explainSentence(
        sentence: cue.text,
        surface: widget.state.selectedToken?.surface ?? '',
        reading: widget.state.selectedToken?.reading ?? '',
      ),
    );
  }
}

/// Kana -> Hepburn romaji, enough for a compact pronunciation hint in the
/// portrait transcript (sokuon, long vowels and digraphs included).
