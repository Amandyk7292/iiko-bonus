import 'package:flutter/rendering.dart';
import 'dart:ui' as ui;
import 'package:bulka_bonus/core/cart_provider.dart';
import 'package:bulka_bonus/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  for (final width in [320.0, 360.0, 430.0])
    testWidgets('Lenta layout at $width', (t) async {
      SharedPreferences.setMockInitialValues({});
      t.view.physicalSize = Size(width, 780);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      var requests = 0;
      int deletes = 0;
      final likes = <bool>[];
      var sentReply = false;
      var published = false;
      int? remoteCount;
      bool manualRefresh = false;
      int feedLoads = 0, searches = 0, alerts = 0;
      final api = BulkaApiClient(
        client: MockClient((r) async {
          if (r.url.path.endsWith('/lenta/feed') && ++feedLoads == 1)
            await Future<void>.delayed(const Duration(milliseconds: 1650));
          if (r.url.path.endsWith('/lenta/purchases')) {
            requests++;
            if (requests > 1)
              await Future<void>.delayed(const Duration(milliseconds: 450));
          }
          if (r.url.path.endsWith('/lenta/comments'))
            await Future<void>.delayed(const Duration(milliseconds: 850));
          if (r.url.path.endsWith('/lenta/comments'))
            return http.Response(
              '{"items":[{"author":"Dana","body":"Hi","id":"c1","likes":3},{"id":"c2","parent_id":"c1","author":"@ali","display_name":"Ali Kasymov","body":"Child","likes":0}]}',
              200,
            );
          if (r.url.path.endsWith('/lenta/delete')) deletes++;
          if (r.url.path.endsWith('/lenta/like')) {
            final active = r.body.contains('true');
            likes.add(active);
            if (likes.length == 4) {
              await Future<void>.delayed(const Duration(milliseconds: 300));
              return http.Response('{"error":"rejected"}', 403);
            }
            await Future<void>.delayed(const Duration(milliseconds: 600));
            return http.Response(
              active
                  ? '{"likes":25,"credited":false}'
                  : '{"likes":24,"credited":false}',
              200,
            );
          }
          if (r.url.path.endsWith('/lenta/comment-like'))
            return http.Response('{"likes":4}', 200);
          if (r.url.path.endsWith('/lenta/comment')) {
            sentReply = r.body.contains('Dana, Hello');
            return http.Response('{"ok":true}', 200);
          }
          if (r.url.path.endsWith('/lenta/preferences'))
            return http.Response(
              '{"push_like":true,"push_comment":true,"push_follow":true}',
              200,
            );
          if (r.url.path.endsWith('/lenta/preferences-save'))
            return http.Response('{"ok":true}', 200);
          if (r.url.path.endsWith('/lenta/earnings'))
            return http.Response(
              '{"items":[{"description":"Return","timestamp":"2026-12-17T00:00:00Z","amount":"-30.00"}]}',
              200,
            );
          if (r.url.path.endsWith('/lenta/search')) {
            searches++;
            return http.Response('{"items":[],"posts":[]}', 200);
          }
          if (r.url.path.endsWith('/lenta/alerts')) alerts++;
          if (r.url.path.endsWith('/lenta/alerts'))
            return http.Response(
              '{"unread":13,"latest":"1","items":[{"grouped":"13","kind":"like","id":"1","seen":false,"display_name":"Dana Ali","nick":"dana","preview":"Bun","avatar":"kz_female_01","post":"p1"}]}',
              200,
            );
          if (r.url.path.endsWith('/lenta/seen'))
            return http.Response('{"ok":true}', 200);
          if (r.url.path.endsWith('/lenta/counts'))
            return http.Response(
              remoteCount == null
                  ? '{"items":[]}'
                  : '{"items":[{"id":"p1","likes":$remoteCount,"liked":false}]}',
              200,
            );
          if (manualRefresh && r.url.path.endsWith('/lenta/feed')) {
            await Future<void>.delayed(const Duration(milliseconds: 400));
          }
          if (published && r.url.path.endsWith('/lenta/feed'))
            return http.Response(
              '{"success":true,"balance":998359,"stats":{"posts":1,"likes":24,"purchases":100,"reactions":24},"posts":[{"id":"p1","official":true,"created":"2026-12-16T13:30:00Z","author":"@alik","display_name":"Ali K","body":"${manualRefresh ? "Changed" : "Review"}","rating":5,"style":4,"product":"Bun","likes":24,"comments":2,"mine":true}],"more":false}',
              200,
            );
          if (r.url.path.endsWith('/lenta/post'))
            return http.Response(
              r.body.contains('"purchase"')
                  ? '{"success":true,"credited":10}'
                  : '{"success":true,"credited":0}',
              200,
            );
          return http.Response(
            '{"success":true,"balance":998359,"stats":{"reactions":24},"items":[{"id":"order1","product":"Bun"}],"posts":[],"more":false}',
            200,
          );
        }),
      );
      await t.pumpWidget(
        MaterialApp(
          theme: buildBulkaTheme(),
          home: ChangeNotifierProvider(
            create: (_) => CartProvider(),
            child: HomeScreen(
              api: api,
              customer: null,
              transactions: const [],
              onHistoryTap: () {},
              onProfileTap: () {},
              onRequireAuth: () async => true,
              onOpenCatalog: (_) async {},
            ),
          ),
        ),
      );
      await t.pump(const Duration(seconds: 1));
      final tile = find.byKey(const ValueKey('home-lenta-card'));
      final play = find.byKey(const ValueKey('home-play-card'));
      expect(t.getCenter(play).dy, t.getCenter(tile).dy);
      expect(t.getSize(play).width, t.getSize(tile).width);
      expect(t.getCenter(play).dx, lessThan(t.getCenter(tile).dx));
      await t.ensureVisible(tile);
      await t.pump();
      await t.pump(const Duration(milliseconds: 100));
      final reactions = t.renderObject<RenderRepaintBoundary>(
        find.byKey(const ValueKey('lenta-floating-reactions')),
      );
      Future<List<int>> snapshot() async {
        final data = await t.runAsync(() async {
          final frame = await reactions.toImage();
          final bytes = await frame.toByteData(
            format: ui.ImageByteFormat.rawRgba,
          );
          frame.dispose();
          return bytes!.buffer.asUint8List();
        });
        return data!;
      }

      final first = await snapshot();
      await t.pump(const Duration(milliseconds: 1250));
      final moved = await snapshot();
      for (final area in [
        const Rect.fromLTRB(0, 53, 45, 102),
        const Rect.fromLTRB(10, 5, 50, 49),
        const Rect.fromLTRB(59, 30, 123, 100),
      ]) {
        int changed = 0;
        for (int y = area.top.toInt(); y < area.bottom; y++) {
          for (int x = area.left.toInt(); x < area.right; x++) {
            final offset = 4 * (123 * y + x) + 3;
            if (first[offset] != moved[offset]) changed++;
          }
        }
        expect(changed, greaterThan(20));
      }
      await t.pump(const Duration(milliseconds: 3750));
      final loop = await snapshot();
      expect(
        List.generate(
          loop.length,
          (i) => (loop[i] - first[i]).abs(),
        ).where((n) => n > 3).length,
        lessThan(100),
      );
      final drag = await t.startGesture(t.getCenter(tile));
      await drag.moveBy(const Offset(0, -32));
      await t.pump(const Duration(milliseconds: 50));
      final during = await snapshot();
      await drag.moveBy(const Offset(0, -12));
      await t.pump(const Duration(milliseconds: 250));
      expect(await snapshot(), isNot(equals(during)));
      await drag.cancel();
      await t.pump(const Duration(milliseconds: 400));
      await t.ensureVisible(tile);
      await t.pump();
      await t.tap(tile);
      await t.pump();
      await t.pump(const Duration(milliseconds: 720));
      final airborne = t
          .widget<CustomPaint>(
            find
                .ancestor(
                  of: find.byKey(const ValueKey('lenta-entry-logo')),
                  matching: find.byType(CustomPaint),
                )
                .first,
          )
          .painter!;
      await t.runAsync(() async {
        final rec = ui.PictureRecorder();
        final canvas = Canvas(rec)
          ..drawColor(const Color(0xffffba20), BlendMode.src);
        airborne.paint(canvas, Size(width, 780));
        final pic = rec.endRecording();
        final frame = await pic.toImage(width.toInt(), 780);
        final bytes = (await frame.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        ))!;
        expect(
          bytes.getUint8((390 * width.toInt() + width ~/ 2) * 4),
          greaterThan(240),
        );
        frame.dispose();
        pic.dispose();
      });
      await t.pump(const Duration(milliseconds: 540));
      await t.pump();
      expect(find.byKey(const ValueKey('lenta-entry-logo')), findsOneWidget);
      final painter = t
          .widget<CustomPaint>(
            find
                .ancestor(
                  of: find.byKey(const ValueKey('lenta-entry-logo')),
                  matching: find.byType(CustomPaint),
                )
                .first,
          )
          .painter!;
      await t.runAsync(() async {
        final recorder = ui.PictureRecorder();
        final canvas = Canvas(recorder)
          ..drawColor(const Color(0xffffba20), BlendMode.src);
        painter.paint(canvas, Size(width, 780));
        final picture = recorder.endRecording();
        final frame = await picture.toImage(width.toInt(), 780);
        final pixels = (await frame.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        ))!.buffer.asUint8List();
        // Filled heart at the centre, surrounded by the yellow bubble interior.
        int redAt(int dx) =>
            pixels[(390 * width.toInt() + width ~/ 2 + dx) * 4];
        expect(redAt(0), lessThan(110));
        expect(redAt(16), greaterThan(240));
        var bright = 0;
        for (int y = 0; y < 780; y++) {
          final offset = (y * width.toInt() + 12) * 4;
          expect(pixels[offset], greaterThanOrEqualTo(254));
          if (pixels[offset + 2] > 35) bright++;
        }
        expect(bright, greaterThan(0));
        frame.dispose();
        picture.dispose();
      });
      await t.pump(const Duration(milliseconds: 340));
      expect(find.byKey(const ValueKey('lenta-skeleton')), findsOneWidget);
      await t.pumpAndSettle();
      final balanceButton = find.byKey(const ValueKey('lenta-balance'));
      final heading = find.text('Bulka Lenta');
      expect(t.getCenter(heading).dx, closeTo(width / 2, 1));
      expect(t.getRect(heading).right, lessThan(t.getRect(balanceButton).left));
      await t.tap(balanceButton);
      await t.pumpAndSettle();
      expect(find.text('Баланс бонусов'), findsOneWidget);
      expect(find.text('За лайки'), findsOneWidget);
      expect(find.text('+24 Б'), findsOneWidget);
      expect(
        t.getTopLeft(find.text('Баланс бонусов')).dy,
        greaterThan(t.getBottomLeft(balanceButton).dy),
      );
      await t.tap(find.text('Вернуться в ленту'));
      await t.pumpAndSettle();
      expect(find.text('Создать пост'), findsOneWidget);
      await t.tap(find.text('Создать пост'));
      await t.pump();
      await t.pump(const Duration(seconds: 1));
      expect(find.text('Опубликовать'), findsOneWidget);
      expect(find.textContaining('Каждый заказ'), findsNothing);
      final field = find.descendant(
        of: find.byType(TextField).last,
        matching: find.byType(InputDecorator),
      );
      final decoration = t.widget<InputDecorator>(field).decoration;
      expect(decoration.enabledBorder, InputBorder.none);
      expect(decoration.focusedBorder, InputBorder.none);
      expect(decoration.filled, false);
      expect(
        t
            .getSize(find.widgetWithText(OutlinedButton, 'Прикрепить покупку'))
            .height,
        greaterThanOrEqualTo(68),
      );
      expect(
        t.getSize(find.widgetWithText(FilledButton, 'Опубликовать')).height,
        greaterThanOrEqualTo(52),
      );
      expect(
        t.widget<FilledButton>(find.byType(FilledButton).last).onPressed,
        isNull,
      );
      await t.enterText(find.byType(TextField).last, 'Test');
      await t.pump();
      await t.tap(find.text('Прикрепить покупку'));
      await t.pump();
      await t.pump(const Duration(seconds: 1));
      await t.pump();
      await t.tap(find.text('Bun'));
      await t.pump();
      await t.pump(const Duration(seconds: 1));
      await t.pump();
      expect(find.text('Добавить покупку'), findsOneWidget);
      await t.drag(find.byType(PageView).last, const Offset(-260, 0));
      await t.pumpAndSettle();
      await t.tap(find.text('Добавить покупку'));
      await t.pumpAndSettle();
      expect(find.text('Оцените покупку'), findsOneWidget);
      expect(
        t.widget<FilledButton>(find.byType(FilledButton).last).onPressed,
        isNull,
      );
      await t.tap(find.text('★').last);
      await t.pump();
      expect(
        t.widget<FilledButton>(find.byType(FilledButton).last).onPressed,
        isNotNull,
      );
      expect(find.text('Test'), findsOneWidget);
      expect(find.text('Изменить или убрать'), findsOneWidget);
      final edit = find.text('Изменить или убрать');
      await t.ensureVisible(edit);
      for (int i = 0; i < 10; i++) {
        await t.tap(edit);
      }
      await t.pump();
      expect(requests, 2);
      await t.pump(const Duration(milliseconds: 500));
      await t.pumpAndSettle();
      expect(find.text('Мои покупки'), findsOneWidget);
      await t.pageBack();
      await t.pumpAndSettle();
      expect(find.text('Test'), findsOneWidget);
      await t.tap(edit);
      await t.pump(const Duration(milliseconds: 500));
      await t.pumpAndSettle();
      expect(requests, 3);
      await t.pageBack();
      await t.pumpAndSettle();
      await t.tap(find.text('Очистить'));
      await t.pump();
      expect(find.text('Test'), findsNothing);
      expect(find.text('Видно всем в Bulka'), findsNothing);
      for (final withOrder in [true, false]) {
        if (!withOrder) {
          await t.tap(find.text('Создать пост'));
          await t.pumpAndSettle();
        }
        await t.enterText(find.byType(TextField).last, 'Test');
        await t.pump();
        await t.ensureVisible(find.text('Опубликовать'));
        published = !withOrder;
        await t.tap(find.text('Опубликовать'));
        await t.pumpAndSettle();
        expect(find.text('Пост опубликован'), findsOneWidget);
        expect(find.text('+10 Б'), withOrder ? findsOneWidget : findsNothing);
        expect(
          find.text('Ваша оценка'),
          withOrder ? findsOneWidget : findsNothing,
        );
        await t.tap(find.text('Понятно'));
        await t.pumpAndSettle();
      }
      await t.tap(find.byTooltip('Действия'));
      await t.pumpAndSettle();
      expect(find.text('Удалить'), findsOneWidget);
      await t.tap(find.text('Изменить'));
      await t.pumpAndSettle();
      expect(find.text('Bun'), findsOneWidget);
      await t.enterText(find.byType(TextFormField), 'Discard');
      await t.pump();
      await t.tap(find.text('Отмена'));
      await t.pumpAndSettle();
      expect(find.text('Review'), findsOneWidget);
      await t.tap(find.byTooltip('Действия'));
      await t.pumpAndSettle();
      await t.tap(find.text('Изменить'));
      await t.pumpAndSettle();
      t.view.viewInsets = const FakeViewPadding(bottom: 330);
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextFormField), 'Changed');
      await t.pump();
      t.view.resetViewInsets();
      await t.pumpAndSettle();
      await t.tap(find.text('Сохранить'));
      await t.pumpAndSettle();
      expect(find.text('Changed'), findsOneWidget);
      expect(find.text('Ali K'), findsOneWidget);
      expect(
        find.byWidgetPredicate(
          (w) =>
              w is Semantics &&
              w.properties.label == 'Официальный аккаунт Bulka',
        ),
        findsOneWidget,
      );
      expect(find.byIcon(Icons.chat_bubble_outline), findsOneWidget);
      await t.ensureVisible(find.text('24').first);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      remoteCount = 26;
      await t.pump(const Duration(seconds: 3));
      await t.pump();
      await t.pump(const Duration(milliseconds: 100));
      final oldNumber = find.byKey(const ValueKey('incoming-old'));
      expect(
        t.widget<Transform>(oldNumber).transform.storage[13],
        inExclusiveRange(-18, 0),
      );
      expect(find.text('26'), findsOneWidget);
      expect(find.byIcon(Icons.favorite_border_rounded), findsWidgets);
      await t.pump(const Duration(milliseconds: 310));
      expect(oldNumber, findsNothing);
      await t.pumpAndSettle();
      expect(find.text('26'), findsOneWidget);
      remoteCount = 24;
      await t.pump(const Duration(seconds: 3));
      await t.pumpAndSettle();
      remoteCount = null;
      await t.tap(find.text('24').first);
      await t.pump();
      expect(find.text('25'), findsOneWidget);
      await t.pump(const Duration(milliseconds: 150));
      expect(find.byIcon(Icons.favorite_rounded), findsWidgets);
      await t.tap(find.text('25'));
      await t.pump();
      expect(find.text('24'), findsOneWidget);
      await t.pump(const Duration(milliseconds: 650));
      await t.pump(const Duration(milliseconds: 650));
      expect(likes, [true, false]);
      await t.tap(find.text('24'));
      await t.pump();
      await t.pumpAndSettle();
      expect(find.text('25'), findsOneWidget);
      await t.tap(find.text('25'));
      await t.pump();
      expect(find.text('24'), findsOneWidget);
      await t.pump(const Duration(milliseconds: 400));
      await t.pumpAndSettle();
      expect(find.text('25'), findsOneWidget);
      double rotation() => t
          .widget<Transform>(find.byKey(const ValueKey('bookmark-rotation')))
          .transform
          .entry(2, 0);
      for (final saved in [true, false]) {
        await t.tap(find.byTooltip('Закладка'));
        await t.pump();
        await t.pump(const Duration(milliseconds: 65));
        expect(rotation(), saved ? lessThan(0) : greaterThan(0));
        expect(
          (await SharedPreferences.getInstance())
              .getStringList('lenta.saved.guest')!
              .contains('p1'),
          saved,
        );
        await t.pumpAndSettle();
        expect(rotation(), closeTo(0, 0.00001));
      }
      for (int i = 0; i < 2; i++) {
        await t.tap(find.byTooltip('Закладка'));
        await t.pump(const Duration(milliseconds: 45));
      }
      await t.tap(find.byTooltip('Закладка'));
      await t.pumpAndSettle();
      expect(
        (await SharedPreferences.getInstance()).getStringList(
          'lenta.saved.guest',
        ),
        contains('p1'),
      );
      await t.tap(find.text('Bun'));
      await t.pumpAndSettle();
      expect(find.text('Bun'), findsNWidgets(2));
      await t.tapAt(const Offset(10, 100));
      await t.pumpAndSettle();
      await t.tap(find.byIcon(Icons.chat_bubble_outline));
      await t.pump();
      await t.pump(const Duration(milliseconds: 450));
      final placeholder = find.byKey(const ValueKey('comments-loading'));
      expect(placeholder, findsOneWidget);
      expect(t.getSize(placeholder).height, 294);
      await t.pumpAndSettle();
      expect(placeholder, findsNothing);
      expect(find.text('Комментарии'), findsOneWidget);
      await t.tap(find.text('3').last);
      await t.pumpAndSettle();
      expect(find.text('4'), findsOneWidget);
      await t.tap(find.textContaining('Показать ответы'));
      await t.pumpAndSettle();
      expect(find.text('Child'), findsOneWidget);
      expect(
        t.getTopLeft(find.text('Ali Kasymov')).dy,
        lessThan(t.getTopLeft(find.text('@ali')).dy),
      );
      await t.tap(find.byTooltip('Ответить').first);
      t.view.viewInsets = const FakeViewPadding(bottom: 330);
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextField).last, 'Hello');
      await t.pump();
      await t.tap(find.byTooltip('Отправить'));
      t.view.resetViewInsets();
      await t.pumpAndSettle();
      expect(sentReply, isTrue);
      await t.pageBack();
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('Уведомления'));
      await t.pumpAndSettle();
      expect(find.text('Непрочитанные'), findsOneWidget);
      expect(find.text('Dana Ali'), findsOneWidget);
      await t.tap(find.byKey(const ValueKey('alert-actions')));
      await t.pumpAndSettle();
      expect(find.text('Настройки уведомлений'), findsOneWidget);
      await t.tap(find.text('Настройки уведомлений'));
      await t.pumpAndSettle();
      expect(find.text('Push-уведомления'), findsOneWidget);
      await t.tap(find.byKey(const ValueKey('push_like')));
      await t.pumpAndSettle();
      expect(find.text('Предпросмотр · 2 из 3'), findsOneWidget);
      await t.pageBack();
      await t.pumpAndSettle();
      expect(find.text('и ещё 12 оценили ваш пост'), findsOneWidget);
      expect(find.text('+13 Б'), findsOneWidget);
      await t.tap(find.textContaining('Прочитать все'));
      await t.pumpAndSettle();
      expect(find.text('Прочитанные'), findsOneWidget);
      await t.pageBack();
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('Поиск'));
      await t.pumpAndSettle();
      await t.enterText(find.byType(EditableText).last, 'dana');
      await t.pump(const Duration(milliseconds: 350));
      await t.pumpAndSettle();
      await t.pageBack();
      await t.pumpAndSettle();
      final previous = searches;
      await t.tap(find.byTooltip('Уведомления'));
      await t.pumpAndSettle();
      expect(find.text('Прочитанные'), findsOneWidget);
      expect(alerts, 1);
      await t.pageBack();
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('Поиск'));
      await t.pumpAndSettle();
      expect(find.text('dana'), findsOneWidget);
      expect(searches, previous);
      await t.pageBack();
      await t.pumpAndSettle();
      final beforeProfile = feedLoads;
      await t.tap(find.text('Ali K').first);
      await t.pump();
      await t.pump(const Duration(milliseconds: 100));
      final rising = find.byKey(const ValueKey('lenta-rise'));
      expect(
        t.widget<Transform>(rising).transform.storage[13],
        inExclusiveRange(0, 55),
      );
      await t.pumpAndSettle();
      expect(t.widget<Transform>(rising).transform.storage[13], 0);
      expect(find.text('+124 Б'), findsOneWidget);
      expect(feedLoads, beforeProfile);
      await t.tap(find.text('Бонусы в Ленте'));
      await t.pumpAndSettle();
      expect(find.text('-30 Б'), findsOneWidget);
      await t.pageBack();
      await t.pumpAndSettle();
      expect(find.textContaining('Закладки'), findsNothing);
      expect(find.textContaining('Рассказчик'), findsNothing);
      expect(find.text('Авторский уровень'), findsNothing);
      await t.tap(find.byIcon(Icons.settings_outlined).last);
      await t.pumpAndSettle();
      expect(find.byType(TextField), findsOneWidget);
      expect(find.text('Новый никнейм'), findsOneWidget);
      expect(find.text('Выберите аватар'), findsNothing);
      await t.tap(find.text('Отмена'));
      await t.pumpAndSettle();
      expect(find.text('Changed'), findsOneWidget);
      await t.tap(find.text('Мои посты · 1'));
      await t.pumpAndSettle();
      final line = find.byKey(const ValueKey('lenta-line'));
      expect(
        t.getCenter(line).dx,
        closeTo(t.getCenter(find.byTooltip('Профиль')).dx, 1),
      );
      await t.tap(find.byKey(const ValueKey('lenta-new')));
      await t.pumpAndSettle();
      expect(find.text('Опубликовать'), findsOneWidget);
      await t.tapAt(const Offset(10, 20));
      await t.pumpAndSettle();
      final beforeReturn = feedLoads;
      await t.tap(find.byTooltip('Лента'));
      await t.pump();
      expect(find.byKey(const ValueKey('lenta-skeleton')), findsNothing);
      expect(feedLoads, beforeReturn);
      await t.pumpAndSettle();
      expect(
        t.getCenter(line).dx,
        closeTo(t.getCenter(find.byTooltip('Лента')).dx, 1),
      );
      manualRefresh = true;
      await t.tap(find.byTooltip('Лента'));
      await t.pump();
      await t.tap(find.byTooltip('Лента'));
      await t.pump();
      expect(find.text('Changed'), findsOneWidget);
      expect(feedLoads, beforeReturn + 1);
      await t.pumpAndSettle();
      expect(feedLoads, beforeReturn + 1);
      manualRefresh = false;
      for (final confirm in [false, true]) {
        await t.tap(find.byTooltip('Действия'));
        await t.pumpAndSettle();
        await t.tap(find.text('Удалить'));
        await t.pumpAndSettle();
        expect(find.text('Удалить пост?'), findsOneWidget);
        expect(find.text('Changed'), findsNWidgets(2));
        await t.tap(find.text(confirm ? 'Удалить' : 'Отмена'));
        await t.pumpAndSettle();
        expect(deletes, confirm ? 1 : 0);
        expect(find.text('Changed'), confirm ? findsNothing : findsOneWidget);
      }
      await t.tap(find.byTooltip('Профиль'));
      await t.pumpAndSettle();
      expect(find.text('Bulka Lenta'), findsNothing);
      await t.tap(find.byKey(const ValueKey('lenta-close')));
      await t.pump();
      await t.pump(const Duration(seconds: 1));
      expect(find.text('Bulka\nLenta'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
    });
}
