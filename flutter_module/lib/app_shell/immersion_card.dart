part of '../app_shell.dart';

/// Collects active watch time and the subtitle lines that went by, between two saves.
class ImmersionMeter {
  int watchMs = 0;
  int _lines = 0;
  int _position = -1;
  int? _tickedAt;
  final Set<int> _seen = <int>{};

  /// Time counts only while the picture moves: not when paused, buffering or left standing.
  void tick(int positionMs, {required bool playing, int cue = -1, int? nowMs}) {
    final int now = nowMs ?? DateTime.now().millisecondsSinceEpoch;
    final int elapsed = (now - (_tickedAt ?? now)).clamp(0, 1000);
    final bool moved = positionMs != _position;
    _tickedAt = now;
    _position = positionMs;
    if (!playing || !moved) return;
    watchMs += elapsed;
    // A line heard again in the same sitting is still one line.
    if (cue >= 0 && _seen.add(cue)) _lines++;
  }

  void newTrack() => _seen.clear();

  (int, int) take() {
    final (int, int) amount = (watchMs, _lines);
    watchMs = 0;
    _lines = 0;
    return amount;
  }
}

/// The three things the study note counts, each shown on its own scale.
enum ImmersionMetric {
  watch('Menonton', 'waktu menonton'),
  lines('Dialog', 'dialog dibaca'),
  words('Kata', 'kata disimpan');

  const ImmersionMetric(this.label, this.unit);

  final String label;
  final String unit;

  String format(int value) {
    if (this != ImmersionMetric.watch) {
      return '$value'.replaceAllMapped(RegExp(r'\B(?=(\d{3})+$)'), (_) => '.');
    }
    final int minutes = value ~/ 60000;
    if (minutes == 0) return value == 0 ? '0 mnt' : '<1 mnt';
    if (minutes < 60) return '$minutes mnt';
    return minutes % 60 == 0
        ? '${minutes ~/ 60} jam'
        : '${minutes ~/ 60} j ${minutes % 60} mnt';
  }
}

@immutable
class ImmersionDay {
  const ImmersionDay({
    required this.date,
    this.watchMs = 0,
    this.lines = 0,
    this.words = 0,
  });

  factory ImmersionDay.fromMap(Map<Object?, Object?> map) => ImmersionDay(
    date: DateTime.tryParse(map['date']?.toString() ?? '') ?? DateTime(1970),
    watchMs: (map['watchMs'] as num?)?.toInt() ?? 0,
    lines: (map['lines'] as num?)?.toInt() ?? 0,
    words: (map['words'] as num?)?.toInt() ?? 0,
  );

  static const List<String> shortNames = <String>[
    'Sen', 'Sel', 'Rab', 'Kam', 'Jum', 'Sab', 'Min', //
  ];
  static const List<String> _names = <String>[
    'Senin', 'Selasa', 'Rabu', 'Kamis', 'Jumat', 'Sabtu', 'Minggu', //
  ];
  static const List<String> _months = <String>[
    'Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun', //
    'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des', //
  ];

  final DateTime date;
  final int watchMs;
  final int lines;
  final int words;

  int value(ImmersionMetric metric) => switch (metric) {
    ImmersionMetric.watch => watchMs,
    ImmersionMetric.lines => lines,
    ImmersionMetric.words => words,
  };

  String get shortDate => '${date.day} ${_months[date.month - 1]}';
  String get name => '${_names[date.weekday - 1]}, $shortDate';
}

/// Monday to Sunday.
@immutable
class ImmersionWeek {
  const ImmersionWeek(this.days);

  final List<ImmersionDay> days;

  /// The native side sends whole weeks, oldest day first; the newest week leads here.
  static List<ImmersionWeek> listFrom(Object? raw) {
    final List<ImmersionDay> days = _mapList(raw)
        .map(ImmersionDay.fromMap)
        .toList(growable: false);
    return <ImmersionWeek>[
      for (int end = days.length; end >= 7; end -= 7)
        ImmersionWeek(days.sublist(end - 7, end)),
    ];
  }

  int total(ImmersionMetric metric) =>
      days.fold(0, (int sum, ImmersionDay day) => sum + day.value(metric));

  bool get isEmpty =>
      ImmersionMetric.values.every((ImmersionMetric m) => total(m) == 0);

  String get label => '${days.first.shortDate} – ${days.last.shortDate}';
}

/// Columns of one measure. A tap selects a column; [_ChartTitle] names it and gives its value.
class ImmersionBars extends StatelessWidget {
  const ImmersionBars({
    super.key,
    required this.values,
    required this.labels,
    required this.names,
    required this.format,
    this.selected,
    this.onSelect,
    this.height = 120,
  });

  final List<int> values;
  final List<String> labels;

