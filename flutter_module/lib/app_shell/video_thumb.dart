part of '../app_shell.dart';

/// A still of the video. The native side takes it once; until then, or without one, a quiet tile.
class VideoThumb extends StatefulWidget {
  const VideoThumb({super.key, required this.source, required this.width});

  final LibrarySource source;
  final double width;

  @override
  State<VideoThumb> createState() => _VideoThumbState();
}

class _VideoThumbState extends State<VideoThumb> {
  static final Map<String, String?> _paths = <String, String?>{};

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(VideoThumb old) {
    super.didUpdateWidget(old);
    if (old.source.uri != widget.source.uri) _load();
  }

  Future<void> _load() async {
    final String uri = widget.source.uri;
    if (_paths.containsKey(uri)) return;
    try {
      _paths[uri] = await hiyoriChannel.invokeMethod<String>('thumbnail', {
        'uri': uri,
        'durationMs': widget.source.durationMs,
      });
    } on Exception {
      _paths[uri] = null;
    }
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final HiyoriPalette palette = _paletteOf(context);
    final String? path = _paths[widget.source.uri];
    final Widget blank = ColoredBox(
      color: palette.accentSoft,
      child: Icon(
        Icons.movie_outlined,
        color: palette.accent,
        size: widget.width / 4,
      ),
    );
    return ClipRRect(
      borderRadius: HiyoriRadius.buttonAll,
      child: SizedBox(
        width: widget.width,
        height: widget.width * 9 / 16,
        child: path == null
            ? blank
            : Image.file(
                File(path),
                fit: BoxFit.cover,
                excludeFromSemantics: true,
                gaplessPlayback: true,
                // Decoded at the size it is shown, not at the size it is stored.
                cacheWidth:
                    (widget.width * MediaQuery.devicePixelRatioOf(context))
                        .round(),
                errorBuilder: (_, _, _) => blank,
              ),
      ),
    );
  }
}
