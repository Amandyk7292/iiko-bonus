part of '../main.dart';

Future<Uint8List> buildPaymentReceiptPdf(PaymentReceipt receipt) async {
  final doc = pw.Document();
  final base = pw.Font.ttf(
    await rootBundle.load('assets/fonts/Montserrat-Regular-subset.ttf'),
  );
  final bold = pw.Font.ttf(
    await rootBundle.load('assets/fonts/Montserrat-Bold-subset.ttf'),
  );
  Future<pw.MemoryImage> brand(String name) async {
    final data = await rootBundle.load(
      'assets/brand/launch-brandbook-$name.webp',
    );
    return pw.MemoryImage(
      data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
    );
  }

  final logo = await brand('logo');
  final pattern = await brand('pattern');
  const cocoa = pdf.PdfColor.fromInt(0xff54280f);
  const muted = pdf.PdfColor.fromInt(0xff775644);
  const gold = pdf.PdfColor.fromInt(0xffffcd48);
  const cream = pdf.PdfColor.fromInt(0xfff8f4ed);
  const pale = pdf.PdfColor.fromInt(0xfffff0c6);
  const rule = pdf.PdfColor.fromInt(0xffeadfcf);
  pw.Widget text(
    String s, {
    double size = 15,
    bool strong = false,
    pdf.PdfColor color = cocoa,
    pw.TextAlign align = pw.TextAlign.left,
  }) => pw.Text(
    s,
    textAlign: align,
    style: pw.TextStyle(
      font: strong ? bold : base,
      fontSize: size,
      color: color,
    ),
  );
  pw.Widget row(String label, String value, {bool total = false}) =>
      pw.Container(
        padding: pw.EdgeInsets.symmetric(
          vertical: total ? 14 : 5,
          horizontal: 11,
        ),
        decoration: total
            ? pw.BoxDecoration(
                color: gold,
                borderRadius: pw.BorderRadius.circular(15),
              )
            : null,
        child: pw.Row(
          children: [
            pw.Expanded(
              child: text(label, size: total ? 23 : 15, strong: total),
            ),
            pw.SizedBox(width: 8),
            text(value, size: total ? 23 : 15, strong: total),
          ],
        ),
      );
  final data = paymentReceiptItemRows(receipt);
  pw.TableRow cells(List<String> values, {bool heading = false}) => pw.TableRow(
    repeat: heading,
    decoration: heading
        ? pw.BoxDecoration(
            color: pale,
            borderRadius: pw.BorderRadius.circular(10),
          )
        : const pw.BoxDecoration(
            border: pw.Border(bottom: pw.BorderSide(color: rule)),
          ),
    children: [
      for (int i = 0; i < 4; i++)
        pw.Padding(
          padding: pw.EdgeInsets.symmetric(
            horizontal: 7,
            vertical: heading ? 8 : 13,
          ),
          child: text(
            values[i],
            size: heading ? 13 : 14,
            strong: heading || i == 3,
            color: !heading && i == 2 ? muted : cocoa,
            align: i == 0
                ? pw.TextAlign.left
                : i == 1
                ? pw.TextAlign.center
                : pw.TextAlign.right,
          ),
        ),
    ],
  );
  doc.addPage(
    pw.MultiPage(
      pageTheme: pw.PageTheme(
        pageFormat: pdf.PdfPageFormat.a4,
        theme: pw.ThemeData.withFont(base: base, bold: bold),
        margin: const pw.EdgeInsets.fromLTRB(40, 180, 40, 46),
        buildBackground: (ctx) => pw.FullPage(
          ignoreMargins: true,
          child: pw.Stack(
            children: [
              pw.Positioned.fill(child: pw.Container(color: cream)),
              pw.Positioned(
                left: 0,
                right: 0,
                top: 0,
                child: pw.Container(height: 194, color: gold),
              ),
              pw.Positioned(
                right: 0,
                top: 0,
                child: pw.Opacity(
                  opacity: .30,
                  child: pw.Image(
                    pattern,
                    width: 238,
                    height: 193,
                    fit: pw.BoxFit.cover,
                  ),
                ),
              ),
              pw.Positioned(
                left: 40,
                top: 28,
                child: pw.Image(logo, width: 94),
              ),
              pw.Positioned(
                left: 40,
                top: 91,
                child: text('receipt_title'.tr, size: 32, strong: true),
              ),
              pw.Positioned(
                left: 21,
                right: 21,
                top: 154,
                bottom: 23,
                child: pw.Container(
                  decoration: pw.BoxDecoration(
                    color: pdf.PdfColors.white,
                    borderRadius: pw.BorderRadius.circular(30),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      header: (ctx) => pw.Padding(
        padding: const pw.EdgeInsets.fromLTRB(9, 0, 9, 15),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Row(
              children: [
                pw.Expanded(
                  child: text(
                    'order_details_title'.trArgs({
                      'number': receipt.orderNumber,
                    }),
                    strong: true,
                    size: 18,
                  ),
                ),
                text(
                  formatDateTime(receipt.transactionAt),
                  size: 13,
                  color: muted,
                ),
              ],
            ),
            pw.SizedBox(height: 5),
            text(
              "${'receipt_document'.tr} ${receipt.documentNumber}",
              size: 14,
              color: muted,
            ),
            if (receipt.isRefund) text('orders_refund'.tr, strong: true),
          ],
        ),
      ),
      build: (_) => [
        pw.Table(
          defaultVerticalAlignment: pw.TableCellVerticalAlignment.middle,
          columnWidths: const {
            0: pw.FlexColumnWidth(4.6),
            1: pw.FlexColumnWidth(1.6),
            2: pw.FlexColumnWidth(1.9),
            3: pw.FlexColumnWidth(1.9),
          },
          children: [
            cells([
              'receipt_item'.tr,
              'receipt_quantity'.tr,
              'receipt_price'.tr,
              'receipt_amount'.tr,
            ], heading: true),
            for (final item in data) cells(item),
          ],
        ),
        pw.Container(
          padding: const pw.EdgeInsets.only(top: 14),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.stretch,
            children: [
              row('receipt_goods'.tr, receipt.money(receipt.goodsSubtotal)),
              if (receipt.discount > 0)
                row(
                  'receipt_discount'.tr,
                  '-${receipt.money(receipt.discount)}',
                ),
              if (receipt.bonusSpent > 0)
                row(
                  'checkout_bonus_spent'.tr,
                  '-${receipt.money(receipt.bonusSpent)}',
                ),
              if (receipt.hasDelivery)
                row(
                  'checkout_delivery_fee'.tr,
                  receipt.money(receipt.deliveryFee),
                ),
              pw.SizedBox(height: 10),
              row(
                'receipt_total'.tr,
                receipt.money(receipt.amount),
                total: true,
              ),
              pw.Padding(
                padding: const pw.EdgeInsets.fromLTRB(11, 12, 11, 0),
                child: text(receipt.paymentLabel, size: 13, color: muted),
              ),
            ],
          ),
        ),
      ],
    ),
  );
  return doc.save();
}
