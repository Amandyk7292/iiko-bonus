part of '../main.dart';

String _accountText(String key) {
  const labels = {
    'title': ['Личный счёт', 'Жеке шот'],
    'topup': ['Пополнить счёт', 'Шотты толтыру'],
    'amount': ['Сумма, ₸ (100–200 000)', 'Сома, ₸ (100–200 000)'],
    'invalid': [
      'Введите целую сумму от 100 до 200 000 ₸',
      '100-ден 200 000 ₸-ге дейінгі бүтін соманы енгізіңіз',
    ],
    'blocked': [
      'Операции приостановлены. Обратитесь в поддержку.',
      'Операциялар тоқтатылды. Қолдау қызметіне хабарласыңыз.',
    ],
    'unavailable': [
      'Личный счёт временно недоступен',
      'Жеке шот уақытша қолжетімсіз',
    ],
    'range': ['От 100 до 200 000 ₸', '100 ₸-ден 200 000 ₸-ге дейін'],
    'stepUp': ['Увеличить на 500 ₸', '500 ₸ қосу'],
    'stepDown': ['Уменьшить на 500 ₸', '500 ₸ азайту'],
    'afterTopup': ['Будет на счёте', 'Шотта болады'],
    'topupValue': ['Пополнить на {amount}', '{amount} сомасына толтыру'],
    'myBalance': ['Мой баланс', 'Менің теңгерімім'],
    'filters': ['Фильтры операций', 'Операция сүзгілері'],
    'filter_all': ['Все', 'Барлығы'],
    'filter_topup': ['Пополнения', 'Толықтырулар'],
    'filter_payment': ['Заказы', 'Тапсырыстар'],
    'filter_refund': ['Возвраты', 'Қайтарымдар'],
    'history': ['История операций', 'Операциялар тарихы'],
    'empty': ['Операций пока нет', 'Әзірге операциялар жоқ'],
    'refresh': ['Обновить', 'Жаңарту'],
    'successTitle': ['Счёт пополнен', 'Шот толықтырылды'],
    'closed': ['Окно оплаты закрыто', 'Төлем терезесі жабылды'],
    'unfinished': ['Оплата не завершена', 'Төлем аяқталмады'],
    'waiting': ['Ждём ответ банка', 'Банк жауабын күтіп отырмыз'],
    'unconfirmed': [
      'Банк пока не подтвердил пополнение. Мы обновим статус автоматически.',
      'Банк шоттың толықтырылғанын әлі растаған жоқ. Мәртебе автоматты түрде жаңарады.',
    ],
    'failureHint': [
      'Проверьте остаток на карте или попробуйте другую карту.',
      'Картадағы қалдықты тексеріңіз немесе басқа картаны қолданып көріңіз.',
    ],
    'notCredited': [
      'При необходимости вы можете пополнить счёт заново.',
      'Қажет болса, шотты қайта толықтыра аласыз.',
    ],
    'cancelled': ['Пополнение отменено', 'Шотты толықтыру тоқтатылды'],
    'expired': ['Время оплаты истекло', 'Төлем уақыты аяқталды'],
    'notFound': ['Пополнение не найдено', 'Толықтыру табылмады'],
    'checkNow': ['Проверить статус', 'Мәртебені тексеру'],
    'pending': ['Проверяем пополнение', 'Толықтыруды тексеріп жатырмыз'],
    'continue': ['Продолжить пополнение', 'Толықтыруды жалғастыру'],
    'credited': ['Деньги зачислены на личный счёт', 'Ақша жеке шотқа түсті'],
    'failed': ['Пополнение не прошло', 'Толықтыру орындалмады'],
    'reversed': ['Банк отменил пополнение', 'Банк толықтыруды қайтарды'],
    'returnToCheckout': ['Вернуться к заказу', 'Тапсырысқа оралу'],
    'checkoutTopupWebHint': [
      'После оплаты вернитесь во вкладку с заказом.',
      'Төлемнен кейін тапсырыс қойындысына оралыңыз.',
    ],
    'payment': ['Заказ', 'Тапсырыс'],
    'refund': ['Возврат', 'Қайтарым'],
    'topupEntry': ['Пополнение', 'Толықтыру'],
    'otherCard': ['Оплатить другой картой', 'Басқа картамен төлеу'],
    'payByCard': ['Оплатить картой', 'Картамен төлеу'],
    'shortfall': ['Не хватает {amount}', '{amount} жетіспейді'],
    'topupShortfall': ['Пополнить на {amount}', '{amount} толтыру'],
    'reversal': ['Списание', 'Есептен шығару'],
    'balance': ['Баланс', 'Теңгерім'],
  };
  return labels[key]?[AppLang.current == 'kk' ? 1 : 0] ?? key;
}

String _accountMoney(double amount) {
  final minor = (amount.abs() * 100).round();
  final decimals = minor % 100;
  return '${amount < 0 ? '−' : ''}${_formatCartMoney(minor ~/ 100)}'
      '${decimals == 0 ? '' : ',${decimals.toString().padLeft(2, '0')}'} ₸';
}

typedef _SavedAccountTopup = ({
  String? requestId,
  String? operationId,
  int? amount,
});

String _accountTopupKey(String? session) =>
    customerPreferenceKey('personal_account_topup', session);

_SavedAccountTopup? _savedAccountTopup(
  SharedPreferences prefs,
  String? session,
) {
  final raw = prefs.getString(_accountTopupKey(session));
  if (raw == null) return null;
  try {
    final saved = jsonDecode(raw) as Map<String, dynamic>;
    final requestId = saved['requestId'] as String?;
    final operationId = saved['topupId'] as String?;
    if (requestId == null && operationId == null) return null;
    return (
      requestId: requestId,
      operationId: operationId,
      amount: saved['amount'] as int?,
    );
  } on FormatException {
    return null;
  } on TypeError {
    return null;
  }
}

String? _terminalAccountTopupStatus(Map<String, dynamic> result) {
  final status = _asString(
    result['paymentStatus'] ?? result['status'],
  ).toLowerCase();
  if (status == 'cancelled' || status == 'canceled') return 'cancelled';
  if (status == 'expired') return 'expired';
  if (status == 'paid') return 'credited';
  if (status == 'refunded') return 'reversed';
  return isTerminalForteFailure(status) ? 'failed' : null;
}

class PersonalAccountOption extends StatefulWidget {
  const PersonalAccountOption({
    required this.api,
    required this.selected,
    required this.onAvailable,
    required this.onSelect,
    super.key,
  });
  final BulkaApiClient api;
  final bool selected;
  final ValueChanged<bool> onAvailable;
  final VoidCallback onSelect;
  @override
  State<PersonalAccountOption> createState() => _PersonalAccountOptionState();
}

class _PersonalAccountOptionState extends State<PersonalAccountOption> {
  Map<String, dynamic>? _account;
  late final _LiveRefresh _live;
  String? _error;
  @override
  void initState() {
    super.initState();
    _live = _LiveRefresh(
      widget.api,
      {'personal-account.updated'},
      _load,
      busy: () => _loading,
    )..request(immediate: true);
  }

  bool _loading = false;
  Future<void> _load() async {
    if (_loading) return;
    _loading = true;
    final session = widget.api.sessionCacheScope;
    try {
      final account = await widget.api.getPersonalAccount();
      if (!mounted || session != widget.api.sessionCacheScope) return;
      setState(() {
        _account = account;
        _error = null;
      });
      widget.onAvailable(
        account['enabled'] == true && account['blocked'] != true,
      );
    } catch (error) {
      if (!mounted || session != widget.api.sessionCacheScope) return;
      setState(() => _error = localizeErrorMessage(error));
      // A failed refresh is not proof that a known account was disabled.
      if (_account == null) widget.onAvailable(false);
      rethrow; // _LiveRefresh retries with backoff, including offline starts.
    } finally {
      _loading = false;
    }
  }

