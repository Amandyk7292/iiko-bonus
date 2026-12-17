import 'package:bulka_bonus/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('Cascade on scroll in both directions', (t) async {
    final c = ScrollController();
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            height: 300,
            child: ListView(
              controller: c,
              children: [
                const SizedBox(height: 340),
                const LentaCascade(
                  children: [
                    Text('author'),
                    Text('body'),
                    Text('purchase'),
                    Text('actions'),
                  ],
                ),
                const SizedBox(height: 500),
              ],
            ),
          ),
        ),
      ),
    );
    double alpha(String text) => t
        .widget<Opacity>(
          find
              .ancestor(
                of: find.text(text, skipOffstage: false),
                matching: find.byType(Opacity, skipOffstage: false),
              )
              .first,
        )
        .opacity;
    for (final offset in [200.0, 380.0]) {
      c.jumpTo(offset);
      await t.pump();
      await t.pump();
      await t.pump(const Duration(milliseconds: 100));
      expect(alpha('author'), greaterThan(alpha('body')));
      expect(alpha('actions'), 0);
      await t.pumpAndSettle();
      expect(alpha('actions'), 1);
      c.jumpTo(490);
      await t.pump();
      await t.pump();
      expect(alpha('author'), 0);
    }
    await t.pumpWidget(const SizedBox());
    c.dispose();
  });
}
