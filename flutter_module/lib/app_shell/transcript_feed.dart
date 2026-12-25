part of '../app_shell.dart';

String kanaToRomaji(String kana) {
  const String hiragana =
      'きゃきゅきょしゃしゅしょちゃちゅちょにゃにゅにょひゃひゅひょ'
      'みゃみゅみょりゃりゅりょぎゃぎゅぎょじゃじゅじょびゃびゅびょ'
      'ぴゃぴゅぴょ';
  const List<String> digraphRomaji = [
    'kya', 'kyu', 'kyo', 'sha', 'shu', 'sho', 'cha', 'chu', 'cho',
    'nya', 'nyu', 'nyo', 'hya', 'hyu', 'hyo', 'mya', 'myu', 'myo',
    'rya', 'ryu', 'ryo', 'gya', 'gyu', 'gyo', 'ja', 'ju', 'jo',
    'bya', 'byu', 'byo', 'pya', 'pyu', 'pyo',
  ];
  const Map<String, String> table = {
    'あ': 'a', 'い': 'i', 'う': 'u', 'え': 'e', 'お': 'o',
    'か': 'ka', 'き': 'ki', 'く': 'ku', 'け': 'ke', 'こ': 'ko',
    'さ': 'sa', 'し': 'shi', 'す': 'su', 'せ': 'se', 'そ': 'so',
    'た': 'ta', 'ち': 'chi', 'つ': 'tsu', 'て': 'te', 'と': 'to',
    'な': 'na', 'に': 'ni', 'ぬ': 'nu', 'ね': 'ne', 'の': 'no',
    'は': 'ha', 'ひ': 'hi', 'ふ': 'fu', 'へ': 'he', 'ほ': 'ho',
    'ま': 'ma', 'み': 'mi', 'む': 'mu', 'め': 'me', 'も': 'mo',
    'や': 'ya', 'ゆ': 'yu', 'よ': 'yo',
    'ら': 'ra', 'り': 'ri', 'る': 'ru', 'れ': 're', 'ろ': 'ro',
    'わ': 'wa', 'を': 'o', 'ん': 'n',
    'が': 'ga', 'ぎ': 'gi', 'ぐ': 'gu', 'げ': 'ge', 'ご': 'go',
    'ざ': 'za', 'じ': 'ji', 'ず': 'zu', 'ぜ': 'ze', 'ぞ': 'zo',
    'だ': 'da', 'ぢ': 'ji', 'づ': 'zu', 'で': 'de', 'ど': 'do',
    'ば': 'ba', 'び': 'bi', 'ぶ': 'bu', 'べ': 'be', 'ぼ': 'bo',
    'ぱ': 'pa', 'ぴ': 'pi', 'ぷ': 'pu', 'ぺ': 'pe', 'ぽ': 'po',
    'ぁ': 'a', 'ぃ': 'i', 'ぅ': 'u', 'ぇ': 'e', 'ぉ': 'o',
    'ゃ': 'ya', 'ゅ': 'yu', 'ょ': 'yo', 'ー': '',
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
      piece = table[char] ?? char;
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
    buffer.write(piece);
    index += consumed;
  }
  return buffer.toString();
}

enum TranscriptReadingMode { furigana, kana, romaji }

