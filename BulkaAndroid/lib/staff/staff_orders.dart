part of '../main.dart';

const staffOrderTransitions = <String, List<String>>{
  'new': ['accepted', 'preparing', 'ready', 'completed', 'cancelled'],
  'accepted': ['preparing', 'ready', 'completed', 'cancelled'],
  'preparing': ['ready', 'completed', 'cancelled'],
  'ready': ['completed', 'cancelled'],
  'completed': [],
  'cancelled': [],
};
bool staffCanEditOrders(String role) =>
    ['owner', 'admin', 'branch_manager', 'operator', 'editor'].contains(role);
bool staffCanRefundOrders(String role) =>
    ['owner', 'admin', 'branch_manager'].contains(role);
bool staffCanCancelOrders(String role) =>
    role == 'cashier' || staffCanRefundOrders(role);
bool staffCanReviewDeliveryResolution(String role) =>
    ['owner', 'admin', 'branch_manager', 'cashier'].contains(role);

bool staffNeedsPickupApproval(Map order) =>
    (order['deliveryResolution'] as Map?)?['status'] ==
    'pickup_pending_approval';
bool staffHasUnresolvedDelivery(Map order) => [
  'pending',
  'pickup_cancelling',
  'cancel_cancelling',
  'pickup_pending_approval',
  'pickup_accepting',
  'pickup_rejecting',
  'cancel_refunding',
].contains((order['deliveryResolution'] as Map?)?['status']);
bool staffDeliveryReplacementVisible(Map order) => [
  'pickup_cancelling',
  'pickup_pending_approval',
  'pickup_accepting',
  'pickup_rejecting',
  'pickup_accepted',
  'pickup_rejected',
].contains((order['deliveryResolution'] as Map?)?['status']);

