part of '../main.dart';

/// Only use the current branch's catalog. Keep exact matches ahead of typos.
class CashierSearch {
  CashierSearch(String input) {
    const latin = "qwertyuiop[]asdfghjkl;'zxcvbnm,.";
    const cyrillic = "йцукенгшщзхъфывапролджэячсмитьбю";
    final raw = input.trim().toLowerCase();
    final fixed = raw.split('').map((c) {
      final i = latin.indexOf(c);
      return i < 0 ? c : cyrillic[i];
    }).join();
    _queries = {normalizeCatalogSearch(raw), normalizeCatalogSearch(fixed)}
        .where((v) => v.isNotEmpty)
        .map((v) => v.split(' ').take(12).toList())
        .toList();
  }
  late final List<List<String>> _queries;
  int score(Map<String, dynamic> product) => match(product).score;

  static final _digit = RegExp(r'\d');

  ({int score, bool suggest}) match(Map<String, dynamic> product) {
    if (_queries.isEmpty) return (score: 1, suggest: false);
    final title = normalizeCatalogSearch(_asString(product['name']));
    final words = title.split(' ');
    final category = normalizeCatalogSearch(_asString(product['category']));
    var best = (score: 0, suggest: false);
    for (final q in _queries) {
      var corrected = q != _queries.first;
      var sum = 0;
      for (final token in q) {
        int hit = category.contains(token) ? 1 : 0;
        for (final w in words) {
          if (w == token) {
            hit = 10;
            break;
          }
          if (w.startsWith(token)) {
            hit = max(hit, 8);
          } else if (w.contains(token)) {
            hit = max(hit, 6);
          } else if (hit < 3 &&
              token.length >= 4 &&
              token.length <= 32 &&
              !_digit.hasMatch(token) &&
              !_digit.hasMatch(w)) {
            // Speech recognition can drop part of a syllable or change an ending.
            final limit =
                w.length >= 6 &&
                    (token.length >= 6 || (q.length > 1 && token.length >= 5))
                ? 2
                : 1;
            if ((w.length - token.length).abs() > limit) continue;
            final distance = catalogEditDistance(token, w, maximum: limit);
            if (distance <= limit) hit = max(hit, 4 - distance);
          }
        }
        if (hit == 0) {
          sum = 0;
          break;
        }
        if (hit == 2 || hit == 3) corrected = true;
        sum += hit;
      }
      if (sum > 0) {
        final phrase = q.join(' ');
        sum += title == phrase
            ? 40
            : title.startsWith(phrase)
            ? 5
            : 0;
      } else if (words.length != q.length &&
          title.length <= 64 &&
          !_digit.hasMatch(title)) {
        // A recognizer can also split or join words, e.g. "плю шка".
        final joined = q.join();
        final compact = words.join();
        if (joined.length >= 6 &&
            !_digit.hasMatch(joined) &&
            (compact.length - joined.length).abs() <= 1 &&
            catalogEditDistance(joined, compact, maximum: 1) <= 1) {
          sum = 4;
          corrected = true;
        }
      }
      if (sum > best.score) best = (score: sum, suggest: corrected);
    }
    return best;
  }
}

class _CatalogVoice extends StatefulWidget {
  const _CatalogVoice({required this.onText, required this.controller});
  final ValueChanged<String> onText;
  final TextEditingController controller;
  @override
  State<_CatalogVoice> createState() => _CatalogVoiceState();
}

class _CatalogVoiceState extends State<_CatalogVoice>
    with WidgetsBindingObserver {
  final speech = stt.SpeechToText();
  bool kazakh = AppLang.current == 'kk';
  bool active = false;
  int session = 0;
  Timer? deadline;
  String get language => kazakh ? 'ҚАЗ' : 'РУС';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.controller.addListener(_typed);
  }

  void _typed() {
    if (active) _cancel();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!TickerMode.of(context) && active) _cancel(rebuild: false);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused) {
      _cancel();
    }
  }

  Future<void> _abort() async {
    try {
      await speech.cancel();
    } catch (_) {
      /* May have already ended. */
    }
  }

  void _cancel({bool rebuild = true}) {
    if (!active) return;
    ++session;
    deadline?.cancel();
    active = false;
    speech.errorListener = null;
    speech.statusListener = null;
    unawaited(_abort());
    if (rebuild && mounted) setState(() {});
  }

  void _fail(int token) {
    if (!mounted || !active || token != session) return;
    _cancel();
    ScaffoldMessenger.of(context).showSnackBar(
      bulkaSnackBar(
        content: Text(
          staffText(
            'Не удалось распознать речь. Проверьте микрофон или введите название.',
            'Сөз танылмады. Микрофонды тексеріңіз немесе атауын енгізіңіз.',
            'Check microphone access or type the product name.',
          ),
        ),
      ),
    );
  }

  Future<void> _listen() async {
    if (active) {
      _cancel();
      return;
    }
    FocusScope.of(context).unfocus();
    final token = ++session;
    setState(() => active = true);
    deadline = Timer(const Duration(seconds: 20), () => _fail(token));
    try {
      final ready = await speech.initialize();
      if (!mounted || session != token) return;
      if (!ready) {
        _fail(token);
        return;
      }
      // The plugin is a singleton. Rebind callbacks for this session only.
      speech.errorListener = (_) => _fail(token);
      speech.statusListener = (s) {
        if (s == stt.SpeechToText.doneStatus) _fail(token);
      };
      await speech.listen(
        listenOptions: stt.SpeechListenOptions(
          localeId: kazakh ? 'kk-KZ' : 'ru-RU',
          partialResults: !kIsWeb,
          listenFor: const Duration(seconds: 9),
          listenMode: stt.ListenMode.search,
        ),
        onResult: (result) {
          if (!mounted || token != session || !active) return;
          // Browser recognition is single-utterance with interim results disabled.
          if (!kIsWeb && !result.finalResult) return;
          final value = result.recognizedWords.trim();
          if (value.isEmpty) {
            _fail(token);
            return;
          }
          _cancel();
          widget.onText(value);
        },
      );
    } catch (_) {
      _fail(token);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_typed);
    WidgetsBinding.instance.removeObserver(this);
    _cancel(rebuild: false);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Material(
    color: active ? const Color(0xffa43824) : _deskGold,
    borderRadius: BorderRadius.circular(14),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Tooltip(
          message: staffText(
            'Сменить язык поиска',
            'Іздеу тілін өзгерту',
            'Switch voice language',
          ),
          child: InkWell(
            onTap: () {
              _cancel();
              setState(() => kazakh = !kazakh);
            },
            borderRadius: BorderRadius.circular(12),
            child: SizedBox(
              width: 38,
              height: 46,
              child: Center(
                child: Text(
                  language,
                  style: TextStyle(
                    color: active ? Colors.white : _deskInk,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ),
        ),
        Container(width: 1, height: 18, color: Colors.black12),
        IconButton(
          key: const ValueKey('cashier-voice'),
          tooltip: active
              ? staffText(
                  'Слушаю… Остановить',
                  'Тыңдап тұрмын… Тоқтату',
                  'Listening… Stop',
                )
              : staffText('Голосовой поиск', 'Дауыспен іздеу', 'Voice search'),
          onPressed: _listen,
          style: IconButton.styleFrom(
            backgroundColor: Colors.transparent,
            foregroundColor: active ? Colors.white : _deskInk,
            minimumSize: const Size(42, 46),
            padding: EdgeInsets.zero,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          icon: Icon(active ? Icons.close_rounded : Icons.mic_none),
        ),
      ],
    ),
  );
}
