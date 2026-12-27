import 'package:finrun/data/balance_data.dart';
import 'package:finrun/data/countries_data.dart';
import 'package:finrun/game/engine.dart';
import 'package:finrun/ui/amount_picker.dart';
import 'package:finrun/ui/dialogs.dart';
import 'package:finrun/ui/theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Country byIso(String iso) => kCountries.firstWhere((c) => c.iso == iso);

/// Тестовый стенд: кнопка открывает диалог с переданным [GameState].
Future<void> pumpHost(
  WidgetTester tester,
  GameState g, {
  required String openLabel,
  required void Function(BuildContext ctx, GameState g) open,
}) async {
  tester.view.physicalSize = const Size(900, 2400);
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

void main() {
  testWidgets('AmountPicker: − / + и ползунок меняют одно значение, границы 0…steps', (tester) async {
    var value = 2;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: StatefulBuilder(
          builder: (ctx, setState) => AmountPicker(
            value: value,
            steps: 5,
            minusKey: 'm',
            plusKey: 'p',
            onChanged: (v) => setState(() => value = v),
            label: (v) => 'шагов: $v',
            minHint: 'минимум',
            maxHint: 'максимум',
          ),
        ),
      ),
    ));
    expect(find.text('шагов: 2'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('p')));
    await tester.pump();
    expect(find.text('шагов: 3'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('m')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('m')));
    await tester.pump();
    expect(find.text('шагов: 1'), findsOneWidget);
    // Ползунок в крайнее правое положение → максимум.
    await tester.drag(find.byType(Slider), const Offset(600, 0));
    await tester.pump();
    expect(find.text('шагов: 5'), findsOneWidget);
    // На максимуме «+» больше не увеличивает.
    await tester.tap(find.byKey(const ValueKey('p')));
    await tester.pump();
    expect(find.text('шагов: 5'), findsOneWidget);
    // Ползунок в крайнее левое положение → 0.
    await tester.drag(find.byType(Slider), const Offset(-600, 0));
    await tester.pump();
    expect(find.text('шагов: 0'), findsOneWidget);
    await tester.drag(find.byType(Slider), const Offset(600, 0));
    await tester.pump();
    expect(find.text('шагов: 5'), findsOneWidget, reason: 'ползунок возвращается к максимуму');
  });

  testWidgets('кредит: сумма, срок 3/6/12, платёж, переплата, правило ≤40% дохода, блокировка и выдача', (tester) async {
    final g = newGame(byIso('USA'), seed: 1);
    final sym = g.c.symbol;
    await pumpHost(tester, g, openLabel: 'OPEN_LOAN', open: (ctx, g) => showLoanDialog(ctx, g));

    expect(find.text('КРЕДИТ БАНКА'), findsOneWidget);
    expect(find.byType(Slider), findsOneWidget);
    expect(find.text('3 мес.'), findsOneWidget);
    expect(find.text('6 мес.'), findsOneWidget);
    expect(find.text('12 мес.'), findsOneWidget);
    expect(find.text('24 мес.'), findsNothing, reason: 'сроки кредита по §7: 3/6/12 мес.');
    expect(find.byKey(const ValueKey('loan_minus')), findsOneWidget);
    expect(find.byKey(const ValueKey('loan_plus')), findsOneWidget);
    expect(find.textContaining('DTI сейчас:'), findsOneWidget);
    expect(find.textContaining('Платёж в месяц'), findsOneWidget);
    expect(find.textContaining('Переплата'), findsOneWidget);
    expect(find.textContaining('Всего выплат'), findsOneWidget);
    expect(find.textContaining('Платежи по всем долгам'), findsWidgets);

    // Стартовая сумма: 25% оклада × 8 шагов = 2 оклада; срок по умолчанию 12 мес.
    final step = (g.monthlyIncome * 0.25).roundToDouble();
    expect(find.text('+${fmtMoney(sym, step * 8)}'), findsOneWidget);
    final offer12 = g.evaluateLoan(step * 8, termMonths: 12);
    expect(offer12.approved, isTrue);
    expect(find.text(fmtMoney(sym, offer12.monthlyPayment)), findsOneWidget);
    expect(find.text(fmtMoney(sym, offer12.overpayment)), findsOneWidget);

    // «+» увеличивает сумму и пересчитывает платёж/переплату.
    await tester.tap(find.byKey(const ValueKey('loan_plus')));
    await tester.pump();
    expect(find.text('+${fmtMoney(sym, step * 9)}'), findsOneWidget);
    final offer9 = g.evaluateLoan(step * 9, termMonths: 12);
    expect(find.text(fmtMoney(sym, offer9.monthlyPayment)), findsOneWidget);
    expect(find.text(fmtMoney(sym, offer9.overpayment)), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('loan_minus')));
    await tester.pump();
    expect(find.text('+${fmtMoney(sym, step * 8)}'), findsOneWidget);

    // Срок 6 мес.: платёж больше, переплата меньше (одобрено).
    await tester.tap(find.text('6 мес.'));
    await tester.pump();
    final offer6 = g.evaluateLoan(step * 8, termMonths: 6);
    expect(offer6.approved, isTrue);
    expect(offer6.monthlyPayment, greaterThan(offer12.monthlyPayment));
    expect(offer6.overpayment, lessThan(offer12.overpayment));
    expect(find.text(fmtMoney(sym, offer6.monthlyPayment)), findsOneWidget);
    expect(find.byType(Slider), findsOneWidget, reason: 'смена срока не сбрасывает выбор суммы');

    // Срок 3 мес. при сумме 2 оклада: платёж превышает 40% дохода — отказ банка и неактивная кнопка.
    await tester.tap(find.text('3 мес.'));
    await tester.pump();
    final offer3 = g.evaluateLoan(step * 8, termMonths: 3);
    expect(offer3.approved, isFalse);
    expect(offer3.reason, contains('платежи по всем долгам превысят'));
    expect(find.textContaining('платежи по всем долгам превысят'), findsOneWidget);
    expect(tester.widget<HardButton>(find.byType(HardButton)).onPressed, isNull);
    await tester.tap(find.byType(HardButton), warnIfMissed: false);
    await tester.pump();
    expect(g.bankLoan, 0);

    // Ползунок влево до 0: кнопка выдачи заблокирована, причина показана.
    await tester.drag(find.byType(Slider), const Offset(-700, 0));
    await tester.pump();
    expect(find.text('+${fmtMoney(sym, 0)}'), findsOneWidget);
    expect(find.text('Сумма кредита должна быть больше нуля.'), findsOneWidget);
    expect(tester.widget<HardButton>(find.byType(HardButton)).onPressed, isNull);
    await tester.tap(find.byType(HardButton));
    await tester.pump();
    expect(g.bankLoan, 0, reason: 'заблокированная кнопка не выдаёт кредит');
    expect(g.actionsLeft, Balance.actionsPerMonth);

    // Возвращаем сумму кнопкой «+» ×3 (3 × 25% оклада) и берём на 12 мес.
    for (var i = 0; i < 3; i++) {
      await tester.tap(find.byKey(const ValueKey('loan_plus')));
      await tester.pump();
    }
    await tester.tap(find.text('12 мес.'));
    await tester.pump();
    final chosen = step * 3;
    expect(find.text('+${fmtMoney(sym, chosen)}'), findsOneWidget);
    final finalOffer = g.evaluateLoan(chosen, termMonths: 12);
    expect(finalOffer.approved, isTrue);
    final btn = tester.widget<HardButton>(find.byType(HardButton));
    expect(btn.onPressed, isNotNull);
    expect(btn.label, 'ВЗЯТЬ ${fmtMoney(sym, chosen)}');
    final cash0 = g.cash;
    await tester.tap(find.byType(HardButton));
    await tester.pumpAndSettle();

    expect(find.text('КРЕДИТ БАНКА'), findsNothing, reason: 'после выдачи диалог закрыт');
    expect(g.bankLoan, closeTo(chosen, 0.01));
    expect(g.bankMonthsLeft, 12);
    expect(g.bankPayment, closeTo(finalOffer.monthlyPayment, 0.01));
    expect(g.cash, closeTo(cash0 + chosen, 0.01));
    expect(g.actionsLeft, Balance.actionsPerMonth - 1);
    expect(g.log.last.text, contains('Кредит в банке'));
    expect(g.log.last.text, contains('12 мес'));
    expect(g.log.last.text, contains('платежи по долгам'));
  });

  testWidgets('кредит: действующий кредит и конец действий блокируют выдачу с понятной причиной', (tester) async {
    // Действия закончились.
    final g0 = newGame(byIso('USA'), seed: 1)..actionsLeft = 0;
    await pumpHost(tester, g0, openLabel: 'OPEN_LOAN', open: (ctx, g) => showLoanDialog(ctx, g));
    expect(find.text('КРЕДИТ БАНКА'), findsOneWidget);
    expect(find.textContaining('Действия в этом месяце закончились'), findsOneWidget);
    expect(tester.widget<HardButton>(find.byType(HardButton)).onPressed, isNull);
    await tester.tap(find.byType(HardButton));
    await tester.pump();
    expect(g0.bankLoan, 0);
    await tester.tap(find.text('ЗАКРЫТЬ'));
    await tester.pumpAndSettle();
    expect(find.text('КРЕДИТ БАНКА'), findsNothing);

    // Уже есть кредит: новый не предлагают, показывается причина и остаток.
    final g1 = newGame(byIso('USA'), seed: 1);
    expect(g1.takeLoan(g1.monthlyIncome * 2, termMonths: 12), isTrue);
    final loan0 = g1.bankLoan;
    await pumpHost(tester, g1, openLabel: 'OPEN_LOAN2', open: (ctx, g) => showLoanDialog(ctx, g));
    expect(find.textContaining('уже есть действующий кредит банка'), findsOneWidget);
    expect(find.byType(Slider), findsNothing);
    expect(find.byType(HardButton), findsNothing);
    await tester.tap(find.text('ЗАКРЫТЬ'));
    await tester.pumpAndSettle();
    expect(g1.bankLoan, closeTo(loan0, 0.01));
  });

  testWidgets('акции: выбор количества ползунком и −/+, пересчёт суммы и спреда, покупка и продажа', (tester) async {
    final g = newGame(byIso('USA'), seed: 1)..cash = 50000;
    final sym = g.c.symbol;
    final unit = g.stockUnitPrice;
    await pumpHost(tester, g, openLabel: 'OPEN_STOCK', open: (ctx, g) => showStockDialog(ctx, g, buy: true));

    expect(find.text('КУПИТЬ АКЦИИ'), findsOneWidget);
    expect(find.byType(Slider), findsOneWidget);
    expect(find.text('5 шт · ${fmtMoney(sym, unit * 5)}'), findsOneWidget);
    expect(find.textContaining('максимум 200 шт'), findsOneWidget);

    // «+» → 6 шт, сумма и остаток наличных пересчитаны.
    await tester.tap(find.byKey(const ValueKey('stock_plus')));
    await tester.pump();
    expect(find.text('6 шт · ${fmtMoney(sym, unit * 6)}'), findsOneWidget);
    expect(find.text(fmtMoney(sym, 50000 - unit * 6)), findsOneWidget);
    expect(find.text(fmtMoney(sym, unit * 6)), findsNWidgets(2), reason: 'сумма покупки и портфель после сделки (старт с нуля)');
    await tester.tap(find.byKey(const ValueKey('stock_minus')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('stock_minus')));
    await tester.pump();
    expect(find.text('4 шт · ${fmtMoney(sym, unit * 4)}'), findsOneWidget);

    // Ползунок вправо → максимум 200 шт; влево → 0 и блокировка кнопки.
    await tester.drag(find.byType(Slider), const Offset(700, 0));
    await tester.pump();
    expect(find.text('200 шт · ${fmtMoney(sym, unit * 200)}'), findsOneWidget);
    await tester.drag(find.byType(Slider), const Offset(-700, 0));
    await tester.pump();
    expect(find.text('0 шт · ${fmtMoney(sym, 0)}'), findsOneWidget);
    expect(tester.widget<HardButton>(find.byType(HardButton)).onPressed, isNull, reason: 'нельзя купить 0 акций');
    expect(find.textContaining('Выберите количество'), findsOneWidget, reason: 'неактивная кнопка объясняет причину');

    // Выбираем «+» ×3 (3 шт) и покупаем.
    for (var i = 0; i < 3; i++) {
      await tester.tap(find.byKey(const ValueKey('stock_plus')));
      await tester.pump();
    }
    expect(find.text('3 шт · ${fmtMoney(sym, unit * 3)}'), findsOneWidget);
    expect(tester.widget<HardButton>(find.byType(HardButton)).label, 'КУПИТЬ ЗА ${fmtMoney(sym, unit * 3)}');
    await tester.tap(find.byType(HardButton));
    await tester.pumpAndSettle();
    expect(find.text('КУПИТЬ АКЦИИ'), findsNothing);
    expect(g.stocks, closeTo(unit * 3, 0.01));
    expect(g.cash, closeTo(50000 - unit * 3, 0.01));
    expect(g.actionsLeft, Balance.actionsPerMonth - 1);
    expect(g.log.last.text, contains('Купил акции'));

    // Продажа: по умолчанию выбран весь портфель, спред saleSpreadStocksPct один раз.
    g.actionsLeft = Balance.actionsPerMonth;
    final stocks0 = g.stocks;
    final cashBeforeSell = g.cash;
    await pumpHost(tester, g, openLabel: 'OPEN_SELL', open: (ctx, g) => showStockDialog(ctx, g, buy: false));
    expect(find.text('ПРОДАТЬ АКЦИИ'), findsOneWidget);
    expect(find.text('${(stocks0 / unit).ceil()} шт · ${fmtMoney(sym, stocks0)}'), findsOneWidget);
    expect(find.text('Спред ${Balance.saleSpreadStocksPct.toStringAsFixed(0)}%'), findsOneWidget);
    expect(find.textContaining('применяется один раз при продаже'), findsOneWidget);
    expect(find.text('−${fmtMoney(sym, stocks0 * Balance.saleSpreadStocksPct / 100)}'), findsOneWidget);
    expect(find.text(fmtMoney(sym, cashBeforeSell + stocks0 * (1 - Balance.saleSpreadStocksPct / 100))), findsOneWidget);
    expect(tester.widget<HardButton>(find.byType(HardButton)).onPressed, isNotNull);
    await tester.tap(find.byType(HardButton));
    await tester.pumpAndSettle();
    expect(g.stocks, closeTo(0, 0.01));
    expect(g.cash, closeTo(cashBeforeSell + stocks0 * (1 - Balance.saleSpreadStocksPct / 100), 0.01));
    expect(g.log.last.text, contains('Продал акции'));
    expect(g.actionsLeft, Balance.actionsPerMonth - 1);
  });

  testWidgets('золото/валюта: выбор суммы, −/+, спред при продаже и блокировка без актива', (tester) async {
    final g = newGame(byIso('USA'), seed: 1)..cash = 50000;
    final sym = g.c.symbol;
    final step = g.tradeStep;
    await pumpHost(tester, g, openLabel: 'OPEN_GOLD', open: (ctx, g) => showGoldDialog(ctx, g, buy: true));

    expect(find.text('КУПИТЬ ЗОЛОТО/ВАЛЮТУ'), findsOneWidget);
    expect(find.byType(Slider), findsOneWidget);
    expect(find.text(fmtMoney(sym, step * 2)), findsWidgets, reason: 'старт: 2 шага');
    await tester.tap(find.byKey(const ValueKey('gold_plus')));
    await tester.pump();
    expect(find.text(fmtMoney(sym, step * 3)), findsWidgets);
    expect(find.text(fmtMoney(sym, 50000 - step * 3)), findsOneWidget, reason: 'наличные после покупки');
    await tester.tap(find.byKey(const ValueKey('gold_plus')));
    await tester.pump();
    expect(find.text(fmtMoney(sym, step * 4)), findsWidgets);
    expect(tester.widget<HardButton>(find.byType(HardButton)).label, 'КУПИТЬ ЗА ${fmtMoney(sym, step * 4)}');
    await tester.tap(find.byType(HardButton));
    await tester.pumpAndSettle();
    expect(g.gold, closeTo(step * 4, 0.01));
    expect(g.cash, closeTo(50000 - step * 4, 0.01));
    expect(g.log.last.text, contains('Купил валюту/золото'));

    // Продажа всего золота: спред 3%.
    g.actionsLeft = 2;
    final gold0 = g.gold;
    final cash0 = g.cash;
    await pumpHost(tester, g, openLabel: 'OPEN_GOLD_SELL', open: (ctx, g) => showGoldDialog(ctx, g, buy: false));
    expect(find.text('ПРОДАТЬ ЗОЛОТО/ВАЛЮТУ'), findsOneWidget);
    expect(find.text('Спред 3%'), findsOneWidget);
    expect(find.textContaining('Спред 3% — один раз при продаже'), findsOneWidget);
    expect(find.text('−${fmtMoney(sym, gold0 * Balance.saleSpreadGoldPct / 100)}'), findsOneWidget);
    expect(tester.widget<HardButton>(find.byType(HardButton)).label, 'ПРОДАТЬ ЗА ${fmtMoney(sym, gold0 * (1 - Balance.saleSpreadGoldPct / 100))}');
    await tester.tap(find.byType(HardButton));
    await tester.pumpAndSettle();
    expect(g.gold, closeTo(0, 0.01));
    expect(g.cash, closeTo(cash0 + gold0 * (1 - Balance.saleSpreadGoldPct / 100), 0.01));
    expect(g.log.last.text, contains('Продал валюту/золото'));

    // Продавать нечего: кнопки подтверждения нет, причина показана.
    await pumpHost(tester, g, openLabel: 'OPEN_GOLD_EMPTY', open: (ctx, g) => showGoldDialog(ctx, g, buy: false));
    expect(find.text('Золота и валюты нет — продавать нечего.'), findsOneWidget);
    expect(find.byType(HardButton), findsNothing);
  });

  testWidgets('защита от двойного нажатия: двойной тап по подтверждению покупает акции один раз', (tester) async {
    final g = newGame(byIso('USA'), seed: 1)..cash = 50000;
    final unit = g.stockUnitPrice;
    await pumpHost(tester, g, openLabel: 'OPEN_STOCK', open: (ctx, g) => showStockDialog(ctx, g, buy: true));
    // Стартовые 5 шагов = 5 акций; два тапа подряд без перерисовки между ними.
    final btn = find.byType(HardButton);
    expect(tester.widget<HardButton>(btn).onPressed, isNotNull);
    await tester.tap(btn);
    await tester.tap(btn, warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(g.stocks, closeTo(unit * 5, 0.01), reason: 'покупка прошла ровно один раз');
    expect(g.cash, closeTo(50000 - unit * 5, 0.01));
    expect(g.actionsLeft, Balance.actionsPerMonth - 1);
    expect(g.log.where((e) => e.text.contains('Купил акции')).length, 1);
  });

  testWidgets('каталог бизнесов: 7 видов, цена/прибыль/риск/навык, покупка и блокировка без наличных', (tester) async {
    final g = newGame(byIso('USA'), seed: 1)..cash = 60000;
    final sym = g.c.symbol;
    await pumpHost(tester, g, openLabel: 'OPEN_BIZ', open: (ctx, g) => showBusinessCatalogDialog(ctx, g));

    expect(find.text('БИЗНЕСЫ'), findsOneWidget);
    expect(find.byType(Slider), findsNothing, reason: 'в каталоге сумма не выбирается — цена фиксирована видом');
    for (final k in BusinessKind.values) {
      expect(find.text(k.shortName), findsOneWidget, reason: 'карточка ${k.name}');
    }
    // 7 видов с разными ценами и подсказками риска.
    final vendingPrice = g.businessPriceOf(BusinessKind.vending);
    expect(find.text('Цена: ${fmtMoney(sym, vendingPrice)}'), findsOneWidget);
    expect(find.textContaining('риск НИЗКИЙ'), findsNWidgets(2), reason: 'вендинг и кладовые — низкий риск');
    expect(find.textContaining('риск ОЧЕНЬ ВЫСОКИЙ'), findsOneWidget);
    expect(find.textContaining('запуск: первые 2 мес. только 35% прибыли'), findsOneWidget);
    expect(find.textContaining('Наличные: ${fmtMoney(sym, 60000)}'), findsOneWidget);

    // Покупаем вендинг: первая карточка, кнопка «КУПИТЬ».
    final firstBuy = find.widgetWithText(MiniButton, 'КУПИТЬ').first;
    expect(tester.widget<MiniButton>(firstBuy).onPressed, isNotNull);
    await tester.tap(firstBuy);
    await tester.pump();
    expect(g.businesses.length, 1);
    expect(g.businesses.single.kind, BusinessKind.vending);
    expect(g.cash, closeTo(60000 - vendingPrice, 0.01));
    expect(g.actionsLeft, Balance.actionsPerMonth - 1);
    expect(find.text('У ВАС: 1'), findsOneWidget);
    expect(g.log.last.text, contains('Куплен бизнес «Вендинговые автоматы»'));
    expect(g.log.last.text, contains('после операционных расходов, до личных налогов'));

    // После покупки вендинга наличных мало (1000), но есть банк и 2 действия:
    // вместо «КУПИТЬ» карточки предлагают «В КРЕДИТ» (встроенный блок §7).
    g.cash = 1000;
    g.actionsLeft = 2;
    await tester.tap(find.text('ЗАКРЫТЬ'));
    await tester.pumpAndSettle();
    await pumpHost(tester, g, openLabel: 'OPEN_BIZ2', open: (ctx, g) => showBusinessCatalogDialog(ctx, g));
    final creditButtons = tester.widgetList<MiniButton>(find.widgetWithText(MiniButton, 'В КРЕДИТ')).toList();
    expect(creditButtons.length, 7, reason: '6 новых видов + «ещё» на вендинге — всё можно купить в кредит');
    for (final b in creditButtons) {
      expect(b.onPressed, isNotNull);
    }
    // Нажимаем «В КРЕДИТ» на вендинге (первая карточка) — открывается встроенный блок кредита
    // с предзаполненной минимальной недостающей суммой (цена 3120 − 1000 = 2120 → 3 шага по 975 = 2925).
    await tester.tap(find.widgetWithText(MiniButton, 'В КРЕДИТ').first);
    await tester.pumpAndSettle();
    expect(find.textContaining('КРЕДИТ БАНКА · БИЗНЕС «ВЕНДИНГОВЫЕ АВТОМАТЫ»'), findsOneWidget);
    expect(find.byKey(const ValueKey('credit_minus')), findsOneWidget);
    expect(find.byKey(const ValueKey('credit_plus')), findsOneWidget);
    final shortfall = g.businessPriceOf(BusinessKind.vending) - 1000;
    final step = (g.monthlyIncome * 0.25).roundToDouble();
    final steps = (shortfall / step - 1e-9).ceil();
    expect(find.text(fmtMoney(sym, steps * step)), findsWidgets, reason: 'минимальная недостающая сумма округлена вверх до шага');
    expect(find.textContaining('Кредит и покупка одной транзакцией'), findsOneWidget);
    // Подтверждаем: кредит + покупка одной транзакцией (2 действия), диалог закрывается.
    final buyBtn = find.widgetWithText(HardButton, 'ВЗЯТЬ КРЕДИТ И КУПИТЬ');
    expect(buyBtn, findsOneWidget);
    expect(tester.widget<HardButton>(buyBtn).onPressed, isNotNull);
    await tester.tap(buyBtn);
    await tester.pumpAndSettle();
    expect(g.businesses.length, 2, reason: 'куплен второй бизнес — вендинг в кредит');
    expect(g.bankLoan, closeTo(steps * step, 0.01));
    expect(g.bankMonthsLeft, Balance.loanDefaultTermMonths);
    expect(g.actionsLeft, 0, reason: 'кредит + покупка = 2 действия');
    expect(g.cash, closeTo(1000 + steps * step - g.businessPriceOf(BusinessKind.vending), 0.01));
    expect(g.log.any((e) => e.text.contains('Куплен бизнес «Вендинговые автоматы»')), isTrue);
    expect(find.text('БИЗНЕСЫ'), findsNothing, reason: 'после покупки в кредит диалог закрыт');

    // Без действий кнопки снова заблокированы и не тратят деньги.
    g.cash = 1000;
    g.actionsLeft = 0;
    g.bankLoan = 0;
    g.bankMonthsLeft = 0;
    g.bankPayment = 0;
    await pumpHost(tester, g, openLabel: 'OPEN_BIZ3', open: (ctx, g) => showBusinessCatalogDialog(ctx, g));
    final disabledBuy = tester.widgetList<MiniButton>(find.widgetWithText(MiniButton, 'КУПИТЬ'));
    expect(disabledBuy.length, 6);
    for (final b in disabledBuy) {
      expect(b.onPressed, isNull, reason: 'нет действий — кнопки заблокированы');
    }
    final again = tester.widgetList<MiniButton>(find.widgetWithText(MiniButton, 'ЕЩЁ')).toList();
    expect(again.length, 1);
    expect(again.single.onPressed, isNull);
    await tester.tap(find.widgetWithText(MiniButton, 'ЕЩЁ'));
    await tester.pump();
    expect(g.businesses.length, 2);
    expect(g.cash, 1000);
  });
}