  @override
  void dispose() {
    _live.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final account = _account;
    if (account == null || account['enabled'] != true) {
      return _error == null ? const SizedBox.shrink() : _retryNotice();
    }
    return Column(
      children: [
        Card(
          margin: const EdgeInsets.only(bottom: 8),
          elevation: 0,
          color: context.bulkaColors.surfaceCream,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(BulkaRadii.control),
          ),
          child: ListTile(
            key: const ValueKey('checkout-personal-account'),
            dense: true,
            contentPadding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
            leading: Icon(
              widget.selected
                  ? Icons.radio_button_checked
                  : Icons.radio_button_off,
              color: context.bulkaColors.brandBrown,
              size: 22,
            ),
            title: Text(
              _accountText('title'),
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            subtitle: Text(
              account['blocked'] == true
                  ? _accountText('blocked')
                  : '${_accountText('balance')}: ${_accountMoney(_asDouble(account['balance']))}',
            ),
            trailing: IconButton(
              key: const ValueKey('checkout-personal-account-topup'),
              tooltip: _accountText('topup'),
              onPressed: () async {
                await Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => PersonalAccountScreen(
                      api: widget.api,
                      initialBalance: _asDouble(account['balance']),
                    ),
                  ),
                );
                _live.request(immediate: true);
              },
              icon: const Icon(Icons.add_circle_outline_rounded),
              color: context.bulkaColors.brandBrown,
            ),
            onTap: account['blocked'] == true ? null : widget.onSelect,
          ),
        ),
        if (_error != null) _retryNotice(),
      ],
    );
  }

  Widget _retryNotice() => ListTile(
    dense: true,
    title: Text(_accountText('unavailable')),
    subtitle: Text(_error ?? ''),
    trailing: IconButton(
      key: const ValueKey('checkout-personal-account-retry'),
      tooltip: _accountText('refresh'),
      onPressed: () => _live.request(immediate: true),
      icon: const Icon(Icons.refresh),
    ),
  );
}

final _accountViewCount = Expando<int>();

class PersonalAccountScreen extends StatefulWidget {
  const PersonalAccountScreen({
    required this.api,
    this.initialTopupId,
    this.returnStatus,
    this.initialBalance,
    this.checkoutTopupAmount,
    super.key,
  });
  final BulkaApiClient api;
  final String? initialTopupId;
  final String? returnStatus;
  final double? initialBalance;
  final int? checkoutTopupAmount;
  @override
  State<PersonalAccountScreen> createState() => _PersonalAccountScreenState();
}

