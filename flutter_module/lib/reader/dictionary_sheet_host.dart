import 'package:material_ui/material_ui.dart';

/// Mounts the dictionary sheet above a screen without a modal route.
///
/// The panel is rendered through an [OverlayPortal] into the root overlay: the
/// host can therefore sit inside scroll columns (the home page) whose children
/// get unbounded constraints, and the sheet always anchors to the real screen
/// bottom. There is no scrim and nothing below is paused. The sheet's live
/// pixel height is reported through [onExtentChanged] so the reader can add
/// matching bottom padding and keep the tapped sentence visible above it.
class DictionarySheetHost extends StatefulWidget {
  const DictionarySheetHost({
    super.key,
    required this.open,
    required this.child,
    required this.panel,
    this.onExtentChanged,
    this.onDismiss,
    this.initialChildSize = 0.40,
    this.minChildSize = 0.25,
    this.maxChildSize = 0.82,
  });

  final bool open;
  final Widget child;
  final Widget panel;
  final ValueChanged<double>? onExtentChanged;
  final VoidCallback? onDismiss;
  final double initialChildSize;
  final double minChildSize;
  final double maxChildSize;

  @override
  State<DictionarySheetHost> createState() => _DictionarySheetHostState();
}

class _DictionarySheetHostState extends State<DictionarySheetHost> {
  final OverlayPortalController _portal = OverlayPortalController();

  @override
  void initState() {
    super.initState();
    // The overlay entry stays mounted; open/close only changes what it paints.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_portal.isShowing) _portal.show();
    });
  }

  @override
  void didUpdateWidget(DictionarySheetHost oldWidget) {
    super.didUpdateWidget(oldWidget);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (!_portal.isShowing) {
        _portal.show();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return OverlayPortal(
      controller: _portal,
      overlayChildBuilder: _buildOverlaySheet,
      child: widget.child,
    );
  }

  Widget _buildOverlaySheet(BuildContext context) {
    final double height = MediaQuery.sizeOf(context).height;
    if (!widget.open) return const SizedBox.shrink();
    // DraggableScrollableNotification only fires on drags; report the initial
    // extent so the reader pads for the sheet as soon as it opens.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (widget.open) {
        widget.onExtentChanged?.call(widget.initialChildSize * height);
      }
    });
    return Stack(
      children: <Widget>[
        // Transparent tap-catcher: tapping the video/subtitle area dismisses
        // the sheet cleanly without a dimming scrim.
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            onTap: widget.onDismiss,
          ),
        ),
        Align(
          alignment: AlignmentDirectional.bottomEnd,
          child: NotificationListener<DraggableScrollableNotification>(
            onNotification: (notification) {
              widget.onExtentChanged?.call(notification.extent * height);
              return false;
            },
            child: DraggableScrollableSheet(
              key: const Key('dictionary-sheet'),
              initialChildSize: widget.initialChildSize,
              minChildSize: widget.minChildSize,
              maxChildSize: widget.maxChildSize,
              snap: true,
              builder: (context, scrollController) => Material(
                type: MaterialType.transparency,
                child: widget.panel,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Reported sheet height in logical pixels, kept by the reader screen.
class SheetExtent {
  const SheetExtent(this.pixels);

  final double pixels;

  double get padding => pixels <= 0 ? 0 : pixels + 12;
}
