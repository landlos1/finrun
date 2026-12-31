// ignore_for_file: avoid_print
import 'package:material_ui/material_ui.dart';
import 'package:finrun/data/balance_data.dart';
import 'package:finrun/data/countries_data.dart';
import 'package:finrun/game/engine.dart';
import 'package:finrun/ui/game_screen.dart';
import 'package:finrun/ui/theme.dart';
import 'package:flutter_test/flutter_test.dart';

/// Блок C (UX) отчёта QA v1.0: U-1…U-11.
/// Проверяется исправленное поведение, а не старое (в отличие от тестов «БАГ-»).
Country byIso(String iso) => kCountries.firstWhere((c) => c.iso == iso);

Future<dynamic> mount(WidgetTester tester, {String iso = 'CHE', bool expanded = false}) async {
  tester.view.physicalSize = const Size(900, 2000);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump();
  await tester.pumpWidget(MaterialApp(
    home: GameScreen(country: byIso(iso), expanded: expanded, skipAnimation: true),
  ));
  await tester.pumpAndSettle();
  return tester.state(find.byType(GameScreen));
}

/// Переключить вкладку (перерисовка экрана после правки g.* из теста).
Future<void> goTab(WidgetTester tester, String name) async {
  await tester.tap(find.textContaining(name).last);
  await tester.pumpAndSettle();
}

