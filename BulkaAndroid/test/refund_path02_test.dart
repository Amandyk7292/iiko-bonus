import 'package:bulka_bonus/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final (stage, provider, title) in [
    ('succeeded', 'forte', 'Возврат отправлен на карту'),
    ('succeeded', 'personal_account', 'Возврат на личный счёт'),
    ('succeeded', 'historical', 'Возвращено'),
    ('partial', 'forte', 'Частичный возврат'),
    ('unknown', 'forte', 'Проверяем с банком'),
    ('pending', 'forte', 'Оформляем возврат'),
    ('failed', 'forte', 'Нужна проверка возврата'),
    ('', 'historical', ''),
  ]) {
    testWidgets('cancelled order: $stage $provider', (tester) async {
      tester.view.physicalSize = const Size(320, 840);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final api = BulkaApiClient();
      final order = CustomerOrder.fromJson({
        'id': 'fixture',
        'number': 100073,
        'amount': 180,
        'paymentStatus': stage == 'succeeded' ? 'refunded' : 'paid',
        'paymentProvider': provider,
        'orderStatus': 'cancelled',
        'refundStatus': stage,
        'refundAmount': 80,
        'cancellationReason': 'Нет в наличии',
        'fulfillmentType': 'pickup',
        'createdAt': '2026-12-13T07:40:00Z',
      });
      await tester.pumpWidget(
        MaterialApp(
          theme: buildBulkaTheme(),
          home: OrderDetailsScreen(
            api: api,
            initialOrder: order,
            onRepeat: (_) async {},
            onOrderChanged: (_) {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Заказ отменён'), findsOneWidget);
      expect(find.text('Нет в наличии'), findsOneWidget);
      if (title.isNotEmpty) expect(find.text(title), findsOneWidget);
      expect(
        find.text('80 ₸'),
        stage == 'succeeded' || stage == 'partial'
            ? findsOneWidget
            : findsNothing,
      );
      if (stage == 'partial') {
        expect(find.textContaining('на карту'), findsOneWidget);
      } else if (stage != 'succeeded' || provider != 'forte')
        expect(find.textContaining('на карту'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      api.dispose();
    });
  }
}
