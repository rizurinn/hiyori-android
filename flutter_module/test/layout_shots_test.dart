import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hiyori_flutter/main.dart';
import 'package:hiyori_flutter/theme/hiyori_theme.dart';
import 'package:material_ui/material_ui.dart';

/// Visual evidence for the v2.0.1 layout fixes. Renders the portrait video box
/// for every aspect mode (plus the decoded-frame case) and the Settings page
/// before/after scrolling, then writes PNGs to `HIYORI_SHOTS_DIR`.
///
/// Skipped in the normal suite; run it with:
///
/// ```bash
/// HIYORI_SHOTS=1 flutter test test/layout_shots_test.dart
/// ```
void main() {
  final String? enabled = Platform.environment['HIYORI_SHOTS'];
  if (enabled == null) return;

  final Directory out = Directory(
    Platform.environment['HIYORI_SHOTS_DIR'] ?? '/tmp/hiyori-shots',
  )..createSync(recursive: true);

  final GlobalKey boundaryKey = GlobalKey();

  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(hiyoriChannel, (MethodCall call) async {
          if (call.method == 'bootstrap') {
            return <Object?, Object?>{
              'language': 'JAPANESE',
              'cards': const <Object?>[],
              'sampleCues': const <Object?>[],
              'sources': const <Object?>[],
            };
          }
          return null;
        });
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(hiyoriSystemChannel, (call) async => null);
  });

  tearDownAll(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(hiyoriChannel, null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(hiyoriSystemChannel, null);
  });

  Future<void> capture(WidgetTester tester, String name) async {
    final RenderRepaintBoundary boundary =
        boundaryKey.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    await tester.runAsync(() async {
      final ui.Image image = await boundary.toImage(pixelRatio: 2);
      final ByteData? data =
          await image.toByteData(format: ui.ImageByteFormat.png);
      File('${out.path}/$name.png').writeAsBytesSync(data!.buffer.asUint8List());
      image.dispose();
    });
  }

  Widget host(AppState state, {required Widget child}) => RepaintBoundary(
        key: boundaryKey,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: HiyoriTheme.light(),
          home: Material(color: Colors.black, child: child),
        ),
      );

  testWidgets('portrait video box for every aspect mode', (tester) async {
    debugDisableShadows = false;
    addTearDown(() => debugDisableShadows = true);

    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final AppState state = AppState()
      ..mediaUri = 'content://media/episode-01.mp4'
      ..fullscreenPlayer = true;

    await tester.pumpWidget(
      host(
        state,
        child: ListenableBuilder(
          listenable: state,
          builder: (BuildContext context, Widget? _) => PlayerCard(
            state: state,
            fullscreen: true,
            surfaceBuilder: (String uri) => KeyedSubtree(
              key: state.playerSurfaceKey,
              child: ColoredBox(
                color: const Color(0xFF16324F),
                child: Center(
                  child: Text(
                    'surface 390x844',
                    style: const TextStyle(color: Colors.white),
                    textDirection: TextDirection.ltr,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    double viewportHeight() =>
        tester.getSize(find.byKey(const Key('portrait-video-viewport'))).height;

    // No decoded frame in a widget test: `auto` falls back to 16:9.
    // The decoded-frame paths are covered by the `effectiveVideoAspect` unit
    // tests above and by the fixed presets below.
    expect(viewportHeight(), closeTo(390 * 9 / 16, 0.5));
    await capture(tester, 'aspect-auto-fallback-16x9');

    for (final String mode in <String>['16:9', '4:3', '1:1', '21:9', '9:16']) {
      await state.setVideoAspectMode(mode);
      await tester.pump();
      final double aspect = effectiveVideoAspect(mode);
      final double expected =
          (390 / aspect).clamp(0.0, 844 * (aspect < 1 ? 0.55 : 0.42));
      expect(viewportHeight(), closeTo(expected, 0.5), reason: 'mode $mode');
      await capture(tester, 'aspect-preset-${mode.replaceAll(':', 'x')}');
    }

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('settings page builds lazily but scrolls to the end',
      (tester) async {
    debugDisableShadows = false;
    addTearDown(() => debugDisableShadows = true);

    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final AppState state = AppState();
    await tester.runAsync(state.bootstrap);
    state.open(Destination.settings);

    await tester.pumpWidget(
      host(
        state,
        child: HiyoriShell(state: state),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Hybrid controls'), findsOneWidget);
    // Only a slice of the ~14 cards exists up front — that is the fix.
    final int builtAtTop = tester.widgetList(find.byType(SectionCard)).length;
    expect(builtAtTop, lessThan(6));
    await capture(tester, 'settings-01-top');

    // Scrolling reveals the rest, including the language and AI cards. A lazy
    // list builds items in its cache extent too, so scroll until the target is
    // inside the viewport, not merely built.
    final Finder list = find.byKey(const Key('settings-list'));
    Future<void> scrollIntoView(Finder target) async {
      for (int i = 0; i < 80; i++) {
        if (target.evaluate().isNotEmpty) {
          final Rect box = tester.getRect(target);
          final Rect viewport = tester.getRect(list);
          if (box.top >= viewport.top && box.top <= viewport.bottom - 80) {
            await tester.pumpAndSettle();
            return;
          }
        }
        await tester.drag(list, const Offset(0, -120));
        await tester.pumpAndSettle();
      }
      fail('$target never scrolled into view');
    }

    await scrollIntoView(find.text('中文 · Mandarin'));
    expect(find.text('中文 · Mandarin'), findsOneWidget);
    await capture(tester, 'settings-02-mid');

    await scrollIntoView(find.byType(AiSettingsCard));
    final int builtAtBottom = tester.widgetList(find.byType(SectionCard)).length;
    // Lazy building keeps the live widget count small at the end too.
    expect(builtAtBottom, lessThan(8));
    await capture(tester, 'settings-03-bottom');

    await tester.pumpWidget(const SizedBox.shrink());
  });
}