  /// Full names for screen readers.
  final List<String> names;
  final String Function(int value) format;
  final int? selected;

  /// Null draws a quiet preview without touch.
  final ValueChanged<int>? onSelect;
  final double height;

  @override
  Widget build(BuildContext context) {
    final HiyoriPalette palette = _paletteOf(context);
    final int top = values.fold(1, max);
    final TextStyle label = TextStyle(fontSize: 11.5, color: palette.textMuted);
    Widget column(int index) {
      final bool on = selected == null || selected == index;
      final double bar = values[index] == 0
          ? 0
          : max(3, height * values[index] / top);
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          SizedBox(
            height: height,
            child: Align(
              alignment: Alignment.bottomCenter,
              child: AnimatedContainer(
                duration: MediaQuery.maybeDisableAnimationsOf(context) == true
                    ? Duration.zero
                    : HiyoriMotion.state,
                curve: Curves.easeOut,
                height: bar,
                width: onSelect == null ? 14 : 22,
                decoration: BoxDecoration(
                  color: on
                      ? palette.accent
                      : palette.accent.withValues(alpha: 0.6),
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(4),
                  ),
                ),
              ),
            ),
          ),
          Container(height: 1, color: palette.borderStrong),
          const SizedBox(height: 4),
          Text(
            labels[index],
            maxLines: 1,
            softWrap: false,
            overflow: TextOverflow.visible,
            style: selected == index
                ? label.copyWith(
                    color: palette.textPrimary,
                    fontWeight: FontWeight.w700,
                  )
                : label,
          ),
        ],
      );
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: <Widget>[
        for (int index = 0; index < values.length; index++)
          Expanded(
            child: onSelect == null
                ? column(index)
                : Semantics(
                    button: true,
                    selected: selected == index,
                    label: '${names[index]}, ${format(values[index])}',
                    excludeSemantics: true,
                    child: GestureDetector(
                      key: ValueKey<String>('bar-${names[index]}'),
                      behavior: HitTestBehavior.opaque,
                      onTap: () => onSelect!(index),
                      child: column(index),
                    ),
                  ),
          ),
      ],
    );
  }
}

/// This week at a glance on the Library page; a tap opens the charts.
class ImmersionNote extends StatelessWidget {
  const ImmersionNote({super.key, required this.weeks});

  final List<ImmersionWeek> weeks;