class _PersonalAccountScreenState extends State<PersonalAccountScreen>
    with WidgetsBindingObserver {
  late final TextEditingController _amount;
  Map<String, dynamic>? _account;
  String? _error;
  String? _loadError;
  String? _topupStatus;
  String? _resultPage;
  double? _resultAmount;
  Timer? _waitingTimer;

  void _startWaiting() {
    _waitingTimer?.cancel();
    if (_topupStatus != null) return;
    _waitingTimer = Timer(const Duration(seconds: 4), () {
      if (!_current || !_pending || _topupStatus != null) return;
      setState(() {
        _topupStatus = 'waiting';
        if (widget.initialTopupId != null && _visible) _resultPage = 'waiting';
      });
    });
  }

  void _returned(String? rawStatus) {
    final hint = _topupReturnHint(rawStatus);
    _topupStatus = hint;
    // Leaving the form is not a payment result. Reconcile silently.
    _resultPage = hint == 'closed' ? null : hint;
    _startWaiting();
  }

  String? _requestId;
  String? _topupId;
  String? _resumeUrl;
  double? _cachedBalance;
  bool _busy = false;
  bool _restoring = true;
  bool _checking = false;
  int _topupRevision = 0;
  bool get _closed => _topupStatus == 'closed' && _topupId != null;
  bool get _resuming => _pending && !_closed;
  bool _requestNotFound = false;
  int _loadRevision = 0;
  Timer? _timer;
  bool _visible = true;
  late final _LiveRefresh _live;
  late final String? _session;
  bool get _current => mounted && _session == widget.api.sessionCacheScope;
  bool get _pending => _requestId != null || _topupId != null;
  bool get _foreground {
    final state = WidgetsBinding.instance.lifecycleState;
    return state == null || state == AppLifecycleState.resumed;
  }

  String get _key => _accountTopupKey(_session);
  String get _balanceKey =>
      customerPreferenceKey('personal_account_balance', _session);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _session = widget.api.sessionCacheScope;
    _accountViewCount[widget.api] = (_accountViewCount[widget.api] ?? 0) + 1;
    _cachedBalance = widget.initialBalance;
    _amount = TextEditingController(
      text: (widget.checkoutTopupAmount ?? 1000).toString(),
    );
    _live = _LiveRefresh(
      widget.api,
      {'personal-account.updated'},
      _loadAccount,
      active: () => _current && _visible,
      acceptEvent: (event) {
        if (_pending) unawaited(_checkPending());
        return true;
      },
      fallbackInterval: null,
    );
    _live.request(immediate: true);
    unawaited(_restore());
  }

  void _updatePolling() {
    if (!_current || !_pending || !_visible || !_foreground || _busy) {
      _timer?.cancel();
      _timer = null;
      return;
    }
    if (_timer != null) return;
    var attempts = 0;
    void schedule() {
      final delay = attempts < 2
          ? 2
          : attempts < 12
          ? 5
          : 20;
      _timer = Timer(Duration(seconds: delay), () async {
        final timer = _timer;
        attempts++;
        await _checkPending();
        if (_current && _pending && identical(_timer, timer)) schedule();
      });
    }

    schedule();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final wasVisible = _visible;
    _visible =
        TickerMode.of(context) && (ModalRoute.of(context)?.isCurrent ?? true);
    _updatePolling();
    if (_visible && !wasVisible) {
      _live.request(immediate: true);
      unawaited(_checkPending());
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _updatePolling();
    if (state == AppLifecycleState.resumed) unawaited(_checkPending());
  }

  Future<void> _restore() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!_current) return;
      final saved = _savedAccountTopup(prefs, _session);
      setState(() {
        if (_account == null) _cachedBalance ??= prefs.getDouble(_balanceKey);
        _requestId = saved?.requestId;
        _topupId = saved?.operationId;
        if (!_pending) _topupId = widget.initialTopupId;
        if (_pending) {
          if (widget.initialTopupId != null &&
              _topupId == widget.initialTopupId) {
            _returned(widget.returnStatus ?? 'closed');
          } else if (_topupId != null) {
            // A saved operation without a bank return can mean a closed tab.
            _returned('closed');
          } else {
            _startWaiting();
          }
        }
        if (saved?.amount != null) {
          _amount.text = saved!.amount.toString();
        }
        _restoring = false;
      });
    } catch (error) {
      if (_current) {
        setState(() {
          _topupId ??= widget.initialTopupId;
          if (_pending) _returned(widget.returnStatus ?? 'closed');
          _restoring = false;
          _error = localizeErrorMessage(error);
        });
      }
    }
    _updatePolling();
    await _checkPending();
  }

  Future<bool> _persist(
    String requestId,
    int amount, {
    String? replaceId,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final saved = _savedAccountTopup(prefs, _session);
    // Replace only the form the customer closed, never another tab's request.
    if (saved != null &&
        !(replaceId != null && saved.operationId == replaceId) &&
        (saved.requestId != requestId ||
            (saved.amount != null && saved.amount != amount))) {
      return false;
    }
    final stored = await prefs.setString(
      _key,
      jsonEncode({
        'requestId': requestId,
        'topupId': replaceId == null ? _topupId : null,
        'amount': amount,
      }),
    );
    if (!stored) throw ApiException(_accountText('unavailable'));
    return true;
  }

  Future<void> _loadAccount() async {
    if (!_current) return;
    final revision = ++_loadRevision;
    try {
      final account = await widget.api.getPersonalAccount();
      if (!_current || revision != _loadRevision) return;
      final balance = _asDouble(account['balance']);
      final balanceChanged = _cachedBalance != balance;
      final previous = _account;
      if (previous != null &&
          !balanceChanged &&
          _loadError == null &&
          _sameJsonValue(
            Map<String, dynamic>.of(previous)..remove('_requestId'),
            Map<String, dynamic>.of(account)..remove('_requestId'),
          )) {
        _account = account;
        return;
      }
      setState(() {
        _account = account;
        _cachedBalance = balance;
        _loadError = null;
      });
      if (balanceChanged) {
        await (await SharedPreferences.getInstance()).setDouble(
          _balanceKey,
          balance,
        );
      }
    } catch (e) {
      if (!_current || revision != _loadRevision) return;
      setState(() => _loadError = localizeErrorMessage(e));
      rethrow;
    }
  }

  Future<void> _checkPending() async {
    if (!_current ||
        !_pending ||
        _checking ||
        _busy ||
        !_visible ||
        !_foreground) {
      return;
    }
    final revision = _topupRevision;
    bool current() => _current && revision == _topupRevision;
    setState(() => _checking = true);
    try {
      final result =
          await (_requestId != null
                  ? widget.api.recoverPersonalAccountTopup(_requestId!)
                  : widget.api.checkPersonalAccountTopup(
                      _topupId!,
                      resume: !_closed,
                    ))
              .timeout(const Duration(seconds: 8));
      if (!current()) return;
      if (_closed && _terminalAccountTopupStatus(result) == null) return;
      await _applyTopupStatus(result);
    } catch (e) {
      if (!current()) return;
      if (_requestId == null &&
          e is ApiException &&
          e.code == 'PERSONAL_ACCOUNT_TOPUP_NOT_FOUND') {
        _waitingTimer?.cancel();
        setState(() {
          _topupId = null;
          _resumeUrl = null;
          _topupStatus = 'notFound';
          _resultPage = 'notFound';
        });
        _updatePolling();
        return;
      }
      // A missing row can race the original POST. Reuse its request ID even
      // when the customer resumes a request that never reached the server.
      final notFound =
          _topupId == null &&
          e is ApiException &&
          e.code == 'PERSONAL_ACCOUNT_TOPUP_NOT_FOUND';
      if (notFound != _requestNotFound || _resumeUrl != null) {
        setState(() {
          _requestNotFound = notFound;
          _resumeUrl = null;
        });
      }
    } finally {
      if (current()) setState(() => _checking = false);
    }
  }

  Future<void> _applyTopupStatus(Map<String, dynamic> result) async {
    final id = _asString(result['operationId']);
    if (_topupId != null && id.isNotEmpty && id != _topupId) return;
    final status = _terminalAccountTopupStatus(result);
    final amount = result['amount'];
    if (amount is num) _resultAmount = amount.toDouble();
    if (status != null) {
      _waitingTimer?.cancel();
      if (_requestId != null) _resultAmount ??= double.tryParse(_amount.text);
      final revision = _topupRevision;
      final prefs = await SharedPreferences.getInstance();
      if (!_current || revision != _topupRevision) return;
      final saved = _savedAccountTopup(prefs, _session);
      if ((_requestId != null && saved?.requestId == _requestId) ||
          (_topupId != null && saved?.operationId == _topupId)) {
        await prefs.remove(_key);
      }
      if (!_current || revision != _topupRevision) return;
      setState(() {
        _requestId = null;
        _topupId = null;
        _resumeUrl = null;
        _requestNotFound = false;
        final silent =
            _topupStatus == 'closed' &&
            (status == 'expired' || status == 'cancelled');
        _topupStatus = silent ? null : status;
        _resultPage = _topupStatus;
        _error = null;
      });
      _updatePolling();
      _live.request(immediate: true);
      return;
    }
    if (id.isNotEmpty && _topupId == null && _requestId != null) {
      _topupId = id;
      await _persist(_requestId!, int.parse(_amount.text));
      if (!_current) return;
    }
    final redirectUrl = _asString(result['redirectUrl']);
    final resumeUrl = redirectUrl.isEmpty ? null : redirectUrl;
    if (resumeUrl != null && !_busy && _topupStatus == null) {
      setState(() {
        final returned = widget.initialTopupId == id;
        _topupStatus = returned ? 'waiting' : 'closed';
        if (returned) _resultPage = 'waiting';
      });
    }
    if (id == _topupId && _resumeUrl == resumeUrl && !_requestNotFound) return;
    setState(() {
      if (_requestId == null && amount is num && amount == amount.round()) {
        _amount.text = amount.round().toString();
      }
      if (id.isNotEmpty) _topupId = id;
      _resumeUrl = resumeUrl;
      _requestNotFound = false;
    });
  }

  Future<void> _refresh() async {
    await _checkPending();
    try {
      await _loadAccount();
    } catch (_) {
      // The account load already displays the error.
    }
  }

  Future<void> _topUp() async {
    if (!_current || _busy || (_checking && !_closed) || _restoring) return;
    if (_resuming && _resumeUrl == null && !_requestNotFound) return;
    final replaceId = _closed ? _topupId : null;
    final amount = int.tryParse(_amount.text.trim());
    if (amount == null || amount < 100 || amount > 200000) {
      unawaited(BulkaMotion.error());
      setState(() => _error = _accountText('invalid'));
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      // A late reply for the previous amount cannot complete this request.
      _topupRevision++;
      _checking = false;
      if (replaceId == null) _topupStatus = null;
      _resultAmount = amount.toDouble();
      _waitingTimer?.cancel();
    });
    _updatePolling();
    try {
      if (replaceId != null || _resumeUrl == null) {
        final requestId = replaceId != null
            ? _newCheckoutId()
            : _requestId ?? _newCheckoutId();
        if (!await _persist(requestId, amount, replaceId: replaceId)) {
          await _restore();
          return;
        }
        if (!_current) return;
        setState(() {
          _requestId = requestId;
          _topupId = null;
          _resumeUrl = null;
          _topupStatus = null;
          _requestNotFound = false;
        });
        final result = await widget.api.createPersonalAccountTopup(
          requestId,
          amount,
        );
        if (!_current) return;
        await _applyTopupStatus(result);
      }
      final url = _resumeUrl;
      final topupId = _topupId;
      if (mounted && _current && url != null && topupId != null) {
        final returned = await Navigator.of(context).push<FortePaymentResult>(
          MaterialPageRoute(
            builder: (_) => FortePaymentScreen(
              api: widget.api,
              operationId: topupId,
              redirectUrl: url,
              personalAccountTopup: true,
              keepCheckoutOpenOnWeb: widget.checkoutTopupAmount != null,
            ),
          ),
        );
        if (!_current) return;
        if (returned != null &&
            returned.operationId == topupId &&
            returned.outcome != FortePaymentOutcome.pending) {
          await _applyTopupStatus({
            'operationId': topupId,
            'paymentStatus':
                returned.topupStatus ?? (returned.paid ? 'paid' : 'failed'),
          });
        } else {
          setState(() => _returned(returned?.topupStatus ?? 'closed'));
        }
      }
    } catch (e) {
      if (_current && !_resuming) {
        setState(() => _error = localizeErrorMessage(e));
      }
    } finally {
      if (_current) {
        if (_pending && _topupStatus == null) _startWaiting();
        setState(() => _busy = false);
        _updatePolling();
        unawaited(_checkPending());
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _live.dispose();
    _timer?.cancel();
    _waitingTimer?.cancel();
    _accountViewCount[widget.api] = (_accountViewCount[widget.api] ?? 1) - 1;
    _amount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final account = _account;
    final enabled =
        account?['enabled'] == true &&
        account?['blocked'] != true &&
        account?['canTopUp'] != false;
    final entries = (account?['entries'] as List?) ?? [];
    final status = _topupStatus ?? (_pending ? 'pending' : null);
    final returnToOrder =
        widget.checkoutTopupAmount != null && status == 'credited';
    final result = _resultPage;
    if (result != null) {
      void finishResult() {
        if (!mounted || _resultPage != result) return;
        if (returnToOrder) {
          Navigator.of(context).pop();
        } else {
          setState(() {
            _resultPage = null;
            if (!_pending) _topupStatus = null;
          });
        }
      }

      return _TimedResult(
        key: ValueKey(result),
        success: result == 'credited',
        onDone: finishResult,
        child: _TopupResultPage(
          status: result,
          amount: _resultAmount,
          returnToOrder: returnToOrder,
          onDone: finishResult,
        ),
      );
    }
    final ready = !_busy && !_restoring;
    final canSubmit =
        ready &&
        (_resuming
            ? _resumeUrl != null || (enabled && _requestNotFound)
            : enabled);
    final error = _error ?? _loadError;
    const cocoa = Color(0xFF542712);
    const gold = Color(0xFFFFBC10);
    final barHeight = MediaQuery.paddingOf(context).top + kToolbarHeight;
    const cream = Color(0xFFFFF9F1);
    final inline =
        widget.checkoutTopupAmount != null && !returnToOrder && !_pending;
    return Scaffold(
      backgroundColor: cream,
      appBar: _accountBar(context),
      body: SafeArea(
        top: false,
        child: BulkaRefresh(
          onRefresh: _refresh,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.zero,
            children: [
              DecoratedBox(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [gold, cream],
                    stops: [.985, .985],
                  ),
                ),
                child: Stack(
                  children: [
                    Positioned.fill(
                      top: -barHeight,
                      // End the pattern inside the cream cap to avoid a subpixel seam.
                      bottom: 2,
                      child: const IgnorePointer(child: _AccountPattern()),
                    ),
                    Column(
                      children: [
                        Center(
                          child: Container(
                            constraints: const BoxConstraints(maxWidth: 640),
                            padding: const EdgeInsets.fromLTRB(20, 12, 20, 22),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text(
                                  _accountText('myBalance'),
                                  style: const TextStyle(
                                    color: cocoa,
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                AnimatedSwitcher(
                                  duration: BulkaMotion.duration(
                                    context,
                                    const Duration(milliseconds: 180),
                                  ),
                                  child:
                                      account != null ||
                                          _cachedBalance != null ||
                                          _loadError != null
                                      ? Align(
                                          key: const ValueKey(
                                            'personal-account-balance',
                                          ),
                                          alignment: Alignment.centerLeft,
                                          child: FittedBox(
                                            fit: BoxFit.scaleDown,
                                            child: Text(
                                              account == null &&
                                                      _cachedBalance == null
                                                  ? '—'
                                                  : _accountMoney(
                                                      _cachedBalance ??
                                                          _asDouble(
                                                            account?['balance'],
                                                          ),
                                                    ),
                                              style: const TextStyle(
                                                fontSize: 34,
                                                fontWeight: FontWeight.w800,
                                                color: cocoa,
                                              ),
                                            ),
                                          ),
                                        )
                                      : const Align(
                                          key: ValueKey(
                                            'personal-account-balance-loading',
                                          ),
                                          alignment: Alignment.centerLeft,
                                          child: SizedBox.square(
                                            dimension: 32,
                                            child: BulkaLoading(),
                                          ),
                                        ),
                                ),
                                if (inline) ...[
                                  const SizedBox(height: 16),
                                  TextField(
                                    key: const ValueKey(
                                      'personal-account-topup-amount',
                                    ),
                                    controller: _amount,
                                    enabled: enabled && ready,
                                    keyboardType: TextInputType.number,
                                    inputFormatters: [
                                      FilteringTextInputFormatter.digitsOnly,
                                    ],
                                    onChanged: (_) {
                                      if (_error == _accountText('invalid')) {
                                        setState(() => _error = null);
                                      }
                                    },
                                    decoration: InputDecoration(
                                      filled: true,
                                      fillColor: cream,
                                      labelText: _accountText('amount'),
                                      errorText:
                                          _error == _accountText('invalid')
                                          ? _error
                                          : null,
                                      errorMaxLines: 3,
                                    ),
                                  ),
                                ],
                                if (!returnToOrder &&
                                    (canSubmit || !_resuming || _busy)) ...[
                                  const SizedBox(height: 18),
                                  _AccountButton(
                                    light: true,
                                    key: const ValueKey(
                                      'personal-account-topup',
                                    ),
                                    label: _accountText(
                                      _resuming ? 'continue' : 'topup',
                                    ),
                                    onTap: !canSubmit || (_checking && !_closed)
                                        ? null
                                        : (_resuming || inline
                                              ? _topUp
                                              : _chooseAmount),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                        Container(
                          height: 24,
                          decoration: const BoxDecoration(
                            color: cream,
                            borderRadius: BorderRadius.vertical(
                              top: Radius.circular(26),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              Center(
                child: Container(
                  constraints: const BoxConstraints(maxWidth: 640),
                  padding: const EdgeInsets.fromLTRB(18, 0, 18, 26),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (account?['blocked'] == true)
                        Text(_accountText('blocked')),
                      if (account != null && account['enabled'] != true)
                        Text(_accountText('unavailable')),
                      if (status != null && status != 'closed')
                        Semantics(
                          liveRegion: true,
                          child: ListTile(
                            key: ValueKey('personal-account-status-$status'),
                            contentPadding: EdgeInsets.zero,
                            leading: Icon(switch (status) {
                              'credited' => Icons.check_circle_outline,
                              'pending' => Icons.schedule_rounded,
                              _ => Icons.info_outline_rounded,
                            }),
                            title: Text(_accountText(status)),
                            subtitle: _pending && status != 'pending'
                                ? Text(_accountText('unconfirmed'))
                                : null,
                          ),
                        ),
                      if (_pending && !_busy && status != 'closed')
                        TextButton(
                          key: const ValueKey('topup-check-now'),
                          onPressed: _checking ? null : _checkPending,
                          child: Text(_accountText('checkNow')),
                        ),
                      if (returnToOrder)
                        FilledButton(
                          onPressed: () => Navigator.of(context).pop(),
                          child: Text(_accountText('returnToCheckout')),
                        ),
                      if (error != null && error != _accountText('invalid'))
                        Text(
                          error,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),

                      _AccountHistory(
                        entries: entries.whereType<Map>(),
                        loaded: account != null,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _chooseAmount() async {
    final amount = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      // Allow the falling coin to paint above the sheet.
      clipBehavior: Clip.none,
      sheetAnimationStyle: MediaQuery.disableAnimationsOf(context)
          ? AnimationStyle.noAnimation
          : const AnimationStyle(duration: Duration(milliseconds: 420)),
      backgroundColor: Colors.transparent,
      elevation: 0,
      builder: (_) => _AccountAmount(
        initial: _amount.text,
        balance: _cachedBalance ?? _asDouble(_account?['balance']),
      ),
    );
    if (!mounted ||
        amount == null ||
        _resultPage != null ||
        _resuming ||
        _account?['enabled'] != true ||
        _account?['blocked'] == true ||
        _account?['canTopUp'] == false) {
      return;
    }
    _amount.text = amount.toString();
    await _topUp();
  }
}

/// A redirect can describe a closed form, never the outcome of a payment.
String? _topupReturnHint(String? value) {
  switch (value?.toLowerCase().replaceAll(RegExp('[^a-z]'), '')) {
    case 'closed':
    case 'returned':
    case 'cancel':
    case 'cancelled':
    case 'canceled':
    case 'cancelledbyuser':
    case 'canceledbyuser':
      return 'closed';
    case 'failed':
    case 'declined':
    case 'rejected':
    case 'error':
    case 'unsuccessful':
      return 'unfinished';
    default:
      return null;
  }
}

class _TopupResultPage extends StatelessWidget {
  const _TopupResultPage({
    super.key,
    required this.status,
    required this.amount,
    required this.onDone,
    required this.returnToOrder,
  });

  final String status;
  final double? amount;
  final VoidCallback onDone;
  final bool returnToOrder;

  @override
  Widget build(BuildContext context) {
    const cocoa = Color(0xFF48200F);
    final paid = status == 'credited';
    final uncertain =
        status == 'closed' || status == 'unfinished' || status == 'waiting';
    final color = paid
        ? const Color(0xFF127655)
        : uncertain
        ? const Color(0xFF92510B)
        : const Color(0xFFB33828);
    final icon = paid
        ? Icons.check_rounded
        : uncertain
        ? Icons.schedule_rounded
        : Icons.close_rounded;
    final hint = paid
        ? 'credited'
        : uncertain
        ? 'unconfirmed'
        : status == 'failed'
        ? 'failureHint'
        : 'notCredited';
    final reduced = MediaQuery.disableAnimationsOf(context);
    return PopScope(
      canPop: returnToOrder,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) onDone();
      },
      child: Scaffold(
        key: ValueKey('topup-result-$status'),
        backgroundColor: const Color(0xFFFFF9F1),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
                child: Column(
                  children: [
                    Expanded(
                      child: LayoutBuilder(
                        builder: (context, box) => SingleChildScrollView(
                          child: ConstrainedBox(
                            constraints: BoxConstraints(
                              minHeight: box.maxHeight,
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                TweenAnimationBuilder<double>(
                                  duration: reduced
                                      ? Duration.zero
                                      : const Duration(milliseconds: 760),
                                  tween: Tween(
                                    begin: reduced ? 1.0 : 0.0,
                                    end: 1.0,
                                  ),
                                  builder: (_, t, child) {
                                    final entry = Curves.easeOutBack.transform(
                                      min(1.0, t * 1.9),
                                    );
                                    final burst = ((t - .27) / .73).clamp(
                                      0.0,
                                      1.0,
                                    );
                                    return SizedBox.square(
                                      dimension: 210,
                                      child: Stack(
                                        alignment: Alignment.center,
                                        children: [
                                          if (burst > 0 && burst < 1)
                                            for (int i = 0; i < 12; i++)
                                              Transform.translate(
                                                offset: Offset.fromDirection(
                                                  i * pi / 6 + .14,
                                                  50 +
                                                      48 *
                                                          Curves.easeOut
                                                              .transform(burst),
                                                ),
                                                child: Transform.rotate(
                                                  angle: i * pi / 6 + burst,
                                                  child: Transform.scale(
                                                    scale: sin(pi * burst),
                                                    child: Container(
                                                      height: paid && i.isEven
                                                          ? 14
                                                          : 7,
                                                      width: 7,
                                                      decoration: BoxDecoration(
                                                        borderRadius:
                                                            BorderRadius.circular(
                                                              4,
                                                            ),
                                                        color:
                                                            paid && i % 3 != 0
                                                            ? const Color(
                                                                0xFFFFB300,
                                                              )
                                                            : color.withValues(
                                                                alpha: .55,
                                                              ),
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              ),
                                          Transform.translate(
                                            offset: Offset(
                                              paid || uncertain
                                                  ? 0
                                                  : 7 *
                                                        sin(4 * pi * burst) *
                                                        (1 - burst),
                                              0,
                                            ),
                                            child: Transform.scale(
                                              scale: entry,
                                              child: child,
                                            ),
                                          ),
                                        ],
                                      ),
                                    );
                                  },
                                  child: CircleAvatar(
                                    radius: 75,
                                    backgroundColor: color.withValues(
                                      alpha: .09,
                                    ),
                                    child: CircleAvatar(
                                      radius: 56,
                                      backgroundColor: color,
                                      child: Icon(
                                        icon,
                                        color: Colors.white,
                                        size: 68,
                                      ),
                                    ),
                                  ),
                                ),
                                Semantics(
                                  liveRegion: true,
                                  header: true,
                                  child: Text(
                                    _accountText(
                                      paid ? 'successTitle' : status,
                                    ),
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      color: cocoa,
                                      fontSize: 26,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                                if (amount != null && amount! > 0) ...[
                                  const SizedBox(height: 14),
                                  FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text(
                                      (paid ? '+' : '') +
                                          _accountMoney(amount!),
                                      style: TextStyle(
                                        color: paid ? color : cocoa,
                                        fontSize: 38,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                ],
                                const SizedBox(height: 14),
                                Text(
                                  _accountText(hint),
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    fontSize: 16,
                                    height: 1.45,
                                    color: Color(0xFF765644),
                                  ),
                                ),
                                const SizedBox(height: 35),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _AccountButton extends StatelessWidget {
  const _AccountButton({
    required this.label,
    required this.onTap,
    this.light = false,
    super.key,
  });
  final bool light;
  final String label;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    button: true,
    enabled: onTap != null,
    child: Material(
      color: onTap == null
          ? const Color(0xFFE6DCCF)
          : light
          ? const Color(0xFFFFFAF0)
          : const Color(0xFFFFB300),
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.add_rounded, color: Color(0xFF49220F), size: 22),
              const SizedBox(width: 7),
              Flexible(
                child: Text(
                  label,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF49220F),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

const _walletSvg =
    '''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 140 125"><defs>
<linearGradient id="hide" x2=".5" y2="1"><stop stop-color="#ab5a27"/><stop offset="1" stop-color="#55200e"/></linearGradient>
<linearGradient id="coin" x2=".8" y2=".7"><stop stop-color="#fff7bb"/><stop offset=".52" stop-color="#ffaa00"/><stop offset="1" stop-color="#ffdf62"/></linearGradient>
</defs>''';
const _walletTilt = '<g transform="rotate(-10 72 68)">';
const _walletBack = '''$_walletSvg
<ellipse cx="72" cy="111" rx="49" ry="5" fill="#995107" opacity=".18"/>
$_walletTilt<rect x="16" y="31" width="104" height="72" rx="15" fill="#58230d"/><rect x="28" y="25" width="78" height="51" rx="8" fill="#fff1b4" transform="rotate(-9 67 50)"/><rect x="31" y="33" width="80" height="51" rx="8" fill="#e49a38"/></g></svg>''';
const _walletCoin =
    '''$_walletSvg$_walletTilt<g transform="translate(89 29)"><circle cy="4" r="24" fill="#b65a08"/><circle r="24" fill="url(#coin)" stroke="#ffed92" stroke-width="3"/><circle r="18" stroke="#d17c0b" fill="none" stroke-width="2"/><path d="M-8 -9H8M-8 -3H8M0 -3V10" stroke="#a85904" stroke-width="4"/></g></g></svg>''';
const _walletFront = '''$_walletSvg$_walletTilt
<rect x="15" y="44" width="109" height="67" rx="15" fill="url(#hide)" stroke="#803811" stroke-width="2"/><rect x="21" y="50" width="97" height="55" rx="10" fill="none" stroke="#faaf62" stroke-dasharray="3 3"/><rect x="85" y="64" width="44" height="28" rx="11" fill="#47200e"/><rect x="84" y="61" width="44" height="28" rx="11" fill="#bd632a"/><circle cx="98" cy="75" r="6" fill="url(#coin)"/></g></svg>''';
const _walletGlints =
    '''$_walletSvg<path d="M21 8q1 12 11 12Q22 21 21 32 20 21 10 20 20 19 21 8M129 28q0 8 7 8-7 1-7 8-1-7-8-8 7 0 8-8" fill="white"/></svg>''';
const _walletSpark =
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24"><path d="M12 0Q12 12 24 12Q12 12 12 24Q12 12 0 12Q12 12 12 0" fill="white"/></svg>';

// The coin travels between the two sides of the wallet, pivoting on its centre.
class _TopupWallet extends StatelessWidget {
  const _TopupWallet();

  static const _size = Size(108, 97);
  static const _coinCenter = Alignment(0.174, -0.571);

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    Widget art(String svg) => SvgPicture.string(
      svg,
      width: _size.width,
      height: _size.height,
      excludeFromSemantics: true,
    );
    final back = art(_walletBack);
    final coin = art(_walletCoin);
    final front = art(_walletFront);
    final glints = art(_walletGlints);
    return IgnorePointer(
      child: TweenAnimationBuilder<double>(
        duration: still ? Duration.zero : const Duration(milliseconds: 800),
        tween: Tween(begin: still ? 800.0 : 0.0, end: 800.0),
        builder: (_, elapsed, _) {
          final t = still ? 800.0 : elapsed;
          double phase(int start, int duration) =>
              ((t - start) / duration).clamp(0.0, 1.0);
          final rise = Curves.easeOutBack.transform(phase(115, 390));
          final drop = phase(210, 340);
          final impact = phase(550, 250);
          final bounce = sin(pi * impact) * (1 - impact);
          final flash = sin(pi * impact);
          final distance = min(260.0, MediaQuery.sizeOf(context).height * .31);
          return Transform.translate(
            offset: Offset(
              0,
              39 * (1 - rise) + 11 * sin(impact * 2 * pi) * (1 - impact),
            ),
            child: Transform.rotate(
              angle: .24 * (1 - rise),
              child: Transform.scale(
                scale: rise,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    back,
                    Transform.translate(
                      key: const ValueKey('topup-coin'),
                      offset: Offset(
                        63 * (1 - drop),
                        -distance * (1 - drop * drop) - 43 * bounce,
                      ),
                      child: Opacity(
                        opacity: phase(210, 85),
                        child: Transform.rotate(
                          alignment: _coinCenter,
                          angle: 3 * (drop - 1),
                          child: Transform.scale(
                            alignment: _coinCenter,
                            scaleX:
                                (.64 + .36 * drop) *
                                (1 - .85 * pow(sin(pi * drop), 2)),
                            scaleY: .64 + .36 * drop,
                            child: coin,
                          ),
                        ),
                      ),
                    ),
                    front,
                    Transform.scale(scale: impact, child: glints),
                    if (impact > 0 && impact < 1)
                      for (final side in [-1, 1])
                        Positioned(
                          top: (side < 0 ? 35 : 6) - 42 * impact,
                          left: 44 + side * (67 + 10 * impact),
                          child: Transform.scale(
                            scale: flash,
                            child: SvgPicture.string(
                              _walletSpark,
                              width: 20,
                              height: 20,
                              excludeFromSemantics: true,
                            ),
                          ),
                        ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _AccountAmount extends StatefulWidget {
  const _AccountAmount({required this.initial, required this.balance});
  final String initial;
  final double balance;
  @override
  State<_AccountAmount> createState() => _AccountAmountState();
}

class _AccountAmountState extends State<_AccountAmount>
    with SingleTickerProviderStateMixin {
  late final _stepMotion = AnimationController(
    vsync: this,
    value: 1,
    duration: const Duration(milliseconds: 240),
  );
  int _direction = 0;

  static const _min = 100, _max = 200000, _step = 500;
  static const _gold = Color(0xFFFFB300), _ink = Color(0xFF49220F);
  late final _controller = TextEditingController(text: widget.initial);
  final _focus = FocusNode();
  bool _submitted = false;
  int? get _amount => int.tryParse(_controller.text);
  @override
  void dispose() {
    _stepMotion.dispose();
    _focus.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _setAmount(int value, {int direction = 0}) {
    _direction = direction;
    if (direction == 0 || MediaQuery.disableAnimationsOf(context)) {
      _stepMotion.value = 1;
    } else {
      _stepMotion.forward(from: 0);
    }
    _focus.unfocus();
    setState(() => _controller.text = value.clamp(_min, _max).toString());
  }

  Widget _stepButton(int delta) {
    final plus = delta > 0;
    final value = _amount ?? 0;
    final enabled = plus ? value < _max : value > _min;
    return AnimatedBuilder(
      animation: _stepMotion,
      builder: (context, child) {
        final t = _direction == delta.sign ? _stepMotion.value : 1.0;
        final press = t < .25
            ? Curves.easeOut.transform(t / .25)
            : 1 - Curves.easeOutBack.transform((t - .25) / .75);
        return Transform.scale(
          key: ValueKey(plus ? 'topup-plus-scale' : 'topup-minus-scale'),
          scale: 1 - .17 * press,
          transformHitTests: false,
          child: child,
        );
      },
      child: IconButton(
        key: ValueKey(plus ? 'topup-plus' : 'topup-minus'),
        tooltip: _accountText(plus ? 'stepUp' : 'stepDown'),
        style: IconButton.styleFrom(
          backgroundColor: plus ? _gold : const Color(0xFFF6EEE4),
          foregroundColor: _ink,
          minimumSize: const Size.square(44),
        ),
        onPressed: enabled
            ? () => _setAmount((_amount ?? 0) + delta, direction: delta.sign)
            : null,
        icon: Icon(plus ? Icons.add_rounded : Icons.remove_rounded, size: 24),
      ),
    );
  }

  Widget _movingAmount(Widget amount) {
    return AnimatedBuilder(
      animation: _stepMotion,
      child: amount,
      builder: (context, child) {
        final progress = Curves.easeOutBack.transform(_stepMotion.value);
        return Transform.translate(
          key: const ValueKey('topup-amount-slide'),
          offset: Offset(0, _direction * 11 * (1 - progress)),
          child: child,
        );
      },
    );
  }

  Widget _preset(int value) {
    final selected = _amount == value;
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? const Color(0xFFFFEDBB) : Colors.white,
        shape: StadiumBorder(
          side: BorderSide(
            color: selected ? _gold : const Color(0xFFEBDDCB),
            width: selected ? 1.5 : 1,
          ),
        ),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: () => _setAmount(value),
          child: Container(
            constraints: const BoxConstraints(minWidth: 84, minHeight: 44),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Text(
              _accountMoney(value.toDouble()),
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: _ink,
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final amount = _amount;
    final valid = amount != null && amount >= _min && amount <= _max;
    final showError = !valid && _controller.text.isNotEmpty;
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final narrow = MediaQuery.sizeOf(context).width < 350;
    return Padding(
      padding: EdgeInsets.only(bottom: keyboard),
      child: SingleChildScrollView(
        child: Stack(
          alignment: Alignment.topCenter,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 50),
              child: Material(
                color: const Color(0xFFFFF9F1),
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(28),
                ),
                child: SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 55, 16, 18),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          _accountText('topup'),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 19,
                            color: _ink,
                          ),
                        ),
                        const SizedBox(height: 17),
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(22),
                          ),
                          child: Row(
                            children: [
                              _stepButton(-_step),
                              Expanded(
                                child: ListenableBuilder(
                                  listenable: _focus,
                                  builder: (context, child) {
                                    final size = narrow ? 21.0 : 25.0;
                                    final style = TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: size,
                                      color: _ink,
                                    );
                                    return Stack(
                                      alignment: Alignment.center,
                                      children: [
                                        Semantics(
                                          label: _accountText('amount'),
                                          child: TextField(
                                            key: const ValueKey(
                                              'personal-account-topup-amount',
                                            ),
                                            controller: _controller,
                                            focusNode: _focus,
                                            keyboardType: TextInputType.number,
                                            textAlign: TextAlign.center,
                                            style: _focus.hasFocus
                                                ? style
                                                : style.copyWith(
                                                    color: Colors.transparent,
                                                  ),
                                            inputFormatters: [
                                              FilteringTextInputFormatter
                                                  .digitsOnly,
                                            ],
                                            onChanged: (_) => setState(() {}),
                                            onTapOutside: (_) =>
                                                _focus.unfocus(),
                                            decoration: const InputDecoration(
                                              isCollapsed: true,
                                              enabledBorder: InputBorder.none,
                                              focusedBorder: InputBorder.none,
                                              border: InputBorder.none,
                                              contentPadding: EdgeInsets.zero,
                                              hintText: '',
                                              filled: false,
                                            ),
                                          ),
                                        ),
                                        if (!_focus.hasFocus)
                                          IgnorePointer(
                                            child: ExcludeSemantics(
                                              child: _movingAmount(
                                                FittedBox(
                                                  fit: BoxFit.scaleDown,
                                                  child: Text(
                                                    amount == null
                                                        ? '— ₸'
                                                        : _accountMoney(
                                                            amount.toDouble(),
                                                          ),
                                                    style: style,
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                      ],
                                    );
                                  },
                                ),
                              ),
                              _stepButton(_step),
                            ],
                          ),
                        ),
                        const SizedBox(height: 9),
                        Text(
                          _accountText(showError ? 'invalid' : 'range'),
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 12,
                            color: showError
                                ? const Color(0xFFAB301D)
                                : const Color(0xFF806352),
                          ),
                        ),
                        const SizedBox(height: 14),
                        Wrap(
                          alignment: WrapAlignment.spaceEvenly,
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            for (final value in [1000, 2000, 5000])
                              _preset(value),
                          ],
                        ),
                        const SizedBox(height: 18),
                        const Divider(height: 1, color: Color(0xFFE7D7C4)),
                        const SizedBox(height: 14),
                        Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 6,
                          children: [
                            Text(
                              _accountText('afterTopup'),
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: _ink,
                              ),
                            ),
                            Semantics(
                              liveRegion: true,
                              child: Text(
                                valid
                                    ? _accountMoney(widget.balance + amount)
                                    : '—',
                                key: const ValueKey('topup-projected-balance'),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 20,
                                  color: _ink,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        _AccountButton(
                          key: const ValueKey('account-confirm-amount'),
                          label: valid
                              ? _accountText('topupValue').replaceAll(
                                  '{amount}',
                                  _accountMoney(amount.toDouble()),
                                )
                              : _accountText('topup'),
                          onTap: valid
                              ? () {
                                  if (_submitted) return;
                                  _submitted = true;
                                  Navigator.pop(context, amount);
                                }
                              : null,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              top: 60,
              right: 12,
              child: IconButton(
                style: IconButton.styleFrom(
                  backgroundColor: const Color(0xFFF3EADD),
                  foregroundColor: _ink,
                ),
                icon: const Icon(Icons.close, size: 20),
                tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                onPressed: () => Navigator.pop(context),
              ),
            ),
            const _TopupWallet(),
          ],
        ),
      ),
    );
  }
}

// Same damped motion for the moving filter and the transaction icons.
double _historySpring(double t) =>
    t >= 1 ? 1 : 1 - exp(-6.8 * t) * (cos(10 * t) + .68 * sin(10 * t));

class _HistoryFilters extends StatefulWidget {
  const _HistoryFilters({required this.selected, required this.onSelect});
  final String selected;
  final ValueChanged<String> onSelect;

  @override
  State<_HistoryFilters> createState() => _HistoryFiltersState();
}

class _HistoryFiltersState extends State<_HistoryFilters>
    with SingleTickerProviderStateMixin {
  final _strip = GlobalKey();
  final _keys = {
    for (final kind in ['all', 'topup', 'payment', 'refund']) kind: GlobalKey(),
  };
  late final AnimationController _motion;
  @override
  void initState() {
    super.initState();
    _motion =
        AnimationController(
          vsync: this,
          duration: const Duration(milliseconds: 540),
        )..addStatusListener((status) {
          if (status == AnimationStatus.completed && mounted) {
            setState(() => _flight = null);
          }
        });
  }

  _HistoryIndicator? _flight;

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }

  void _select(String kind) {
    if (kind == widget.selected) return;
    if (!BulkaMotion.reduced(context)) {
      final strip = _strip.currentContext!.findRenderObject()! as RenderBox;
      Rect bounds(String key) {
        final box =
            _keys[key]!.currentContext!.findRenderObject()! as RenderBox;
        return box.localToGlobal(Offset.zero, ancestor: strip) & box.size;
      }

      // Continue from the visible position when taps overlap.
      final start = _flight?.rect ?? bounds(widget.selected);
      _flight = _HistoryIndicator(start, bounds(kind), _motion);
      _motion.forward(from: 0);
    }
    widget.onSelect(kind);
  }

  @override
  Widget build(BuildContext context) {
    final flight = BulkaMotion.reduced(context) ? null : _flight;
    Widget chip(String kind, bool overlay) {
      final selected = widget.selected == kind;
      final filled = overlay || (selected && flight == null);
      final label = Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
        child: Text(
          _accountText('filter_$kind'),
          style: TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 11,
            color: const Color(0xFF49220F),
          ),
        ),
      );
      if (overlay) return label;
      return Semantics(
        key: _keys[kind],
        selected: selected,
        button: true,
        child: Material(
          color: filled ? const Color(0xFFFFCF52) : Colors.white,
          animationDuration: Duration.zero,
          shape: StadiumBorder(
            side: BorderSide(
              color: filled ? Colors.transparent : const Color(0xFFEBDDCB),
            ),
          ),
          child: InkWell(
            key: ValueKey('history-filter-$kind'),
            customBorder: const StadiumBorder(),
            onTap: () => _select(kind),
            child: label,
          ),
        ),
      );
    }

    Widget strip(bool overlay) => Wrap(
      spacing: 5,
      runSpacing: 6,
      children: [for (final kind in _keys.keys) chip(kind, overlay)],
    );

    return Stack(
      key: _strip,
      children: [
        strip(false),
        // Clip the labels with the pill so text remains legible in flight.
        if (flight != null)
          Positioned.fill(
            child: IgnorePointer(
              child: ExcludeSemantics(
                child: ClipPath(
                  key: const ValueKey('history-indicator'),
                  clipper: flight,
                  child: ColoredBox(
                    color: const Color(0xFFFFCF52),
                    child: strip(true),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _HistoryIndicator extends CustomClipper<Path> {
  _HistoryIndicator(this.from, this.to, this.motion) : super(reclip: motion);
  final Rect from;
  final Rect to;
  final Animation<double> motion;

  Rect get rect {
    final t = motion.value;
    final k = _historySpring(t);
    final width = ui.lerpDouble(from.width, to.width, k)!;
    final center = Offset.lerp(from.center, to.center, k)!;
    return Rect.fromCenter(
      center: Offset(max(width / 2, center.dx), center.dy),
      width: width,
      height: ui.lerpDouble(from.height, to.height, t)! - 3.2 * sin(pi * t),
    );
  }

  @override
  Path getClip(Size size) =>
      Path()
        ..addRRect(RRect.fromRectAndRadius(rect, const Radius.circular(99)));

  @override
  bool shouldReclip(_HistoryIndicator oldClipper) => oldClipper != this;
}

class _AccountHistory extends StatefulWidget {
  const _AccountHistory({required this.entries, required this.loaded});
  final Iterable<Map> entries;
  final bool loaded;
  @override
  State<_AccountHistory> createState() => _AccountHistoryState();
}

class _AccountHistoryState extends State<_AccountHistory> {
  String _filter = 'all';
  bool _changedFilter = false;
  bool _expanded = true;

  @override
  Widget build(BuildContext context) {
    final days = <String, List<Widget>>{};
    var index = 0;
    for (final entry in widget.entries) {
      final kind = _asString(entry['kind']);
      if (_filter != 'all' &&
          _filter != kind &&
          !(_filter == 'refund' && kind == 'reversal')) {
        continue;
      }
      final date = DateTime.tryParse(_asString(entry['createdAt']))?.toLocal();
      final key = date == null ? '' : _historyDay(date);
      (days[key] ??= []).add(_entry(entry, kind, date, index++));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                _accountText('history'),
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 18,
                ),
              ),
            ),
            IconButton(
              tooltip: _accountText('filters'),
              onPressed: () => setState(() {
                _expanded = !_expanded;
                if (!_expanded && _filter != 'all') {
                  _changedFilter = true;
                  _filter = 'all';
                }
              }),
              icon: const Icon(Icons.tune_rounded, size: 21),
              style: IconButton.styleFrom(
                backgroundColor: const Color(0xFFF4EADC),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(13),
                ),
              ),
            ),
          ],
        ),
        if (_expanded)
          Padding(
            padding: const EdgeInsets.only(top: 8, bottom: 4),
            child: _HistoryFilters(
              selected: _filter,
              onSelect: (kind) => setState(() {
                _changedFilter = true;
                _filter = kind;
              }),
            ),
          ),
        if (BulkaMotion.reduced(context))
          _list(days)
        else
          AnimatedSize(
            duration: const Duration(milliseconds: 270),
            alignment: Alignment.topCenter,
            curve: Curves.easeOutCubic,
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 150),
              layoutBuilder: (current, previous) => Stack(
                alignment: Alignment.topCenter,
                children: [
                  if (previous.isNotEmpty)
                    ExcludeSemantics(
                      key: previous.last.key,
                      child: previous.last,
                    ),
                  if (current != null)
                    ExcludeSemantics(
                      key: current.key,
                      excluding: false,
                      child: current,
                    ),
                ],
              ),
              child: _list(days),
            ),
          ),
      ],
    );
  }

  Widget _list(Map<String, List<Widget>> days) {
    final rows = <Widget>[];
    var index = 0;
    for (final day in days.entries) {
      if (day.key.isNotEmpty) {
        rows.add(
          _appear(
            index,
            Padding(
              padding: const EdgeInsets.only(top: 18, bottom: 3),
              child: Text(
                day.key,
                style: const TextStyle(
                  color: Color(0xFF785840),
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        );
      }
      for (var i = 0; i < day.value.length; i++) {
        if (i > 0) {
          rows.add(
            _appear(
              index,
              const Divider(height: 1, color: Color(0xFFEEE2D4)),
              distance: 0,
            ),
          );
        }
        rows.add(day.value[i]);
        index++;
      }
    }
    if (widget.loaded && rows.isEmpty) {
      rows.add(
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 24),
          child: Text(_accountText('empty')),
        ),
      );
    }
    return Column(
      key: ValueKey('history-list-$_filter'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: rows,
    );
  }

  // Stagger only the visible portion. Long statements must not wait for every row.
  Widget _appear(
    int index,
    Widget child, {
    int delay = 0,
    bool pop = false,
    double distance = 12,
  }) {
    if (index >= 8 || BulkaMotion.reduced(context)) return child;
    final start = (_changedFilter ? 105 : 0) + index * 73 + delay;
    final duration = pop ? 360 : 305;
    return TweenAnimationBuilder<double>(
      duration: Duration(milliseconds: start + duration),
      tween: Tween(begin: 0.0, end: 1.0),
      child: child,
      builder: (_, time, content) {
        final progress = ((time * (start + duration) - start) / duration).clamp(
          0.0,
          1.0,
        );
        final k = Curves.easeOutCubic.transform(progress);
        return Opacity(
          opacity: k,
          child: pop
              ? Transform.scale(scale: _historySpring(progress), child: content)
              : Transform.translate(
                  offset: Offset(0, distance * (1 - k)),
                  child: content,
                ),
        );
      },
    );
  }

  Widget _entry(Map entry, String kind, DateTime? date, int index) {
    final amount = _asDouble(entry['amount']);
    final number = _asString(entry['orderNumber']).trim();
    final description = _accountText(kind == 'topup' ? 'topupEntry' : kind);
    final label = '$description${number.isEmpty ? '' : ' №$number'}';
    final time = date == null
        ? ''
        : '${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
    const green = Color(0xFF17734E);
    final value = _appear(
      index,
      Text(
        '${amount > 0 ? '+' : ''}${_accountMoney(amount)}',
        style: TextStyle(
          fontWeight: FontWeight.w700,
          fontSize: 14,
          color: amount > 0 ? green : const Color(0xFF49220F),
        ),
      ),
      delay: 103,
      distance: 20,
    );
    final compact =
        MediaQuery.textScalerOf(context).scale(14) > 17 ||
        MediaQuery.sizeOf(context).width < 340;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: [
          _appear(
            index,
            CircleAvatar(
              radius: 19,
              backgroundColor: kind == 'topup'
                  ? const Color(0xFFE4F5E9)
                  : kind == 'payment'
                  ? const Color(0xFFFFEDC7)
                  : const Color(0xFFF2E9DF),
              child: Icon(
                kind == 'topup'
                    ? Icons.add_rounded
                    : kind == 'payment'
                    ? Icons.shopping_bag_outlined
                    : Icons.replay_rounded,
                color: kind == 'topup' ? green : const Color(0xFF653317),
                size: 21,
              ),
            ),
            pop: true,
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _appear(
                  index,
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        label,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                        ),
                      ),
                      if (time.isNotEmpty)
                        Text(
                          time,
                          style: const TextStyle(
                            color: Color(0xFF81695B),
                            fontSize: 12,
                          ),
                        ),
                    ],
                  ),
                  delay: 45,
                  distance: 14,
                ),
                if (compact) value,
              ],
            ),
          ),
          if (!compact) ...[
            const SizedBox(width: 6),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 126),
              child: FittedBox(fit: BoxFit.scaleDown, child: value),
            ),
          ],
        ],
      ),
    );
  }
}

class _AccountPattern extends StatelessWidget {
  const _AccountPattern();
  @override
  Widget build(BuildContext context) => const DecoratedBox(
    decoration: BoxDecoration(
      color: Color(0xFFFFBC10),
      image: DecorationImage(
        image: AssetImage('assets/brand/launch-brandbook-pattern.webp'),
        alignment: Alignment.topRight,
        repeat: ImageRepeat.repeat,
        scale: 2.18,
        fit: BoxFit.none,
      ),
    ),
    child: DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [Color(0xFFFFCE53), Color(0xAAFFB810)],
          stops: [.32, 1.0],
        ),
      ),
    ),
  );
}

AppBar _accountBar(BuildContext context,{VoidCallback? back}){const cocoa=Color(0xff542712); const gold=Color(0xffffbc10); return AppBar(leading: back == null ? null : BackButton(onPressed:back),
        backgroundColor: gold,
        flexibleSpace: const SizedBox.expand(child: _AccountPattern()),
        elevation: 0,
        systemOverlayStyle: SystemUiOverlayStyle.dark,
        foregroundColor: cocoa,
        iconTheme: const IconThemeData(color: cocoa),
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        centerTitle: true,
        title: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            _accountText('title'),
            style: const TextStyle(
              color: cocoa,
              fontWeight: FontWeight.w700,
              fontSize: 18,
            ),
          ),
        ),
       );
}
