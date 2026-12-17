import 'package:bulka_bonus/core/cart_provider.dart';
import 'package:bulka_bonus/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

void main() {
  testWidgets(
    'bottom navigation keeps accessible tabs and centered cart at 320 pixels',
    (tester) async {
      final semantics = tester.ensureSemantics();
      appLanguageNotifier.value = 'kk';
      tester.view.physicalSize = const Size(320, 700);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(() => appLanguageNotifier.value = 'ru');

      await tester.pumpWidget(
        ChangeNotifierProvider(
          create: (_) => CartProvider(),
          child: MaterialApp(
            theme: buildBulkaTheme(),
            home: Scaffold(
              bottomNavigationBar: FloatingNavBar(
                selectedIndex: 1,
                onChanged: (_) {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final labels = ['Басты бет', 'Мәзір', 'Себет', 'Нүктелер', 'Профиль'];
      final tabRect = (int index) =>
          tester.getRect(find.byKey(ValueKey('nav-$index')));
      for (var index = 0; index < labels.length; index++) {
        expect(find.bySemanticsLabel(labels[index]), findsOneWidget);
        expect(tabRect(index).width, greaterThanOrEqualTo(44));
        expect(tabRect(index).height, greaterThanOrEqualTo(44));
      }

      final highlight = tester.getRect(
        find.byKey(const ValueKey('nav-selection-indicator')),
      );
      expect(tabRect(1).contains(highlight.center), isTrue);
      expect(tabRect(2).center.dx, closeTo(160, .01));
      expect(find.text('Мәзір'), findsOneWidget);
      for (var i = 1; i < 5; i++) {
        expect(tabRect(i).left, closeTo(tabRect(i - 1).right, .01));
      }
      expect(tester.takeException(), isNull);
      semantics.dispose();
    },
  );
}
