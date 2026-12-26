part of '../app_shell.dart';

String kanaToRomaji(String kana) {
  const String hiragana =
      'きゃきゅきょしゃしゅしょちゃちゅちょにゃにゅにょひゃひゅひょ'
      'みゃみゅみょりゃりゅりょぎゃぎゅぎょじゃじゅじょびゃびゅびょ'
      'ぴゃぴゅぴょ';
  const List<String> digraphRomaji = [
    'kya',
    'kyu',
    'kyo',
    'sha',
    'shu',
    'sho',
    'cha',
    'chu',
    'cho',
    'nya',
    'nyu',
    'nyo',
    'hya',
    'hyu',
    'hyo',
    'mya',
    'myu',
    'myo',
    'rya',
    'ryu',
    'ryo',
    'gya',
    'gyu',
    'gyo',
    'ja',
    'ju',
    'jo',
    'bya',
    'byu',
    'byo',
    'pya',
    'pyu',
    'pyo',
  ];
  const Map<String, String> table = {
    'あ': 'a',
    'い': 'i',
    'う': 'u',
    'え': 'e',
    'お': 'o',
    'か': 'ka',
    'き': 'ki',
    'く': 'ku',
    'け': 'ke',
    'こ': 'ko',
    'さ': 'sa',
    'し': 'shi',
    'す': 'su',
    'せ': 'se',
    'そ': 'so',
    'た': 'ta',
    'ち': 'chi',
    'つ': 'tsu',
    'て': 'te',
    'と': 'to',
    'な': 'na',
    'に': 'ni',
    'ぬ': 'nu',
    'ね': 'ne',
    'の': 'no',
    'は': 'ha',
    'ひ': 'hi',
    'ふ': 'fu',
    'へ': 'he',
    'ほ': 'ho',
    'ま': 'ma',
    'み': 'mi',
    'む': 'mu',
    'め': 'me',
    'も': 'mo',
    'や': 'ya',
    'ゆ': 'yu',
    'よ': 'yo',
    'ら': 'ra',
    'り': 'ri',
    'る': 'ru',
    'れ': 're',
    'ろ': 'ro',
    'わ': 'wa',
    'を': 'o',
    'ん': 'n',
    'が': 'ga',
    'ぎ': 'gi',
    'ぐ': 'gu',
    'げ': 'ge',
    'ご': 'go',
    'ざ': 'za',
    'じ': 'ji',
    'ず': 'zu',
    'ぜ': 'ze',
    'ぞ': 'zo',
    'だ': 'da',
    'ぢ': 'ji',
    'づ': 'zu',
    'で': 'de',
    'ど': 'do',
    'ば': 'ba',
    'び': 'bi',
    'ぶ': 'bu',
    'べ': 'be',
    'ぼ': 'bo',
    'ぱ': 'pa',
    'ぴ': 'pi',
    'ぷ': 'pu',
    'ぺ': 'pe',
    'ぽ': 'po',
    'ぁ': 'a',
    'ぃ': 'i',
    'ぅ': 'u',
    'ぇ': 'e',
    'ぉ': 'o',
    'ゃ': 'ya',
    'ゅ': 'yu',
    'ょ': 'yo',
    'ー': '',
  };
  String katakanaToHiragana(String value) {
    final buffer = StringBuffer();
    for (final rune in value.runes) {
      if (rune >= 0x30A1 && rune <= 0x30F6) {
        buffer.writeCharCode(rune - 0x60);
      } else {
        buffer.writeCharCode(rune);
      }
    }
    return buffer.toString();
  }

  final String normalized = katakanaToHiragana(kana);
  final buffer = StringBuffer();
  var index = 0;
  var doubleNext = false;
  var previousVowel = '';
  while (index < normalized.length) {
    final String pair = index + 1 < normalized.length
        ? normalized.substring(index, index + 2)
        : '';
    final int pairIndex = pair.isEmpty ? -1 : hiragana.indexOf(pair);
    String piece = '';
    var consumed = 1;
    if (pairIndex >= 0 && pairIndex.isEven) {
      piece = digraphRomaji[pairIndex ~/ 2];
      consumed = 2;
    } else {
      final String char = normalized[index];
      if (char == 'っ') {
        doubleNext = true;
        index++;
        continue;
      }
      piece = char == 'ー' ? previousVowel : table[char] ?? char;
    }
    if (doubleNext && piece.isNotEmpty) {
      final String first = piece[0];
      if ('aiueoyn'.contains(first)) {
        buffer.write("n'");
      } else {
        buffer.write(first);
      }
      doubleNext = false;
    }
    previousVowel =
        piece.isNotEmpty && 'aiueo'.contains(piece[piece.length - 1])
        ? piece[piece.length - 1]
        : '';
    buffer.write(piece);
    index += consumed;
  }
  return buffer.toString();
}

