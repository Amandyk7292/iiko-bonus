import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:bulka_bonus/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('grouping', () {
    expect(formatMoney(10670), '10 670');
    expect(formatMoney(-1234567.89), '-1 234 567.89');
  });
  test('branded PDF', () async {
    final items = [
      for (final (name, q, p) in [
        ('Плетёнка с маком', 2, 650),
        ('Синнабон', 2, 950),
        ('Пирог Орео', 1, 3000),
        ('Мини пончики в стаканчике', 1, 800),
        ('Пончик Орео', 1, 890),
        ('Пончик Шоколадный', 1, 890),
        ('Мороженое', 1, 2900),
      ])
        {'name': name, 'quantity': q, 'unitPrice': p, 'lineTotal': q * p},
    ];
    for (final count in [1, 6]) {
      final r = PaymentReceipt.fromJson({
        'orderNumber': 100075,
        'documentNumber': 'BLK-100075',
        'transactionAt': '2026-11-05T17:43:00Z',
        'cardLastFour': '1328',
        'amount': 11680 * count,
        'hasDelivery': true,
        'items': [for (int i = 0; i < count; i++) ...items],
      });
      final bytes = await buildPaymentReceiptPdf(r);
      expect(bytes, isNotEmpty);
      await File('../scratch/bulka-$count.pdf').writeAsBytes(bytes);
    }
  });
}
