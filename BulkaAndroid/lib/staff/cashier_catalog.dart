part of '../main.dart';

String _cashierQuantity(dynamic value) {
  final number = num.tryParse('$value');
  if (number == null) return '—';
  return number.toStringAsFixed(3).replaceFirst(RegExp(r'\.?0+$'), '');
}

Future<bool> confirmCashierStockChange(
  BuildContext context,
  Map<String, dynamic> product,
  Map<String, dynamic> changes,
) async {
  FocusScope.of(context).unfocus();
  final current = num.tryParse('${product['sourceQuantity']}');
  final entered = num.tryParse('${changes['sourceQuantity']}');
  final receipt = changes['stockReason'] == 'receipt';
  final unit = '${changes['unit'] ?? product['unit'] ?? 'шт'}';
  final resulting = entered == null
      ? null
      : receipt
      ? (current ?? 0) + entered
      : entered;
  final detail = changes['useIiko'] == true
      ? '${staffText('Остаток iikoFront', 'iikoFront қалдығы', 'iikoFront stock')}: ${product['frontQuantity'] ?? staffText('не ограничен', 'шектеусіз', 'unlimited')}'
      : changes.containsKey('sourceQuantity')
      ? receipt
            ? '${staffText('Добавить', 'Қосу', 'Add')}: +${_cashierQuantity(entered)} $unit\n${staffText('Остаток', 'Қалдық', 'Stock')}: ${_cashierQuantity(current ?? 0)} → ${_cashierQuantity(resulting)} $unit'
            : '${staffText('Фактический остаток', 'Нақты қалдық', 'Physical stock')}: ${_cashierQuantity(current)} → ${_cashierQuantity(resulting)} $unit'
      : changes['manualStop'] == true || changes['preorderStop'] == true
      ? staffText(
          'Добавить в стоп-лист',
          'Стоп-тізімге қосу',
          'Add to stop list',
        )
      : staffText(
          'Снять со стоп-листа',
          'Стоп-тізімнен алу',
          'Remove from stop list',
        );
  return await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          backgroundColor: Colors.white,
          scrollable: true,
          title: Text(
            staffText(
              'Сохранить изменения?',
              'Өзгерістер сақталсын ба?',
              'Save changes?',
            ),
          ),
          content: Text('${product['name']}\n\n$detail'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(staffText('Отмена', 'Бас тарту', 'Cancel')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(staffText('Сохранить', 'Сақтау', 'Save')),
            ),
          ],
        ),
      ) ??
      false;
}

class CashierCatalog extends StatefulWidget {
  const CashierCatalog({required this.api, super.key});
  final StaffApiClient api;
  @override
  State<CashierCatalog> createState() => _CashierCatalogState();
}

class _CashierCatalogState extends State<CashierCatalog> {
  late final StaffLiveRefresh _live;
  List<Map<String, dynamic>> _products = [];
  Map<String, dynamic> _frontSync = {};
  bool _loading = true, _running = false, _pending = false;
  String? _error;
  bool _low = false;
  String _search = '', _filter = 'all', _category = '__all__';
  final _searchController = TextEditingController();
  final _scroll = ScrollController();
  final Set<String> _saving = {};
  bool _visible = true;
  @override
  void initState() {
    super.initState();
    unawaited(_load());
    _live = StaffLiveRefresh(
      widget.api,
      _load,
      events: ['inventory.updated', 'order.updated', 'order.created'],
      isVisible: () => mounted && _visible,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final visible = TickerMode.of(context);
    final wasVisible = _visible;
    _visible = visible;
    if (visible && !wasVisible) _live.request();
  }

  Future<void> _load() async {
    _pending = true;
    if (_running) return;
    _running = true;
    try {
      while (_pending && mounted) {
        _pending = false;
        try {
          final result = await widget.api.request('/staff/catalog');
          if (mounted) {
            setState(() {
              _products = staffRows(result['products']);
              final lookup = context
                  .getInheritedWidgetOfExactType<_CashierScope>()
                  ?.notifier;
              if (lookup != null) {
                lookup.value = {
                  for (final item in _products)
                    if (item['id'] != null &&
                        _asString(item['imageUrl']).trim().isNotEmpty)
                      '${item['id']}': _asString(item['imageUrl']),
                };
              }
              _frontSync = result['frontSync'] is Map
                  ? Map<String, dynamic>.from(result['frontSync'] as Map)
                  : {};
              _error = null;
            });
          }
        } catch (error) {
          if (mounted) setState(() => _error = '$error');
        } finally {
          if (mounted) setState(() => _loading = false);
        }
      }
    } finally {
      _running = false;
    }
  }

  bool _stopped(Map<String, dynamic> p) =>
      p['manualStop'] == true ||
      p['blockedBy'] != null ||
      p['availableQuantity'] == 0;
  Future<void> _save(
    Map<String, dynamic> product,
    Map<String, dynamic> changes,
  ) async {
    final response = await widget.api.request(
      '/staff/catalog/${Uri.encodeComponent('${product['id']}')}',
      method: 'PATCH',
      body: {'expectedRevision': product['revision'] ?? 0, ...changes},
    );
    final inventory = response is Map && response['inventory'] is Map
        ? Map<String, dynamic>.from(response['inventory'] as Map)
        : null;
    if (mounted && inventory != null) {
      final index = _products.indexWhere((item) => item['id'] == product['id']);
      if (index >= 0) {
        setState(() => _products[index] = {..._products[index], ...inventory});
      }
    }
    unawaited(_load());
  }

  Future<void> _stop(Map<String, dynamic> product, bool stopped) async {
    final id = '${product['id']}';
    if (_saving.contains(id)) return;
    _remember(product);
    setState(() => _saving.add(id));
    try {
      final changes = {
        product['preorder'] == true ? 'preorderStop' : 'manualStop': stopped,
      };
      if (!await confirmCashierStockChange(context, product, changes) ||
          !mounted) {
        return;
      }
      await _save(product, changes);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(bulkaSnackBar(content: Text('$error')));
      }
      await _load();
    } finally {
      if (mounted) setState(() => _saving.remove(id));
    }
  }

