part of '../main.dart';

class PaymentReceiptScreen extends StatefulWidget {
  const PaymentReceiptScreen({required this.receiptUrl, this.api, super.key});
  final String receiptUrl;
  final BulkaApiClient? api;

  @override
  State<PaymentReceiptScreen> createState() => _PaymentReceiptScreenState();
}

class _PaymentReceiptScreenState extends State<PaymentReceiptScreen> {
  late final _api = widget.api ?? BulkaApiClient();
  late Future<PaymentReceipt> _receipt;
  bool _sharing = false;

  @override
  void initState() {
    super.initState();
    _receipt = _api.getPaymentReceipt(widget.receiptUrl);
  }

  @override
  void dispose() {
    if (widget.api == null) _api.dispose();
    super.dispose();
  }

  Future<void> _share(
    PaymentReceipt receipt,
    BuildContext buttonContext,
  ) async {
    if (_sharing) return;
    final box = buttonContext.findRenderObject() as RenderBox?;
    final origin = box == null
        ? null
        : box.localToGlobal(Offset.zero) & box.size;
    setState(() => _sharing = true);
    try {
      final bytes = await buildPaymentReceiptPdf(receipt);
      if (!mounted) return;
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile.fromData(bytes, mimeType: 'application/pdf')],
          fileNameOverrides: ['Bulka-${receipt.documentNumber}.pdf'],
          subject: '${'receipt_title'.tr} ${receipt.documentNumber}',
          sharePositionOrigin: origin,
        ),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(bulkaSnackBar(content: Text('receipt_share_error'.tr)));
      }
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: _storefrontBackground,
    appBar: AppBar(
      centerTitle: true,
      scrolledUnderElevation: 0,
      title: Text(
        'receipt_title'.tr,
        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 17),
      ),
      backgroundColor: _storefrontBackground,
      leading: IconButton(
        tooltip: 'close_tooltip'.tr,
        icon: const CircleAvatar(
          radius: 17,
          backgroundColor: Color(0xfffffdfa),
          child: Icon(Icons.close_rounded, size: 21, color: Color(0xff54270f)),
        ),
        onPressed: () => Navigator.pop(context),
      ),
    ),
    body: SafeArea(
      top: false,
      child: FutureBuilder<PaymentReceipt>(
        future: _receipt,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('receipt_load_error'.tr, textAlign: TextAlign.center),
                    const SizedBox(height: 16),
                    OutlinedButton(
                      onPressed: () => setState(() {
                        _receipt = _api.getPaymentReceipt(widget.receiptUrl);
                      }),
                      child: Text('retry_btn'.tr),
                    ),
                  ],
                ),
              ),
            );
          }
          final receipt = snapshot.data;
          if (receipt == null) {
            return const Center(child: CircularProgressIndicator());
          }
          return ListView(
            padding: const EdgeInsets.fromLTRB(13, 6, 13, 28),
            children: [
              Center(
                child: CircleAvatar(
                  radius: 23,
                  backgroundColor: const Color(0xffffce45),
                  child: Icon(
                    receipt.isRefund
                        ? Icons.replay_rounded
                        : Icons.check_rounded,
                    size: 28,
                    color: const Color(0xff54270f),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                receipt.isRefund ? 'orders_refund'.tr : 'receipt_paid'.tr,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 3),
              Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text.rich(
                    TextSpan(text: receipt.money(receipt.amount)),
                    style: const TextStyle(
                      fontSize: 31,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -1,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Container(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                decoration: BoxDecoration(
                  color: const Color(0xfffffdfa),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'order_details_title'.trArgs({
                        'number': receipt.orderNumber,
                      }),
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 5),
                    DefaultTextStyle(
                      style: Theme.of(context).textTheme.bodySmall!.copyWith(
                        color: const Color(0xff775c4a),
                        fontSize: 11.5,
                      ),
                      child: Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        spacing: 8,
                        runSpacing: 4,
                        children: [
                          Wrap(
                            spacing: 4,
                            children: [
                              Text('receipt_document'.tr),
                              Text(receipt.documentNumber),
                            ],
                          ),
                          Text(formatDateTime(receipt.transactionAt)),
                        ],
                      ),
                    ),
                    const SizedBox(height: 9),
                    if (receipt.items.isEmpty) Text('receipt_empty'.tr),
                    for (final item in receipt.items) ...[
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        child: Row(
                          children: [
                            Expanded(
                              flex: 2,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    localizedOrderItemName(item),
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                      fontSize: 13,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    '${orderItemQuantityLabel(item)} × ${receipt.money(orderItemUnitPrice(item))}',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: Color(0xff775c4a),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            ConstrainedBox(
                              constraints: BoxConstraints(
                                maxWidth: MediaQuery.sizeOf(context).width * .3,
                              ),
                              child: Align(
                                alignment: Alignment.centerRight,
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    receipt.money(orderItemLineTotal(item)),
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Divider(height: 1, color: Color(0xffeee6dc)),
                    ],
                    const SizedBox(height: 10),
                    if (receipt.hasDelivery ||
                        receipt.discount > 0 ||
                        receipt.bonusSpent > 0)
                      _OrderInfoRow(
                        label: 'receipt_goods'.tr,
                        value: receipt.money(receipt.goodsSubtotal),
                      ),
                    if (receipt.bonusSpent > 0)
                      _OrderInfoRow(
                        label: 'checkout_bonus_spent'.tr,
                        value: '−${receipt.money(receipt.bonusSpent)}',
                      ),
                    if (receipt.discount > 0)
                      _OrderInfoRow(
                        label: 'receipt_discount'.tr,
                        value: '−${receipt.money(receipt.discount)}',
                      ),
                    if (receipt.hasDelivery)
                      _OrderInfoRow(
                        label: 'checkout_delivery_fee'.tr,
                        value: receipt.money(receipt.deliveryFee),
                      ),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'receipt_total'.tr,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 16,
                            ),
                          ),
                        ),
                        Flexible(
                          child: Align(
                            alignment: Alignment.centerRight,
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                receipt.money(receipt.amount),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 21,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              if (!receipt.isRefund &&
                  receipt.paymentLabel != 'receipt_paid'.tr)
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 16, 10, 0),
                  child: Row(
                    children: [
                      const Icon(Icons.credit_card_rounded, size: 19),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          receipt.paymentLabel,
                          style: const TextStyle(fontSize: 13),
                        ),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 16),
              Builder(
                builder: (buttonContext) => FilledButton.icon(
                  onPressed: _sharing
                      ? null
                      : () => _share(receipt, buttonContext),
                  icon: const Icon(Icons.ios_share_rounded),
                  label: Text('receipt_share'.tr),
                ),
              ),
            ],
          );
        },
      ),
    ),
  );
}