enum TranscriptReadingMode { furigana, kana, romaji }

/// Synchronized, auto-scrolling transcript under the portrait video viewport.
/// Index-based navigation stays accurate as readings and translations change row heights.
class PortraitTranscriptFeed extends StatefulWidget {
  const PortraitTranscriptFeed({
    super.key,
    required this.state,
    required this.onSeek,
  });

  final AppState state;
  final ValueChanged<int> onSeek;

  @override
  State<PortraitTranscriptFeed> createState() => _PortraitTranscriptFeedState();
}

class _PortraitTranscriptFeedState extends State<PortraitTranscriptFeed> {
  final _items = ItemScrollController();
  final _positions = ItemPositionsListener.create();
  TranscriptReadingMode _readingMode = TranscriptReadingMode.furigana;
  int _revision = 0;

  /// The reader dragged the list away; stop pulling it back to the active line.
  bool _paused = false;

  @override
  void initState() {
    super.initState();
    widget.state.activeCueNotifier.addListener(_follow);
  }

  @override
  void didUpdateWidget(PortraitTranscriptFeed oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.state != widget.state) {
      oldWidget.state.activeCueNotifier.removeListener(_follow);
      widget.state.activeCueNotifier.addListener(_follow);
      _follow();
    }
    final state = widget.state;
    final cue = state.sheetOpen ? state.lookupCue : null;
    final opened = _sheetExtent == 0 && state.sheetExtent > 0;
    if (cue != null && (opened || !identical(cue, _sheetCue))) _reveal(cue);
    _sheetCue = cue;
    _sheetExtent = state.sheetExtent;
  }

  SubtitleCue? _sheetCue;
  double _sheetExtent = 0;

  /// Keeps the line the word sheet talks about above the sheet.
  void _reveal(SubtitleCue cue) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final box = context.mounted ? context.findRenderObject() : null;
      final index = widget.state.cues.indexOf(cue);
      if (box is! RenderBox || !_items.isAttached || index < 0) return;
      final free =
          MediaQuery.sizeOf(context).height -
          widget.state.sheetExtent -
          box.localToGlobal(Offset.zero).dy;
      final covered = _positions.itemPositions.value.any(
        (item) =>
            item.index == index &&
            item.itemTrailingEdge * box.size.height > free - 48,
      );
      if (covered) _items.jumpTo(index: index);
    });
  }

  @override
  void dispose() {
    widget.state.activeCueNotifier.removeListener(_follow);
    super.dispose();
  }

  /// The active line, or the last one spoken when playback sits in a gap.
  int get _current {
    final state = widget.state;
    final active = state.activeCueNotifier.value;
    if (active >= 0) return active;
    final time = state.positionNotifier.value - state.subtitleOffsetMs;
    return state.cues
        .lastIndexWhere((cue) => cue.startMs <= time)
        .clamp(0, state.cues.length - 1);
  }

  bool _isVisible(int index) => _positions.itemPositions.value.any(
    (item) =>
        item.index == index &&
        item.itemLeadingEdge < 1 &&
        item.itemTrailingEdge > 0,
  );

  bool _onUserScroll(UserScrollNotification scroll) {
    final paused =
        scroll.direction != ScrollDirection.idle || !_isVisible(_current);
    if (paused != _paused) setState(() => _paused = paused);
    return false;
  }

  void _resume() {
    setState(() => _paused = false);
    _follow();
  }

  void _follow() {
    if (_paused || widget.state.cues.isEmpty) return;
    final target = _current;
    final revision = ++_revision;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          revision != _revision ||
          !_items.isAttached ||
          target >= widget.state.cues.length) {
        return;
      }
      final alignment = target == 0 ? 0.0 : 0.26;
      if (!_isVisible(target) || MediaQuery.maybeDisableAnimationsOf(context) == true) {
        _items.jumpTo(index: target, alignment: alignment);
      } else {
        unawaited(
          _items.scrollTo(
            index: target,
            alignment: alignment,
            duration: const Duration(milliseconds: 140),
            curve: Curves.easeOut,
          ),
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    if (state.cues.isEmpty) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Belum ada subtitle', style: TextStyle(color: _paletteOf(context).textMuted)),
              const SizedBox(height: 12),
              FilledButton.icon(
                key: const Key('portrait-online-subtitles'),
                icon: const Icon(Icons.search_rounded),
                label: const Text('Cari subtitle online'),
                onPressed: state.showSubtitleSearchSheet,
              ),
              TextButton.icon(
                icon: const Icon(Icons.folder_open_rounded),
                label: const Text('Impor lokal'),
                onPressed: state.openSubtitle,
              ),
            ],
          ),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 8, 4),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  state.translating
                      ? 'Menerjemahkan ${state.cueTranslations.length}/${state.cues.length}'
                      : 'Transcript · ${state.cues.length} baris',
                  key: const Key('transcript-status'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: _paletteOf(context).textMuted,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.2,
                  ),
                ),
              ),
              if (state.translating)
                IconButton(
                  key: const Key('translate-stop'),
                  tooltip: 'Hentikan terjemahan',
                  constraints: const BoxConstraints.tightFor(width: 40, height: 36),
                  padding: EdgeInsets.zero,
                  style: const ButtonStyle(tapTargetSize: MaterialTapTargetSize.shrinkWrap, minimumSize: WidgetStatePropertyAll(Size(40, 36))),
                  icon: const Icon(Icons.stop_circle_outlined, size: 20),
                  onPressed: () => setState(state.stopTranslation),
                )
              else if (state.cueTranslations.length < state.cues.length)
                IconButton(
                  key: const Key('translate-all'),
                  tooltip: 'Terjemahkan semua baris',
                  constraints: const BoxConstraints.tightFor(width: 40, height: 36),
                  padding: EdgeInsets.zero,
                  style: const ButtonStyle(tapTargetSize: MaterialTapTargetSize.shrinkWrap, minimumSize: WidgetStatePropertyAll(Size(40, 36))),
                  icon: const Icon(Icons.g_translate, size: 20),
                  onPressed: state.translateSubtitles,
                ),
              TextButton.icon(
                key: const Key('transcript-reading-mode'),
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  minimumSize: const Size(0, 36),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                onPressed: () {
                  setState(() {
                    _readingMode =
                        TranscriptReadingMode.values[(TranscriptReadingMode
                                    .values
                                    .indexOf(_readingMode) +
                                1) %
                            TranscriptReadingMode.values.length];
                  });
                },
                icon: const Icon(Icons.translate, size: 16),
                label: Text(switch (_readingMode) {
                  TranscriptReadingMode.furigana => 'Furigana + Romaji',
                  TranscriptReadingMode.kana => 'Kana',
                  TranscriptReadingMode.romaji => 'Romaji',
                }),
              ),
            ],
          ),
        ),
        Expanded(
          child: Stack(children: [NotificationListener<UserScrollNotification>(
            onNotification: _onUserScroll,
            child: ScrollablePositionedList.builder(
            key: const Key('portrait-transcript-list'),
            itemScrollController: _items,
            itemPositionsListener: _positions,
            initialScrollIndex: state.activeCueNotifier.value.clamp(
              0,
              state.cues.length - 1,
            ),
            initialAlignment: state.activeCueNotifier.value > 0 ? 0.26 : 0,
            padding: EdgeInsets.fromLTRB(8, 0, 8, state.sheetOpen ? 24 + state.sheetExtent : 24),
            itemCount: state.cues.length,
            itemBuilder: (context, index) {
              final cue = state.cues[index];
              return _TranscriptRow(
                key: ValueKey(cue),
                state: state,
                cue: cue,
                index: index,
                readingMode: _readingMode,
                onSeek: () {
                  widget.onSeek(
                    (cue.startMs + state.subtitleOffsetMs).clamp(0, 1 << 53),
                  );
                  _resume();
                },
              );
            },
          ),
          ),
          if (_paused)
            Positioned(
              left: 0,
              right: 0,
              bottom: 8,
              child: Center(
                child: FilledButton.icon(
                  key: const Key('transcript-follow'),
                  onPressed: _resume,
                  icon: const Icon(Icons.my_location, size: 18),
                  label: const Text('Ke subtitle saat ini'),
                ),
              ),
            ),
          ]),
        ),
      ],
    );
  }
}

