import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/hiyori.dart';

/// Playback speeds offered by the HUD speed button, in cycle order.
const List<double> kSpeedSteps = <double>[0.75, 1.0, 1.25, 1.5, 2.0];

/// How long the HUD stays on screen after the last interaction while playing.
const Duration kHudHoldDuration = Duration(seconds: 3);

/// Formats a speed the way the HUD labels it: `1.0x`, `0.75x`, `2.0x`.
String formatSpeedLabel(double speed) {
  final bool wholeTenth = (speed * 10 - (speed * 10).roundToDouble()).abs() < 0.001;
  return '${speed.toStringAsFixed(wholeTenth ? 1 : 2)}x';
}

/// The next speed after [current] in [steps], wrapping back to the first.
double nextSpeed(double current, {List<double> steps = kSpeedSteps}) {
  final int index = steps.indexWhere((double step) => (step - current).abs() < 0.01);
  return steps[(index + 1) % steps.length];
}

/// Owns HUD visibility and the 3 second auto-hide timer.
///
/// The timer only runs while the player is playing: a paused player keeps its
/// controls on screen so the viewer can resume without hunting for them.
class HudVisibility extends ChangeNotifier {
  HudVisibility({this.hold = kHudHoldDuration});

  final Duration hold;

  Timer? _timer;
  bool _visible = true;
  bool _playing = false;

  bool get visible => _visible;

  bool get playing => _playing;

  /// Replaces the timers with a single one after [hold] while playing.
  void _arm() {
    _timer?.cancel();
    if (!_playing) return;
    _timer = Timer(hold, () {
      if (!_playing) return;
      _setVisible(false);
    });
  }

  void _setVisible(bool value) {
    if (_visible == value) return;
    _visible = value;
    notifyListeners();
  }

  void setPlaying(bool playing) {
    if (playing == _playing) return;
    _playing = playing;
    if (playing) {
      _arm();
    } else {
      _timer?.cancel();
      _setVisible(true);
    }
  }

  /// Any user interaction shows the HUD and restarts the auto-hide timer.
  void interaction() {
    _setVisible(true);
    _arm();
  }

  void show() => interaction();