class StaffDeliveryResolutionNotice extends StatelessWidget {
  const StaffDeliveryResolutionNotice({
    required this.order,
    this.saving = false,
    this.onReview,
    super.key,
  });
  final Map<String, dynamic> order;
  final bool saving;
  final Future<void> Function(String action)? onReview;
  @override
  Widget build(BuildContext context) {
    if (!staffDeliveryReplacementVisible(order) &&
        !staffHasUnresolvedDelivery(order)) {
      return const SizedBox.shrink();
    }
    final resolution = order['deliveryResolution'] as Map;
    final label = switch (resolution['status']) {
      'pickup_cancelling' => staffText(
        'Самовывоз запрошен',
        'Алып кету сұралды',
        'Pickup requested',
      ),
      'pickup_pending_approval' => staffText(
        'Клиент выбрал самовывоз',
        'Клиент алып кетуді таңдады',
        'Customer chose pickup',
      ),
      'pickup_accepted' => staffText(
        'Самовывоз подтверждён',
        'Алып кету расталды',
        'Pickup confirmed',
      ),
      'pending' => staffText(
        'Клиент выбирает получение',
        'Клиент алу тәсілін таңдауда',
        'Customer is choosing fulfillment',
      ),
      'cancel_cancelling' => staffText(
        'Отмена доставки обрабатывается',
        'Жеткізуді тоқтату өңделуде',
        'Cancelling delivery',
      ),
      'pickup_accepting' => staffText(
        'Проверяем возврат стоимости доставки',
        'Жеткізу ақысын қайтару тексерілуде',
        'Verifying delivery fee refund',
      ),
      'pickup_rejecting' => staffText(
        'Самовывоз отклонён. Возврат проверяется',
        'Алып кету қабылданбады. Қайтару тексерілуде',
        'Pickup rejected. Verifying refund',
      ),
      'cancel_refunding' => staffText(
        'Возврат проверяется',
        'Қайтару тексерілуде',
        'Verifying refund',
      ),
      _ => staffText(
        'Самовывоз отклонён',
        'Алып кету қабылданбады',
        'Pickup rejected',
      ),
    };
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF0DD),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            staffDeliveryReplacementVisible(order)
                ? staffText(
                    'Замена доставки',
                    'Жеткізуді ауыстыру',
                    'Delivery replacement',
                  )
                : staffText(
                    'Курьер не найден',
                    'Курьер табылмады',
                    'Courier not found',
                  ),
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          Text(label),
          if (resolution['pickupTime'] != null)
            Text(
              '${staffText('Получение', 'Алу уақыты', 'Pickup')}: ${staffDate(resolution['pickupTime'])}',
            ),
          if (staffNeedsPickupApproval(order) && onReview != null) ...[
            const SizedBox(height: 10),
            FilledButton(
              onPressed: saving ? null : () => onReview!('accept'),
              child: Text(
                staffText(
                  'Принять самовывоз',
                  'Алып кетуді қабылдау',
                  'Accept pickup',
                ),
              ),
            ),
            TextButton(
              onPressed: saving
                  ? null
                  : () async {
                      final confirmed = await showDialog<bool>(
                        context: context,
                        builder: (dialogContext) => AlertDialog(
                          title: Text(
                            staffText(
                              'Отклонить самовывоз',
                              'Алып кетуді қабылдамау',
                              'Reject pickup',
                            ),
                          ),
                          content: Text(
                            staffText(
                              'Заказ будет отменён. Оплата будет возвращена.',
                              'Тапсырыс тоқтатылады. Төлем қайтарылады.',
                              'The order will be cancelled and refunded.',
                            ),
                          ),
                          actions: [
                            TextButton(
                              onPressed: () =>
                                  Navigator.pop(dialogContext, false),
                              child: Text(staffText('Назад', 'Артқа', 'Back')),
                            ),
                            FilledButton(
                              onPressed: () =>
                                  Navigator.pop(dialogContext, true),
                              child: Text(
                                staffText('Подтвердить', 'Растау', 'Confirm'),
                              ),
                            ),
                          ],
                        ),
                      );
                      if (confirmed == true) await onReview!('reject');
                    },
              child: Text(
                staffText(
                  'Отклонить самовывоз',
                  'Алып кетуді қабылдамау',
                  'Reject pickup',
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class StaffOrderAmounts extends StatelessWidget {
  const StaffOrderAmounts({required this.order, super.key});
  final Map<String, dynamic> order;

  @override
  Widget build(BuildContext context) {
    final amount = _asDouble(order['amount']);
    final discount = _asDouble(order['discount']);
    final bonusSpent = _asDouble(order['bonusSpent']);
    final deliveryFee = _asDouble(order['deliveryFee']);
    final type = order['orderType'] ?? order['fulfillmentType'];
    final hasDelivery =
        deliveryFee > 0 ||
        order['effectiveFulfillmentType'] == 'delivery' ||
        type == 'delivery';
    return Column(
      children: [
        _OrderInfoRow(
          label: 'receipt_goods'.tr,
          value: staffMoney(
            max(0, amount - deliveryFee + discount + bonusSpent),
          ),
        ),
        if (discount > 0)
          _OrderInfoRow(
            label: 'receipt_discount'.tr,
            value: '−${staffMoney(discount)}',
          ),
        if (bonusSpent > 0)
          _OrderInfoRow(
            label: 'checkout_bonus_spent'.tr,
            value: '−${staffMoney(bonusSpent)}',
          ),
        if (hasDelivery)
          _OrderInfoRow(
            label: 'checkout_delivery_fee'.tr,
            value: staffMoney(deliveryFee),
          ),
        const Divider(),
        _OrderInfoRow(
          label: 'receipt_total'.tr,
          value: staffMoney(amount),
          strong: true,
        ),
      ],
    );
  }
}

class StaffOrders extends StatefulWidget {
  const StaffOrders({
    required this.api,
    required this.role,
    this.initialSearch = '',
    super.key,
  });
  final StaffApiClient api;
  final String role, initialSearch;
  @override
  State<StaffOrders> createState() => _StaffOrdersState();
}

class _StaffOrdersState extends State<StaffOrders> {
  late final TextEditingController _search;
  late final StaffLiveRefresh _live;
  Timer? _debounce;
  String _payment = '', _status = '';
  List<Map<String, dynamic>> _orders = [];
  bool _loading = true;
  String? _error;
  int _page = 1, _total = 0, _generation = 0;
  bool _visible = true;
  bool _reportLoading = false;
  DateTimeRange? _range;
  String _day(DateTime value) =>
      '${value.year.toString().padLeft(4, '0')}-${value.month.toString().padLeft(2, '0')}-${value.day.toString().padLeft(2, '0')}';
  String get _periodLabel {
    if (_range == null) return 'Все даты';
    final now = DateTime.now().toUtc().add(const Duration(hours: 5));
    if (_day(_range!.start) == _day(now) && _day(_range!.end) == _day(now)) {
      return 'Сегодня';
    }
    return '${_day(_range!.start).split('-').reversed.join('.')} — ${_day(_range!.end).split('-').reversed.join('.')}';
  }

  @override
  void initState() {
    super.initState();
    if (widget.role == 'cashier') {
      final now = DateTime.now().toUtc().add(const Duration(hours: 5));
      final today = DateTime(now.year, now.month, now.day);
      _range = DateTimeRange(start: today, end: today);
    }
    _search = TextEditingController(text: widget.initialSearch);
    _live = StaffLiveRefresh(
      widget.api,
      () => _load(),
      isBusy: () => _loading,
      events: ['order.updated', 'order.created', 'order.customer_arrived'],
      isVisible: () => mounted && _visible,
    );
    unawaited(_load());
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
    if (!mounted) return;
    final generation = ++_generation;
    setState(() => _loading = true);
    try {
      final query = Uri(
        queryParameters: {
          'page': '$_page',
          'pageSize': '50',
          'search': _search.text.trim(),
          'paymentStatus': _payment,
          'orderStatus': _status,
          if (_range != null) 'dateFrom': _day(_range!.start),
          if (_range != null) 'dateTo': _day(_range!.end),
        },
      ).query;
      final result = await widget.api.request('/orders?$query');
      if (mounted && generation == _generation) {
        setState(() {
          _orders = staffRows(result['orders']);
          _total = (result['total'] as num?)?.toInt() ?? 0;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted && generation == _generation) setState(() => _error = '$e');
    } finally {
      if (mounted && generation == _generation) {
        setState(() => _loading = false);
      }
    }
  }

  void _setDates(DateTimeRange range) {
    setState(() {
      _range = range;
      _page = 1;
    });
    unawaited(_load());
  }

  Future<void> _dates() async {
    final range = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 1)),
      initialDateRange: _range,
      helpText: 'Период заказов',
      saveText: 'Применить',
    );
    if (range != null && mounted) _setDates(range);
  }

  Future<void> _report() async {
    if (_reportLoading) return;
    if (_range == null) {
      await _dates();
      if (_range == null || !mounted) return;
    }
    final range = _range!;
    final label = _periodLabel;
    setState(() => _reportLoading = true);
    try {
      final result = await widget.api.request(
        '/staff/order-sales-report?dateFrom=${_day(range.start)}&dateTo=${_day(range.end)}',
      );
      if (!mounted) return;
      final report = Map<String, dynamic>.from(result['report'] as Map);
      final revenue = (report['revenue'] as num?)?.toDouble() ?? 0;
      final count = (report['orders'] as num?)?.toInt() ?? 0;
      var channels = staffRows(report['channels']);
      final legacy = channels.where((r) => r['kind'] == 'preorder').firstOrNull;
      if (legacy != null) {
        final pickup = channels.where((r) => r['kind'] == 'pickup').firstOrNull;
        channels = [
          ...channels.where(
            (r) => r['kind'] != 'pickup' && r['kind'] != 'preorder',
          ),
          {
            'kind': 'pickup',
            for (final field in ['orders', 'revenue'])
              field:
                  ((legacy[field] as num?) ?? 0) +
                  ((pickup?[field] as num?) ?? 0),
          },
        ];
      }
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        builder: (context) => SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Отчёт по заказам',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
                Text(label),
                const SizedBox(height: 20),
                Text(
                  '${formatMoney(revenue)} ₸',
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
                Text('Выручка · $count завершённых заказов'),
                const SizedBox(height: 16),
                for (final entry in {
                  'delivery': 'Доставка',
                  'pickup': 'Самовывоз',
                  'other': 'Прочее',
                }.entries)
                  Builder(
                    builder: (context) {
                      final row = channels
                          .where((item) => item['kind'] == entry.key)
                          .firstOrNull;
                      return ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(entry.value),
                        subtitle: Text('${row?['orders'] ?? 0} заказов'),
                        trailing: Text(
                          '${formatMoney((row?['revenue'] as num?)?.toDouble() ?? 0)} ₸',
                        ),
                      );
                    },
                  ),
                const Divider(),
                Text(
                  'Средний чек: ${formatMoney(count == 0 ? 0 : revenue / count)} ₸',
                ),
                const SizedBox(height: 12),
                const Text(
                  'По дате создания, время Казахстана. Завершённые оплаченные заказы, с учётом скидок и вычетом возвратов. Включает доставку. Бонусная оплата не считается денежной выручкой. Поиск и фильтры статуса не влияют на отчёт.',
                ),
              ],
            ),
          ),
        ),
      );
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Не удалось загрузить отчёт: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _reportLoading = false);
    }
  }

  Future<void> _open(Map<String, dynamic> order) async {
    await Navigator.push(
      context,
      StaffPageRoute<void>(
        builder: (_) =>
            StaffOrderDetail(api: widget.api, role: widget.role, order: order),
      ),
    );
    if (mounted) unawaited(_load());
  }

  Future<void> _filters() async {
    var payment = _payment, statusCode = _status;
    final apply = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, update) => SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  staffText('Фильтры', 'Сүзгілер', 'Filters'),
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 18),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: StaffPicker(
                        label: staffText('Оплата', 'Төлем', 'Payment'),
                        value: payment,
                        options: {
                          '': staffText('Все', 'Барлығы', 'All'),
                          for (final status in [
                            'pending',
                            'paid',
                            'failed',
                            'cancelled',
                            'refunded',
                          ])
                            status: staffStatus(status),
                        },
                        onChanged: (value) {
                          update(() => payment = value);
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: StaffPicker(
                        label: staffText('Статус', 'Мәртебе', 'Status'),
                        value: statusCode,
                        options: {
                          '': staffText('Все', 'Барлығы', 'All'),
                          for (final status in staffOrderTransitions.keys)
                            status: staffStatus(status),
                        },
                        onChanged: (value) {
                          update(() => statusCode = value);
                        },
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 16),
                FilledButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  child: Text(staffText('Применить', 'Қолдану', 'Apply')),
                ),
                TextButton(
                  onPressed: () {
                    payment = '';
                    statusCode = '';
                    Navigator.pop(ctx, true);
                  },
                  child: Text(staffText('Сбросить', 'Тазалау', 'Reset')),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (!mounted || apply != true) return;
    setState(() {
      _payment = payment;
      _status = statusCode;
      _page = 1;
    });
    unawaited(_load());
  }

  Widget _deskTools() {
    final now = DateTime.now().toUtc().add(const Duration(hours: 5));
    final today = DateTime(now.year, now.month, now.day);
    final ranges = [
      for (final d in [0, 1, 6])
        DateTimeRange(
          start: today.subtract(Duration(days: d)),
          end: d == 1 ? today.subtract(const Duration(days: 1)) : today,
        ),
    ];
    final current = ranges.indexWhere((r) => r == _range);
    final filtered = _payment.isNotEmpty || _status.isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 7),
        _DeskTabs(
          [
            staffText('Сегодня', 'Бүгін', 'Today'),
            staffText('Вчера', 'Кеше', 'Yesterday'),
            staffText('7 дней', '7 күн', '7 days'),
          ],
          current,
          (i) => _setDates(ranges[i]),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: StaffTouchField(
                controller: _search,
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.search, size: 21),
                  hintText: staffText(
                    'Номер заказа или телефон',
                    'Тапсырыс № немесе телефон',
                    'Order number or phone',
                  ),
                ),
                onChanged: (_) {
                  _generation++;
                  _page = 1;
                  _debounce?.cancel();
                  _debounce = Timer(const Duration(milliseconds: 300), _load);
                },
              ),
            ),
            const SizedBox(width: 8),
            IconButton(
              tooltip: staffText('Фильтры', 'Сүзгілер', 'Filters'),
              style: IconButton.styleFrom(
                backgroundColor: filtered ? _deskGold : Colors.white,
                minimumSize: const Size(46, 46),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              onPressed: _filters,
              icon: const Icon(Icons.tune_rounded),
            ),
          ],
        ),
        if (current < 0)
          TextButton(onPressed: _dates, child: Text(_periodLabel)),
        Row(
          children: [
            Expanded(
              child: Text(
                '${staffText('Заказы', 'Тапсырыстар', 'Orders')} · $_total',
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 15,
                ),
              ),
            ),
            IconButton(
              onPressed: _dates,
              tooltip: staffText('Период', 'Кезең', 'Period'),
              icon: const Icon(Icons.calendar_month_outlined, size: 18),
            ),
            TextButton.icon(
              onPressed: _reportLoading ? null : _report,
              icon: const Icon(Icons.assessment_outlined, size: 17),
              label: Text(
                staffText('Отчёт', 'Есеп', 'Report'),
                style: const TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 12,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _deskOrder(Map<String, dynamic> order) {
    final items = staffRows(order['items']);
    final first = items.firstOrNull;
    final customer = order['customer'] as Map?;
    final name = '${customer?['name'] ?? ''}'.trim();
    final rawTime = staffDate(order['createdAt']);
    final time = _range?.start == _range?.end
        ? rawTime.split(' ').last
        : rawTime;
    final type =
        order['effectiveFulfillmentType'] ??
        order['fulfillmentType'] ??
        order['orderType'];
    final info = [
      if (first != null) '× ${first['quantity'] ?? 1}',
      if (items.length > 1) '+${items.length - 1} поз.',
      if (name.isNotEmpty)
        name
      else if (customer?['phone'] != null)
        '${customer?['phone']}',
    ].join(' · ');
    return Card(
      margin: const EdgeInsets.only(bottom: 11),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () => _open(order),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 6,
                runSpacing: 4,
                children: [
                  Text.rich(
                    TextSpan(
                      text: '№${order['number']}',
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: _deskInk,
                      ),
                      children: [
                        TextSpan(
                          text: '  $time',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                            color: Color(0xff74665d),
                          ),
                        ),
                      ],
                    ),
                  ),
                  _deskStatus(
                    staffStatus(order['orderStatus']),
                    '${order['orderStatus']}',
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 9),
                child: Row(
                  children: [
                    if (first != null)
                      _DeskPhoto(
                        '${first['productId'] ?? first['product_id'] ?? first['id'] ?? ''}',
                        url: '${first['imageUrl'] ?? first['image_url'] ?? ''}',
                      ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            first == null
                                ? '${order['branch'] ?? ''}'
                                : localizedOrderItemName(first),
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          if (info.isNotEmpty)
                            Text(
                              info,
                              style: const TextStyle(
                                fontSize: 12,
                                color: Color(0xff736357),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const Icon(Icons.chevron_right_rounded, size: 19),
                  ],
                ),
              ),
              const Divider(height: 12, color: Color(0xffeee9e4)),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 6,
                runSpacing: 5,
                children: [
                  if (type != null)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          type == 'delivery'
                              ? Icons.delivery_dining_outlined
                              : Icons.shopping_bag_outlined,
                          size: 17,
                        ),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            staffStatus(type),
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                      ],
                    ),
                  Text(
                    staffStatus(order['paymentStatus']),
                    style: const TextStyle(fontSize: 12),
                  ),
                  Text(
                    staffMoney(order['amount']),
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              if (staffDeliveryReplacementVisible(order))
                Text(
                  staffText(
                    'Замена доставки',
                    'Жеткізуді ауыстыру',
                    'Delivery replacement',
                  ),
                ),
              if (order['lastError'] != null)
                Text(
                  '${order['lastError']}',
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => BulkaRefresh(
    onRefresh: _load,
    child: ListView(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 32),
      children: [
        if (_CashierScope.active(context))
          _deskTools()
        else ...[
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              OutlinedButton(onPressed: _dates, child: Text(_periodLabel)),
              FilledButton(
                onPressed: _reportLoading ? null : _report,
                child: Text(_reportLoading ? 'Загрузка…' : 'Отчёт'),
              ),
              for (final days in [0, 1, 6])
                TextButton(
                  onPressed: () {
                    final now = DateTime.now().toUtc().add(
                      const Duration(hours: 5),
                    );
                    final today = DateTime(now.year, now.month, now.day);
                    _setDates(
                      DateTimeRange(
                        start: today.subtract(Duration(days: days)),
                        end: days == 1
                            ? today.subtract(const Duration(days: 1))
                            : today,
                      ),
                    );
                  },
                  child: Text(
                    days == 0
                        ? 'Сегодня'
                        : days == 1
                        ? 'Вчера'
                        : '7 дней',
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          StaffTouchField(
            controller: _search,
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search),
              labelText: staffText(
                'Поиск заказа',
                'Тапсырысты іздеу',
                'Search orders',
              ),
            ),
            onChanged: (_) {
              _generation++;
              _page = 1;
              _debounce?.cancel();
              _debounce = Timer(const Duration(milliseconds: 300), _load);
            },
          ),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: StaffPicker(
                  label: staffText('Оплата', 'Төлем', 'Payment'),
                  value: _payment,
                  options: {
                    '': staffText('Все', 'Барлығы', 'All'),
                    for (final status in [
                      'pending',
                      'paid',
                      'failed',
                      'cancelled',
                      'refunded',
                    ])
                      status: staffStatus(status),
                  },
                  onChanged: (value) {
                    setState(() {
                      _payment = value;
                      _page = 1;
                    });
                    unawaited(_load());
                  },
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: StaffPicker(
                  label: staffText('Статус', 'Мәртебе', 'Status'),
                  value: _status,
                  options: {
                    '': staffText('Все', 'Барлығы', 'All'),
                    for (final status in staffOrderTransitions.keys)
                      status: staffStatus(status),
                  },
                  onChanged: (value) {
                    setState(() {
                      _status = value;
                      _page = 1;
                    });
                    unawaited(_load());
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
        ],
        if (_loading) const BulkaLoading.wide(),
        if (_error != null) _StaffError(message: _error!, onRetry: _load),
        if (!_loading && _error == null && _orders.isEmpty)
          StaffEmptyState(
            icon: Icons.inbox_outlined,
            title: staffText(
              'Заказов пока нет',
              'Тапсырыстар әлі жоқ',
              'No orders yet',
            ),
            description:
                _search.text.isNotEmpty ||
                    _payment.isNotEmpty ||
                    _status.isNotEmpty
                ? staffText(
                    'Измените поиск или фильтры.',
                    'Іздеуді немесе сүзгілерді өзгертіңіз.',
                    'Try a different search or filter.',
                  )
                : staffText(
                    'После онлайн-оплаты заказ появится здесь.',
                    'Онлайн төлемнен кейін тапсырыс осында пайда болады.',
                    'Paid online orders will appear here.',
                  ),
          ),
        for (final order in _orders)
          if (_CashierScope.active(context))
            _deskOrder(order)
          else
            Card(
              margin: const EdgeInsets.symmetric(vertical: 7),
              child: InkWell(
                borderRadius: BorderRadius.circular(20),
                onTap: () => _open(order),
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        spacing: 12,
                        children: [
                          Text(
                            '№${order['number']}',
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text('${order['branch'] ?? ''}'),
                      Text(
                        '${(order['customer'] as Map?)?['name'] ?? ''} · ${(order['customer'] as Map?)?['phone'] ?? ''}',
                      ),
                      const SizedBox(height: 10),
                      StaffOrderAmounts(order: order),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          Chip(
                            label: Text(staffStatus(order['paymentStatus'])),
                          ),
                          Chip(label: Text(staffStatus(order['orderStatus']))),
                          if (staffDeliveryReplacementVisible(order))
                            Chip(
                              label: Text(
                                staffText(
                                  'Замена доставки',
                                  'Жеткізуді ауыстыру',
                                  'Delivery replacement',
                                ),
                              ),
                            ),
                        ],
                      ),
                      Text(
                        staffDate(order['createdAt']),
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      if (order['lastError'] != null)
                        Text(
                          '${order['lastError']}',
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
        if (_total > 50)
          Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            children: [
              IconButton(
                tooltip: staffText('Назад', 'Артқа', 'Previous'),
                onPressed: _page > 1 && !_loading
                    ? () {
                        _page--;
                        unawaited(_load());
                      }
                    : null,
                icon: const Icon(Icons.chevron_left),
              ),
              Text('$_page / ${max(1, (_total / 50).ceil())} · $_total'),
              IconButton(
                tooltip: staffText('Далее', 'Келесі', 'Next'),
                onPressed: _page * 50 < _total && !_loading
                    ? () {
                        _page++;
                        unawaited(_load());
                      }
                    : null,
                icon: const Icon(Icons.chevron_right),
              ),
            ],
          ),
      ],
    ),
  );
  @override
  void dispose() {
    _generation++;
    _debounce?.cancel();
    _live.dispose();
    _search.dispose();
    super.dispose();
  }
}

class StaffOrderDetail extends StatefulWidget {
  const StaffOrderDetail({
    required this.api,
    required this.role,
    required this.order,
    super.key,
  });
  final StaffApiClient api;
  final String role;
  final Map<String, dynamic> order;
  @override
  State<StaffOrderDetail> createState() => _StaffOrderDetailState();
}

class _StaffOrderDetailState extends State<StaffOrderDetail> {
  late Map<String, dynamic> _order;
  late final StaffLiveRefresh _live;
  String? _error;
  bool _loading = false;
  bool _resolutionSaving = false;
  int _generation = 0;
  String get _path => '/orders/${Uri.encodeComponent('${_order['id']}')}';
  bool get _canEdit => staffCanEditOrders(widget.role);
  bool get _canRefund => staffCanRefundOrders(widget.role);
  bool get _canCancel => staffCanCancelOrders(widget.role);
  @override
  void initState() {
    super.initState();
    _order = Map.of(widget.order);
    _live = StaffLiveRefresh(
      widget.api,
      () => _refresh(),
      isBusy: () => _loading,
      events: ['order.updated', 'order.customer_arrived'],
    );
  }

  Future<void> _refresh() async {
    if (!mounted) return;
    final generation = ++_generation;
    setState(() => _loading = true);
    try {
      final result = await widget.api.request(
        '/orders?search=${Uri.encodeQueryComponent('${_order['number']}')}&pageSize=50',
      );
      final updated = staffRows(
        result['orders'],
      ).where((row) => row['id'] == _order['id']).firstOrNull;
      if (mounted && generation == _generation) {
        setState(() {
          if (updated != null) _order = updated;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted && generation == _generation) setState(() => _error = '$e');
    } finally {
      if (mounted && generation == _generation) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _status(String status) async {
    if (staffHasUnresolvedDelivery(_order) || _resolutionSaving) return;
    if (status == 'cancelled' ? !_canCancel : !_canEdit) return;
    final saved = await staffEdit(
      context,
      title: staffStatus(status),
      description: status == 'cancelled'
          ? staffText(
              'Вызванный курьер отменится автоматически, затем отменится заказ и начнётся возврат оплаченной суммы.',
              'Шақырылған курьер автоматты түрде тоқтатылады, содан кейін тапсырыс тоқтатылып, төлемді қайтару басталады.',
              'The dispatched courier will be cancelled automatically, then the order will be cancelled and its payment refunded.',
            )
          : '№${_order['number']}',
      fields: status == 'cancelled'
          ? [
              StaffField(
                'reason',
                staffText(
                  'Причина отмены',
                  'Бас тарту себебі',
                  'Cancellation reason',
                ),
                required: true,
                type: 'multiline',
                maxLength: 500,
              ),
            ]
          : [],
      save: (values) async {
        final reason = '${values['reason'] ?? ''}'.trim().replaceAll(
          RegExp(r'\s+'),
          ' ',
        );
        if (status == 'cancelled' &&
            (reason.length < 3 ||
                !RegExp(
                  r'[a-zA-Zа-яА-ЯәғқңөұүһіӘҒҚҢӨҰҮҺІ0-9]',
                ).hasMatch(reason))) {
          throw Exception(
            staffText(
              'Укажите причину минимум из 3 символов',
              'Кемінде 3 таңбадан тұратын себеп жазыңыз',
              'Enter a reason of at least 3 characters',
            ),
          );
        }
        final result = await widget.api.request(
          '$_path/status',
          method: 'PATCH',
          body: {'status': status, 'cancellationReason': reason},
        );
        if (mounted) {
          _generation++;
          setState(
            () => _order = {
              ..._order,
              ...Map<String, dynamic>.from(result['order'] as Map),
            },
          );
        }
      },
    );
    if (saved == true && mounted) unawaited(_refresh());
  }

  Future<void> _courier() async {
    if (staffHasUnresolvedDelivery(_order) || _resolutionSaving) return;
    if (!_canEdit) return;
    try {
      final result = await widget.api.request('/couriers');
      if (!mounted) return;
      final options = {
        for (final c in staffRows(
          result['couriers'],
        ).where((c) => c['active'] == true))
          '${c['id']}': '${c['name']} · ${c['phone']}',
      };
      if (options.isEmpty) {
        throw Exception(
          staffText(
            'Нет активных курьеров',
            'Белсенді курьерлер жоқ',
            'No active couriers',
          ),
        );
      }
      await staffEdit(
        context,
        title: staffText(
          'Назначить курьера',
          'Курьер тағайындау',
          'Assign courier',
        ),
        fields: [
          StaffField(
            'courierId',
            staffText('Курьер', 'Курьер', 'Courier'),
            options: options,
          ),
        ],
        save: (values) async {
          await widget.api.request(
            '$_path/courier',
            method: 'PATCH',
            body: {...values, 'estimatedDeliveryAt': null},
          );
        },
      );
      if (mounted) unawaited(_refresh());
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  Future<void> _proof() async {
    try {
      final result = await widget.api.request('$_path/delivery-proof');
      if (!mounted) return;
      final proof = Map<String, dynamic>.from(result['proof'] as Map);
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => BulkaActionDialog(
          title: Text(
            staffText(
              'Подтверждение доставки',
              'Жеткізу растамасы',
              'Delivery proof',
            ),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                StaffFacts({
                  staffText('Получатель', 'Алушы', 'Recipient'):
                      '${(_order['customer'] as Map?)?['name'] ?? '—'}',
                  'PIN': proof['pinVerified'] == true
                      ? staffText('Проверен', 'Тексерілді', 'Verified')
                      : staffText(
                          'Не проверен',
                          'Тексерілмеді',
                          'Not verified',
                        ),
                  staffText(
                    'Курьер',
                    'Курьер',
                    'Courier',
                  ): '${(proof['courier'] as Map?)?['name'] ?? '—'} · ${(proof['courier'] as Map?)?['phone'] ?? ''}',
                  staffText('Время', 'Уақыт', 'Time'): staffDate(
                    proof['deliveredAt'] ?? proof['createdAt'],
                  ),
                }),
                if (proof['latitude'] is num && proof['longitude'] is num)
                  TextButton.icon(
                    onPressed: () => launchUrl(
                      Uri.https('yandex.kz', '/maps/', {
                        'pt': '${proof['longitude']},${proof['latitude']}',
                        'z': '17',
                      }),
                      mode: LaunchMode.externalApplication,
                    ),
                    icon: const Icon(Icons.location_on_outlined),
                    label: Text(
                      staffText(
                        'Место вручения',
                        'Тапсыру орны',
                        'Delivery location',
                      ),
                    ),
                  ),
                if (proof['photoUrl'] != null)
                  Image.network(
                    '${proof['photoUrl']}',
                    errorBuilder: (_, _, _) => Text(
                      staffText(
                        'Фото недоступно',
                        'Фото қолжетімсіз',
                        'Photo unavailable',
                      ),
                    ),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: Text(staffText('Закрыть', 'Жабу', 'Close')),
            ),
          ],
        ),
      );
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  Future<void> _refund() async {
    if (!_canRefund) return;
    await Navigator.push(
      context,
      StaffPageRoute<void>(
        builder: (_) => StaffRefund(api: widget.api, order: _order),
      ),
    );
    if (mounted) unawaited(_refresh());
  }

  Future<void> _reviewDelivery(String action) async {
    if (_resolutionSaving ||
        !staffNeedsPickupApproval(_order) ||
        !staffCanReviewDeliveryResolution(widget.role)) {
      return;
    }
    final resolutionId = (_order['deliveryResolution'] as Map)['id'];
    setState(() => _resolutionSaving = true);
    _generation++;
    try {
      final result = await widget.api.request(
        '$_path/delivery-resolution',
        method: 'POST',
        body: {'action': action, 'resolutionId': resolutionId},
      );
      if (mounted) {
        setState(() {
          _generation++;
          _order = {
            ..._order,
            ...Map<String, dynamic>.from(result['order'] as Map),
          };
          _loading = false;
          _error = null;
        });
      }
    } catch (error) {
      if (mounted) setState(() => _error = '$error');
      await _refresh();
    } finally {
      if (mounted) setState(() => _resolutionSaving = false);
    }
  }

  Future<void> _substitute() async {
    if (!_canEdit) return;
    try {
      final result = await widget.api.request('$_path/substitution-options');
      final options = result['options'] as Map;
      final lines = staffRows(options['lines']);
      if (lines.isEmpty) {
        throw Exception(
          staffText(
            'Нет доступных позиций',
            'Қолжетімді тауарлар жоқ',
            'No eligible items',
          ),
        );
      }
      if (!mounted) return;
      await staffEdit(
        context,
        title: staffText(
          'Замена товара',
          'Тауарды ауыстыру',
          'Item substitution',
        ),
        fields: [
          StaffField(
            'lineKey',
            staffText('Товар', 'Тауар', 'Item'),
            options: {
              for (final row in lines)
                '${row['lineKey']}':
                    '${row['name']} · ${row['refundableQuantity']}',
            },
          ),
          StaffField(
            'quantity',
            staffText('Количество', 'Саны', 'Quantity'),
            type: 'number',
            required: true,
            minimum: 0.001,
          ),
          StaffField(
            'action',
            staffText('Действие', 'Әрекет', 'Action'),
            options: {
              'call_customer': staffText(
                'Позвонить клиенту',
                'Клиентке қоңырау шалу',
                'Call customer',
              ),
              'remove_refund': staffText(
                'Убрать и вернуть деньги',
                'Алып тастап, ақшаны қайтару',
                'Remove and refund',
              ),
              'replace_with_approval': staffText(
                'Предложить замену клиенту',
                'Клиентке ауыстыру ұсыну',
                'Request customer approval',
              ),
            },
          ),
          StaffField(
            'replacementProductId',
            staffText('Товар для замены', 'Ауыстыратын тауар', 'Replacement'),
            options: {
              '': staffText('Не выбран', 'Таңдалмады', 'Not selected'),
              for (final row in staffRows(options['replacements']))
                '${row['productId']}': '${row['productName']}',
            },
          ),
          StaffField(
            'note',
            staffText('Комментарий', 'Пікір', 'Note'),
            type: 'multiline',
            maxLength: 500,
          ),
        ],
        initial: {'quantity': 1},
        save: (values) async {
          final line = lines.firstWhere(
            (row) => row['lineKey'] == values['lineKey'],
          );
          if ((values['quantity'] as num) >
              (line['refundableQuantity'] as num)) {
            throw Exception(
              staffText(
                'Количество превышает доступное',
                'Саны қолжетімді мөлшерден асады',
                'Quantity exceeds available amount',
              ),
            );
          }
          if (values['action'] == 'replace_with_approval' &&
              values['replacementProductId'] == '') {
            throw Exception(
              staffText(
                'Выберите замену',
                'Ауыстыруды таңдаңыз',
                'Select a replacement',
              ),
            );
          }
          final body = Map<String, dynamic>.of(values);
          if (body['replacementProductId'] == '') {
            body.remove('replacementProductId');
          }
          await widget.api.request(
            '$_path/substitutions',
            method: 'POST',
            body: body,
          );
        },
      );
      if (mounted) unawaited(_refresh());
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final customer = _order['customer'] as Map? ?? {};
    final courier = _order['courier'] as Map?;
    final delivery =
        (_order['effectiveFulfillmentType'] ?? _order['fulfillmentType']) ==
        'delivery';
    return Scaffold(
      appBar: AppBar(title: Text('№${_order['number']}'), centerTitle: true),
      body: BulkaRefresh(
        onRefresh: _refresh,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            if (_loading) const BulkaLoading.wide(),
            if (_error != null)
              _StaffError(message: _error!, onRetry: _refresh),
            StaffOrderAmounts(order: _order),
            StaffDeliveryResolutionNotice(
              order: _order,
              saving: _resolutionSaving,
              onReview: staffCanReviewDeliveryResolution(widget.role)
                  ? _reviewDelivery
                  : null,
            ),
            if (_order['courierDispatchStatus'] == 'awaiting_receipt')
              const StaffReceiptDispatchNotice(),
            if (_order['posReceiptDue'] == true)
              const StaffDeferredReceiptNotice(),
            const SizedBox(height: 12),
            StaffFacts({
              staffText('Оплата', 'Төлем', 'Payment'): staffStatus(
                _order['paymentStatus'],
              ),
              staffText('Статус', 'Мәртебе', 'Status'): staffStatus(
                _order['orderStatus'],
              ),
              staffText('Филиал', 'Филиал', 'Branch'):
                  '${_order['branch'] ?? '—'}',
              staffText('Создан', 'Құрылды', 'Created'): staffDate(
                _order['createdAt'],
              ),
              staffText('Клиент', 'Клиент', 'Customer'):
                  '${customer['name'] ?? '—'}',
              staffText('Телефон', 'Телефон', 'Phone'):
                  '${customer['phone'] ?? '—'}',
              staffText('Получение', 'Алу', 'Fulfillment'): staffStatus(
                _order['orderType'] ?? _order['fulfillmentType'],
              ),
              if (_order['pickupTime'] != null)
                staffText('Время получения', 'Алу уақыты', 'Pickup time'):
                    staffDate(_order['pickupTime']),
              staffText('Бонусы', 'Бонустар', 'Bonus'): staffNumber(
                _order['earnedBonus'],
              ),
              if (_order['refundStatus'] != null)
                staffText(
                  'Возврат',
                  'Қайтару',
                  'Refund',
                ): '${staffStatus(_order['refundStatus'])} · ${staffMoney(_order['refundAmount'])}',
              if (courier != null)
                staffText('Курьер', 'Курьер', 'Courier'):
                    '${courier['name']} · ${courier['phone']}',
            }),
            if (customer['phone'] != null)
              OutlinedButton.icon(
                onPressed: () =>
                    launchUrl(Uri(scheme: 'tel', path: '${customer['phone']}')),
                icon: const Icon(Icons.phone_outlined),
                label: Text(
                  staffText(
                    'Позвонить клиенту',
                    'Клиентке қоңырау шалу',
                    'Call customer',
                  ),
                ),
              ),
            const Divider(height: 32),
            for (final item in staffRows(_order['items']))
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(localizedOrderItemName(item)),
                subtitle: Text(
                  '${staffNumber(item['quantity'])} × ${staffMoney(item['price'])}',
                ),
              ),
            if ('${_order['comment'] ?? ''}'.isNotEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text('${_order['comment']}'),
              ),
            if ((_canEdit || _canCancel) && !staffHasUnresolvedDelivery(_order))
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (final status
                      in staffOrderTransitions['${_order['orderStatus']}'] ??
                          <String>[])
                    if (status == 'cancelled' ? _canCancel : _canEdit)
                      OutlinedButton(
                        onPressed: () => _status(status),
                        child: Text(staffStatus(status)),
                      ),
                  if (_canEdit && _order['paymentStatus'] == 'paid')
                    OutlinedButton(
                      onPressed: _substitute,
                      child: Text(
                        staffText(
                          'Замена товара',
                          'Тауарды ауыстыру',
                          'Substitute item',
                        ),
                      ),
                    ),
                  if (_canEdit && delivery)
                    OutlinedButton(
                      onPressed: _courier,
                      child: Text(
                        staffText(
                          'Назначить курьера',
                          'Курьер тағайындау',
                          'Assign courier',
                        ),
                      ),
                    ),
                ],
              ),
            if (_canRefund &&
                !staffHasUnresolvedDelivery(_order) &&
                _order['paymentStatus'] == 'paid' &&
                !['processing', 'unknown'].contains(_order['refundStatus']))
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: OutlinedButton(
                  onPressed: _refund,
                  child: Text(
                    staffText(
                      'Частичный возврат',
                      'Ішінара қайтару',
                      'Partial refund',
                    ),
                  ),
                ),
              ),
            if (delivery)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: OutlinedButton(
                  onPressed: _proof,
                  child: Text(
                    staffText(
                      'Подтверждение доставки',
                      'Жеткізу растамасы',
                      'Delivery proof',
                    ),
                  ),
                ),
              ),
            if (delivery && ['owner', 'admin'].contains(widget.role))
              OutlinedButton.icon(
                onPressed: () async {
                  await Navigator.push(
                    context,
                    StaffPageRoute<void>(
                      builder: (_) => Scaffold(
                        appBar: AppBar(
                          title: Text(
                            staffText('Доставка', 'Жеткізу', 'Delivery'),
                          ),
                        ),
                        body: StaffDispatch(
                          api: widget.api,
                          orderId: '${_order['id']}',
                        ),
                      ),
                    ),
                  );
                  if (mounted) unawaited(_refresh());
                },
                icon: const Icon(Icons.local_shipping_outlined),
                label: Text(
                  staffText(
                    'Управление доставкой',
                    'Жеткізуді басқару',
                    'Manage delivery',
                  ),
                ),
              ),
            for (final sub in staffRows(_order['substitutions']))
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text('${sub['productName']} × ${sub['quantity']}'),
                      if (sub['replacementProductName'] != null)
                        Text('→ ${sub['replacementProductName']}'),
                      Text(staffStatus(sub['status'])),
                      if (sub['error'] != null) Text('${sub['error']}'),
                      if (_canEdit && sub['status'] == 'approved')
                        OutlinedButton(
                          onPressed: () async {
                            await staffEdit(
                              context,
                              title: staffText(
                                'Завершить замену',
                                'Ауыстыруды аяқтау',
                                'Complete substitution',
                              ),
                              fields: [],
                              save: (_) async {
                                await widget.api.request(
                                  '$_path/substitutions/${Uri.encodeComponent('${sub['id']}')}/complete',
                                  method: 'PATCH',
                                );
                              },
                            );
                            if (mounted) unawaited(_refresh());
                          },
                          child: Text(
                            staffText('Завершить', 'Аяқтау', 'Complete'),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    _generation++;
    _live.dispose();
    super.dispose();
  }
}

class StaffRefund extends StatefulWidget {
  const StaffRefund({required this.api, required this.order, super.key});
  final StaffApiClient api;
  final Map<String, dynamic> order;
  @override
  State<StaffRefund> createState() => _StaffRefundState();
}

class _StaffRefundState extends State<StaffRefund> {
  Map<String, dynamic>? _options, _preview;
  final _quantities = <String, TextEditingController>{};
  final _reason = TextEditingController();
  bool _loading = true, _busy = false;
  String? _error, _idempotency;
  String get _path => '/orders/${Uri.encodeComponent('${widget.order['id']}')}';
  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final result = await widget.api.request('$_path/refund-options');
      if (!mounted) return;
      _options = Map<String, dynamic>.from(result['refund'] as Map);
      for (final line in staffRows(_options!['lines'])) {
        _quantities['${line['lineKey']}'] = TextEditingController(text: '0');
      }
    } catch (e) {
      if (mounted) _error = '$e';
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  List<Map<String, dynamic>> _items() {
    final result = <Map<String, dynamic>>[];
    for (final line in staffRows(_options?['lines'])) {
      final quantity = num.tryParse(
        _quantities['${line['lineKey']}']!.text.replaceAll(',', '.'),
      );
      final step = (line['quantityStep'] as num?) ?? 1;
      final scaled = quantity == null || !quantity.isFinite
          ? 0
          : (quantity * 1000).round();
      if (quantity == null ||
          !quantity.isFinite ||
          (quantity * 1000 - scaled).abs() > 0.000001 ||
          scaled % (step * 1000).round().clamp(1, 1000) != 0 ||
          quantity < 0 ||
          quantity > (line['refundableQuantity'] as num)) {
        throw Exception(
          staffText(
            'Проверьте количество товаров',
            'Тауарлар санын тексеріңіз',
            'Check item quantities',
          ),
        );
      }
      if (quantity > 0) {
        result.add({'lineKey': line['lineKey'], 'quantity': quantity});
      }
    }
    if (result.isEmpty) {
      throw Exception(
        staffText(
          'Выберите товары для возврата',
          'Қайтарылатын тауарларды таңдаңыз',
          'Select items to refund',
        ),
      );
    }
    return result;
  }

  Future<void> _calculate() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final items = _items();
      final result = await widget.api.request(
        '$_path/partial-refund-preview',
        method: 'POST',
        body: {'items': items, 'reason': _reason.text.trim()},
      );
      if (mounted) {
        setState(
          () => _preview = Map<String, dynamic>.from(result['preview'] as Map),
        );
      }
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _submit() async {
    if (_preview == null || _busy) return;
    final items = _items();
    final saved = await staffEdit(
      context,
      title: staffText(
        'Подтвердить возврат',
        'Қайтаруды растау',
        'Confirm refund',
      ),
      description:
          '№${widget.order['number']} · ${staffMoney(_preview!['amount'])}',
      fields: [],
      submitLabel: staffText(
        'Вернуть деньги',
        'Ақшаны қайтару',
        'Refund payment',
      ),
      save: (_) async {
        // Retain this key after uncertain network failures. Never double-submit a refund.
        _idempotency ??= staffRequestId();
        final result = await widget.api.request(
          '$_path/partial-refund',
          method: 'POST',
          body: {
            'idempotencyKey': _idempotency,
            'items': items,
            'reason': _reason.text.trim(),
          },
        );
        final status = (result['refund'] as Map?)?['status'];
        if (status == 'failed') {
          throw Exception(
            staffText(
              'Возврат отклонён',
              'Қайтару қабылданбады',
              'Refund failed',
            ),
          );
        }
      },
    );
    if (saved == true && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(
        staffText('Частичный возврат', 'Ішінара қайтару', 'Partial refund'),
      ),
    ),
    body: ListView(
      padding: const EdgeInsets.all(20),
      children: [
        if (_loading || _busy) const BulkaLoading.wide(),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.all(12),
            child: Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        if (_options != null) ...[
          StaffFacts({
            staffText('Оплачено', 'Төленді', 'Paid'): staffMoney(
              _options!['paidAmount'],
            ),
            staffText('Уже возвращено', 'Қайтарылды', 'Already refunded'):
                staffMoney(_options!['alreadyRefunded']),
            staffText(
              'Доступно для возврата',
              'Қайтаруға қолжетімді',
              'Available',
            ): staffMoney(
              _options!['remainingAmount'],
            ),
          }),
          for (final line in staffRows(_options!['lines']))
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: StaffTouchField(
                controller: _quantities['${line['lineKey']}'],
                enabled: !_busy && _idempotency == null,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  labelText: '${line['name']}',
                  helperText:
                      '${staffText('Доступно', 'Қолжетімді', 'Available')}: ${line['refundableQuantity']}',
                ),
                onChanged: (_) => setState(() => _preview = null),
              ),
            ),
          StaffTouchField(
            controller: _reason,
            enabled: !_busy && _idempotency == null,
            maxLength: 500,
            decoration: InputDecoration(
              labelText: staffText('Причина', 'Себебі', 'Reason'),
            ),
            onChanged: (_) => setState(() => _preview = null),
          ),
          const SizedBox(height: 16),
          if (_preview != null) ...[
            StaffFacts({
              staffText(
                'Вернём на карту',
                'Картаға қайтарылады',
                'Card refund',
              ): staffMoney(
                _preview!['amount'],
              ),
              staffText(
                'Восстановим бонусы',
                'Бонустар қалпына келеді',
                'Restore bonus',
              ): staffNumber(
                (_preview!['adjustment'] as Map?)?['spentBonusRestored'],
              ),
              staffText(
                'Отменим начисление',
                'Есептеу жойылады',
                'Reverse earned bonus',
              ): staffNumber(
                (_preview!['adjustment'] as Map?)?['earnedBonusReversed'],
              ),
            }),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _busy ? null : _submit,
              child: Text(
                staffText(
                  'Подтвердить сумму',
                  'Соманы растау',
                  'Confirm amount',
                ),
              ),
            ),
          ],
          if (_preview == null)
            FilledButton(
              onPressed: _busy ? null : _calculate,
              child: Text(
                staffText(
                  'Рассчитать возврат',
                  'Қайтаруды есептеу',
                  'Calculate refund',
                ),
              ),
            ),
        ],
      ],
    ),
  );
  @override
  void dispose() {
    for (final c in _quantities.values) {
      c.dispose();
    }
    _reason.dispose();
    super.dispose();
  }
}
