part of '../main.dart';

String _accountText(String key) {
  const labels = {
    'deliveryAsap': [
      'Доставим как можно скорее. Заказ поступит на кухню после оплаты.',
      'Мүмкіндігінше тез жеткіземіз. Төлемнен кейін тапсырыс асүйге түседі.',
      'Delivery as soon as possible. Your order reaches the kitchen after payment.',
    ],
    'title': ['Личный счёт', 'Жеке шот', 'Personal account'],
    'topup': ['Пополнить счёт', 'Шотты толтыру', 'Top up'],
    'amount': [
      'Сумма, ₸ (100–200 000)',
      'Сома, ₸ (100–200 000)',
      'Amount, ₸ (100–200,000)',
    ],
    'invalid': [
      'Введите целую сумму от 100 до 200 000 ₸',
      '100-ден 200 000 ₸-ге дейінгі бүтін соманы енгізіңіз',
      'Enter a whole amount from 100 to 200,000 ₸',
    ],
    'blocked': [
      'Операции приостановлены. Обратитесь в поддержку.',
      'Операциялар тоқтатылды. Қолдау қызметіне хабарласыңыз.',
      'Transactions are paused. Contact support.',
    ],
    'unavailable': [
      'Личный счёт временно недоступен',
      'Жеке шот уақытша қолжетімсіз',
      'Personal account is temporarily unavailable',
    ],
    'history': [
      'История операций',
      'Операциялар тарихы',
      'Transaction history',
    ],
    'empty': [
      'Операций пока нет',
      'Әзірге операциялар жоқ',
      'No transactions yet',
    ],
    'refresh': ['Обновить', 'Жаңарту', 'Refresh'],
    'pending': [
      'Проверяем пополнение',
      'Толықтыруды тексеріп жатырмыз',
      'Checking top-up',
    ],
    'continue': [
      'Продолжить пополнение',
      'Толықтыруды жалғастыру',
      'Continue top-up',
    ],
    'credited': [
      'Деньги зачислены на личный счёт',
      'Ақша жеке шотқа түсті',
      'Funds credited to your personal account',
    ],
    'failed': [
      'Пополнение не прошло',
      'Толықтыру орындалмады',
      'Top-up failed',
    ],
    'reversed': [
      'Банк отменил пополнение',
      'Банк толықтыруды қайтарды',
      'Bank reversed the top-up',
    ],
    'returnToCheckout': [
      'Вернуться к заказу',
      'Тапсырысқа оралу',
      'Back to order',
    ],
    'checkoutTopupWebHint': [
      'После оплаты вернитесь во вкладку с заказом.',
      'Төлемнен кейін тапсырыс қойындысына оралыңыз.',
      'After paying, return to the order tab.',
    ],
    'payment': ['Заказ', 'Тапсырыс', 'Order'],
    'refund': ['Возврат', 'Қайтарым', 'Refund'],
    'topupEntry': ['Пополнение', 'Толықтыру', 'Top-up'],
    'otherCard': [
      'Оплатить другой картой',
      'Басқа картамен төлеу',
      'Pay with another card',
    ],
    'payByCard': ['Оплатить картой', 'Картамен төлеу', 'Pay by card'],
    'shortfall': [
      'Не хватает {amount}',
      '{amount} жетіспейді',
      '{amount} short',
    ],
    'topupShortfall': [
      'Пополнить на {amount}',
      '{amount} толтыру',
      'Top up {amount}',
    ],
    'reversal': ['Списание', 'Есептен шығару', 'Debit'],
    'balance': ['Баланс', 'Теңгерім', 'Balance'],
  };
  return labels[key]?[AppLang.current == 'kk'
          ? 1
          : AppLang.current == 'en'
          ? 2
          : 0] ??
      key;
}