  /// Tap on the video surface: hide a playing HUD, otherwise bring it back.
  void toggle() {
    if (_visible && _playing) {
      _timer?.cancel();
      _setVisible(false);
    } else {
      interaction();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}

/// Player overlay: the main play button, fading with [visibility].
///
/// Fullscreen adds [top] and [bottom] bars on thin gradients and seek buttons around the play
/// button. Nothing else is dimmed and empty space lets taps through to the video.
class PlayerHud extends StatelessWidget {
  const PlayerHud({
    super.key,
    required this.visibility,
    required this.isPlaying,
    required this.onTogglePlay,
    this.leading = const <Widget>[],
    this.trailing = const <Widget>[],
    this.top,
    this.bottom,
  });

  final HudVisibility visibility;
  final ValueListenable<bool> isPlaying;
  final VoidCallback onTogglePlay;
  final List<Widget> leading;
  final List<Widget> trailing;
  final Widget? top;
  final Widget? bottom;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: isPlaying,
      builder: (BuildContext context, bool playing, Widget? child) {
        return ListenableBuilder(
          listenable: visibility,
          builder: (BuildContext context, Widget? child) {
            final bool visible = visibility.visible;
            return IgnorePointer(
              ignoring: !visible,
              child: AnimatedOpacity(
                key: const Key('player-hud'),
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOut,
                opacity: visible ? 1 : 0,
                child: Stack(
                  fit: StackFit.expand,
                  children: <Widget>[
                    if (top == null) const ColoredBox(color: Colors.black26),
                    Center(
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        spacing: 18,
                        children: <Widget>[
                          ...leading,
                          IconButton.filled(
                            key: const Key('player-play-toggle'),
                            tooltip: playing ? 'Jeda' : 'Putar',
                            iconSize: 38,
                            style: IconButton.styleFrom(
                              backgroundColor: HiyoriPalette.study.sun,
                              foregroundColor: HiyoriPalette.study.onSun,
                            ),
                            onPressed: onTogglePlay,
                            icon: Icon(playing ? Icons.pause : Icons.play_arrow),
                          ),
                          ...trailing,
                        ],
                      ),
                    ),
                    if (top != null) _bar(Alignment.topCenter, top!),
                    if (bottom != null) _bar(Alignment.bottomCenter, bottom!),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _bar(Alignment edge, Widget child) => Align(
    alignment: edge,
    // Touching a bar keeps the controls up instead of reaching the video.
    child: Listener(
      onPointerDown: (_) => visibility.interaction(),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {},
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: edge,
              end: -edge,
              colors: const <Color>[Color(0xB3000000), Color(0x00000000)],
            ),
          ),
          child: SafeArea(
            top: edge == Alignment.topCenter,
            bottom: edge == Alignment.bottomCenter,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: child,
            ),
          ),
        ),
      ),
    ),
  );
}

/// Speed chip that cycles [kSpeedSteps] and reports the chosen speed immediately.
class PlayerSpeedButton extends StatelessWidget {
  const PlayerSpeedButton({
    super.key,
    required this.speed,
    required this.onChanged,
    this.enabled = true,
  });

  final ValueListenable<double> speed;
  final ValueChanged<double> onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<double>(
      valueListenable: speed,
      builder: (BuildContext context, double value, Widget? child) {
        return TextButton(
          key: const Key('player-speed'),
          onPressed: enabled ? () => onChanged(nextSpeed(value)) : null,
          child: Text(
            formatSpeedLabel(value),
            style: const TextStyle(
              fontFeatures: <FontFeature>[FontFeature.tabularFigures()],
            ),
          ),
        );
      },
    );
  }
}

/// Landscape double-tap feedback: which way playback jumped and by how much, on that side.
class SeekFlash extends StatefulWidget {
  const SeekFlash({super.key});

  @override
  State<SeekFlash> createState() => SeekFlashState();
}

class SeekFlashState extends State<SeekFlash>
    with SingleTickerProviderStateMixin {
  late final AnimationController _run = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 800),
  );
  int _totalMs = 0;

  /// Shows a jump of [deltaMs]. Repeating it the same way adds up while the last one shows.
  void show(int deltaMs) {
    final adds = _run.isAnimating && _totalMs.sign == deltaMs.sign;
    setState(() => _totalMs = adds ? _totalMs + deltaMs : deltaMs);
    _run.forward(from: adds ? 0.15 : 0);
  }

  @override
  void dispose() {
    _run.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: AnimatedBuilder(
      animation: _run,
      builder: (context, _) {
        if (!_run.isAnimating) return const SizedBox.shrink();
        final t = _run.value;
        final back = _totalMs < 0;
        final seconds = _totalMs.abs() ~/ 1000;
        return Opacity(
          opacity: (t < 0.15 ? t / 0.15 : (1 - t) / 0.3).clamp(0.0, 1.0),
          child: Align(
            alignment: back ? Alignment.centerLeft : Alignment.centerRight,
            child: FractionallySizedBox(
              widthFactor: 0.34,
              heightFactor: 1,
              child: LayoutBuilder(
                builder: (context, box) {
                  final curve = Radius.elliptical(
                    box.maxWidth * 0.4,
                    box.maxHeight / 2,
                  );
                  return DecoratedBox(
                    decoration: BoxDecoration(
                      color: const Color(0x66000000),
                      borderRadius: back
                          ? BorderRadius.horizontal(right: curve)
                          : BorderRadius.horizontal(left: curve),
                    ),
                    child: Semantics(
                      liveRegion: true,
                      label: '${back ? 'Mundur' : 'Maju'} $seconds detik',
                      excludeSemantics: true,
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          RotatedBox(
                            quarterTurns: back ? 2 : 0,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                for (var i = 0; i < 3; i++)
                                  Opacity(
                                    // A highlight runs through the arrows twice.
                                    opacity:
                                        ((t * 6).floor() % 3) == i ? 1 : 0.4,
                                    child: const Icon(
                                      Icons.play_arrow_rounded,
                                      color: Colors.white,
                                      size: 30,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '$seconds detik',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        );
      },
    ),
  );
}
