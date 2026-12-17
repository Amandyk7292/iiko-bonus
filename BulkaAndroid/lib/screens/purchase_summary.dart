part of '../main.dart';

const _detailInk = Color(0xFF52260F);
const _detailPaper = Color(0xFFFFFEFA);
const _detailYellow = Color(0xFFFFBF18);

class _OrderPage extends StatelessWidget {
  const _OrderPage({
    required this.order,
    required this.body,
    this.action,
    this.bottom,
  });
  final CustomerOrder order;
  final Widget body;
  final Widget? action, bottom;

  @override
  Widget build(BuildContext context) {
    final height = BulkaLayout.appBarHeight(context);
    final bar = MediaQuery.paddingOf(context).top + height;
    final cream = context.bulkaColors.surfaceCream;
    return Scaffold(
      backgroundColor: cream,
      appBar: AppBar(
        toolbarHeight: height,
        centerTitle: true,
        foregroundColor: _detailInk,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        systemOverlayStyle: SystemUiOverlayStyle.dark,
        backgroundColor: _detailYellow,
        flexibleSpace: const SizedBox.expand(child: _AccountPattern()),
        title: _BulkaPageTitle(
          'order_details_title'.trArgs({'number': order.number}),
          color: _detailInk,
        ),
        actions: [SizedBox(width: BulkaLayout.appBarSideSlot, child: action)],
      ),
      body: Stack(
        children: [
          Positioned(
            top: -bar,
            left: 0,
            right: 0,
            height: bar + 48,
            child: const _AccountPattern(),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 20),
            child: ClipRRect(
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(26),
              ),
              child: ColoredBox(color: cream, child: body),
            ),
          ),
        ],
      ),
      bottomNavigationBar: bottom == null
          ? null
          : SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 8, 14, 14),
                child: bottom!,
              ),
            ),
    );
  }
}

class _DetailCard extends StatelessWidget {
  const _DetailCard(this.child);
  final Widget child;
  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: _detailPaper,
      borderRadius: BorderRadius.circular(19),
    ),
    padding: const EdgeInsets.all(15),
    child: child,
  );
}

