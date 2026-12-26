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
    this.initialChildSize = 0.45,
    this.minChildSize = 0.25,
    this.maxChildSize = 0.9,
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
  final DraggableScrollableController _sheet = DraggableScrollableController();

  /// Height the reader last chose; the next word opens at the same size.
  late double _size = widget.initialChildSize;
  late double _openedAt = _size;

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
    if (widget.open && !oldWidget.open) _openedAt = _size;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (!_portal.isShowing) {
        _portal.show();
      }
    });
  }

  @override
  void dispose() {
    _sheet.dispose();
    super.dispose();
  }

  void _resize(double pixels, double height) {
    if (!_sheet.isAttached) return;
    _sheet.jumpTo(
      (_sheet.size - pixels / height).clamp(
        widget.minChildSize,
        widget.maxChildSize,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return OverlayPortal(
      controller: _portal,
      overlayChildBuilder: _buildOverlaySheet,
      // Behind the content: a tapped word or button wins, a tap on empty space closes the sheet.
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: widget.open ? widget.onDismiss : null,
        child: widget.child,
      ),
    );
  }

  Widget _buildOverlaySheet(BuildContext context) {
    final double height = MediaQuery.sizeOf(context).height;
    if (!widget.open) return const SizedBox.shrink();
    // DraggableScrollableNotification only fires on drags; report the initial
    // extent so the reader pads for the sheet as soon as it opens.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && widget.open) widget.onExtentChanged?.call(_size * height);
    });
    return Align(
      alignment: AlignmentDirectional.bottomEnd,
      child: NotificationListener<DraggableScrollableNotification>(
        onNotification: (notification) {
          _size = notification.extent;
          widget.onExtentChanged?.call(notification.extent * height);
          return false;
        },
        child: DraggableScrollableSheet(
          key: const Key('dictionary-sheet'),
          controller: _sheet,
          initialChildSize: _openedAt,
          minChildSize: widget.minChildSize,
          maxChildSize: widget.maxChildSize,
          builder: (context, scrollController) => Material(
            type: MaterialType.transparency,
            child: DictionarySheetScope(
              scrollController: scrollController,
              onDrag: (pixels) => _resize(pixels, height),
              child: widget.panel,
            ),
          ),
        ),
      ),
    );
  }
}

/// Hands the sheet's scroll and resize controls to the panel inside it.
class DictionarySheetScope extends InheritedWidget {
  const DictionarySheetScope({
    super.key,
    required this.scrollController,
    required this.onDrag,
    required super.child,
  });

  final ScrollController scrollController;
  final ValueChanged<double> onDrag;

  static DictionarySheetScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<DictionarySheetScope>();

  @override
  bool updateShouldNotify(DictionarySheetScope oldWidget) =>
      scrollController != oldWidget.scrollController;
}

/// Reported sheet height in logical pixels, kept by the reader screen.
class SheetExtent {
  const SheetExtent(this.pixels);

  final double pixels;

  double get padding => pixels <= 0 ? 0 : pixels + 12;
}