void main() {
  group('U-11/U-3/U-4: выход из партии', () {
    testWidgets('U-11: PopScope не даёт выйти с первого нажатия «Назад», выход — со второго', (tester) async {
      tester.view.physicalSize = const Size(900, 2000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      // Игровой экран всегда лежит поверх главной — как на телефоне.
      await tester.pumpWidget(MaterialApp(
        home: Builder(builder: (ctx) => Scaffold(body: Text('СТАРТ', style: rText(14)))),
      ));
      await tester.pumpAndSettle();
      Navigator.of(tester.element(find.text('СТАРТ'))).push(
        MaterialPageRoute(builder: (_) => GameScreen(country: byIso('CHE'), skipAnimation: true)),
      );
      await tester.pumpAndSettle();
      expect(find.byType(GameScreen), findsOneWidget);

      // 1) В дереве есть PopScope, закрывающий попытку мгновенного выхода.
      final scopes = tester.widgetList(find.byWidgetPredicate((w) => w is PopScope)).toList();
      expect(scopes, isNotEmpty, reason: 'игровой экран обёрнут в PopScope');
      expect((scopes.first as PopScope).canPop, isFalse, reason: 'canPop: false — системная «Назад» блокируется');

      // 2) Первое нажатие — только подтверждение, из партии не выходим.
      await tester.binding.handlePopRoute();
      await tester.pump();
      expect(find.byType(GameScreen), findsOneWidget, reason: 'первое нажатие не закрывает партию');
      expect(find.textContaining('ПРОГРЕСС НЕ СОХРАНИТСЯ'), findsWidgets, reason: 'показано подтверждение выхода');

      // 3) Второе нажатие в течение 5 с — выход.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(GameScreen), findsNothing, reason: 'второе нажатие выходит из партии');
      expect(find.text('СТАРТ'), findsOneWidget, reason: 'вернулись на предыдущий экран');
    });

    testWidgets('U-3: подтверждение выхода сбрасывается по таймауту 5 с; рядом есть «ОТМЕНА»', (tester) async {
      final st = await mount(tester);
      st.g.month = 1; // U-4: на 0-м месяце подтверждение не включается
      await goTab(tester, 'ДНЕВНИК');
      expect(find.text('ЗАВЕРШИТЬ ПАРТИЮ'), findsOneWidget);

      await tester.tap(find.text('ЗАВЕРШИТЬ ПАРТИЮ'));
      await tester.pump();
      expect(find.textContaining('НАЖМИТЕ ЕЩЁ РАЗ'), findsOneWidget, reason: 'первое нажатие только армит');
      expect(find.text('ОТМЕНА'), findsOneWidget, reason: 'кнопка отмены рядом с подтверждением');
      expect(st.g.finished, isFalse, reason: 'партия не завершена одним нажатием');

      await tester.pump(const Duration(seconds: 6));
      await tester.pump();
      expect(find.text('ЗАВЕРШИТЬ ПАРТИЮ'), findsOneWidget, reason: 'через 5 с armed сброшен');
      expect(find.text('ОТМЕНА'), findsNothing);
      expect(st.g.finished, isFalse);
    });

    testWidgets('U-3: смена вкладки снимает подтверждение выхода', (tester) async {
      final st = await mount(tester);
      st.g.month = 1;
      await goTab(tester, 'ДНЕВНИК');
      await tester.tap(find.text('ЗАВЕРШИТЬ ПАРТИЮ'));
      await tester.pump();
      expect(find.text('ОТМЕНА'), findsOneWidget, reason: 'armed включён');

      await goTab(tester, 'ДОСКА');
      await goTab(tester, 'ДНЕВНИК');
      expect(find.text('ЗАВЕРШИТЬ ПАРТИЮ'), findsOneWidget, reason: 'после смены вкладки armed сброшен');
      expect(find.text('ОТМЕНА'), findsNothing);
      expect(st.g.finished, isFalse);
    });

    testWidgets('U-4: на 0-м месяце «ЗАВЕРШИТЬ ПАРТИЮ» не завершает партию, а объясняет', (tester) async {
      final st = await mount(tester);
      final logBefore = st.g.log.length;
      await goTab(tester, 'ДНЕВНИК');
      await tester.tap(find.text('ЗАВЕРШИТЬ ПАРТИЮ'));
      await tester.pump();
      expect(st.g.finished, isFalse, reason: 'до первой получки партию не завершаем');
      expect(st.g.log.length, logBefore, reason: 'в журнал ничего не записано');
      expect(find.textContaining('ни одной получки'), findsWidgets, reason: 'подсказка «сыграть месяц?» на экране');
      print('UX U-4: month=0 → finished=${st.g.finished}, подсказка показана');
    });
  });

  group('U-1/U-10: рынок при 0 действиях', () {
    testWidgets('U-1/U-10: строки гаснут, объясняют причину и не пишут в журнал', (tester) async {
      final st = await mount(tester);
      await goTab(tester, 'РЫНОК');
      st.g.actionsLeft = 0;
      await goTab(tester, 'НАВЫКИ');
      await goTab(tester, 'РЫНОК');

      final logBefore = st.g.log.length;
      // U-10: «КУПИТЬ БИЗНЕС» и «КУПИТЬ АВТОМОБИЛЬ» подчиняются общему правилу.
      await tester.tap(find.textContaining('КУПИТЬ БИЗНЕС').last, warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(find.text('БИЗНЕСЫ'), findsNothing, reason: 'каталог не открывается без действий');
      await tester.tap(find.textContaining('КУПИТЬ АВТОМОБИЛЬ').last, warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(find.text('АВТОМОБИЛЬ'), findsNothing, reason: 'диалог авто не открывается без действий');

      // U-1: причина видна прямо в строке, в журнал пусто.
      expect(find.textContaining('нет действий'), findsWidgets, reason: 'строка объясняет, почему не работает');
      await tester.tap(find.textContaining('ВКЛАД 25%').last, warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(st.g.log.length, logBefore, reason: 'отказ молчаливый для журнала — записей нет');
      expect(find.textContaining('Лимит действий'), findsNothing);
      print('UX U-1: 0 действий → тап по вкладу, записей в журнале: ${st.g.log.length - logBefore}');
    });
  });

  group('U-5/U-6: КНДР', () {
    testWidgets('U-5: при ставке ниже 1% строка «ВКЛАД» погашена с пояснением', (tester) async {
      await mount(tester, iso: 'PRK');
      await goTab(tester, 'РЫНОК');
      expect(find.textContaining('ВКЛАД 25%'), findsNothing, reason: 'бессмысленный вклад не предлагается');
      expect(find.textContaining('в КНДР вклады не работают'), findsWidgets, reason: 'причина объяснена');
      print('UX U-5: PRK вклад погашен, пояснение на месте');
    });

    testWidgets('U-6: для КНДР подпись шкалы — «ЦЕЛЬ ВЫЖИТЬ» с золотом и требованием «без долгов»', (tester) async {
      await mount(tester, iso: 'PRK');
      expect(find.textContaining('ЦЕЛЬ ВЫЖИТЬ'), findsOneWidget, reason: 'шкала подписана по цели выживания');
      expect(find.textContaining('БЕЗ ДОЛГОВ'), findsWidgets, reason: 'видно требование «без долгов»');
      expect(find.textContaining('СВОБОДА ·'), findsNothing, reason: 'подпись «СВОБОДА» для КНДР не показывается');
      print('UX U-6: ${find.textContaining('ЦЕЛЬ ВЫЖИТЬ').evaluate().length} подписей цели выживания');
    });
  });

  group('U-2/U-7/U-9: рубеж, сделки, флип', () {
    testWidgets('U-2: месячных ограничений нет — на 24-м месяце нет баннера и кнопок итогов', (tester) async {
      final st = await mount(tester);
      st.g.month = Balance.monthsTarget;
      await goTab(tester, 'РЫНОК');
      await goTab(tester, 'ДОСКА');
      // B-2: рубеж убран, остались только подсчёт месяцев и добровольный выход в Дневнике.
      expect(find.textContaining('МЕСЯЦА ПОЗАДИ'), findsNothing, reason: 'баннер рубежа убран');
      expect(find.textContaining('ПОДВЕСТИ ИТОГИ'), findsNothing, reason: 'кнопки итогов по рубежу убраны');
      expect(find.text('ИГРАТЬ ДАЛЬШЕ'), findsNothing);
      expect(st.g.finished, isFalse, reason: 'игра не завершается по месяцам');
      expect(find.text('БРОСИТЬ КУБИК'), findsOneWidget, reason: 'ход доступен дальше');
      print('UX U-2: ограничение по месяцам убрано, месяц=${st.g.month}');
    });

    testWidgets('U-7: кнопки сделок v1.0 видны, цена в действиях указана', (tester) async {
      final st = await mount(tester);
      st.g.addBusiness(BusinessKind.coffee, 100000.0);
      st.g.cash = 5000000.0; // хватает на флип, чтобы открыть диалог сделки
      await goTab(tester, 'РЫНОК');
      expect(find.textContaining('ПРОДАТЬ БИЗНЕС (ДО 95% ЦЕНЫ)'), findsOneWidget);
      expect(find.textContaining('ВЕНЧУРНЫЙ РАУНД (20%)'), findsOneWidget);
      expect(find.textContaining('ФЛИП НЕДВИЖИМОСТИ'), findsOneWidget);

      await tester.tap(find.textContaining('ПРОДАТЬ БИЗНЕС (ДО 95% ЦЕНЫ)'));
      await tester.pumpAndSettle();
      expect(find.text('Цена в действиях'), findsWidgets, reason: 'в диалоге видна цена в действиях');
      await tester.tap(find.text('ЗАКРЫТЬ'));
      await tester.pumpAndSettle();

      await tester.tap(find.textContaining('ФЛИП НЕДВИЖИМОСТИ'));
      await tester.pumpAndSettle();
      expect(find.text('Цена в действиях'), findsWidgets, reason: 'у флипа тоже указана цена в действиях');
      await tester.tap(find.text('ЗАКРЫТЬ'));
      await tester.pumpAndSettle();
      print('UX U-7: сделки v1.0 доступны из UI (бизнесов: ${st.g.businesses.length})');
    });

    testWidgets('U-9: активный флип виден на «Доске» и в тикере', (tester) async {
      final st = await mount(tester);
      st.g.flipValue = 123456.0;
      st.g.flipMonths = 5;
      await goTab(tester, 'РЫНОК');
      await goTab(tester, 'ДОСКА');
      expect(find.textContaining('ФЛИП'), findsWidgets, reason: 'индикатор флипа на доске/тикер');
      expect(find.textContaining('через 5 мес'), findsWidgets, reason: 'осталось время заморозки');
      expect(find.textContaining('123 456'), findsWidgets, reason: 'сумма возврата видна');
      print('UX U-9: индикатор флипа показан (flipMonths=${st.g.flipMonths})');
    });
  });

  testWidgets('U-8: экран 320 px — шапка и плитки не обрезаются', (tester) async {
    tester.view.physicalSize = const Size(320, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    await tester.pumpWidget(MaterialApp(
      home: GameScreen(country: byIso('CHE'), skipAnimation: true),
    ));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull, reason: 'переполнений на 320 px быть не должно');
    expect(find.textContaining('МЕСЯЦ 0'), findsOneWidget, reason: 'месяц в шапке виден');
    expect(find.text('НАЛИЧНЫЕ'), findsOneWidget);
    expect(find.text('ПАССИВ'), findsOneWidget);
    print('UX U-8: 320 px — ошибок разметки нет');
  });
}
