import 'package:finrun/data/balance_data.dart';
import 'package:finrun/data/countries_data.dart';
import 'package:finrun/game/engine.dart';
import 'package:flutter_test/flutter_test.dart';

Country byIso(String iso) => kCountries.firstWhere((c) => c.iso == iso);

/// Прожить один месяц: встать на 8 и бросить 2 → получка на 10 (без карточки клетки).
void advanceMonth(GameState g) {
  g.boardPos = 5;
  g.rollBoardDice(forced: 2);
  if (g.boardCard != null) g.resolveBoardCard(1);
}

void main() {
  group('автомобиль v0.8: классы, амортизация, содержание', () {
    test('3 класса: цена ×1.0/1.35/2.0 оклада×2, покупка в классике и expanded', () {
      expect(CarClass.values.length, 3);
      expect(Balance.carClassPriceMult.length, 3);
      expect(Balance.carDepreciationAnnualPct, [8.0, 10.0, 15.0]);
      expect(Balance.carPriceIncomeMult, 2.0);
      expect(Balance.carOwnershipCostPct, 4.0);
      expect(Balance.carTaxiGrossIncomeShare, 0.26);
      expect(Balance.carTaxiCostsIncomeShare, 0.07);
      expect(Balance.carCourierGrossIncomeShare, 0.21);
      expect(Balance.carCourierCostsIncomeShare, 0.04);
      expect(Balance.carSidejobInitiativeThreshold, 5.0);
      expect(Balance.carSidejobInitiativeBonusShare, 0.2);

      final g = newGame(byIso('USA'), seed: 1)..cash = 100000;
      final base = g.monthlyIncome * Balance.carPriceIncomeMult;
      expect(g.carPriceOf(CarClass.economy), closeTo(base * 1.0, 0.01));
      expect(g.carPriceOf(CarClass.universal), closeTo(base * 1.35, 0.01));
      expect(g.carPriceOf(CarClass.luxury), closeTo(base * 2.0, 0.01));
      expect(g.carPrice, closeTo(base, 0.01), reason: 'базовая цена = эконом');
      expect(g.hasCar, isFalse);

      // Классика: покупка доступна (не только expanded), 1 действие, полная оплата наличными.
      final price = g.carPriceOf(CarClass.universal);
      final cash0 = g.cash;
      expect(g.buyCar(CarClass.universal), isTrue);
      expect(g.hasCar, isTrue);
      expect(g.carClass, CarClass.universal);
      expect(g.carValue, closeTo(price, 0.01));
      expect(g.cash, closeTo(cash0 - price, 0.01));
      expect(g.actionsLeft, Balance.actionsPerMonth - 1);
      expect(g.carOwnershipCostMonthly, closeTo(price * Balance.carOwnershipCostPct / 100 / 12, 0.01));
      expect(g.carDepreciationAnnualPct, 10.0);
      expect(g.log.last.text, contains('Универсал'));
      expect(g.log.last.text, contains('10%/год'));
      // Второй автомобиль не нужен.
      expect(g.buyCar(CarClass.economy), isFalse);
      expect(g.carValue, closeTo(price, 0.01));
      expect(g.actionsLeft, Balance.actionsPerMonth - 1);

      // Без денег покупка не проходит и не тратит действие.
      final poor = newGame(byIso('USA'), seed: 1)..cash = 100;
      expect(poor.buyCar(CarClass.economy), isFalse);
      expect(poor.hasCar, isFalse);
      expect(poor.cash, 100);
      expect(poor.actionsLeft, Balance.actionsPerMonth);

      // Expanded: после покупки доступен полис «Авто».
      final ge = newGame(byIso('USA'), seed: 1, expanded: true)..cash = 100000;
      expect(ge.toggleInsurance(InsuranceKind.auto), isFalse, reason: 'без авто полис недоступен');
      expect(ge.buyCar(CarClass.economy), isTrue);
      expect(ge.toggleInsurance(InsuranceKind.auto), isTrue);
    });

    test('амортизация: за 12 получок реальная стоимость падает на 8/10/15% (эконом/универсал/дорогая)', () {
      // Низкая инфляция (Швейцария 0.2%) — сравниваем реальную стоимость carValue / cpi.
      final expectedReal = <CarClass, double>{
        CarClass.economy: 1 - 0.08,
        CarClass.universal: 1 - 0.10,
        CarClass.luxury: 1 - 0.15,
      };
      for (final cls in CarClass.values) {
        final g = newGame(byIso('CHE'), seed: 3)..cash = 10000000;
        expect(g.buyCar(cls), isTrue);
        final real0 = g.carValue / g.cpi;
        for (var m = 0; m < 12; m++) {
          advanceMonth(g);
          // Содержание считается от текущей стоимости: 4%/год.
          expect(g.carOwnershipCostMonthly, closeTo(g.carValue * Balance.carOwnershipCostPct / 100 / 12, 0.01));
        }
        expect(g.month, 12);
        final real12 = g.carValue / g.cpi;
        expect(real12 / real0, closeTo(expectedReal[cls]!, 0.002), reason: '${cls.name}: реальная амортизация за 12 мес.');
        expect(g.lastMonthRevalCar, isNot(0), reason: 'переоценка авто попала в отчёт месяца');
      }
      // Дорогая теряет в реальной стоимости быстрее эконома.
      expect(Balance.carDepreciationAnnualPct[CarClass.luxury.index], greaterThan(Balance.carDepreciationAnnualPct[CarClass.economy.index]));
    });
  });

  group('подработки на машине v0.8: такси 0.19× и курьер 0.17×, Инициатива ≥ 5 → +20%', () {
    test('без машины подработки недоступны и действие не тратится', () {
      final g = newGame(byIso('USA'), seed: 1);
      expect(g.runTaxi(), 0);
      expect(g.runCourier(), 0);
      expect(g.cash, g.c.startingCash);
      expect(g.actionsLeft, Balance.actionsPerMonth);
      expect(g.log.last.text, contains('нужен автомобиль'));
    });

    test('такси и курьер: чистый доход, 1 действие, разовый доход (не пассив), журнал', () {
      final g = newGame(byIso('USA'), seed: 1)..cash = 100000;
      expect(g.buyCar(CarClass.economy), isTrue);
      final income = g.monthlyIncome;
      expect(g.taxiGross, closeTo(income * 0.26, 0.01));
      expect(g.taxiCosts, closeTo(income * 0.07, 0.01));
      expect(g.courierGross, closeTo(income * 0.21, 0.01));
      expect(g.courierCosts, closeTo(income * 0.04, 0.01));
      expect(g.sidejobInitiativeFactor, 1.0);
      expect(g.taxiNet, closeTo(income * 0.19, 0.01));
      expect(g.courierNet, closeTo(income * 0.17, 0.01));

      final cash0 = g.cash;
      final passive0 = g.passiveIncome;
      final actions0 = g.actionsLeft;
      final logLen0 = g.log.length;
      final net = g.runTaxi();
      expect(net, closeTo(income * 0.19, 0.01));
      expect(g.cash, closeTo(cash0 + net, 0.01));
      expect(g.actionsLeft, actions0 - 1);
      expect(g.passiveIncome, closeTo(passive0, 0.01), reason: 'подработка не входит в пассив');
      expect(g.windfallMonth, closeTo(net, 0.01));
      expect(g.windfallByKindMonth['work'], closeTo(net, 0.01));
      expect(g.log.length, logLen0 + 1, reason: 'одна операция — одна запись в журнал');
      expect(g.log.last.text, contains('Такси (1 действие)'));
      expect(g.log.last.text, contains('валовый доход'));
      expect(g.log.last.text, contains('топливо/износ'));

      // Курьер: следующее действие месяца.
      g.actionsLeft = 1;
      final cash1 = g.cash;
      final netC = g.runCourier();
      expect(netC, closeTo(income * 0.17, 0.01));
      expect(g.cash, closeTo(cash1 + netC, 0.01));
      expect(g.actionsLeft, 0);
      // Действия закончились — подработка не проходит.
      expect(g.runTaxi(), 0);
      expect(g.cash, closeTo(cash1 + netC, 0.01));

      // После получки разовый доход месяца виден в отчёте, счётчик месяца обнулён.
      advanceMonth(g);
      expect(g.lastWindfallIncome, closeTo(net + netC, 0.01));
      expect(g.lastWindfallByKind['work'], closeTo(net + netC, 0.01));
      expect(g.windfallMonth, 0);
    });

    test('Инициатива ≥ 5 даёт +20% к чистому; авто в ремонте блокирует подработки', () {
      final g = newGame(byIso('USA'), seed: 1)..cash = 100000;
      expect(g.buyCar(CarClass.economy), isTrue);
      g.skills[Skill.initiative] = 5.0;
      expect(g.sidejobInitiativeFactor, closeTo(1.2, 1e-9));
      expect(g.taxiNet, closeTo(g.monthlyIncome * 0.19 * 1.2, 0.01));
      expect(g.courierNet, closeTo(g.monthlyIncome * 0.17 * 1.2, 0.01));
      final cash0 = g.cash;
      final net = g.runTaxi();
      expect(net, closeTo(g.monthlyIncome * 0.228, 0.01));
      expect(g.cash, closeTo(cash0 + net, 0.01));
      expect(g.log.last.text, contains('Инициатива 5.0'));
      expect(g.log.last.text, contains('+20%'));

      // Поломка авто: подработки недоступны, пока carBrokenMonths > 0; получка уменьшает счётчик.
      g.carBrokenMonths = 1;
      g.actionsLeft = 1;
      final cash1 = g.cash;
      final actions1 = g.actionsLeft;
      expect(g.runCourier(), 0);
      expect(g.cash, cash1);
      expect(g.actionsLeft, actions1);
      expect(g.log.last.text, contains('в ремонте'));
      g.actionsLeft = 2;
      advanceMonth(g);
      expect(g.carBrokenMonths, 0, reason: 'месяц ремонта прошёл на получке');
    });
  });

  group('кредит v0.8: сроки 3/6/12 и правило «платежи по всем долгам ≤ 40% дохода»', () {
    test('сроки loanTermOptionsMonths = [3, 6, 12], по умолчанию 12', () {
      expect(Balance.loanTermOptionsMonths, [3, 6, 12]);
      expect(Balance.loanDefaultTermMonths, 12);
      final g = newGame(byIso('USA'), seed: 1);
      final o = g.evaluateLoan(g.monthlyIncome, termMonths: 12);
      expect(o.approved, isTrue);
      expect(o.termMonths, 12);
      expect(o.debtServiceAfter, closeTo(o.monthlyPayment / g.monthlyIncome, 1e-9));
      expect(o.maxDebtService, Balance.maxPti);
      expect(g.evaluateLoan(g.monthlyIncome).termMonths, 12);
    });

    test('платёж по всем долгам после кредита ≤ 40% дохода: ипотека учитывается, DTI — нет', () {
      final g = newGame(byIso('USA'), seed: 1);
      // Ипотека 200 000 под 6.5%: проценты 1083/мес = 27.8% дохода (в DTI не входит, в платежах — да).
      g.mortgageDebt = 200000;
      final service = g.monthlyDebtService;
      expect(service, closeTo(200000 * 0.065 / 12, 0.01));

      // Крупный кредит: по DTI проходит (16.7% ≤ 35%), но платежи 27.8% + 34.6% > 40% — отказ.
      final big = g.evaluateLoan(g.monthlyIncome * 2, termMonths: 6);
      expect(big.dtiAfter, closeTo(7800 / 46800, 0.001));
      expect(big.dtiAfter, lessThanOrEqualTo(big.maxDti));
      expect(big.approved, isFalse);
      expect(big.reason, contains('платежи по всем долгам превысят 40% дохода'));
      expect(big.debtServiceAfter, greaterThan(0.40));
      expect(big.monthlyPayment, 0, reason: 'отказ не выдаёт платёж к оплате');

      // Маленький кредит: 1083 + ~53 = 29.1% ≤ 40% — одобрен.
      final small = g.evaluateLoan(600, termMonths: 12);
      expect(small.approved, isTrue);
      expect(small.debtServiceAfter, lessThanOrEqualTo(0.40));
      expect(small.debtServiceAfter, closeTo((service + small.monthlyPayment) / g.monthlyIncome, 1e-9));

      // Тот же крупный кредит без ипотеки — одобрен.
      final g2 = newGame(byIso('USA'), seed: 1);
      expect(g2.evaluateLoan(g2.monthlyIncome * 2, termMonths: 6).approved, isTrue);

      // Карта и МФО (expanded) тоже входят в платежи по долгам.
      final g3 = newGame(byIso('USA'), seed: 1, expanded: true);
      g3.cardDebt = 8000;
      g3.microLoan = 1000;
      final expected = 8000 * Balance.cardMinPaymentShare + 1000 * (1 + Balance.mfiAprPct / 100 / 12);
      expect(g3.monthlyDebtService, closeTo(expected, 0.01));
      // Кредит 12 000 на 3 мес: по DTI проходит (27.6% ≤ 35%), но платежи > 40% — отказ по правилу §7.
      final big3 = g3.evaluateLoan(g3.monthlyIncome, termMonths: 3);
      expect(big3.dtiAfter, lessThanOrEqualTo(big3.maxDti));
      expect(big3.approved, isFalse);
      expect(big3.reason, contains('платежи по всем долгам'));
    });
  });

  group('покупка в кредит v0.8: атомарная транзакция «кредит + покупка»', () {
    test('бизнес: префилл недостающей суммы, 2 действия, откат при повторе', () {
      final g = newGame(byIso('USA'), seed: 1)..cash = 1000;
      final price = g.businessPriceOf(BusinessKind.vending); // 3120
      final quote = g.previewBusinessPurchase(BusinessKind.vending);
      expect(quote.canApply, isFalse);
      expect(quote.blockReason, contains('Не хватает наличных'));
      final need = price - g.cash; // 2120
      final offer = g.evaluateLoan(need, termMonths: 12);
      expect(offer.approved, isTrue);

      expect(g.purchaseWithLoan(quote: quote, loanAmount: need, termMonths: 12), isTrue);
      expect(g.businesses.length, 1);
      expect(g.businesses.single.kind, BusinessKind.vending);
      expect(g.bankLoan, closeTo(need, 0.01));
      expect(g.bankPayment, closeTo(offer.monthlyPayment, 0.01));
      expect(g.bankMonthsLeft, 12);
      expect(g.cash, closeTo(1000 + need - price, 0.01));
      expect(g.actionsLeft, Balance.actionsPerMonth - 2, reason: 'кредит + покупка = 2 действия');
      expect(g.log.where((e) => e.text.contains('Кредит в банке')).length, 1);
      expect(g.log.where((e) => e.text.contains('Куплен бизнес «Вендинговые автоматы»')).length, 1);
      expect(quote.applied, isTrue);

      // Повторное подтверждение старого предложения: отказ без изменений.
      final cashA = g.cash;
      final loanA = g.bankLoan;
      expect(g.purchaseWithLoan(quote: quote, loanAmount: need, termMonths: 12), isFalse);
      expect(g.cash, cashA);
      expect(g.bankLoan, loanA);
      expect(g.businesses.length, 1);
    });

    test('отказы: мало действий, кредит меньше недостающего, банк не одобряет', () {
      final g = newGame(byIso('USA'), seed: 1)..cash = 1000;
      final quote = g.previewBusinessPurchase(BusinessKind.vending);
      final need = g.businessPriceOf(BusinessKind.vending) - g.cash;
      // Мало действий (нужно 2).
      g.actionsLeft = 1;
      expect(g.purchaseWithLoan(quote: quote, loanAmount: need, termMonths: 12), isFalse);
      expect(g.businesses, isEmpty);
      expect(g.bankLoan, 0);
      expect(g.cash, 1000);
      expect(g.actionsLeft, 1);
      expect(g.log.last.text, contains('нужно 2 действия'));
      // Кредит меньше недостающей суммы.
      g.actionsLeft = 2;
      expect(g.purchaseWithLoan(quote: quote, loanAmount: need - 500, termMonths: 12), isFalse);
      expect(g.businesses, isEmpty);
      expect(g.bankLoan, 0);
      expect(g.cash, 1000);
      expect(g.actionsLeft, 2);
      expect(g.log.last.text, contains('не хватает'));
      // Банк не одобряет: ипотека 200 000 (27.8% дохода) + платёж по кредиту 2925 на 3 мес (25.8%) > 40%.
      g.mortgageDebt = 200000;
      final offerBad = g.evaluateLoan(2925, termMonths: 3);
      expect(offerBad.approved, isFalse);
      expect(g.purchaseWithLoan(quote: quote, loanAmount: 2925, termMonths: 3), isFalse);
      expect(g.businesses, isEmpty);
      expect(g.bankLoan, 0);
      expect(g.cash, 1000);
      expect(g.actionsLeft, 2);
      expect(g.log.last.text, contains('Покупка не проведена:'));
      // Небанковская страна: отказ без изменений.
      final prk = newGame(byIso('PRK'), seed: 1)..cash = 100;
      final qPrk = TradeQuote(
        asset: 'gold', buy: true, title: 'x', amount: 3000, canApply: false, blockReason: 'Недостаточно наличных',
        cashBefore: 100, cashAfter: 0, assetBefore: 0, assetAfter: 3000, fee: 0, gain: 0, steps: 10,
      );
      expect(prk.purchaseWithLoan(quote: qPrk, loanAmount: 3000, termMonths: 12), isFalse);
      expect(prk.gold, 0);
      expect(prk.cash, 100);
      expect(prk.actionsLeft, Balance.actionsPerMonth);
    });

    test('золото в кредит и откат обеих операций при ошибке после оформления кредита', () {
      final g = newGame(byIso('USA'), seed: 1)..cash = 100;
      final qGold = g.previewGoldTrade(buy: true, steps: 2); // 2 шага × 195 = 390
      expect(qGold.amount, closeTo(390, 0.01));
      expect(qGold.canApply, isFalse);
      expect(g.purchaseWithLoan(quote: qGold, loanAmount: 390, termMonths: 12), isTrue);
      expect(g.gold, closeTo(390, 0.01));
      expect(g.bankLoan, closeTo(390, 0.01));
      expect(g.cash, closeTo(100 + 390 - 390, 0.01));
      expect(g.actionsLeft, Balance.actionsPerMonth - 2);

      // Искусственная ошибка после выдачи кредита: предложение с 0 шагов не проходит
      // повторную проверку → откатываются и кредит, и действие, и журнал.
      final g2 = newGame(byIso('USA'), seed: 1)..cash = 100000;
      final fake = TradeQuote(
        asset: 'stocks', buy: true, title: 'битое предложение', amount: 500, steps: 0, canApply: false,
        blockReason: 'Недостаточно наличных', cashBefore: g2.cash, cashAfter: g2.cash - 500,
        assetBefore: g2.stocks, assetAfter: 500, fee: 0, gain: 0,
      );
      final cash0 = g2.cash;
      final logLen0 = g2.log.length;
      final actions0 = g2.actionsLeft;
      expect(g2.purchaseWithLoan(quote: fake, loanAmount: 500, termMonths: 12), isFalse);
      expect(g2.cash, cash0, reason: 'кредит откатан — наличные вернулись');
      expect(g2.bankLoan, 0, reason: 'кредит не оформлен');
      expect(g2.bankPayment, 0);
      expect(g2.bankMonthsLeft, 0);
      expect(g2.stocks, 0);
      expect(g2.actionsLeft, actions0, reason: 'действия не потрачены');
      expect(g2.totalBorrowed, 0);
      expect(g2.log.length, logLen0 + 1, reason: 'записи об откате добавлена, записи кредита и покупки удалены');
      expect(g2.log.any((e) => e.text.contains('Кредит в банке')), isFalse);
      expect(g2.log.last.text, contains('Покупка не проведена'));
      expect(g2.log.last.text, contains('отменены'));
    });

    test('оплата счёта события кредитом банка (payWithBankLoan): shortfall, без траты действия, откат', () {
      final g = newGame(byIso('USA'), seed: 1)..cash = 100;
      final actions0 = g.actionsLeft;
      expect(g.payWithBankLoan(1000, termMonths: 12, reason: 'счёт'), isTrue);
      expect(g.bankLoan, closeTo(900, 0.01));
      expect(g.cash, closeTo(0, 0.01));
      expect(g.actionsLeft, actions0, reason: 'оплата счёта в событии не тратит действие');
      expect(g.log.any((e) => e.text.contains('Кредит в банке') && e.text.contains('+${fmtUsd(900)}')), isTrue);
      expect(g.log.any((e) => e.text.contains('Оплачено наличными')), isTrue);

      // При действующем кредите банка — отказ без изменений.
      expect(g.payWithBankLoan(500, termMonths: 12), isFalse);
      expect(g.cash, closeTo(0, 0.01));
      expect(g.log.last.text, contains('уже есть действующий кредит'));

      // Банк не одобряет (огромный счёт > лимита DTI) — отказ, состояние не меняется.
      final g2 = newGame(byIso('USA'), seed: 1)..cash = 0;
      final cash2 = g2.cash;
      expect(g2.payWithBankLoan(g2.monthlyIncome * 30, termMonths: 12), isFalse);
      expect(g2.bankLoan, 0);
      expect(g2.cash, cash2);
      expect(g2.log.last.text, contains('Оплата кредитом банка не проведена'));
    });
  });

  group('отчёт месяца v0.8: мост «начало → поток + переоценка → конец»', () {
    test('классика: тождество капитала и разложение переоценки (акции, золото, жильё, аренда, авто)', () {
      final g = newGame(byIso('USA'), seed: 5)..cash = 1000000;
      // Активы до получки: акции, золото, жильё, аренда, авто (эконом).
      g.stocks = 10000;
      g.gold = 5000;
      g.ownsHome = true;
      g.homeValue = 100000;
      g.rentalValue = 50000;
      expect(g.buyCar(CarClass.economy), isTrue);
      final stocks0 = g.stocks, gold0 = g.gold, home0 = g.homeValue, rental0 = g.rentalValue, car0 = g.carValue;
      // Разовый доход и событийный расход в течение месяца.
      g.creditOneOff(1234, kind: 'work', reason: 'тест');
      g.payFromCash(321, reason: 'тестовый ремонт');

      advanceMonth(g);

      expect(g.lastMonthOpenWorth, isNot(0));
      expect(g.lastMonthCloseWorth, closeTo(g.netWorth, 0.01));
      // 1. Тождество моста: начало + реализованный поток + переоценка = конец.
      expect(g.lastMonthOpenWorth + g.lastMonthRealizedFlow + g.lastMonthRevaluation, closeTo(g.lastMonthCloseWorth, 0.01));
      expect(g.lastMonthRealizedFlow, closeTo(g.lastMonthOperatingFlow + g.lastMonthWindfallFlow + g.lastMonthOtherFlow, 0.01));
      // 2. Компоненты переоценки равны фактическому изменению стоимости активов.
      expect(g.lastMonthRevalStocks, closeTo(g.stocks - stocks0, 0.01));
      expect(g.lastMonthRevalGold, closeTo(g.gold - gold0, 0.01));
      expect(g.lastMonthRevalHome, closeTo(g.homeValue - home0, 0.01));
      expect(g.lastMonthRevalRental, closeTo(g.rentalValue - rental0, 0.01));
      expect(g.lastMonthRevalCar, closeTo(g.carValue - car0, 0.01));
      expect(
        g.lastMonthRevaluation,
        closeTo(g.lastMonthRevalStocks + g.lastMonthRevalGold + g.lastMonthRevalHome + g.lastMonthRevalRental + g.lastMonthRevalCar, 0.01),
      );
      // 3. Разовые доходы и прочие операции (событийный расход) попали в поток.
      expect(g.lastMonthWindfallFlow, closeTo(1234, 0.01));
      expect(g.lastMonthOtherFlow, lessThanOrEqualTo(-321), reason: 'ремонт 321 — в прочих операциях');
      // 4. В журнале — строка моста капитала.
      final bridge = g.log.lastWhere((e) => e.text.startsWith('Капитал за месяц:'));
      expect(bridge.text, contains('поток'));
      expect(bridge.text, contains('переоценка'));
      expect(bridge.text, contains('акции'));
      expect(bridge.text, contains('золото'));
      expect(bridge.text, contains('авто'));
    });

    test('expanded: мост считается и при просрочке/автоправилах; конверты и переводы нейтральны', () {
      final g = newGame(byIso('USA'), seed: 2, expanded: true)..cash = 500000;
      g.stocks = 8000;
      g.gold = 4000;
      g.deposit = 20000;
      // Автоправила: перевод в конверт и на вклад не меняет капитал.
      g.setAutoReserve(true);
      g.setAutoInvest(true);
      advanceMonth(g);
      expect(g.lastMonthOpenWorth + g.lastMonthRealizedFlow + g.lastMonthRevaluation, closeTo(g.lastMonthCloseWorth, 0.01));
      expect(g.lastMonthRealizedFlow, closeTo(g.lastMonthOperatingFlow + g.lastMonthWindfallFlow + g.lastMonthOtherFlow, 0.01));
      expect(g.lastMonthRevalStocks, isNot(0));
      expect(g.lastMonthRevalGold, isNot(0));
      expect(g.lastReportMonth, g.month);
      expect(g.log.any((e) => e.text.startsWith('Капитал за месяц:')), isTrue);
    });
  });
}
