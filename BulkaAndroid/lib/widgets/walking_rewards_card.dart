part of '../main.dart';

String _walkingText(String ru, String kk) => AppLang.current == 'kk' ? kk : ru;

class WalkingRewardsCard extends StatefulWidget {
  const WalkingRewardsCard({
    required this.api,
    required this.onReward,
    super.key,
  });
  final BulkaApiClient api;
  final Future<void> Function() onReward;
  @override
  State<WalkingRewardsCard> createState() => _WalkingRewardsCardState();
}

class _WalkingRewardsCardState extends State<WalkingRewardsCard>
    with WidgetsBindingObserver {
  bool _supported = false;
  bool _consent = false;
  bool _busy = false;
  bool _disconnecting = false;
  bool _failed = false;
  bool _permission = false;
  bool _iosDenied = false;
  bool _requiresPlayServicesUpdate = false;
  String? _failureMessage;
  Timer? _pollTimer;
  bool _loading = false;
  bool _visible = false;
  bool _foreground = true;
  bool _inViewport = true;
  ScrollPosition? _scrollPosition;
  bool _viewportCheckScheduled = false;
  String? _sessionScope;
  WalkingProgress? _orbit;

  Future<void> _celebrate(
    WalkingProgress earned,
    String scope,
    bool Function() current,
  ) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final key = 'walking_orbit_${digests.sha256.convert(utf8.encode(scope))}';
      if (!current() || !_canRefresh || prefs.getString(key) == earned.date)
        return;
      if (!BulkaMotion.reduced(context)) setState(() => _orbit = earned);
      await prefs.setString(key, earned.date);
    } catch (_) {
      // The celebration must not affect credit or balance refresh.
    }
  }

  int _revision = 0;

  bool get _canRefresh =>
      mounted &&
      _visible &&
      _foreground &&
      _inViewport &&
      widget.api.isAuthenticated;

  @override
  void initState() {
    super.initState();
    _sessionScope = widget.api.sessionCacheScope;
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    _foreground = lifecycle == null || lifecycle == AppLifecycleState.resumed;
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final position = Scrollable.maybeOf(context)?.position;
    if (!identical(position, _scrollPosition)) {
      _scrollPosition?.removeListener(_scheduleViewportCheck);
      _scrollPosition = position;
      _scrollPosition?.addListener(_scheduleViewportCheck);
    }
    _scheduleViewportCheck();
    final visible =
        TickerMode.of(context) && (ModalRoute.isCurrentOf(context) ?? true);
    if (visible == _visible) return;
    _visible = visible;
    _updatePolling();
    if (_canRefresh) unawaited(_load());
  }

  @override
  void didUpdateWidget(covariant WalkingRewardsCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.api, widget.api) ||
        _sessionScope != widget.api.sessionCacheScope) {
      _orbit = null;
      _sessionScope = widget.api.sessionCacheScope;
      _iosDenied = false;
      _revision++;
      _supported = false;
      _consent = false;
      _failed = false;
      _busy = false;
      _disconnecting = false;
      _updatePolling();
      if (_canRefresh) unawaited(_load());
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    _updatePolling();
    if (_canRefresh) unawaited(_load());
  }

  void _updatePolling() {
    if (!_canRefresh ||
        !_supported ||
        !_consent ||
        _disconnecting ||
        _busy ||
        _loading) {
      _pollTimer?.cancel();
      _pollTimer = null;
      return;
    }
    final remaining = widget.api.walkingRefreshDelay;
    _pollTimer ??= Timer(
      remaining > Duration.zero ? remaining : const Duration(minutes: 1),
      () {
        _pollTimer = null;
        if (_canRefresh) unawaited(_load());
      },
    );
  }

  void _scheduleViewportCheck() {
    if (_viewportCheckScheduled) return;
    _viewportCheckScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _viewportCheckScheduled = false;
      if (!mounted) return;
      final box = context.findRenderObject();
      if (box is! RenderBox ||
          !box.attached ||
          !box.hasSize ||
          box.size.isEmpty) {
        return;
      }
      final visible = (box.localToGlobal(Offset.zero) & box.size).overlaps(
        Offset.zero & MediaQuery.sizeOf(context),
      );
      if (visible == _inViewport) return;
      _inViewport = visible;
      _updatePolling();
      if (_canRefresh) unawaited(_load());
    });
  }

  @override
  void dispose() {
    _revision++;
    _pollTimer?.cancel();
    _scrollPosition?.removeListener(_scheduleViewportCheck);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _load() async {
    if (_busy || _loading || !_canRefresh) return;
    _loading = true;
    final revision = _revision;
    final api = widget.api;
    final session = widget.api.sessionCacheScope;
    bool isCurrent() =>
        _canRefresh &&
        revision == _revision &&
        identical(api, widget.api) &&
        session == api.sessionCacheScope;
    try {
      final capabilities = await WalkingRewardsNative.capabilities();
      final consent = await api.walkingConsent();
      if (!isCurrent() || _busy) return;
      setState(() {
        _supported = capabilities['supported'] == true;
        _consent = consent;
        _requiresPlayServicesUpdate =
            capabilities['requiresPlayServicesUpdate'] == true;
        _permission =
            consent &&
            capabilities['authorized'] != true &&
            !_requiresPlayServicesUpdate;
        if (!_permission) _iosDenied = false;
        if (_permission) _failed = true;
      });
      _updatePolling();
      if (_supported &&
          consent &&
          !_requiresPlayServicesUpdate &&
          capabilities['authorized'] == true) {
        await _sync();
      }
    } catch (_) {
      if (isCurrent()) setState(() => _failed = true);
    } finally {
      _loading = false;
      if (mounted) {
        _updatePolling();
        _scheduleViewportCheck();
        if (revision != _revision && _canRefresh) unawaited(_load());
      }
    }
  }

  Future<void> _connect() async {
    if (_busy || !_canRefresh) return;
    final revision = _revision;
    final api = widget.api;
    final session = widget.api.sessionCacheScope;
    final allowed = await showModalBottomSheet<bool>(
      context: context,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _walkingText('Шаги за бонусы', 'Қадамдар үшін бонустар'),
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 12),
                Text(
                  WalkingRewardsNative.isAndroid
                      ? _walkingText(
                          'После подключения телефон считает шаги в фоне. Bulka получает число шагов за день и дату для начисления бонусов. Отключить можно здесь.',
                          'Қосылғаннан кейін телефон қадамдарды фондық режимде санайды. Bulka бонус есептеу үшін күндік қадам санын және күнін алады. Осы жерден өшіруге болады.',
                        )
                      : _walkingText(
                          'Разрешите доступ к шагомеру iPhone. Для начисления Bulka получит число шагов и дату. Ручные записи и маршруты не передаются.',
                          'iPhone қадам санағышына рұқсат беріңіз. Бонус есептеу үшін Bulka қадам санын және күнін алады. Қолмен енгізілген жазбалар мен бағыттар жіберілмейді.',
                        ),
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: () => Navigator.pop(context, true),
                  child: Text(
                    _walkingText(
                      'Разрешить и подключить',
                      'Рұқсат беру және қосу',
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: Text(_walkingText('Не сейчас', 'Қазір емес')),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (allowed != true ||
        !mounted ||
        revision != _revision ||
        !identical(api, widget.api) ||
        session != widget.api.sessionCacheScope) {
      return;
    }
    try {
      await api.setWalkingConsent(true);
      if (!mounted ||
          revision != _revision ||
          !identical(api, widget.api) ||
          session != widget.api.sessionCacheScope) {
        return;
      }
      setState(() => _consent = true);
      _updatePolling();
      await _sync(requestPermission: true, connecting: true);
    } catch (_) {
      if (mounted && revision == _revision && identical(api, widget.api)) {
        setState(() => _failed = true);
      }
    }
  }

  Future<void> _sync({
    bool requestPermission = false,
    bool connecting = false,
  }) async {
    // The confirmed consent sheet may still cover the route as it closes.
    final canConnect =
        connecting &&
        mounted &&
        _foreground &&
        (WalkingRewardsNative.isIOS || _inViewport) &&
        widget.api.isAuthenticated;
    if (_busy || (!_canRefresh && !canConnect) || !_consent || _disconnecting) {
      return;
    }
    final revision = _revision;
    final api = widget.api;
    final session = widget.api.sessionCacheScope;
    final previous = api.walkingProgress.value;
    bool isCurrent() =>
        mounted &&
        revision == _revision &&
        identical(api, widget.api) &&
        session == widget.api.sessionCacheScope &&
        _consent &&
        !_disconnecting;
    setState(() {
      _busy = true;
      _failed = false;
      _permission = false;
      _failureMessage = null;
    });
    _updatePolling();
    try {
      await api.syncWalking(requestPermission: requestPermission);
      // A throttled call shares the last outcome. Reopening the card must not
      // clear a failure before a real native/server sync has succeeded.
      final failure = api.walkingSyncFailure;
      if (failure != null) throw failure;
      // A balance refresh cannot turn an accepted step measurement into a
      // failed sync. Keep the confirmed progress if this separate read fails.
      final progress = api.walkingProgress.value;
      if (isCurrent() &&
          progress?.rewarded == true &&
          (previous?.date != progress?.date || previous?.rewarded != true)) {
        if (progress != null &&
            progress.steps >= 10000 &&
            progress.creditedAmount > 0 &&
            session != null) {
          unawaited(_celebrate(progress, session, isCurrent));
        }
        try {
          await widget.onReward();
        } catch (_) {}
      }
    } on PlatformException catch (error) {
      if (isCurrent()) {
        setState(() {
          _failed = true;
          _permission = error.code == 'WALKING_PERMISSION';
          _iosDenied = WalkingRewardsNative.isIOS && _permission;
          _requiresPlayServicesUpdate =
              error.code == 'WALKING_PLAY_SERVICES_UPDATE';
          if (error.code == 'WALKING_BUSY') {
            _failureMessage = _walkingText(
              WalkingRewardsNative.isAndroid
                  ? 'Проверка ещё идёт. Шаги обновятся автоматически.'
                  : 'Проверка iPhone ещё идёт. Шаги обновятся автоматически.',
              WalkingRewardsNative.isAndroid
                  ? 'Тексеру жүріп жатыр. Қадамдар автоматты жаңартылады.'
                  : 'iPhone тексеріліп жатыр. Қадамдар автоматты жаңартылады.',
            );
          }
        });
      }
    } on TimeoutException {
      if (isCurrent()) {
        setState(() {
          _failed = true;
          _failureMessage = _walkingText(
            'Проверка заняла больше времени. Шаги обновятся автоматически.',
            'Тексеру ұзаққа созылды. Қадамдар автоматты жаңартылады.',
          );
        });
      }
    } catch (_) {
      if (isCurrent()) setState(() => _failed = true);
    } finally {
      if (connecting &&
          WalkingRewardsNative.isIOS &&
          isCurrent() &&
          !_iosDenied) {
        final caps = await WalkingRewardsNative.capabilities();
        if (isCurrent() && caps['authorized'] != true) {
          setState(() {
            _permission = true;
            _failed = true;
          });
        }
      }
      if (mounted && revision == _revision) {
        setState(() => _busy = _disconnecting);
        _updatePolling();
      }
    }
  }

  Future<void> _disconnect() async {
    if (_disconnecting || (_busy && !WalkingRewardsNative.isAndroid)) return;
    final revision = _revision;
    final session = widget.api.sessionCacheScope;
    setState(() {
      _disconnecting = true;
      _busy = true;
      _failed = false;
      _permission = false;
    });
    _updatePolling();
    try {
      await widget.api.setWalkingConsent(false);
      if (mounted && session == widget.api.sessionCacheScope) {
        setState(() => _consent = false);
      }
    } catch (_) {
      if (mounted && session == widget.api.sessionCacheScope) {
        setState(() {
          _failed = true;
          _failureMessage = _walkingText(
            'Не удалось отключить шагомер. Повторите.',
            'Қадам санағышы өшірілмеді. Қайталаңыз.',
          );
        });
        _updatePolling();
      }
    } finally {
      if (mounted && revision == _revision) {
        setState(() {
          _disconnecting = false;
          _busy = false;
        });
        _updatePolling();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_supported || !widget.api.isAuthenticated) {
      return const SizedBox.shrink();
    }
    final colors = context.bulkaColors;
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: DecoratedBox(
        key: const ValueKey('walking-rewards-card'),
        decoration: BoxDecoration(
          color: colors.surfaceCream,
          borderRadius: BorderRadius.circular(BulkaRadii.card),
          border: Border.all(
            color: colors.cardBorder,
            width: BulkaStrokes.hairline,
          ),
          boxShadow: BulkaShadows.card,
        ),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: ValueListenableBuilder<WalkingProgress?>(
            valueListenable: widget.api.walkingProgress,
            builder: (context, progress, _) => Stack(
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _WalkingSegments(progress: progress),
                    const SizedBox(height: 12),
                    Divider(height: 1, color: colors.cardBorder),
                    if (_consent &&
                        (progress?.rewarded == true ||
                            progress?.deviceRewarded == true)) ...[
                      const SizedBox(height: 16),
                      Semantics(
                        liveRegion: true,
                        child: Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: colors.success.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(
                              BulkaRadii.control,
                            ),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                Icons.check_circle,
                                color: colors.success,
                                size: 20,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  progress?.rewarded == true
                                      ? _walkingText(
                                          '${_walkingNumber(progress!.creditedAmount)} бонусов начислено',
                                          '${_walkingNumber(progress.creditedAmount)} бонус есептелді',
                                        )
                                      : _walkingText(
                                          'Награда на этом телефоне уже получена сегодня',
                                          'Бұл телефонда бүгінгі сыйақы алынды',
                                        ),
                                  style: TextStyle(
                                    color: colors.success,
                                    fontSize: BulkaTypeScale.bodySmall,
                                    height: 1.35,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                    if (_failed) ...[
                      const SizedBox(height: 12),
                      Semantics(
                        liveRegion: true,
                        child: Text(
                          _permission &&
                                  WalkingRewardsNative.isIOS &&
                                  !_iosDenied
                              ? _walkingText(
                                  'Нажмите «Подключить шагомер» и разрешите доступ к движению и фитнесу в окне iPhone.',
                                  '«Қадам санағышын қосу» түймесін басып, iPhone терезесінде қозғалыс пен фитнеске рұқсат беріңіз.',
                                )
                              : _permission
                              ? _walkingText(
                                  WalkingRewardsNative.isAndroid
                                      ? 'Разрешите доступ к шагам в настройках телефона'
                                      : 'Настройки → Конфиденциальность и безопасность → Движение и фитнес → Bulka Bakery',
                                  WalkingRewardsNative.isAndroid
                                      ? 'Телефон баптауларында қадамдарға рұқсат беріңіз'
                                      : 'iPhone баптауларында «Қозғалыс және фитнес» рұқсатын беріңіз',
                                )
                              : _failureMessage ??
                                    _walkingText(
                                      'Не удалось обновить шаги. Обновим автоматически.',
                                      'Қадамдар жаңартылмады. Автоматты жаңартылады.',
                                    ),
                          style: TextStyle(
                            color: colors.mutedText,
                            fontSize: BulkaTypeScale.bodySmall,
                            height: 1.4,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 12),
                    if (_requiresPlayServicesUpdate) ...[
                      Text(
                        _walkingText(
                          'Обновите сервисы Google Play для шагомера',
                          'Қадам санағышы үшін Google Play қызметтерін жаңартыңыз',
                        ),
                        style: TextStyle(
                          color: colors.mutedText,
                          fontSize: BulkaTypeScale.bodySmall,
                        ),
                      ),
                      TextButton(
                        onPressed: WalkingRewardsNative.openSettings,
                        child: Text(
                          _walkingText(
                            'Обновить сервисы Google Play',
                            'Google Play қызметтерін жаңарту',
                          ),
                        ),
                      ),
                    ] else if (!_consent ||
                        (WalkingRewardsNative.isIOS &&
                            _permission &&
                            !_iosDenied))
                      FilledButton(
                        onPressed: _busy ? null : _connect,
                        child: Text(
                          _walkingText(
                            'Подключить шагомер',
                            'Қадам санағышын қосу',
                          ),
                        ),
                      )
                    else if (_permission)
                      Wrap(
                        spacing: 12,
                        runSpacing: 8,
                        children: [
                          TextButton(
                            onPressed: WalkingRewardsNative.openSettings,
                            child: Text(
                              _walkingText(
                                'Открыть настройки',
                                'Баптауларды ашу',
                              ),
                            ),
                          ),
                          if (WalkingRewardsNative.isAndroid)
                            FilledButton(
                              onPressed: _busy ? null : _connect,
                              child: Text(
                                _walkingText(
                                  'Подключить шагомер',
                                  'Қадам санағышын қосу',
                                ),
                              ),
                            ),
                        ],
                      ),
                    if (_consent)
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final caption = Text(
                            _busy
                                ? _walkingText(
                                    'Обновляем шаги…',
                                    'Қадамдар жаңартылуда…',
                                  )
                                : _walkingText(
                                    'Шаги обновляются автоматически',
                                    'Қадамдар автоматты жаңартылады',
                                  ),
                            style: TextStyle(
                              color: colors.mutedText,
                              fontSize: BulkaTypeScale.caption,
                              height: 1.4,
                            ),
                          );
                          final disconnect = TextButton(
                            onPressed:
                                _disconnecting ||
                                    (_busy && !WalkingRewardsNative.isAndroid)
                                ? null
                                : _disconnect,
                            child: Text(_walkingText('Отключить', 'Өшіру')),
                          );
                          if (MediaQuery.textScalerOf(context).scale(1) > 1.3) {
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                caption,
                                Align(
                                  alignment: Alignment.centerRight,
                                  child: disconnect,
                                ),
                              ],
                            );
                          }
                          return Row(
                            children: [
                              Expanded(child: caption),
                              const SizedBox(width: 8),
                              disconnect,
                            ],
                          );
                        },
                      ),
                  ],
                ),
                if (_orbit != null &&
                    _consent &&
                    progress?.rewarded == true &&
                    progress?.date == _orbit!.date)
                  Positioned.fill(
                    child: IgnorePointer(
                      child: _RewardOrbit(
                        amount: _orbit!.creditedAmount,
                        finished: () {
                          if (mounted) setState(() => _orbit = null);
                        },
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
}

String _walkingNumber(int steps) => steps.toString().replaceAllMapped(
  RegExp(r'\B(?=(\d{3})+(?!\d))'),
  (_) => ' ',
);

class _WalkingSegments extends StatelessWidget {
  const _WalkingSegments({required this.progress});
  final WalkingProgress? progress;

  @override
  Widget build(BuildContext context) {
    final colors = context.bulkaColors;
    final steps = progress?.steps;
    final reward = _walkingNumber(progress?.rewardAmount ?? 100);
    final body = TextStyle(color: colors.mutedText, fontSize: 12);
    final bold = TextStyle(color: colors.brandBrown, fontFamily: _headingFont);
    Widget pair(Widget left, Widget right) => Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 6,
      runSpacing: 6,
      children: [left, right],
    );
    return TweenAnimationBuilder<double>(
      key: ValueKey(('walking-progress-animation', progress?.date)),
      tween: Tween(begin: 0.0, end: (steps ?? 0).toDouble()),
      duration: BulkaMotion.duration(
        context,
        const Duration(milliseconds: 650),
      ),
      curve: Curves.easeOutCubic,
      builder: (context, value, _) {
        final count = value.round();
        final remaining = (10000 - count).clamp(0, 10000).toInt();
        final percent = (count / 100).floor().clamp(0, 100);
        final sweep = BulkaMotion.duration(
          context,
          const Duration(milliseconds: 1550),
        );
        Widget segments(double phase) {
          // Sweep once across the filled portion, including partial segments.
          final beam = -4 + phase * (8 + (steps ?? 0).clamp(0, 10000) / 500);
          return Row(
            key: const ValueKey('walking-segments'),
            children: List.generate(
              10,
              (i) => Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 1.5),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: ColoredBox(
                      color: colors.brandBrown.withValues(alpha: .08),
                      child: FractionallySizedBox(
                        alignment: Alignment.centerLeft,
                        widthFactor: (value / 1000 - i)
                            .clamp(0.0, 1.0)
                            .toDouble(),
                        child: Container(
                          height: 21,
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment(beam - 2 * i - 1.4, -.65),
                              end: Alignment(beam - 2 * i + 1.4, .65),
                              colors: [
                                colors.brandGold,
                                const Color(0xfffff6c8),
                                colors.brandGold,
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            pair(
              Text(
                _walkingText('Шаги сегодня', 'Бүгінгі қадамдар'),
                style: bold.copyWith(fontSize: 16),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: colors.brandGold.withValues(alpha: .22),
                  borderRadius: BorderRadius.circular(30),
                ),
                child: Text(
                  _walkingText('+$reward бонусов', '+$reward бонус'),
                  style: bold.copyWith(fontSize: 12),
                ),
              ),
            ),
            const SizedBox(height: 10),
            pair(
              Text(
                steps == null ? '—' : _walkingNumber(count),
                key: const ValueKey('walking-step-count'),
                style: bold.copyWith(fontSize: 34),
              ),
              Text(
                _walkingText('/ 10 000 шагов', '/ 10 000 қадам'),
                style: body,
              ),
            ),
            const SizedBox(height: 10),
            if (sweep == Duration.zero || (steps ?? 0) == 0)
              segments(1)
            else
              TweenAnimationBuilder<double>(
                key: ValueKey(('walking-glint', steps)),
                tween: Tween(begin: 0.0, end: 1.0),
                duration: sweep,
                builder: (context, phase, _) => segments(phase),
              ),
            const SizedBox(height: 8),
            pair(
              Text(
                steps == null
                    ? _walkingText('Пока нет данных', 'Деректер әлі жоқ')
                    : remaining == 0
                    ? _walkingText('Цель достигнута', 'Мақсат орындалды')
                    : _walkingText(
                        'До цели · ${_walkingNumber(remaining)}',
                        'Тағы ${_walkingNumber(remaining)} қадам',
                      ),
                style: body,
              ),
              Text(steps == null ? '' : '$percent%', style: bold),
            ),
          ],
        );
      },
    );
  }
}

class _RewardOrbit extends StatelessWidget {
  const _RewardOrbit({required this.amount, required this.finished});
  final int amount;
  final VoidCallback finished;

  Widget coin(double size) => Container(
    width: size,
    height: size,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      border: Border.all(color: const Color(0xffffe08a), width: size * .055),
      gradient: const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xffffb000), Color(0xfffff4a7), Color(0xffffbd09)],
      ),
      boxShadow: [
        BoxShadow(
          color: const Color(0xffcf7806),
          offset: Offset(0, size * .06),
        ),
      ],
    ),
    child: Text(
      _bonusUnit,
      textScaler: TextScaler.noScaling,
      style: TextStyle(
        fontSize: size * .56,
        fontFamily: _headingFont,
        color: const Color(0xffa55200),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    key: const ValueKey('walking-reward-orbit'),
    tween: Tween(begin: 0.0, end: 2200.0),
    duration: BulkaMotion.duration(context, const Duration(milliseconds: 2200)),
    onEnd: finished,
    builder: (context, ms, _) {
      double unit(double v) => v.clamp(0.0, 1.0).toDouble();
      final t = unit((ms - 210) / 1110);
      final radius = 116 * (1 - t * t);
      final reveal = Curves.easeOutBack.transform(unit((ms - 850) / 490));
      return Opacity(
        opacity: unit(ms / 210) * unit((2200 - ms) / 270),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: context.bulkaColors.surfaceCream,
            borderRadius: BorderRadius.circular(18),
          ),
          child: Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: SizedBox(
                width: 264,
                child: Column(
                  children: [
                    SizedBox(
                      height: 112,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          for (int i = 0; i < 7; i++)
                            Transform.translate(
                              offset: Offset(
                                radius * cos(t * 5 + 2 * pi * i / 7),
                                radius * .41 * sin(t * 5 + 2 * pi * i / 7),
                              ),
                              child: Transform.scale(
                                scale: unit(t * 9) * (1 - pow(t, 5).toDouble()),
                                child: coin(22),
                              ),
                            ),
                          Transform.scale(scale: reveal, child: coin(64)),
                        ],
                      ),
                    ),
                    Opacity(
                      opacity: unit((ms - 520) / 330),
                      child: Column(
                        children: [
                          Text(
                            _walkingText('+$amount бонусов', '+$amount бонус'),
                            style: TextStyle(
                              fontFamily: _headingFont,
                              fontSize: 26,
                              color: context.bulkaColors.brandBrown,
                            ),
                          ),
                          Text(
                            _walkingText(
                              'Бонусы начислены',
                              'Бонустар есептелді',
                            ),
                            style: TextStyle(
                              color: context.bulkaColors.brandBrown,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}
