import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hiyori_flutter/main.dart';
import 'package:hiyori_flutter/theme/hiyori.dart';
import 'package:material_ui/material_ui.dart';

/// Renders the shipped shell at the three reference widths in both themes and
/// writes PNGs to `HIYORI_SHOTS_DIR` (default `/tmp/hiyori-shots`).
///
/// Run it explicitly, it is skipped in the normal suite:
///
/// ```bash
/// HIYORI_SHOTS=1 flutter test test/design_screens_test.dart
/// ```
void main() {
  final String? enabled = Platform.environment['HIYORI_SHOTS'];
  if (enabled == null) return;

  final Directory out = Directory(
    Platform.environment['HIYORI_SHOTS_DIR'] ?? '/tmp/hiyori-shots',
  )..createSync(recursive: true);

  const Map<String, double> widths = <String, double>{
    'phone': 390,
    'tablet': 834,
    'desktop': 1280,
  };

  final GlobalKey boundaryKey = GlobalKey();

  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(hiyoriChannel, (call) async {
          if (call.method == 'bootstrap') {
            return <Object?, Object?>{
              'cards': const <Object?>[],
              'sampleCues': const <Object?>[],
              'sources': const <Object?>[
                <Object?, Object?>{
                  'uri': 'content://media/episode-01.mp4',
                  'title': 'Episode 01',
                  'subtitleName': 'episode-01.ass',
                  'positionMs': 250000,
                  'durationMs': 1000000,
                  'progress': 0.25,
                  'updatedAt': 1733800000000,
                },
                <Object?, Object?>{
                  'uri': 'content://media/episode-02.mp4',
                  'title': 'Episode 02',
                  'subtitleName': 'episode-02.ass',
                  'positionMs': 1000000,
                  'durationMs': 1000000,
                  'progress': 1.0,
                  'updatedAt': 1733700000000,
                },
                <Object?, Object?>{
                  'uri': 'content://media/podcast.mp4',
                  'title': 'Podcast harian',
                  'positionMs': 0,
                  'durationMs': 0,
                  'progress': 0.0,
                  'updatedAt': 0,
                },
              ],
            };
          }
          return null;
        });
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(hiyoriSystemChannel, (call) async => null);
  });

  Future<void> capture(WidgetTester tester, String name) async {
    final RenderRepaintBoundary boundary =
        boundaryKey.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    // toImage needs the real event loop, not the fake-async test zone.
    await tester.runAsync(() async {
      final ui.Image image = await boundary.toImage(pixelRatio: 1);
      final ByteData? data = await image.toByteData(
        format: ui.ImageByteFormat.png,
      );
      File('${out.path}/$name.png').writeAsBytesSync(
        data!.buffer.asUint8List(),
      );
      image.dispose();
    });
  }

  for (final HiyoriPalette palette in <HiyoriPalette>[
    HiyoriPalette.study,
    HiyoriPalette.cinema,
  ]) {
    final String mode = palette.brightness == Brightness.dark
        ? 'dark'
        : 'light';

    for (final MapEntry<String, double> size in widths.entries) {
      testWidgets('shell $mode at ${size.key}', (WidgetTester tester) async {
        debugDisableShadows = false;
        addTearDown(() => debugDisableShadows = true);

        tester.view.physicalSize = Size(size.value, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        final AppState state = AppState();
        await tester.runAsync(state.bootstrap);
        await tester.pumpWidget(
          RepaintBoundary(
            key: boundaryKey,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: HiyoriTheme.light(),
              darkTheme: HiyoriTheme.dark(),
              themeMode: palette.brightness == Brightness.dark
                  ? ThemeMode.dark
                  : ThemeMode.light,
              home: HiyoriShell(state: state),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 500));

        await capture(tester, 'home-$mode-${size.key}');

        // Library is the second destination and carries the densest card list.
        await tester.tap(find.byType(NavigationDestination).at(1));
        await tester.pumpAndSettle();
        expect(find.byType(LibraryPage), findsOneWidget);
        expect(find.byType(HomePage), findsNothing);
        expect(find.text('Media tersimpan'), findsOneWidget);
        await capture(tester, 'library-$mode-${size.key}');

        // Settings holds the theme control and the densest card stack. The
        // shell rebuilds via its own setState on nav taps, so tap the bar.
        await tester.tap(find.byType(NavigationDestination).at(3));
        await tester.pumpAndSettle();
        expect(find.byType(SettingsPage), findsOneWidget);
        await capture(tester, 'settings-$mode-${size.key}');
      });
    }
  }
}