String _accountMoney(double amount) {
  final minor = (amount.abs() * 100).round();
  final decimals = minor % 100;
  final separator = AppLang.current == 'en' ? '.' : ',';
  return '${amount < 0 ? '−' : ''}${_formatCartMoney(minor ~/ 100)}'
      '${decimals == 0 ? '' : '$separator${decimals.toString().padLeft(2, '0')}'} ₸';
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
  final status = _asString(result['paymentStatus']).toLowerCase();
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
                  : '${_accountText('balance')}: ${_asDouble(account['balance']).toStringAsFixed(2)} ₸',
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

class PersonalAccountScreen extends StatefulWidget {
  const PersonalAccountScreen({
    required this.api,
    this.initialTopupId,
    this.initialBalance,
    this.checkoutTopupAmount,
    super.key,
  });
  final BulkaApiClient api;
  final String? initialTopupId;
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
  String? _requestId;
  String? _topupId;
  String? _resumeUrl;
  double? _cachedBalance;
  bool _busy = false;
  bool _restoring = true;
  bool _checking = false;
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
    _cachedBalance = widget.initialBalance;
    _amount = TextEditingController(
      text: (widget.checkoutTopupAmount ?? 1000).toString(),
    );
    _live = _LiveRefresh(
      widget.api,
      {'personal-account.updated'},
      _loadAccount,
      active: () => _current && _visible,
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
    _timer ??= Timer.periodic(const Duration(seconds: 5), (_) {
      unawaited(_checkPending());
    });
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
        if (saved?.amount != null) {
          _amount.text = saved!.amount.toString();
        }
        _restoring = false;
      });
    } catch (error) {
      if (_current) {
        setState(() {
          _topupId ??= widget.initialTopupId;
          _restoring = false;
          _error = localizeErrorMessage(error);
        });
      }
    }
    _updatePolling();
    await _checkPending();
  }

  Future<bool> _persist(String requestId, int amount) async {
    final prefs = await SharedPreferences.getInstance();
    final saved = _savedAccountTopup(prefs, _session);
    if (saved != null &&
        (saved.requestId != requestId ||
            (saved.amount != null && saved.amount != amount))) {
      return false;
    }
    final stored = await prefs.setString(
      _key,
      jsonEncode({
        'requestId': requestId,
        'topupId': _topupId,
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
    _checking = true;
    try {
      final result = _requestId != null
          ? await widget.api.recoverPersonalAccountTopup(_requestId!)
          : await widget.api.checkPersonalAccountTopup(_topupId!, resume: true);
      if (_current) await _applyTopupStatus(result);
    } catch (e) {
      if (!_current) return;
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
      _checking = false;
    }
  }

  Future<void> _applyTopupStatus(Map<String, dynamic> result) async {
    final id = _asString(result['operationId']);
    final status = _terminalAccountTopupStatus(result);
    if (status != null) {
      final prefs = await SharedPreferences.getInstance();
      final saved = _savedAccountTopup(prefs, _session);
      if ((_requestId != null && saved?.requestId == _requestId) ||
          (_topupId != null && saved?.operationId == _topupId)) {
        await prefs.remove(_key);
      }
      if (!_current) return;
      setState(() {
        _requestId = null;
        _topupId = null;
        _resumeUrl = null;
        _requestNotFound = false;
        _topupStatus = status;
        _error = null;
      });
      _updatePolling();
      _live.request(immediate: true);
      return;
    }
    final redirectUrl = _asString(result['redirectUrl']);
    final resumeUrl = redirectUrl.isEmpty ? null : redirectUrl;
    if (id == _topupId && _resumeUrl == resumeUrl && !_requestNotFound) return;
    setState(() {
      final amount = result['amount'];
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
    if (!_current || _busy || _checking || _restoring) return;
    if (_pending && _resumeUrl == null && !_requestNotFound) return;
    final amount = int.tryParse(_amount.text.trim());
    if (amount == null || amount < 100 || amount > 200000) {
      unawaited(BulkaMotion.error());
      setState(() => _error = _accountText('invalid'));
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _topupStatus = null;
    });
    _updatePolling();
    try {
      if (_resumeUrl == null) {
        final requestId = _requestId ?? _newCheckoutId();
        if (!await _persist(requestId, amount)) {
          await _restore();
          return;
        }
        if (!_current) return;
        setState(() {
          _requestId = requestId;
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
        await Navigator.of(context).push<FortePaymentResult>(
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
      }
    } catch (e) {
      if (_current && !_pending) {
        setState(() => _error = localizeErrorMessage(e));
      }
    } finally {
      if (_current) {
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
    final status = _pending ? 'pending' : _topupStatus;
    final returnToOrder =
        widget.checkoutTopupAmount != null && status == 'credited';
    final ready = !_busy && !_restoring;
    final canSubmit =
        ready &&
        (_pending
            ? _resumeUrl != null || (enabled && _requestNotFound)
            : enabled);
    final error = _error ?? _loadError;
    return Scaffold(
      appBar: AppBar(title: Text(_accountText('title'))),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(24),
          children: [
            AnimatedSwitcher(
              duration: BulkaMotion.duration(
                context,
                const Duration(milliseconds: 180),
              ),
              child: account != null || _cachedBalance != null
                  ? Align(
                      key: const ValueKey('personal-account-balance'),
                      alignment: Alignment.centerLeft,
                      child: Text(
                        _accountMoney(
                          _cachedBalance ?? _asDouble(account?['balance']),
                        ),
                        style: const TextStyle(
                          fontSize: 34,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    )
                  : _loadError != null
                  ? const Text('—', style: TextStyle(fontSize: 34))
                  : const Align(
                      key: ValueKey('personal-account-balance-loading'),
                      alignment: Alignment.centerLeft,
                      child: SizedBox.square(
                        dimension: 32,
                        child: CircularProgressIndicator(strokeWidth: 3),
                      ),
                    ),
            ),
            const SizedBox(height: 24),
            if (account?['blocked'] == true) Text(_accountText('blocked')),
            if (account != null && account['enabled'] != true)
              Text(_accountText('unavailable')),
            if (!returnToOrder)
              TextField(
                key: const ValueKey('personal-account-topup-amount'),
                controller: _amount,
                enabled: enabled && ready && !_pending,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                onChanged: (_) {
                  if (_error == _accountText('invalid')) {
                    setState(() => _error = null);
                  }
                },
                decoration: InputDecoration(
                  labelText: _accountText('amount'),
                  errorText: _error == _accountText('invalid') ? _error : null,
                ),
              ),
            const SizedBox(height: 12),
            if (!returnToOrder && (canSubmit || !_pending || _busy))
              FilledButton(
                key: const ValueKey('personal-account-topup'),
                onPressed: canSubmit ? _topUp : null,
                child: Text(_accountText(_pending ? 'continue' : 'topup')),
              ),
            if (status != null)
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
                ),
              ),
            if (returnToOrder)
              FilledButton(
                onPressed: () => Navigator.of(context).pop(),
                child: Text(_accountText('returnToCheckout')),
              ),
            if (error != null && error != _accountText('invalid'))
              Text(
                error,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            const SizedBox(height: 24),
            Text(
              _accountText('history'),
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 20),
            ),
            if (account != null && entries.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Text(_accountText('empty')),
              ),
            for (final entry in entries.whereType<Map>())
              _historyEntry(context, entry),
          ],
        ),
      ),
    );
  }

  Widget _historyEntry(BuildContext context, Map entry) {
    final amount = _asDouble(entry['amount']);
    final amountText = '${amount > 0 ? '+' : ''}${_accountMoney(amount)}';
    final kind = _asString(entry['kind']);
    final number = _asString(entry['orderNumber']).trim();
    final description = _accountText(kind == 'topup' ? 'topupEntry' : kind);
    final date = DateTime.tryParse(_asString(entry['createdAt']))?.toLocal();
    final localizations = MaterialLocalizations.of(context);
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: CircleAvatar(
        backgroundColor: context.bulkaColors.surfaceCream,
        foregroundColor: context.bulkaColors.brandBrown,
        child: Icon(amount > 0 ? Icons.add_rounded : Icons.remove_rounded),
      ),
      title: Text(
        '$amountText · $description${number.isEmpty ? '' : ' №$number'}',
      ),
      subtitle: date == null
          ? null
          : Text(
              '${localizations.formatShortDate(date)} · '
              '${localizations.formatTimeOfDay(TimeOfDay.fromDateTime(date), alwaysUse24HourFormat: true)}',
            ),
    );
  }
}