  @override
  Widget build(BuildContext context) {
    if (weeks.every((ImmersionWeek week) => week.isEmpty)) {
      return const SizedBox.shrink();
    }
    final HiyoriPalette palette = _paletteOf(context);
    final ImmersionWeek week = weeks.first;
    return Padding(
      padding: const EdgeInsets.only(bottom: HiyoriSpace.md),
      child: Material(
        color: palette.surface,
        shape: RoundedRectangleBorder(
          borderRadius: HiyoriRadius.cardAll,
          side: BorderSide(color: palette.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: const Key('immersion-note'),
          onTap: () => showModalBottomSheet<void>(
            context: context,
            isScrollControlled: true,
            showDragHandle: true,
            useSafeArea: true,
            builder: (_) => ImmersionCharts(weeks: weeks),
          ),
          child: Padding(
            padding: const EdgeInsets.all(HiyoriSpace.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        'Minggu ini',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: palette.textPrimary,
                        ),
                      ),
                    ),
                    Icon(
                      Icons.chevron_right_rounded,
                      semanticLabel: 'Buka grafik',
                      color: palette.textMuted,
                    ),
                  ],
                ),
                const SizedBox(height: HiyoriSpace.xs),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    for (final ImmersionMetric metric in ImmersionMetric.values)
                      Expanded(
                        flex: metric == ImmersionMetric.watch ? 4 : 3,
                        child: _Figure(
                          value: metric.format(week.total(metric)),
                          label: metric.unit,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: HiyoriSpace.md),
                ExcludeSemantics(
                  child: ImmersionBars(
                    height: 36,
                    values: <int>[for (final d in week.days) d.watchMs],
                    labels: ImmersionDay.shortNames,
                    names: ImmersionDay.shortNames,
                    format: ImmersionMetric.watch.format,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Figure extends StatelessWidget {
  const _Figure({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final HiyoriPalette palette = _paletteOf(context);
    return Padding(
      padding: const EdgeInsets.only(right: HiyoriSpace.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w700,
                color: palette.textPrimary,
              ),
            ),
          ),
          Text(label, style: TextStyle(fontSize: 12, color: palette.textMuted)),
        ],
      ),
    );
  }
}

/// What a chart shows on the left, the value of the chosen column on the right.
class _ChartTitle extends StatelessWidget {
  const _ChartTitle({required this.title, required this.value});

  final String title;
  final String value;

  @override
  Widget build(BuildContext context) {
    final TextStyle style = TextStyle(
      fontSize: 15,
      color: _paletteOf(context).textPrimary,
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: HiyoriSpace.md),
      child: Row(
        children: <Widget>[
          Expanded(child: Text(title, style: style)),
          Text(value, style: style.copyWith(fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }
}

/// One measure at a time: the chosen week by day, and eight weeks to choose from.
class ImmersionCharts extends StatefulWidget {
  const ImmersionCharts({super.key, required this.weeks});

  final List<ImmersionWeek> weeks;

  @override
  State<ImmersionCharts> createState() => _ImmersionChartsState();
}

class _ImmersionChartsState extends State<ImmersionCharts> {
  ImmersionMetric _metric = ImmersionMetric.watch;

  /// Weeks back from this one.
  int _week = 0;
  late int _day = DateTime.now().weekday - 1;

  @override
  Widget build(BuildContext context) {
    final HiyoriPalette palette = _paletteOf(context);
    final List<ImmersionWeek> weeks = widget.weeks;
    final ImmersionWeek week = weeks[_week];
    final int total = week.total(_metric);
    final int active = week.days
        .where((ImmersionDay day) => day.value(_metric) > 0)
        .length;
    final int? change = _week + 1 < weeks.length
        ? total - weeks[_week + 1].total(_metric)
        : null;
    final List<ImmersionWeek> oldestFirst = weeks.reversed.toList();
    return ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.fromLTRB(
        HiyoriSpace.lg,
        0,
        HiyoriSpace.lg,
        HiyoriSpace.xl,
      ),
      children: <Widget>[
        SegmentedButton<ImmersionMetric>(
          segments: <ButtonSegment<ImmersionMetric>>[
            for (final ImmersionMetric metric in ImmersionMetric.values)
              ButtonSegment<ImmersionMetric>(
                value: metric,
                label: Text(metric.label),
              ),
          ],
          selected: <ImmersionMetric>{_metric},
          showSelectedIcon: false,
          onSelectionChanged: (Set<ImmersionMetric> choice) =>
              setState(() => _metric = choice.first),
        ),
        const SizedBox(height: HiyoriSpace.lg),
        Text(
          _week == 0 ? 'Minggu ini' : week.label,
          style: TextStyle(color: palette.textMuted),
        ),
        Text(
          _metric.format(total),
          key: const Key('immersion-total'),
          style: TextStyle(
            fontSize: 48,
            height: 1.15,
            fontWeight: FontWeight.w700,
            color: palette.textPrimary,
          ),
        ),
        Text(
          <String>[
            _metric.unit,
            if (change != null)
              change == 0
                  ? 'sama dengan minggu sebelumnya'
                  : '${_metric.format(change.abs())} ${change > 0 ? 'lebih banyak' : 'lebih sedikit'} dari minggu sebelumnya',
          ].join(' · '),
          key: const Key('immersion-change'),
          style: TextStyle(color: palette.textSecondary),
        ),
        const SizedBox(height: HiyoriSpace.lg),
        _ChartTitle(
          title: week.days[_day].name,
          value: _metric.format(week.days[_day].value(_metric)),
        ),
        ImmersionBars(
          values: <int>[for (final d in week.days) d.value(_metric)],
          labels: ImmersionDay.shortNames,
          names: <String>[for (final d in week.days) d.name],
          format: _metric.format,
          selected: _day,
          onSelect: (int day) => setState(() => _day = day),
        ),
        const SizedBox(height: HiyoriSpace.md),
        Row(
          children: <Widget>[
            Expanded(
              child: _Figure(value: '$active dari 7', label: 'hari aktif'),
            ),
            Expanded(
              child: _Figure(
                value: _metric.format(
                  active == 0 ? 0 : (total / active).round(),
                ),
                label: 'rata-rata per hari aktif',
              ),
            ),
          ],
        ),
        const SizedBox(height: HiyoriSpace.lg),
        _ChartTitle(title: '8 minggu terakhir', value: _metric.format(total)),
        ImmersionBars(
          height: 90,
          values: <int>[for (final w in oldestFirst) w.total(_metric)],
          labels: <String>[
            for (final w in oldestFirst)
              '${w.days.first.date.day}/${w.days.first.date.month}',
          ],
          names: <String>[for (final w in oldestFirst) w.label],
          format: _metric.format,
          selected: weeks.length - 1 - _week,
          onSelect: (int index) => setState(() {
            _week = weeks.length - 1 - index;
          }),
        ),
        const SizedBox(height: HiyoriSpace.xs),
        Text(
          'Ketuk batang minggu untuk melihat rincian hariannya.',
          style: TextStyle(fontSize: 12, color: palette.textMuted),
        ),
      ],
    );
  }
}