  Future<void> _edit(Map<String, dynamic> product) async {
    if (product['preorder'] == true) return;
    _remember(product);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      showDragHandle: true,
      useSafeArea: true,
      builder: (_) => _CashierQuantitySheet(
        product: product,
        save: (quantity, reason, unit, operationId) => _save(product, {
          'sourceQuantity': quantity,
          'stockReason': reason,
          'unit': unit,
          'operationId': operationId,
        }),
        useIiko:
            product['stockSource'] == 'manual' &&
                product['isIikoProduct'] == true &&
                _frontSync['connected'] == true
            ? () => _save(product, {'useIiko': true})
            : null,
      ),
    );
  }

  final _recentIds = <String>[];
  void _remember(Map<String, dynamic> p) {
    final id = _asString(p['id']);
    if (id.isEmpty) return;
    setState(() {
      _recentIds.remove(id);
      _recentIds.insert(0, id);
      if (_recentIds.length > 3) _recentIds.removeLast();
    });
  }

  void _enterQuery(String value) {
    _searchController.value = TextEditingValue(
      text: value,
      selection: TextSelection.collapsed(offset: value.length),
    );
    _filterChanged(() => _search = value.trim());
  }

  Widget _suggestions(List<String> names) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: const Color(0xffffefc4),
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Text(
                staffText(
                  'Возможно, вы имели в виду…',
                  'Сіз мынаны іздедіңіз бе?',
                  'Did you mean…',
                ),
                style: const TextStyle(fontSize: 13, color: _deskInk),
              ),
            ),
            for (final name in names)
              InkWell(
                key: ValueKey('cashier-suggest-$name'),
                onTap: () {
                  FocusScope.of(context).unfocus();
                  _enterQuery(name);
                },
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            name,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: _deskInk,
                            ),
                          ),
                        ),
                        const Icon(
                          Icons.chevron_right_rounded,
                          color: _deskInk,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _shortcuts() {
    final byId = {for (final p in _products) _asString(p['id']): p};
    final recent = _recentIds.map((id) => byId[id]).nonNulls.toList();
    if (recent.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          staffText('Недавние', 'Соңғы тауарлар', 'Recent products'),
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 6),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final p in recent)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(right: 5),
                  child: Material(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(15),
                    child: InkWell(
                      key: ValueKey("recent-${p['id']}"),
                      borderRadius: BorderRadius.circular(15),
                      onTap: () {
                        _remember(p);
                        _enterQuery(_asString(p['name']));
                      },
                      child: Padding(
                        padding: const EdgeInsets.all(7),
                        child: Column(
                          children: [
                            if (_asString(p['imageUrl']).isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(
                                  left: 10,
                                  bottom: 3,
                                ),
                                child: _DeskPhoto(
                                  _asString(p['id']),
                                  url: _asString(p['imageUrl']),
                                  size: 40,
                                ),
                              ),
                            Text(
                              _asString(p['name']),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: _deskInk,
                                fontWeight: FontWeight.w600,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 10),
      ],
    );
  }

  void _filterChanged(VoidCallback change) {
    setState(change);
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  Future<void> _useTablet() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          staffText(
            'Управлять с планшета?',
            'Планшеттен басқару керек пе?',
            'Manage from the tablet?',
          ),
        ),
        content: Text(
          staffText(
            'Кассы временно не смогут начинать новые продажи. Оплаченные заказы и резервы сохранятся. Для возврата управления выполните сверку витрины на главной кассе.',
            'Кассалар жаңа сатылымдарды уақытша бастай алмайды. Төленген тапсырыстар мен резервтер сақталады. Басқаруды қайтару үшін негізгі кассада қалдықты салыстырыңыз.',
            'Registers will temporarily stop starting new sales. Paid orders and reservations stay protected. Reconcile stock on the main register to return control.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(staffText('Отмена', 'Бас тарту', 'Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(staffText('Переключить', 'Ауыстыру', 'Switch')),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await widget.api.request(
        '/staff/catalog/fallback',
        method: 'POST',
        body: {'requestId': _newCheckoutId(), 'confirmed': true},
      );
      await _load();
    } catch (error) {
      if (mounted) setState(() => _error = '$error');
    }
  }

  @override
  Widget build(BuildContext context) {
    final categories =
        _products.map((p) => '${p['category'] ?? ''}').toSet().toList()..sort();
    final categoryOptions = {
      '__all__': staffText(
        'Все категории',
        'Барлық санаттар',
        'All categories',
      ),
      for (final category in categories)
        category: category.isEmpty
            ? staffText('Без категории', 'Санатсыз', 'Uncategorized')
            : category,
    };
    final selectedCategory = categoryOptions.containsKey(_category)
        ? _category
        : '__all__';
    final search = CashierSearch(_search);
    final matches = {
      if (_search.isNotEmpty)
        for (final p in _products) p: search.match(p),
    };
    final visible =
        _products
            .where(
              (p) =>
                  (matches[p]?.score ?? 1) > 0 &&
                  (selectedCategory == '__all__' ||
                      '${p['category'] ?? ''}' == selectedCategory) &&
                  (!_low ||
                      (!_stopped(p) &&
                          (num.tryParse('${p['availableQuantity']}') ?? 4) <=
                              3)) &&
                  (_filter == 'all' ||
                      (_filter == 'sale' && !_stopped(p)) ||
                      (_filter != 'sale' &&
                          (_filter == 'stopped'
                              ? _stopped(p)
                              : p['sourceQuantity'] == null))),
            )
            .toList()
          ..sort((a, b) {
            int rank(Map<String, dynamic> product) {
              if (product['manualStop'] == true ||
                  product['blockedBy'] != null) {
                return 2;
              }
              if (product['sourceQuantity'] == null) return 3;
              final available = num.tryParse('${product['availableQuantity']}');
              return available == null || available > 0 ? 0 : 1;
            }

            final relevance = (matches[b]?.score ?? 1).compareTo(
              matches[a]?.score ?? 1,
            );
            if (relevance != 0) return relevance;
            final byState = rank(a).compareTo(rank(b));
            return byState != 0
                ? byState
                : '${a['name']}'.toLowerCase().compareTo(
                    '${b['name']}'.toLowerCase(),
                  );
          });
    final hints = <String>[];
    if (_search.isNotEmpty &&
        visible.isNotEmpty &&
        visible.every((p) => matches[p]!.suggest)) {
      final topScore = matches[visible.first]!.score;
      hints.addAll(
        visible
            .takeWhile((p) => matches[p]!.score == topScore)
            .map((p) => _asString(p['name']).trim())
            .where((name) => name.isNotEmpty)
            .toSet()
            .take(3),
      );
    }
    return LayoutBuilder(
      builder: (context, space) {
        final compact = space.maxHeight < 365;
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: StaffTouchField(
                          controller: _searchController,
                          onTapOutside: (_) => FocusScope.of(context).unfocus(),
                          decoration: InputDecoration(
                            prefixIcon: const Icon(
                              Icons.search_rounded,
                              size: 21,
                            ),
                            hintText: staffText(
                              'Название товара',
                              'Тауар атауы',
                              'Product name',
                            ),
                            suffixIcon: _search.isEmpty
                                ? null
                                : IconButton(
                                    tooltip: staffText(
                                      'Очистить поиск',
                                      'Іздеуді тазалау',
                                      'Clear search',
                                    ),
                                    icon: const Icon(
                                      Icons.close_rounded,
                                      size: 18,
                                    ),
                                    onPressed: () {
                                      _searchController.clear();
                                      _filterChanged(() => _search = '');
                                    },
                                  ),
                          ),
                          onChanged: (value) =>
                              _filterChanged(() => _search = value.trim()),
                        ),
                      ),
                      const SizedBox(width: 6),
                      _CatalogVoice(
                        controller: _searchController,
                        onText: _enterQuery,
                      ),
                      const SizedBox(width: 6),
                      IconButton(
                        tooltip: staffText('Категория', 'Санат', 'Category'),
                        icon: const Icon(Icons.tune_rounded),
                        style: IconButton.styleFrom(
                          backgroundColor:
                              selectedCategory == '__all__' &&
                                  _filter != 'untracked'
                              ? Colors.white
                              : _deskGold,
                          minimumSize: const Size(46, 46),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        onPressed: () =>
                            _categories(categoryOptions, selectedCategory),
                      ),
                    ],
                  ),
                  if (!compact) ...[
                    const SizedBox(height: 10),
                    _DeskTabs(
                      [
                        staffText('Все', 'Барлығы', 'All'),
                        staffText('В продаже', 'Сатылымда', 'On sale'),
                        staffText('На стопе', 'Тоқтатылған', 'Stopped'),
                      ],
                      ['all', 'sale', 'stopped'].indexOf(_filter),
                      (i) => _filterChanged(() {
                        _filter = ['all', 'sale', 'stopped'][i];
                        _low = false;
                      }),
                    ),
                    const SizedBox(height: 8),
                    if (_frontSync['guardEnabled'] == true)
                      _frontSync['controlMode'] == 'tablet'
                          ? Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: Text(
                                staffText(
                                  'Учёт с планшета. Кассовые продажи приостановлены.',
                                  'Планшеттен есепке алу. Кассадағы сатылымдар тоқтатылды.',
                                  'Tablet stock control. Register sales are paused.',
                                ),
                              ),
                            )
                          : OutlinedButton.icon(
                              onPressed: _useTablet,
                              icon: const Icon(
                                Icons.tablet_android_outlined,
                                size: 18,
                              ),
                              label: Text(
                                staffText(
                                  'Управлять с планшета',
                                  'Планшеттен басқару',
                                  'Manage from tablet',
                                ),
                              ),
                            ),
                    if (_frontSync['configured'] == true)
                      Container(
                        decoration: BoxDecoration(
                          color: const Color(0xfffff2d6),
                          borderRadius: BorderRadius.circular(13),
                        ),
                        padding: const EdgeInsets.symmetric(
                          vertical: 9,
                          horizontal: 12,
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.circle,
                              size: 7,
                              color: _frontSync['connected'] == true
                                  ? const Color(0xFF34714F)
                                  : const Color(0xFFA33C34),
                            ),
                            const SizedBox(width: 7),
                            Expanded(
                              child: Text(
                                _frontSync['controlMode'] == 'tablet'
                                    ? staffText(
                                        'Резервы синхронизированы',
                                        'Резервтер синхрондалған',
                                        'Reservations synchronized',
                                      )
                                    : _frontSync['connected'] == true
                                    ? staffText(
                                        'iikoFront подключён',
                                        'iikoFront қосылған',
                                        'iikoFront connected',
                                      )
                                    : staffText(
                                        'Касса не на связи. Доступно ручное управление.',
                                        'Касса байланыста емес. Қолмен өзгертуге болады.',
                                        'Register offline. Manual editing is available.',
                                      ),
                                style: const TextStyle(fontSize: 11),
                              ),
                            ),
                          ],
                        ),
                      ),
                    Row(
                      children: [
                        Expanded(
                          child: TextButton(
                            style: TextButton.styleFrom(
                              alignment: Alignment.centerLeft,
                              padding: EdgeInsets.zero,
                            ),
                            onPressed: () =>
                                _categories(categoryOptions, selectedCategory),
                            child: Text(
                              categoryOptions[selectedCategory]!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: _deskInk,
                              ),
                            ),
                          ),
                        ),
                        Text(
                          '${staffText('Найдено', 'Табылды', 'Found')}: ${visible.length}',
                          style: const TextStyle(
                            fontSize: 11,
                            color: Color(0xff746b63),
                          ),
                        ),
                        const SizedBox(width: 8),
                        TextButton(
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                          ),
                          onPressed: () => _filterChanged(() {
                            _low = !_low;
                            if (_low) _filter = 'all';
                          }),
                          child: Text(
                            _low
                                ? staffText('Сбросить', 'Тазалау', 'Reset')
                                : staffText(
                                    'До 3 шт.',
                                    '3 данаға дейін',
                                    'Up to 3',
                                  ),
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (_filter == 'untracked')
                      ActionChip(
                        label: Text(
                          staffText(
                            'Остаток не указан ×',
                            'Қалдық жоқ ×',
                            'Stock not set ×',
                          ),
                        ),
                        onPressed: () => _filterChanged(() => _filter = 'all'),
                      ),
                    if (space.maxHeight >= 495 &&
                        _recentIds.isNotEmpty &&
                        _search.isEmpty &&
                        _filter == 'all' &&
                        !_low &&
                        selectedCategory == '__all__')
                      _shortcuts(),
                  ],
                ],
              ),
            ),
            if (_loading) const BulkaLoading.wide(),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: _StaffError(message: _error!, onRetry: _load),
              ),
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final tablet = constraints.maxWidth >= 700;
                  final empty = _loading
                      ? const SizedBox.shrink()
                      : StaffEmptyState(
                          icon: Icons.search_off_rounded,
                          title: staffText(
                            'Товары не найдены',
                            'Тауарлар табылмады',
                            'No products found',
                          ),
                          description: staffText(
                            'Измените название или категорию.',
                            'Атауын немесе санатын өзгертіңіз.',
                            'Try another name or category.',
                          ),
                        );
                  return BulkaRefresh(
                    onRefresh: _load,
                    child:
                        tablet &&
                            hints.isEmpty &&
                            visible.isNotEmpty &&
                            MediaQuery.textScalerOf(context).scale(16) <= 19
                        ? GridView.builder(
                            controller: _scroll,
                            keyboardDismissBehavior:
                                ScrollViewKeyboardDismissBehavior.onDrag,
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                            gridDelegate:
                                const SliverGridDelegateWithFixedCrossAxisCount(
                                  crossAxisCount: 2,
                                  mainAxisExtent: 212,
                                  crossAxisSpacing: 14,
                                  mainAxisSpacing: 14,
                                ),
                            itemCount: visible.length,
                            itemBuilder: (context, index) =>
                                _tile(visible[index], tablet: true),
                          )
                        : ListView.builder(
                            controller: _scroll,
                            keyboardDismissBehavior:
                                ScrollViewKeyboardDismissBehavior.onDrag,
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                            itemCount: visible.isEmpty
                                ? 1
                                : visible.length + (hints.isEmpty ? 0 : 1),
                            itemBuilder: (context, index) {
                              if (visible.isEmpty) return empty;
                              if (hints.isNotEmpty && index == 0) {
                                return _suggestions(hints);
                              }
                              return Padding(
                                padding: const EdgeInsets.only(bottom: 10),
                                child: _tile(
                                  visible[hints.isEmpty ? index : index - 1],
                                ),
                              );
                            },
                          ),
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }

  Future<void> _categories(Map<String, String> options, String selected) async {
    final result = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            ListTile(
              leading: const Icon(Icons.inventory_2_outlined),
              title: Text(
                staffText(
                  'Остаток не указан',
                  'Қалдық көрсетілмеген',
                  'Stock not set',
                ),
              ),
              onTap: () => Navigator.pop(ctx, '__untracked__'),
            ),
            const Divider(),
            for (final e in options.entries)
              ListTile(
                title: Text(e.value),
                selected: e.key == selected,
                trailing: e.key == selected
                    ? const Icon(Icons.check_rounded)
                    : null,
                onTap: () => Navigator.pop(ctx, e.key),
              ),
          ],
        ),
      ),
    );
    if (result == null || !mounted) return;
    _filterChanged(() {
      if (result == '__untracked__') {
        _filter = 'untracked';
        _low = false;
      } else {
        _category = result;
        if (_filter == 'untracked') _filter = 'all';
      }
    });
  }

  Widget _tile(Map<String, dynamic> p, {bool tablet = false}) {
    final blocked = p['blockedBy'] != null,
        busy = _saving.contains('${p['id']}');
    final stopped = _stopped(p);
    final image = '${p['imageUrl'] ?? ''}';
    final status = p['blockedBy'] == 'iiko'
        ? staffText('Стоп iiko', 'iiko стоп', 'Stopped in iiko')
        : blocked
        ? staffText(
            'Отключён администратором',
            'Әкімші өшірген',
            'Disabled by administrator',
          )
        : p['manualStop'] == true
        ? staffText('В стоп-листе', 'Стоп-тізімде', 'In stop list')
        : p['preorder'] == true
        ? staffText('Доступно', 'Қолжетімді', 'Available')
        : p['availableQuantity'] == null
        ? staffText(
            'Остаток не указан',
            'Қалдық көрсетілмеген',
            'Quantity not set',
          )
        : '${staffText('Доступно', 'Қолжетімді', 'Available')}: ${p['availableQuantity']}';
    final photo = _DeskPhoto('${p['id']}', url: image, size: tablet ? 82 : 66);
    final details = Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${p['name']}',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: tablet ? 16 : 14,
              fontWeight: FontWeight.w700,
              height: 1.25,
              color: const Color(0xFF492416),
            ),
          ),
          const SizedBox(height: 7),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
            decoration: BoxDecoration(
              color: stopped
                  ? const Color(0xFFFFE8E5)
                  : const Color(0xFFE8F5EC),
              borderRadius: BorderRadius.circular(99),
            ),
            child: Text(
              status,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: stopped
                    ? const Color(0xFFA33C34)
                    : const Color(0xFF34714F),
              ),
            ),
          ),
          if ((p['reserved'] as num? ?? 0) > 0) ...[
            const SizedBox(height: 5),
            Text(
              '${staffText('В заказах', 'Тапсырыстарда', 'Reserved')}: ${p['reserved']}',
              style: const TextStyle(fontSize: 11, color: Color(0xFF746B63)),
            ),
          ],
        ],
      ),
    );
    final green = stopped;
    final tone = green ? _deskGreen : const Color(0xffad3025);
    final common = OutlinedButton.styleFrom(
      side: BorderSide.none,
      padding: const EdgeInsets.symmetric(horizontal: 5),
      minimumSize: const Size(0, 42),
      backgroundColor: const Color(0xfff5f3f1),
      foregroundColor: _deskInk,
      textStyle: const TextStyle(
        fontFamily: _descriptionFont,
        fontSize: 12,
        fontWeight: FontWeight.w600,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
    );
    final actions = Row(
      children: [
        if (p['preorder'] != true) ...[
          Expanded(
            child: Tooltip(
              message: staffText(
                'Изменить остаток',
                'Қалдықты өзгерту',
                'Edit stock',
              ),
              child: OutlinedButton(
                style: common,
                onPressed: blocked || busy ? null : () => _edit(p),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.edit_outlined, size: 16),
                    const SizedBox(width: 5),
                    Flexible(
                      child: Text(
                        staffText('Остаток', 'Қалдық', 'Stock'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const Text(' · '),
                    Flexible(
                      child: Text(
                        '${p['sourceQuantity'] ?? '—'}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
        ],
        Expanded(
          child: OutlinedButton(
            style: common.copyWith(
              foregroundColor: WidgetStateProperty.resolveWith(
                (states) =>
                    states.contains(WidgetState.disabled) ? Colors.grey : tone,
              ),
              backgroundColor: WidgetStatePropertyAll(
                tone.withValues(alpha: .08),
              ),
            ),
            onPressed: blocked || busy ? null : () => _stop(p, !stopped),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (busy)
                  const SizedBox.square(dimension: 15, child: BulkaLoading())
                else
                  Icon(
                    stopped ? Icons.check_rounded : Icons.block_rounded,
                    size: 16,
                  ),
                const SizedBox(width: 5),
                Flexible(
                  child: Text(
                    stopped
                        ? staffText('Вернуть', 'Қайтару', 'Restore')
                        : staffText('В стоп-лист', 'Стоп-тізімге', 'Stop sale'),
                    textAlign: TextAlign.center,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
    return Container(
      key: ValueKey('stock-${p['id']}'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0A2E160C),
            blurRadius: 12,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(children: [photo, details]),
          const SizedBox(height: 10),
          actions,
        ],
      ),
    );
  }

  @override
  void dispose() {
    _live.dispose();
    _searchController.dispose();
    _scroll.dispose();
    super.dispose();
  }
}

class _CashierQuantitySheet extends StatefulWidget {
  const _CashierQuantitySheet({
    required this.product,
    required this.save,
    this.useIiko,
  });
  final Map<String, dynamic> product;
  final Future<void> Function(num, String, String, String) save;
  final Future<void> Function()? useIiko;
  @override
  State<_CashierQuantitySheet> createState() => _CashierQuantitySheetState();
}

class _CashierQuantitySheetState extends State<_CashierQuantitySheet> {
  late final TextEditingController _quantity;
  String? _error;
  String? _operationId;
  bool _saving = false;
  String _reason = 'receipt';
  late final String _unit;

  @override
  void initState() {
    super.initState();
    _quantity = TextEditingController(
      text: widget.product['unit'] == 'кг' ? '' : '1',
    );
    _unit = widget.product['unit'] == 'кг' ? 'кг' : 'шт';
  }

  num? get _entered => num.tryParse(_quantity.text.replaceAll(',', '.'));
  num get _current => num.tryParse('${widget.product['sourceQuantity']}') ?? 0;
  num? get _resulting {
    final entered = _entered;
    if (entered == null) return null;
    return _reason == 'receipt' ? _current + entered : entered;
  }

  void _changeReason(String reason) {
    setState(() {
      _reason = reason;
      _operationId = null;
      _error = null;
      if (reason == 'correction' && widget.product['sourceQuantity'] != null) {
        _quantity.text = _cashierQuantity(widget.product['sourceQuantity']);
        _quantity.selection = TextSelection(
          baseOffset: 0,
          extentOffset: _quantity.text.length,
        );
      } else {
        _quantity.text = reason == 'receipt' && !_weight ? '1' : '';
      }
    });
  }

  Future<void> _returnToIiko() async {
    setState(() => _saving = true);
    try {
      if (!await confirmCashierStockChange(context, widget.product, {
            'useIiko': true,
          }) ||
          !mounted) {
        return;
      }
      await widget.useIiko!();
      if (mounted) Navigator.pop(context);
    } catch (error) {
      if (mounted) setState(() => _error = '$error');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  bool get _adding => _reason == 'receipt';
  bool get _weight => _unit == 'кг';
  String get _suffix =>
      _weight ? staffText('кг', 'кг', 'kg') : staffText('шт.', 'дана', 'pcs');
  String _pretty(num value) => _cashierQuantity(
    value,
  ).replaceAll('.', AppLang.current == 'en' ? '.' : ',');
  bool get _valid {
    final n = _entered;
    if (n == null ||
        !n.isFinite ||
        n < 0 ||
        (_adding && n == 0) ||
        n > 100000 ||
        _resulting! > 100000) {
      return false;
    }
    final scaled = n * (_weight ? 1000 : 1);
    return (scaled - scaled.round()).abs() < .000001;
  }

  void _inputChanged(String _) {
    setState(() {
      _operationId = null;
      _error = null;
    });
  }

  void _selectQuantity(num n) {
    FocusScope.of(context).unfocus();
    final text = _pretty(n);
    _quantity.value = TextEditingValue(
      text: text,
      selection: TextSelection(baseOffset: 0, extentOffset: text.length),
    );
    _inputChanged(text);
  }

  Future<void> _submit() async {
    if (_saving || !_valid) return;
    final value = _entered!;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      _operationId ??= staffRequestId();
      if (!await confirmCashierStockChange(context, widget.product, {
            'sourceQuantity': value,
            'stockReason': _reason,
            'unit': _unit,
          }) ||
          !mounted) {
        return;
      }
      await widget.save(value, _reason, _unit, _operationId!);
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _step(int direction) {
    final step = _weight ? 100 : 1000;
    final next = (((_entered ?? 0) * 1000).round() + direction * step) / 1000;
    final possible =
        next >= 0 && next <= 100000 && (!_adding || next + _current <= 100000);
    return IconButton(
      onPressed: _saving || !possible ? null : () => _selectQuantity(next),
      tooltip: direction < 0
          ? staffText('Уменьшить', 'Азайту', 'Decrease')
          : staffText('Увеличить', 'Көбейту', 'Increase'),
      style: IconButton.styleFrom(
        backgroundColor: const Color(0xfff6f1ea),
        foregroundColor: _deskInk,
        minimumSize: const Size(50, 50),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      icon: Icon(direction < 0 ? Icons.remove_rounded : Icons.add_rounded),
    );
  }

  Widget _presets() {
    final List<num> choices = _weight
        ? (_adding ? [.25, .5, 1, 2] : [0, .25, .5, 1])
        : (_adding ? [1, 3, 5, 10] : [0, 1, 3, 5]);
    return Row(
      children: [
        for (final n in choices) ...[
          if (n != choices.first) const SizedBox(width: 7),
          Expanded(
            child: Semantics(
              selected: _entered == n,
              child: TextButton(
                key: ValueKey('stock-preset-$n'),
                onPressed: _saving ? null : () => _selectQuantity(n),
                style: TextButton.styleFrom(
                  backgroundColor: _entered == n
                      ? const Color(0xffffe8a8)
                      : const Color(0xfff8f5f0),
                  foregroundColor: _deskInk,
                  minimumSize: const Size(0, 42),
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(13),
                  ),
                ),
                child: Text(
                  _pretty(n),
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.product;
    final reserved = num.tryParse('${p['reserved']}') ?? 0;
    final current = p['sourceQuantity'] == null
        ? '—'
        : '${_pretty(_current)} $_suffix';
    final touch = StaffDesktopScope.enabledOf(context);
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final action = _adding
        ? staffText('Добавить', 'Қосу', 'Add')
        : staffText('Установить', 'Орнату', 'Set stock');
    final total = _resulting;
    final formats = <TextInputFormatter>[
      TextInputFormatter.withFunction((old, next) {
        final allowed = _weight
            ? RegExp(r'^\d{0,6}([,.]\d{0,3})?$')
            : RegExp(r'^\d{0,6}$');
        return allowed.hasMatch(next.text) ? next : old;
      }),
    ];
    return PopScope(
      canPop: !_saving,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.only(bottom: keyboard),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    _DeskPhoto(
                      _asString(p['id']),
                      url: _asString(p['imageUrl']),
                      size: 50,
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _asString(p['name']),
                            style: const TextStyle(
                              color: _deskInk,
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            [
                              "${staffText('Сейчас', 'Қазір', 'Now')} $current",
                              if (reserved > 0)
                                "${staffText('В заказах', 'Тапсырыстарда', 'Reserved')} ${_pretty(reserved)} $_suffix",
                            ].join('  ·  '),
                            style: const TextStyle(
                              fontSize: 13,
                              color: Color(0xff746457),
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: staffText('Закрыть', 'Жабу', 'Close'),
                      onPressed: _saving ? null : () => Navigator.pop(context),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                IgnorePointer(
                  ignoring: _saving,
                  child: _DeskTabs(
                    [
                      staffText('Добавить', 'Қосу', 'Add'),
                      staffText('Задать остаток', 'Қалдықты қою', 'Set stock'),
                    ],
                    _adding ? 0 : 1,
                    (i) {
                      if (_saving || i == (_adding ? 0 : 1)) return;
                      FocusScope.of(context).unfocus();
                      _changeReason(i == 0 ? 'receipt' : 'correction');
                    },
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    _step(-1),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: _quantity,
                        textAlign: TextAlign.center,
                        readOnly: touch,
                        enabled: !_saving,
                        keyboardType: TextInputType.numberWithOptions(
                          decimal: _weight,
                        ),
                        textInputAction: TextInputAction.done,
                        inputFormatters: formats,
                        onTap: () => _quantity.selection = TextSelection(
                          baseOffset: 0,
                          extentOffset: _quantity.text.length,
                        ),
                        onTapOutside: (_) => FocusScope.of(context).unfocus(),
                        onChanged: _inputChanged,
                        style: const TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w700,
                          color: _deskInk,
                        ),
                        decoration: InputDecoration(
                          isDense: true,
                          hintText: '0',
                          suffixText: _suffix,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 11,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    _step(1),
                  ],
                ),
                if (keyboard == 0 && !touch) ...[
                  const SizedBox(height: 8),
                  _presets(),
                ],
                if (touch) ...[
                  const SizedBox(height: 10),
                  StaffTouchKeyboard(
                    controller: _quantity,
                    numeric: true,
                    decimal: _weight,
                    enabled: !_saving,
                    inputFormatters: formats,
                    onChanged: _inputChanged,
                  ),
                ],
                if (_error != null ||
                    (_entered != null && (_resulting ?? 0) > 100000))
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      _error ??
                          staffText(
                            'Максимальный остаток 100 000',
                            'Ең көп қалдық 100 000',
                            'Maximum stock 100,000',
                          ),
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                const SizedBox(height: 14),
                FilledButton(
                  key: const ValueKey('stock-apply'),
                  style: FilledButton.styleFrom(
                    backgroundColor: _deskGold,
                    foregroundColor: _deskInk,
                    minimumSize: const Size(0, 54),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(17),
                    ),
                  ),
                  onPressed: _saving || !_valid ? null : _submit,
                  child: _saving && ModalRoute.isCurrentOf(context) == true
                      ? const BulkaLoading()
                      : Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Flexible(
                              child: Text(
                                _valid
                                    ? '$action ${_pretty(_entered!)} $_suffix'
                                    : action,
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 15,
                                ),
                              ),
                            ),
                            if (_adding && _valid && total != null) ...[
                              const SizedBox(width: 10),
                              Container(
                                width: 1,
                                height: 20,
                                color: Colors.black26,
                              ),
                              const SizedBox(width: 10),
                              Flexible(
                                child: Text(
                                  "${staffText('Будет', 'Болады', 'Total')} ${_pretty(total)} $_suffix",
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                    fontSize: 13,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                ),
                if (widget.useIiko != null)
                  TextButton(
                    onPressed: _saving ? null : _returnToIiko,
                    child: Text(
                      staffText(
                        'Использовать остаток iikoFront',
                        'iikoFront қалдығын қолдану',
                        'Use iikoFront stock',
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

  @override
  void dispose() {
    _quantity.dispose();
    super.dispose();
  }
}
