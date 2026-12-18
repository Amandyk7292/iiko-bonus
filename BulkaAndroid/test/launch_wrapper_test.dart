import 'package:bulka_bonus/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final slow in [false, true]) {
    testWidgets('wrapper reveals ready app once, slow=$slow', (tester) async {
      final ready = ValueNotifier(!slow);
      addTearDown(ready.dispose);
      await tester.pumpWidget(const MaterialApp(home: SizedBox()));
      final context = tester.element(find.byType(SizedBox).first);
      await tester.runAsync(() async {
        for (final key in [
          'launch-brandbook-logo.webp',
          'launch-brandbook-pattern.webp',
          'wrapper-start.png',
        ]) {
          await precacheImage(AssetImage('assets/brand/$key'), context);
        }
      });
      await tester.pumpWidget(
        BulkaLaunchWrapper(
          child: MaterialApp(
            home: ValueListenableBuilder<bool>(
              valueListenable: ready,
              builder: (_, value, _) =>
                  value ? const Text('home') : const NativeLaunchArtwork(),
            ),
          ),
        ),
      );
      final cover = find.descendant(
        of: find.byType(BulkaLaunchWrapper),
        matching: find.byKey(const ValueKey('launch-wrapper-cover')),
      );
      await tester.pump();
      // Widget tests have no raster thread. Advance through the safety timeout.
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1400));
      expect(cover, findsOneWidget);
      if (slow) {
        await tester.pump(const Duration(seconds: 2));
        expect(cover, findsOneWidget);
        ready.value = true;
        await tester.pump();
      }
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(cover, findsOneWidget);
      await tester.pumpAndSettle();
      expect(cover, findsNothing);
      expect(find.text('home'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
