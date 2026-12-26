import 'package:finrun/data/balance_data.dart';
import 'package:finrun/data/countries_data.dart';
import 'package:finrun/game/engine.dart';
import 'package:finrun/ui/dialogs.dart';
import 'package:finrun/ui/report_tab.dart';
import 'package:finrun/ui/theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Country byIso(String iso) => kCountries.firstWhere((c) => c.iso == iso);

void advanceMonth(GameState g) {
  g.boardPos = 8;
  g.rollBoardDice(forced: 2);
  if (g.boardCard != null) g.resolveBoardCard(1);
}

Future<void> pumpHost(
  WidgetTester tester,
  GameState g, {
  required String openLabel,
  required void Function(BuildContext ctx, GameState g) open,
}) async {
  tester.view.physicalSize = const Size(900, 2600);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(MaterialApp(
    home: Scaffold(
      body: Builder(
        builder: (ctx) => Center(
          child: TextButton(
            onPressed: () => open(ctx, g),
            child: Text(openLabel),
          ),
        ),
      ),
    ),
  ));
  await tester.pumpAndSettle();
  await tester.tap(find.text(openLabel));
  await tester.pumpAndSettle();
}

int countTextsContaining(String needle) => find.textContaining(needle).evaluate().length;

void main() {
  testWidgets('акции в кредит: «Взять кредит и продолжить» в окне покупки, префилл недостающего, сделка одной транзакцией', (tester) async {
    final g = newGame(byIso('USA'), seed: 1)
      ..cash = 300
      ..actionsLeft = 2;
    final sym = g.c.symbol;
    final unit = g.stockUnitPrice;
    await pumpHost(tester, g, openLabel: 'OPEN_STOCK', open: (ctx, g) => showStockDialog(ctx, g, buy: true));

    // 5 акций = 975 > 300 наличных: основная кнопка заблокирована, предложен кредит.
    final amount = unit * 5;
    expect(find.textContaining('Наличных не хватает: не достаёт ${fmtMoney(sym, amount - 300)}'), findsOneWidget);
    expect(tester.widget<HardButton>(find.widgetWithText(HardButton, 'КУПИТЬ ЗА ${fmtMoney(sym, amount)}')).onPressed, isNull);
    final toggle = find.widgetWithText(HardButton, 'ВЗЯТЬ КРЕДИТ И ПРОДОЛЖИТЬ');
    expect(toggle, findsOneWidget);
    expect(tester.widget<HardButton>(toggle).onPressed, isNotNull);
    await tester.tap(toggle);
    await tester.pumpAndSettle();

    // Встроенный блок кредита: минимальная недостающая сумма 675 → 1 шаг × 975 = 975.
    expect(find.textContaining('КРЕДИТ БАНКА · ПОКУПКА АКЦИЙ'), findsOneWidget);
    expect(find.byKey(const ValueKey('credit_minus')), findsOneWidget);
    expect(find.byKey(const ValueKey('credit_plus')), findsOneWidget);
    expect(find.text('нужно ${fmtMoney(sym, amount - 300)}'), findsOneWidget);
    final step = (g.monthlyIncome * 0.25).roundToDouble(); // 975
    expect(find.text(fmtMoney(sym, step)), findsWidgets, reason: 'префилл: ceil(675 / 975) = 1 шаг');
    final offer = g.evaluateLoan(step, termMonths: Balance.loanDefaultTermMonths);
    expect(offer.approved, isTrue);
    expect(find.text(fmtMoney(sym, offer.monthlyPayment)), findsWidgets, reason: 'платёж в сводке кредита');
    expect(find.text(fmtMoney(sym, offer.overpayment)), findsOneWidget);
    expect(find.textContaining('из ${(Balance.maxPti * 100).round()}%'), findsWidgets, reason: 'нагрузка по всем долгам ≤ 40%');

    // Увеличиваем сумму кредита на шаг и подтверждаем: кредит + покупка одной транзакцией.
    await tester.tap(find.byKey(const ValueKey('credit_plus')));
    await tester.pump();
    expect(find.text(fmtMoney(sym, step * 2)), findsWidgets);
    final buyBtn = find.widgetWithText(HardButton, 'ВЗЯТЬ КРЕДИТ И КУПИТЬ');
    expect(buyBtn, findsOneWidget);
    expect(tester.widget<HardButton>(buyBtn).onPressed, isNotNull);
    await tester.tap(buyBtn);
    await tester.pumpAndSettle();

    expect(find.text('КУПИТЬ АКЦИИ'), findsNothing, reason: 'диалог закрыт после покупки');
    expect(g.stocks, closeTo(amount, 0.01));
    expect(g.bankLoan, closeTo(step * 2, 0.01));
    expect(g.bankMonthsLeft, Balance.loanDefaultTermMonths);
    expect(g.cash, closeTo(300 + step * 2 - amount, 0.01));
    expect(g.actionsLeft, 0, reason: 'кредит + покупка = 2 действия');
    expect(g.log.any((e) => e.text.contains('Кредит в банке') && e.text.contains('+${fmtMoney(sym, step * 2)}')), isTrue);
    expect(g.log.any((e) => e.text.contains('Купил акции')), isTrue);
  });

  testWidgets('кредит в окне покупки: при одном действии кнопка «КРЕДИТ НЕДОСТУПЕН» с причиной', (tester) async {
    final g = newGame(byIso('USA'), seed: 1)
      ..cash = 300
      ..actionsLeft = 1;
    final unit = g.stockUnitPrice;
    await pumpHost(tester, g, openLabel: 'OPEN_STOCK', open: (ctx, g) => showStockDialog(ctx, g, buy: true));
    await tester.tap(find.widgetWithText(HardButton, 'ВЗЯТЬ КРЕДИТ И ПРОДОЛЖИТЬ'));
    await tester.pumpAndSettle();
    expect(find.textContaining('нужно 2 действия (кредит и покупка), осталось 1'), findsOneWidget);
    final btn = find.widgetWithText(HardButton, 'КРЕДИТ НЕДОСТУПЕН');
    expect(btn, findsOneWidget);
    expect(tester.widget<HardButton>(btn).onPressed, isNull);
    await tester.tap(btn, warnIfMissed: false);
    await tester.pump();
    expect(g.bankLoan, 0);
    expect(g.stocks, 0);
    expect(g.cash, 300);
    expect(g.actionsLeft, 1);
    expect(unit, greaterThan(0));
  });

  testWidgets('автомобиль: 3 класса, выбор класса пересчитывает цену, покупка за наличные и в кредит', (tester) async {
    // Наличные: выбор класса «Универсал» и покупка.
    final g = newGame(byIso('USA'), seed: 1)
      ..cash = 50000
      ..actionsLeft = 2;
    final sym = g.c.symbol;
    await pumpHost(tester, g, openLabel: 'OPEN_CAR', open: (ctx, g) => showCarDialog(ctx, g));
    expect(find.text('АВТОМОБИЛЬ'), findsOneWidget);
    expect(find.text('ЭКОНОМ'), findsOneWidget);
    expect(find.text('УНИВЕРСАЛ'), findsOneWidget);
    expect(find.text('ДОРОГАЯ'), findsOneWidget);
    final ecoPrice = g.carPriceOf(CarClass.economy);
    final uniPrice = g.carPriceOf(CarClass.universal);
    final luxPrice = g.carPriceOf(CarClass.luxury);
    expect(ecoPrice, closeTo(7800, 0.01));
    expect(uniPrice, closeTo(7800 * 1.35, 0.01));
    expect(luxPrice, closeTo(7800 * 2.0, 0.01));
    expect(find.textContaining('Такси: чистыми за действие'), findsOneWidget);
    expect(find.textContaining('Курьер: чистыми за действие'), findsOneWidget);
    expect(tester.widget<HardButton>(find.widgetWithText(HardButton, 'КУПИТЬ ЗА ${fmtMoney(sym, ecoPrice)}')).onPressed, isNotNull);

    await tester.tap(find.text('УНИВЕРСАЛ'));
    await tester.pumpAndSettle();
    expect(find.text('Цена «Универсал»'), findsOneWidget);
    expect(find.textContaining('−10% в год'), findsWidgets);
    final buy = find.widgetWithText(HardButton, 'КУПИТЬ ЗА ${fmtMoney(sym, uniPrice)}');
    expect(buy, findsOneWidget);
    await tester.tap(buy);
    await tester.pumpAndSettle();
    expect(find.text('АВТОМОБИЛЬ'), findsNothing);
    expect(g.hasCar, isTrue);
    expect(g.carClass, CarClass.universal);
    expect(g.carValue, closeTo(uniPrice, 0.01));
    expect(g.cash, closeTo(50000 - uniPrice, 0.01));
    expect(g.actionsLeft, 1);
    expect(g.log.last.text, contains('Куплен автомобиль «Универсал»'));
    expect(g.log.last.text, contains('10%/год'));

    // Наличных не хватает: в окне автомобиля доступна покупка в кредит.
    final g2 = newGame(byIso('USA'), seed: 1)
      ..cash = 1000
      ..actionsLeft = 2;
    await pumpHost(tester, g2, openLabel: 'OPEN_CAR2', open: (ctx, g) => showCarDialog(ctx, g));
    expect(find.textContaining('Наличных не хватает: не достаёт ${fmtMoney(sym, ecoPrice - 1000)}'), findsOneWidget);
    expect(tester.widget<HardButton>(find.widgetWithText(HardButton, 'КУПИТЬ ЗА ${fmtMoney(sym, ecoPrice)}')).onPressed, isNull);
    await tester.tap(find.widgetWithText(HardButton, 'ВЗЯТЬ КРЕДИТ И ПРОДОЛЖИТЬ'));
    await tester.pumpAndSettle();
    expect(find.textContaining('КРЕДИТ БАНКА · АВТОМОБИЛЬ «ЭКОНОМ»'), findsOneWidget);
    final step = (g2.monthlyIncome * 0.25).roundToDouble();
    final steps = ((ecoPrice - 1000) / step - 1e-9).ceil();
    final loanAmount = steps * step;
    expect(find.text(fmtMoney(sym, loanAmount)), findsWidgets);
    final takeBtn = find.widgetWithText(HardButton, 'ВЗЯТЬ КРЕДИТ И КУПИТЬ');
    expect(takeBtn, findsOneWidget);
    await tester.tap(takeBtn);
    await tester.pumpAndSettle();
    expect(find.text('АВТОМОБИЛЬ'), findsNothing);
    expect(g2.hasCar, isTrue);
    expect(g2.carClass, CarClass.economy);
    expect(g2.bankLoan, closeTo(loanAmount, 0.01));
    expect(g2.cash, closeTo(1000 + loanAmount - ecoPrice, 0.01));
    expect(g2.actionsLeft, 0);
  });

  testWidgets('отчёт expanded: после получки появился «МОСТ КАПИТАЛА ЗА МЕСЯЦ»', (tester) async {
    tester.view.physicalSize = const Size(900, 2600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final g = newGame(byIso('USA'), seed: 1, expanded: true)..cash = 50000;
    g.stocks = 10000;
    g.gold = 3000;
    advanceMonth(g);
    expect(g.lastReportMonth, 1);
    expect(g.lastMonthOpenWorth + g.lastMonthRealizedFlow + g.lastMonthRevaluation, closeTo(g.lastMonthCloseWorth, 0.01));

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: ReportTab(g: g, run: (action) => action())),
    ));
    await tester.pumpAndSettle();
    expect(find.text('МОСТ КАПИТАЛА ЗА МЕСЯЦ'), findsOneWidget);
    expect(find.text('Капитал на начало'), findsOneWidget);
    expect(find.text('= Реализованный поток'), findsOneWidget);
    expect(find.text('+ Переоценка активов'), findsOneWidget);
    expect(find.text('Капитал на конец'), findsOneWidget);
    expect(countTextsContaining('акции'), greaterThan(0));
    expect(find.textContaining('Начало + поток + переоценка = конец'), findsOneWidget);
  });
}
