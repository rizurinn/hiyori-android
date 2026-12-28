import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hiyori_flutter/main.dart';
import 'package:hiyori_flutter/theme/hiyori.dart';
import 'package:material_ui/material_ui.dart';

Widget _harness(
  Widget child, {
  HiyoriPalette palette = HiyoriPalette.study,
  bool reduceMotion = false,
  double width = 390,
}) {
  return MaterialApp(
    theme: palette.brightness == Brightness.light
        ? HiyoriTheme.light()
        : HiyoriTheme.dark(),
    home: Builder(
      builder: (BuildContext context) {
        final MediaQueryData base = MediaQuery.of(context);
        return MediaQuery(
          data: base.copyWith(
            disableAnimations: reduceMotion,
            size: Size(width, 844),
          ),
          child: Scaffold(
            body: SingleChildScrollView(
              child: Padding(
                padding: const EdgeInsets.all(HiyoriSpace.md),
                child: child,
              ),
            ),
          ),
        );
      },
    ),
  );
}

void main() {
  final List<HiyoriPalette> palettes = <HiyoriPalette>[
    HiyoriPalette.study,
    HiyoriPalette.cinema,
  ];

  group('HiyoriSectionCard', () {
    testWidgets('renders eyebrow, title and body in both palettes', (
      WidgetTester tester,
    ) async {
      for (final HiyoriPalette palette in palettes) {
        await tester.pumpWidget(
          _harness(
            palette: palette,
            const HiyoriSectionCard(
              eyebrow: 'Library',
              title: 'Kartu tersimpan',
              child: Text('12 kartu'),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Library'), findsOneWidget);
        expect(find.text('Kartu tersimpan'), findsOneWidget);
        expect(find.text('12 kartu'), findsOneWidget);

        final Container header = tester.widget<Container>(
          find
              .ancestor(
                of: find.text('Kartu tersimpan'),
                matching: find.byType(Container),
              )
              .first,
        );
        final BoxDecoration decoration =
            header.decoration! as BoxDecoration;
        expect(decoration.color, palette.surfaceHeader);
      }
    });

    testWidgets('a tappable card gains focus handlers and fires on tap', (
      WidgetTester tester,
    ) async {
      int taps = 0;
      await tester.pumpWidget(
        _harness(
          HiyoriSectionCard(
            title: 'Ketuk',
            onTap: () => taps++,
            child: const Text('body'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(FocusableActionDetector), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('Ketuk')), findsWidgets);

      await tester.tap(find.byType(HiyoriSectionCard));
      await tester.pumpAndSettle();
      expect(taps, 1);
    });

    testWidgets('cards stay flat while pressed', (WidgetTester tester) async {
      await tester.pumpWidget(
        _harness(
          HiyoriSectionCard(
            title: 'Tekan',
            onTap: () {},
            child: const Text('body'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      List<BoxShadow> shadows() {
        final AnimatedContainer container = tester.widget<AnimatedContainer>(
          find.byType(AnimatedContainer).first,
        );
        return (container.decoration! as BoxDecoration).boxShadow ??
            const <BoxShadow>[];
      }

      // Flat at rest: the hairline border is the whole edge treatment.
      expect(shadows(), isEmpty);

      final TestGesture gesture = await tester.startGesture(
        tester.getCenter(find.byType(HiyoriSectionCard)),
      );
      await tester.pump(const Duration(milliseconds: 250));
      expect(shadows(), isEmpty);

      await gesture.up();
      await tester.pumpAndSettle();
      expect(shadows(), isEmpty);
    });

    testWidgets('a static card is not focusable', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        _harness(const HiyoriSectionCard(title: 'Statis', child: Text('x'))),
      );
      await tester.pumpAndSettle();
      expect(find.byType(FocusableActionDetector), findsNothing);
    });

    testWidgets('shell variant floats with the blurred overlay shadow', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        _harness(
          const HiyoriSectionCard(
            title: 'Shell',
            variant: HiyoriCardVariant.shell,
            child: Text('x'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final AnimatedContainer container = tester.widget<AnimatedContainer>(
        find.byType(AnimatedContainer).first,
      );
      final BoxShadow shadow =
          (container.decoration! as BoxDecoration).boxShadow!.single;
      expect(shadow.blurRadius, greaterThan(0));
    });
  });

  group('HiyoriStatusBadge', () {
    testWidgets('every status paints its palette intent', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        _harness(
          Column(
            children: <Widget>[
              for (final HiyoriStatus status in HiyoriStatus.values)
                HiyoriStatusBadge(label: status.name, status: status),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();

      const HiyoriPalette study = HiyoriPalette.study;
      final Map<HiyoriStatus, Color> expected = <HiyoriStatus, Color>{
        HiyoriStatus.live: study.success,
        HiyoriStatus.ready: study.accent,
        HiyoriStatus.pending: study.warning,
        HiyoriStatus.offline: study.textSecondary,
        HiyoriStatus.error: study.danger,
        HiyoriStatus.neutral: study.textMuted,
      };

      for (final HiyoriStatus status in HiyoriStatus.values) {
        final Text text = tester.widget<Text>(find.text(status.name));
        expect(text.style!.color, expected[status], reason: status.name);
      }
    });

    testWidgets('badge keeps a readable minimum size', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        _harness(
          const HiyoriStatusBadge(
            label: 'Live',
            status: HiyoriStatus.live,
          ),
        ),
      );
      await tester.pumpAndSettle();
      final Size size = tester.getSize(find.byType(HiyoriStatusBadge));
      expect(size.height, greaterThan(16));
      expect(size.width, greaterThan(40));
    });
  });

  group('HiyoriPitchAccentTag', () {
    testWidgets('renders the Japanese label for each pattern', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        _harness(
          Wrap(
            children: <Widget>[
              for (final PitchAccentPattern pattern
                  in PitchAccentPattern.values)
                HiyoriPitchAccentTag(pattern: pattern),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('平板'), findsOneWidget);
      expect(find.text('頭高'), findsOneWidget);
      expect(find.text('中高'), findsOneWidget);
      expect(find.text('尾高'), findsOneWidget);
    });

    testWidgets('shows the numeric pattern and English label on request', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        _harness(
          const HiyoriPitchAccentTag(
            pattern: PitchAccentPattern.odaka,
            accentPattern: 3,
            showMeaning: true,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('[3] 尾高 odaka, tinggi sampai akhir'), findsOneWidget);
    });

    testWidgets('uses the palette colour for the pattern', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        _harness(
          const HiyoriPitchAccentTag(pattern: PitchAccentPattern.nakadaka),
        ),
      );
      await tester.pumpAndSettle();
      final Text label = tester.widget<Text>(find.text('中高'));
      expect(label.style!.color, HiyoriPalette.study.pitchNakadaka);
    });
  });

  group('HiyoriSkeleton', () {
    testWidgets('shimmer advances while motion is allowed', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(_harness(const HiyoriSkeleton(width: 200)));
      await tester.pump();
      final double first = _gradientStart(tester);
      await tester.pump(const Duration(milliseconds: 300));
      final double second = _gradientStart(tester);
      expect(second, isNot(closeTo(first, 0.001)));
      expect(tester.hasRunningAnimations, isTrue);
    });

    testWidgets('renders a flat block when animations are disabled', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        _harness(const HiyoriSkeleton(width: 200), reduceMotion: true),
      );
      await tester.pump();
      final double first = _gradientStart(tester);
      await tester.pump(const Duration(milliseconds: 300));
      expect(_gradientStart(tester), first);
      expect(tester.hasRunningAnimations, isFalse);
    });

    testWidgets('the list placeholder reserves three card rows', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        _harness(const HiyoriSkeletonList(), reduceMotion: true),
      );
      await tester.pump();
      // Each row is a title plus two body lines.
      expect(find.byType(HiyoriSkeleton), findsNWidgets(3 * 3));
      expect(find.bySemanticsLabel('Memuat'), findsOneWidget);
    });
  });

  group('empty and error states', () {
    testWidgets('empty state offers its next step', (
      WidgetTester tester,
    ) async {
      int retries = 0;
      await tester.pumpWidget(
        _harness(
          HiyoriEmptyState(
            title: 'Belum ada kartu',
            message: 'Simpan kata pertamamu dari subtitle.',
            onAction: () => retries++,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Belum ada kartu'), findsOneWidget);
      expect(find.text('Simpan kata pertamamu dari subtitle.'), findsOneWidget);
      await tester.tap(find.text('Muat ulang'));
      expect(retries, 1);
    });

    testWidgets('error state clamps details and retries', (
      WidgetTester tester,
    ) async {
      int retries = 0;
      await tester.pumpWidget(
        _harness(
          HiyoriErrorState(
            message: 'Kamus offline tidak bisa dibuka.',
            details: 'PlatformException(dictionary, ' * 20,
            onRetry: () => retries++,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Terjadi kesalahan'), findsOneWidget);
      final Text details = tester.widget<Text>(
        find.text('PlatformException(dictionary, ' * 20),
      );
      expect(details.maxLines, 2);
      expect(details.overflow, TextOverflow.ellipsis);

      await tester.tap(find.text('Coba lagi'));
      expect(retries, 1);
    });

    testWidgets('error state hides retry when no handler is given', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        _harness(const HiyoriErrorState(message: 'Gagal')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Coba lagi'), findsNothing);
    });
  });

  group('HiyoriJapaneseText', () {
    testWidgets('uses the CJK line height and fallback chain', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        _harness(const HiyoriJapaneseText('今日はいい日和ですね。')),
      );
      await tester.pumpAndSettle();

      final Text text = tester.widget<Text>(
        find.text('今日はいい日和ですね。'),
      );
      expect(text.style!.height, HiyoriType.cjkHeight);
      expect(text.style!.fontFamilyFallback, contains('Noto Sans CJK JP'));
      expect(text.strutStyle!.forceStrutHeight, isTrue);
      expect(text.strutStyle!.height, HiyoriType.cjkHeight);

      // The painted box is the stylised line box, rounded down by layout.
      final RenderBox box = tester.renderObject(find.byType(Text).first);
      expect(
        box.size.height,
        greaterThanOrEqualTo(15 * HiyoriType.cjkHeight - 0.5),
      );
    });
  });

  group('interaction targets', () {
    testWidgets('themed buttons and icon buttons keep 48px targets', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        _harness(
          Column(
            children: <Widget>[
              FilledButton(onPressed: () {}, child: const Text('Simpan')),
              OutlinedButton(onPressed: () {}, child: const Text('Batal')),
              IconButton(onPressed: () {}, icon: const Icon(Icons.add)),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();

      for (final Finder finder in <Finder>[
        find.byType(FilledButton),
        find.byType(OutlinedButton),
        find.byType(IconButton),
      ]) {
        final Size size = tester.getSize(finder);
        expect(
          size.height,
          greaterThanOrEqualTo(48),
          reason: '$finder is shorter than the 48px target',
        );
      }
    });

    testWidgets('a missing token layer falls back instead of throwing', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: HiyoriSectionCard(title: 'Tanpa tema', child: const Text('x')),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Tanpa tema'), findsOneWidget);
    });
  });

  group('theme mode state', () {
    test('setThemeMode notifies once and ignores the current value', () {
      final AppState state = AppState();
      int notifications = 0;
      state.addListener(() => notifications++);

      expect(state.themeMode, HiyoriThemeMode.system);

      state.setThemeMode(HiyoriThemeMode.system);
      expect(notifications, 0);

      state.setThemeMode(HiyoriThemeMode.dark);
      expect(notifications, 1);
      expect(state.themeMode, HiyoriThemeMode.dark);
    });
  });

  group('pointer and keyboard reachability', () {
    testWidgets('hovering raises the card border, tab focuses it', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        _harness(
          HiyoriSectionCard(
            title: 'Sorot',
            onTap: () {},
            child: const Text('body'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      BorderSide borderOf() {
        final AnimatedContainer container = tester.widget<AnimatedContainer>(
          find.byType(AnimatedContainer).first,
        );
        return ((container.decoration! as BoxDecoration).border! as Border)
            .top;
      }

      expect(borderOf().color, HiyoriPalette.study.border);
      expect(borderOf().width, 1);

      // Hover highlights are only reported in the traditional highlight mode.
      final FocusHighlightStrategy previous =
          FocusManager.instance.highlightStrategy;
      FocusManager.instance.highlightStrategy =
          FocusHighlightStrategy.alwaysTraditional;
      addTearDown(() => FocusManager.instance.highlightStrategy = previous);

      final TestGesture mouse = await tester.createGesture(
        kind: PointerDeviceKind.mouse,
      );
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);
      await tester.pump();
      await mouse.moveTo(tester.getCenter(find.byType(HiyoriSectionCard)));
      await tester.pumpAndSettle();

      expect(borderOf().color, HiyoriPalette.study.borderStrong);
      expect(borderOf().width, 1);

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      expect(borderOf().color, HiyoriPalette.study.accent);
      expect(borderOf().width, 2);
    });

    testWidgets('keyboard activation invokes onTap', (
      WidgetTester tester,
    ) async {
      int taps = 0;
      await tester.pumpWidget(
        _harness(
          HiyoriSectionCard(
            title: 'Aksi',
            onTap: () => taps++,
            child: const Text('body'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(taps, 1);
    });
  });
}

double _gradientStart(WidgetTester tester) {
  final Container container = tester.widget<Container>(
    find
        .descendant(
          of: find.byType(HiyoriSkeleton).first,
          matching: find.byType(Container),
        )
        .first,
  );
  final LinearGradient gradient =
      (container.decoration! as BoxDecoration).gradient! as LinearGradient;
  final Alignment begin = gradient.begin as Alignment;
  return begin.x;
}