class _OrderBranchCard extends StatelessWidget {
  const _OrderBranchCard(this.order);
  final CustomerOrder order;
  @override
  Widget build(BuildContext context) {
    final name = order.purchaseBranchName;
    if (name.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 11),
      child: _DetailCard(
        Row(
          children: [
            Container(
              height: 40,
              width: 40,
              decoration: BoxDecoration(
                color: const Color(0xFFFFF0CA),
                borderRadius: BorderRadius.circular(13),
              ),
              child: const Icon(
                Icons.location_on_outlined,
                color: _detailInk,
                size: 21,
              ),
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name, style: _cashStyle(14, _detailInk)),
                  const SizedBox(height: 3),
                  Text(
                    'order_${order.fulfillmentType}'.tr,
                    style: _cashStyle(
                      12,
                      context.bulkaColors.mutedText,
                      FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _OrderItemsCard extends StatelessWidget {
  const _OrderItemsCard(this.order);
  final CustomerOrder order;
  String money(num value) =>
      '${value == value.round() ? _formatCartMoney(value.round()) : formatMoney(value.toDouble())} ₸';
  @override
  Widget build(BuildContext context) {
    final muted = _cashStyle(
      12,
      context.bulkaColors.mutedText,
      FontWeight.w500,
    );
    Widget amountRow(String label, String amount, {bool strong = false}) =>
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: strong ? _cashStyle(16, _detailInk) : muted,
                ),
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Align(
                  alignment: Alignment.centerRight,
                  child: Text(
                    amount,
                    textAlign: TextAlign.right,
                    style: strong ? _cashStyle(19, _detailInk) : muted,
                  ),
                ),
              ),
            ],
          ),
        );
    return _DetailCard(
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('order_items_title'.tr, style: _cashStyle(16, _detailInk)),
          for (final (i, item) in order.items.indexed) ...[
            if (i > 0) const Divider(height: 1, color: Color(0xFFF1E7DD)),
            Builder(
              builder: (context) {
                final url = _asString(item['imageUrl'] ?? item['image_url']);
                final price = orderItemUnitPrice(item);
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 9),
                  child: Row(
                    children: [
                      if (url.isNotEmpty) ...[
                        ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: SizedBox.square(
                            dimension: 44,
                            child: _NetworkImage(
                              photo: true,
                              url: url,
                              fit: BoxFit.cover,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                      ],
                      Expanded(
                        flex: 2,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              localizedOrderItemName(item),
                              style: _cashStyle(13, _detailInk),
                            ),
                            const SizedBox(height: 3),
                            Wrap(
                              children: [
                                if (price > 0)
                                  Text('${money(price)} ', style: muted),
                                Text(
                                  '× ${orderItemQuantityLabel(item)}',
                                  style: muted,
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Align(
                          alignment: Alignment.centerRight,
                          child: Text(
                            money(orderItemLineTotal(item)),
                            textAlign: TextAlign.right,
                            style: _cashStyle(14, _detailInk),
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ],
          const Divider(height: 6, color: Color(0xFFEFE3D7)),
          if (order.discount > 0)
            amountRow('receipt_discount'.tr, '−${money(order.discount)}'),
          amountRow(
            order.paymentStatus.isEmpty || order.paymentStatus == 'refunded'
                ? 'orders_total'.tr
                : 'payment_status_${order.paymentStatus}'.tr,
            money(order.amount),
            strong: true,
          ),
        ],
      ),
    );
  }
}

class _OrderActions extends StatelessWidget {
  const _OrderActions({required this.order, required this.api, this.onSupport});
  final CustomerOrder order;
  final BulkaApiClient api;
  final VoidCallback? onSupport;
  @override
  Widget build(BuildContext context) {
    Widget button(IconData icon, String label, VoidCallback tap) => Expanded(
      child: TextButton.icon(
        onPressed: tap,
        icon: Icon(icon, size: 18),
        label: Text(label, textAlign: TextAlign.center),
        style: TextButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
          foregroundColor: _detailInk,
          backgroundColor: _detailPaper,
          minimumSize: const Size(0, 50),
          textStyle: _cashStyle(12, _detailInk),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(15),
          ),
        ),
      ),
    );
    final receipt = order.receiptUrl;
    return Row(
      children: [
        if (receipt != null && receipt.isNotEmpty) ...[
          button(
            Icons.receipt_long_outlined,
            'order_receipt'.tr,
            () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) =>
                    PaymentReceiptScreen(receiptUrl: receipt, api: api),
              ),
            ),
          ),
          if (onSupport != null) const SizedBox(width: 8),
        ],
        if (onSupport != null)
          button(Icons.support_agent_rounded, 'order_support'.tr, onSupport!),
      ],
    );
  }
}

class _PurchaseSummary extends StatelessWidget {
  const _PurchaseSummary({
    required this.order,
    required this.api,
    required this.onRepeat,
    required this.repeatLoading,
    required this.onSupport,
  });
  final CustomerOrder order;
  final BulkaApiClient api;
  final VoidCallback onRepeat, onSupport;
  final bool repeatLoading;
  @override
  Widget build(BuildContext context) => _OrderPage(
    order: order,
    body: ListView(
      padding: const EdgeInsets.fromLTRB(14, 15, 14, 16),
      children: [
        if (order.orderStatus == 'cancelled')
          _RefundProgressCard(order: order)
        else ...[
          _OrderTimeline(order: order),
          if (_hasRefund(order))
            Padding(
              padding: const EdgeInsets.only(top: 11),
              child: _RefundProgressCard(order: order),
            ),
        ],
        _OrderBranchCard(order),
        const SizedBox(height: 11),
        _OrderItemsCard(order),
        const SizedBox(height: 11),
        _OrderActions(order: order, api: api, onSupport: onSupport),
      ],
    ),
    bottom: order.fulfillmentType == 'preorder'
        ? null
        : FilledButton.icon(
            onPressed: repeatLoading ? null : onRepeat,
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
              backgroundColor: _detailYellow,
              foregroundColor: _detailInk,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
            icon: repeatLoading
                ? const SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.shopping_bag_outlined),
            label: Text(
              'purchase_add_to_cart'.tr,
              style: _cashStyle(15, _detailInk),
            ),
          ),
  );
}