/// Synchronized, auto-scrolling transcript under the portrait video viewport.
/// Rows are built lazily by `ListView.builder` so 2 000+ cue files stay smooth.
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
  final ScrollController _scrollController = ScrollController();
  final Map<int, GlobalKey> _rowKeys = <int, GlobalKey>{};
  TranscriptReadingMode _readingMode = TranscriptReadingMode.furigana;
  int _lastActiveIndex = -2;

  @override
  void initState() {
    super.initState();
    _lastActiveIndex = widget.state.activeCueNotifier.value;
    widget.state.activeCueNotifier.addListener(_onActiveCueChanged);
  }

  @override
  void dispose() {
    widget.state.activeCueNotifier.removeListener(_onActiveCueChanged);
    _scrollController.dispose();
    _rowKeys.clear();
    super.dispose();
  }

  void _onActiveCueChanged() {
    final active = widget.state.activeCueNotifier.value;
    if (active == _lastActiveIndex) return;
    _lastActiveIndex = active;
    if (active < 0) return;
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToCue(active));
  }

  void _scrollToCue(int index, {bool retry = true}) {
    if (!mounted || !_scrollController.hasClients) return;
    final position = _scrollController.position;
    if (!position.hasViewportDimension) return;
    final context = _rowKeys[index]?.currentContext;
    if (context != null) {
      Scrollable.ensureVisible(
        context,
        alignment: 0.3,
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOut,
      );
      return;
    }
    if (!retry) return;
    final target = (index * 96.0).clamp(0.0, position.maxScrollExtent);
    _scrollController.jumpTo(target);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _scrollToCue(index, retry: false);
    });
  }

  GlobalKey _keyFor(int index) =>
      _rowKeys.putIfAbsent(index, () => GlobalKey(debugLabel: 'cue-$index'));

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    if (state.cues.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'Belum ada subtitle. Muat file .srt/.ass atau cari online.',
            textAlign: TextAlign.center,
            style: TextStyle(color: _muted),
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
                  'Transcript · ${state.cues.length} baris',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: _muted,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.2,
                  ),
                ),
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
                        TranscriptReadingMode
                            .values[(TranscriptReadingMode.values.indexOf(_readingMode) + 1) %
                                TranscriptReadingMode.values.length];
                  });
                },
                icon: const Icon(Icons.translate, size: 16),
                label: Text(switch (_readingMode) {
                  TranscriptReadingMode.furigana => 'Furigana',
                  TranscriptReadingMode.kana => 'Kana',
                  TranscriptReadingMode.romaji => 'Romaji',
                }),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView.builder(
            key: const Key('portrait-transcript-list'),
            controller: _scrollController,
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 24),
            itemCount: state.cues.length,
            itemBuilder: (context, index) {
              final cue = state.cues[index];
              return _TranscriptRow(
                key: _keyFor(index),
                state: state,
                cue: cue,
                index: index,
                readingMode: _readingMode,
                onSeek: () => widget.onSeek(cue.startMs),
              );
            },
          ),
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
            color: isActive ? _inkRaised : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isActive ? _mint.withValues(alpha: 0.55) : Colors.transparent,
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
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: isActive
                        ? _mint.withValues(alpha: 0.18)
                        : Colors.white.withValues(alpha: 0.06),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    formatTime(cue.startMs),
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: isActive ? _mint : _muted,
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
                    ),
                    if (translation != null && translation.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        translation,
                        key: Key('transcript-translation-$index'),
                        style: const TextStyle(
                          color: _muted,
                          fontSize: 13,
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
  });

  final AppState state;
  final SubtitleCue cue;
  final TranscriptReadingMode readingMode;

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
        if (widget.readingMode == TranscriptReadingMode.furigana) {
          return TokenizedCueText(
            tokens: items
                .map((token) => token.toCueToken())
                .toList(growable: false),
            size: 17 * widget.state.readerFontScale,
            rubyScale: widget.state.rubyScale,
            showFurigana: widget.state.furiganaVisible,
            selectedIndex: widget.state.selectedToken?.startOffset,
            onTap: (token) => _lookup(token, items),
          );
        }
        return Wrap(
          spacing: 2,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.end,
          children: [
            for (final token in items)
              _PlainToken(
                token: token,
                mode: widget.readingMode,
                selected: widget.state.selectedToken?.startOffset ==
                    token.startOffset,
                onTap: () => _lookup(token.toCueToken(), items),
              ),
          ],
        );
      },
    );
  }

  Future<void> _lookup(CueToken token, List<WordToken> items) async {
    final match = items.firstWhere(
      (item) => item.startOffset == token.startOffset,
      orElse: () => items.first,
    );
    await widget.state.lookup(match);
  }
}

class _PlainToken extends StatelessWidget {
  const _PlainToken({
    required this.token,
    required this.mode,
    required this.selected,
    required this.onTap,
  });

  final WordToken token;
  final TranscriptReadingMode mode;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final reading = token.reading.isEmpty ? '' : token.reading;
    final hint = switch (mode) {
      TranscriptReadingMode.kana => reading,
      TranscriptReadingMode.romaji => kanaToRomaji(reading),
      TranscriptReadingMode.furigana => reading,
    };
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(4),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 1),
        decoration: selected
            ? BoxDecoration(
                color: _mint.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(4),
              )
            : null,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (hint.isNotEmpty)
              Text(
                hint,
                style: const TextStyle(
                  fontSize: 10,
                  height: 1.1,
                  color: _muted,
                ),
              ),
            Text(
              token.surface,
              style: const TextStyle(fontSize: 17, height: 1.25),
            ),
          ],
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
          tokens: items.map((token) => token.toCueToken()).toList(growable: false),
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