class _TranscriptRow extends StatelessWidget {
  const _TranscriptRow({
    super.key,
    required this.state,
    required this.cue,
    required this.index,
    required this.readingMode,
    required this.onSeek,
  });

  final AppState state;
  final SubtitleCue cue;
  final int index;
  final TranscriptReadingMode readingMode;
  final VoidCallback onSeek;

  @override
  Widget build(BuildContext context) {
    final palette = _paletteOf(context);
    return ValueListenableBuilder<int>(
      valueListenable: state.activeCueNotifier,
      builder: (context, activeIndex, _) {
        final isActive = activeIndex == index;
        final translation = state.translationForCue(index);
        return AnimatedContainer(
          key: Key('transcript-row-$index'),
          duration: const Duration(milliseconds: 160),
          margin: const EdgeInsets.symmetric(vertical: 3),
          decoration: BoxDecoration(
            color: isActive ? palette.accentSoft : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isActive
                  ? palette.accent.withValues(alpha: 0.55)
                  : Colors.transparent,
            ),
          ),
          padding: const EdgeInsets.fromLTRB(8, 8, 10, 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              InkWell(
                key: Key('transcript-time-$index'),
                onTap: onSeek,
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: isActive
                        ? palette.accent.withValues(alpha: 0.18)
                        : palette.textPrimary.withValues(alpha: 0.06),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    formatTime(cue.startMs),
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: isActive ? palette.accent : palette.textMuted,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _TranscriptTokenLine(
                      state: state,
                      cue: cue,
                      readingMode: readingMode,
                      active: isActive,
                    ),
                    if (isActive &&
                        (translation == null || translation.isEmpty))
                      TextButton.icon(
                        key: Key('translate-cue-$index'),
                        style: TextButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          padding: EdgeInsets.zero,
                        ),
                        onPressed: state.aiLoading
                            ? null
                            : () async {
                                await state.explainSentence(sentence: cue.text);
                                if (state.aiError != null) {
                                  state.showNotice(state.aiError!);
                                }
                              },
                        icon: const Icon(Icons.translate, size: 15),
                        label: Text(
                          state.aiLoading ? 'Menerjemahkan…' : 'Terjemahkan',
                        ),
                      ),
                    if (translation != null && translation.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      TranslationText(
                        key: Key('transcript-translation-$index'),
                        state: state,
                        cueIndex: index,
                        text: translation,
                        style: TextStyle(
                          color: palette.textSecondary,
                          fontSize: 14,
                          height: 1.35,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _TranscriptTokenLine extends StatefulWidget {
  const _TranscriptTokenLine({
    required this.state,
    required this.cue,
    required this.readingMode,
    required this.active,
  });

  final AppState state;
  final SubtitleCue cue;
  final TranscriptReadingMode readingMode;
  final bool active;

  @override
  State<_TranscriptTokenLine> createState() => _TranscriptTokenLineState();
}

class _TranscriptTokenLineState extends State<_TranscriptTokenLine> {
  late Future<List<WordToken>> tokens = widget.state.tokenize(widget.cue.text);

  @override
  void didUpdateWidget(_TranscriptTokenLine oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.cue.text != widget.cue.text ||
        oldWidget.state.language != widget.state.language) {
      tokens = widget.state.tokenize(widget.cue.text);
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<WordToken>>(
      future: tokens,
      builder: (context, snapshot) {
        final items = snapshot.data;
        if (items == null || items.isEmpty) {
          return Text(
            widget.cue.text,
            style: const TextStyle(fontSize: 17, height: 1.4),
          );
        }
        return Wrap(
          spacing: 4,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.end,
          children: [
            for (final token in items)
              _ReadingWord(
                token: token,
                mode: widget.readingMode,
                state: widget.state,
                active: widget.active,
                cue: widget.cue,
              ),
          ],
        );
      },
    );
  }
}

class _ReadingWord extends StatelessWidget {
  const _ReadingWord({
    required this.token,
    required this.mode,
    required this.state,
    required this.active,
    required this.cue,
  });
  final WordToken token;
  final TranscriptReadingMode mode;
  final AppState state;
  final bool active;
  final SubtitleCue cue;

  @override
  Widget build(BuildContext context) {
    final palette = _paletteOf(context);
    final size = 18 * state.readerFontScale;
    final reading = token.reading;
    final selected =
        state.lookupCue == cue &&
        state.selectedToken?.startOffset == token.startOffset;
    final color = !active
        ? palette.textPrimary
        : switch (token.partOfSpeech) {
            'noun' => palette.accent,
            'verb' => palette.accentWarm,
            'i-adj' || 'na-adj' => palette.pitchOdaka,
            'particle' => palette.brightness == Brightness.dark
                ? const Color(0xFF92C9FF)
                : const Color(0xFF1F5A94),
            _ => palette.textPrimary,
          };
    final kana = RegExp(r'[ぁ-ヿ]').hasMatch(reading);
    // The particles は and へ are written ha/he but read wa/e.
    final romaji = !kana
        ? ''
        : token.partOfSpeech == 'particle' && reading.endsWith('は')
        ? '${kanaToRomaji(reading.substring(0, reading.length - 1))}wa'
        : token.partOfSpeech == 'particle' && reading == 'へ'
        ? 'e'
        : kanaToRomaji(reading);
    final combined = mode == TranscriptReadingMode.furigana;
    // The empty line stays, so words around a known one do not jump.
    final hidden = combined && state.hideKnownReadings && state.isKnown(token);
    final runs = combined && token.ruby.isNotEmpty
        ? token.ruby
        : [
            RubyRun(
              text: token.surface,
              reading: mode == TranscriptReadingMode.kana && kana
                  ? reading
                  : '',
            ),
          ];
    return InkWell(
      onTap: () => state.lookup(token, cue: cue),
      borderRadius: BorderRadius.circular(5),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: selected ? palette.accent.withValues(alpha: 0.19) : Colors.transparent,
          borderRadius: BorderRadius.circular(5),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final run in runs)
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if ((combined && state.furiganaVisible) ||
                            mode == TranscriptReadingMode.kana)
                          Text(
                            hidden ? '' : run.reading,
                            style: TextStyle(
                              color: active ? color : palette.textMuted,
                              fontSize: size * state.rubyScale,
                              height: 1.15,
                            ),
                          ),
                        Text(
                          run.text,
                          style: TextStyle(
                            fontSize: size,
                            height: 1.32,
                            fontWeight: FontWeight.w600,
                            color: color,
                          ),
                        ),
                      ],
                    ),
                ],
              ),
              if (mode != TranscriptReadingMode.kana)
                Text(
                  hidden ? '' : romaji,
                  style: TextStyle(
                    color: palette.textMuted,
                    fontSize: size * 0.64,
                    height: 1.3,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class SubtitleTokens extends StatefulWidget {
  const SubtitleTokens({
    super.key,
    required this.state,
    required this.cue,
    required this.pausePlayer,
  });

  final AppState state;
  final SubtitleCue cue;
  final Future<void> Function() pausePlayer;

  @override
  State<SubtitleTokens> createState() => _SubtitleTokensState();
}

class _SubtitleTokensState extends State<SubtitleTokens> {
  late Future<List<WordToken>> tokens = widget.state.tokenize(widget.cue.text);

  @override
  void didUpdateWidget(SubtitleTokens oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.cue.text != widget.cue.text ||
        oldWidget.state.language != widget.state.language) {
      tokens = widget.state.tokenize(widget.cue.text);
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<WordToken>>(
      future: tokens,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Text(
            widget.cue.text,
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
          );
        }
        final items = snapshot.data ?? const <WordToken>[];
        if (items.isEmpty) {
          return const SizedBox(
            height: 44,
            child: HiyoriSkeleton(width: 320, height: 22),
          );
        }
        return TokenizedCueText(
          tokens: items
              .map((token) => token.toCueToken())
              .toList(growable: false),
          size: 22 * widget.state.readerFontScale,
          rubyScale: widget.state.rubyScale,
          showFurigana: widget.state.furiganaVisible,
          selectedIndex: widget.state.selectedToken?.startOffset,
          onTap: (token) async {
            if (widget.state.pauseOnLookup) await widget.pausePlayer();
            await widget.state.lookup(
              WordToken(
                surface: token.surface,
                reading: token.reading,
                baseForm: token.baseForm,
                partOfSpeech: token.partOfSpeech,
                startOffset: token.startOffset,
                endOffset: token.endOffset,
                pitchAccent: token.pitchAccent,
                ruby: token.ruby,
              ),
            );
          },
        );
      },
    );
  }
}

class CueTools extends StatefulWidget {
  const CueTools({super.key, required this.state});

  final AppState state;

  @override
  State<CueTools> createState() => _CueToolsState();
}

class _CueToolsState extends State<CueTools> {
  final searchController = TextEditingController();
  final scrollController = ScrollController();

  @override
  void dispose() {
    searchController.dispose();
    scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final query = searchController.text.trim().toLowerCase();
    final AppState state = widget.state;
    // Materialise the filtered indices once. `where` + `elementAt` on a lazy
    // iterable costs O(n) per row, which makes a 2 000-cue track quadratic.
    final List<int> visible = <int>[];
    for (var i = 0; i < state.cues.length; i++) {
      if (query.isEmpty || state.cues[i].text.toLowerCase().contains(query)) {
        visible.add(i);
      }
    }
    return SectionCard(
      title: 'Transcript · ${state.cues.length} cues',
      child: Column(
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                'Offset ${state.subtitleOffsetMs >= 0 ? '+' : ''}${state.subtitleOffsetMs}ms',
              ),
              OutlinedButton(
                key: const Key('offset-minus-50'),
                onPressed: () => state.nudgeSubtitleOffset(-50),
                child: const Text('-50ms'),
              ),
              OutlinedButton(
                key: const Key('offset-plus-50'),
                onPressed: () => state.nudgeSubtitleOffset(50),
                child: const Text('+50ms'),
              ),
              OutlinedButton(
                onPressed: () => state.adjustOffset(-250),
                child: const Text('-250ms'),
              ),
              OutlinedButton(
                onPressed: () => state.adjustOffset(250),
                child: const Text('+250ms'),
              ),
            ],
          ),
          const SizedBox(height: 10),
          TextField(
            controller: searchController,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.search),
              hintText: 'Cari dialog dalam transkrip',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 8),
          if (visible.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: HiyoriSpace.md),
              child: Text(
                state.cues.isEmpty
                    ? 'Belum ada subtitle dimuat. Buka berkas .srt, .vtt, atau .ass dari pemutar.'
                    : 'Tidak ada baris yang cocok dengan “$query”.',
                style: TextStyle(
                  color: HiyoriTokens.of(context).palette.textMuted,
                ),
              ),
            )
          else
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 360),
              child: AnimatedPadding(
                duration: const Duration(milliseconds: 240),
                curve: Curves.easeOut,
                padding: EdgeInsets.only(bottom: state.sheetExtent),
                child: ListView.builder(
                  controller: scrollController,
                  shrinkWrap: true,
                  itemCount: visible.length,
                  itemBuilder: (context, visibleIndex) {
                    final index = visible[visibleIndex];
                    final cue = state.cues[index];
                    return ValueListenableBuilder<int>(
                      valueListenable: state.activeCueNotifier,
                      builder: (context, activeIndex, _) {
                        return ListTile(
                          dense: true,
                          selected: activeIndex == index,
                          leading: Text(formatTime(cue.startMs)),
                          title: Text(cue.text),
                          trailing: const Icon(Icons.play_arrow, size: 18),
                          onTap: () => state.seekToCue(cue),
                        );
                      },
                    );
                  },
                ),
              ),
            ),
        ],
      ),
    );
  }
}
