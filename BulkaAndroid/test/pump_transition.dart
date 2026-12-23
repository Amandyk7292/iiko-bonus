import 'package:flutter_test/flutter_test.dart';

// Advance past page transitions without waiting for continuous decorative tickers.
Future<void> pumpTransition(WidgetTester tester) async {
  await tester.pump();
  for (var i = 0; i < 15; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}
