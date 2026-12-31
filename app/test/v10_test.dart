import 'package:finrun/data/balance_data.dart';
import 'package:finrun/data/countries_data.dart';
import 'package:finrun/game/engine.dart';
import 'package:flutter_test/flutter_test.dart';

Country byIso(String iso) => kCountries.firstWhere((c) => c.iso == iso);

/// Закрыть месяц: 5 → 7 («Получка»).
void payday(GameState g) {
  g.boardPos = 5;
  g.rollBoardDice(forced: 2);
}

/// Карточка из актуальной колоды (с учётом условия available).
GameEvent eventById(GameState g, String id) => g.availableEvents().firstWhere((e) => e.id == id);

/// Новые карточки v1.0.
const v10Cards = <String>[
  'g_rate_hike',
  'g_market_crash',
  'g_housing_bubble',
  'g_dividend_cut',
  'g_expropriation',
  'g_key_employee',
  'g_lawsuit',
  'g_inheritance',
  'g_tax_refund',
  'g_wedding',
  'g_mortgage_reset',
  'g_buy_existing_biz',
  'g_franchise_offer',
  'g_venture_round',
  'g_ipo',
  'g_flip',
];

/// Богатое состояние, в котором доступны все 16 новых карточек v1.0
/// (вклад, акции, бизнес, ипотека, своё и арендное жильё, наличные, навыки 5.0).
GameState richV10(Country c, {int seed = 5, bool expanded = false}) {
  final g = newGame(c, seed: seed, expanded: expanded);
  g.cash = 300000;
  g.deposit = 10000;
  g.stocks = 10000;
  g.gold = 5000;
  g.rentalValue = 20000;
  g.ownsHome = true;
  g.homeValue = 100000;
  g.mortgageDebt = 50000;
  g.addBusiness(BusinessKind.repair, 12000);
  for (final s in Skill.values) {
    g.skills[s] = 5.0;
  }
  return g;
}

void main() {
  // ======================= КОНСТАНТЫ v1.0 =======================

  test('v1.0: константы — 3 действия, рубеж 24 мес, открытый горизонт, цикл 20 мес, 79 карточек', () {
    expect(Balance.actionsPerMonth, 3);
    expect(Balance.monthsTarget, 24);
    expect(Balance.openEnded, 1);
    expect(Balance.baseFreedomStableMonths, 3);
    expect(Balance.survivalPillowMonths, 3);
    expect(Balance.cycleEnabled, 1);
    expect(Balance.cyclePhaseMonths, 20);
    expect(Balance.scoreWeights[4], 0, reason: 'вес времени в счёте v1.0 обнулён');
    expect(Balance.dealsMortgageLtvShare, closeTo(0.8, 1e-9));
    expect(Balance.dealsVentureStakeShare, closeTo(0.2, 1e-9));
    expect(Balance.dealsVentureProfitMultiple, 18);
    expect(Balance.dealsVentureCycleFactor, closeTo(0.5, 1e-9), reason: 'B-3: фаза цикла в оценке ±10%');
    expect(Balance.dealsBusinessSaleShare, closeTo(0.9, 1e-9), reason: 'B-4: продажа ≈90% вложения');
    expect(Balance.dealsBusinessSaleMaxShare, closeTo(0.95, 1e-9), reason: 'B-4: потолок 95% вложения');
    expect(Balance.dealsFlipDiscountShare, closeTo(0.7, 1e-9));
    expect(Balance.dealsFlipHoldMonths, 6);
    expect(Balance.dealsFlipProfitPct, 18);
    expect(Balance.eventCardWeights.length, 79, reason: '63 карточки v0.9 + 16 новых v1.0');
    for (final id in v10Cards) {
      expect(Balance.eventCardWeights.containsKey(id), isTrue, reason: '$id без веса');
      expect(Balance.eventCardWeights[id]!, greaterThan(0), reason: '$id: вес > 0');
    }
  });

  // ======================= ОТКРЫТЫЙ ГОРИЗОНТ =======================

  test('v1.0: месячных ограничений нет — после 24-го месяца партия продолжается (B-2)', () {
    final g = newGame(byIso('CHE'), seed: 1);
    expect(g.openEnded, isTrue);
    g.cash = 10000000;

    for (var i = 0; i < 23; i++) {
      payday(g);
    }
    expect(g.month, 23);
    expect(g.finished, isFalse);

    payday(g);
    expect(g.month, 24);
    expect(g.finished, isFalse, reason: 'B-2: месяц 24 — только счётчик, а не ограничение');

    // Играем дальше — 25-й и 30-й месяц не завершают партию.
    for (var i = 0; i < 6; i++) {
      payday(g);
    }
    expect(g.month, 30);
    expect(g.finished, isFalse, reason: 'B-2: партия не закрывается по месячному рубежу');

    // Итоги подводит только сам игрок (Дневник → «Завершить партию»).
    g.finishVoluntary();
    expect(g.finished, isTrue);
    expect(g.finishReason, 'quit');
    expect(g.freedom, isFalse);
    expect(g.bankrupt, isFalse);
    expect(g.freedomMonth, 0);
  });

  test('v1.0: добровольный финал — «Завершить партию» в любой месяц → quit', () {
    final g = newGame(byIso('USA'), seed: 2);
    payday(g);
    payday(g);
    expect(g.month, 2);
    expect(g.finished, isFalse);
    g.finishVoluntary();
    expect(g.finished, isTrue);
    expect(g.finishReason, 'quit');
    expect(g.freedom, isFalse);
    expect(g.bankrupt, isFalse);
    // Повторный вызов ничего не ломает.
    g.finishVoluntary();
    expect(g.finishReason, 'quit');
  });

  // ======================= СВОБОДА: 3 СТАБИЛЬНЫХ МЕСЯЦА =======================

  test('v1.0: свобода в классике и expanded — 3 стабильных месяца подряд, freedomMonth фиксируется', () {
    for (final expanded in [false, true]) {
      final g = newGame(byIso('RUS'), seed: 4, expanded: expanded);
      g.deposit = 3000000; // 15% годовых: пассивного дохода с запасом хватает на расходы
      expect(g.passiveIncome, greaterThan(g.freedomTarget), reason: 'expanded=$expanded');
      expect(g.freedomProgress, 1.0);

      payday(g);
      expect(g.stableMonths, 1, reason: 'expanded=$expanded');
      expect(g.finished, isFalse);
      payday(g);
      expect(g.stableMonths, 2);
      expect(g.finished, isFalse);
      payday(g);
      expect(g.stableMonths, 3);
      expect(g.finished, isTrue, reason: 'третий стабильный месяц подряд закрывает партию');
      expect(g.freedom, isTrue);
      expect(g.finishReason, 'freedom');
      expect(g.freedomMonth, 3);
    }
  });

  test('v1.0: сброс стабильных месяцев — просрочка обнуляет серию, нужны новые 3 подряд', () {
    final g = newGame(byIso('RUS'), seed: 4, expanded: true);
    g.deposit = 3000000;
    payday(g);
    payday(g);
    expect(g.stableMonths, 2);
    expect(g.finished, isFalse);

    // Искусственная просрочка: огромный заём МФО, который нечем гасить в этом месяце.
    g.cash = 0;
    g.microLoan = 500000;
    payday(g);
    expect(g.overdueMonths, 1);
    expect(g.stableMonths, 0, reason: 'просрочка обнуляет серию стабильных месяцев');
    expect(g.finished, isFalse);

    // Гасим заём: отсчёт трёх стабильных месяцев подряд начинается заново.
    g.microLoan = 0;
    payday(g);
    expect(g.stableMonths, 1);
    expect(g.finished, isFalse);
    payday(g);
    expect(g.stableMonths, 2);
    expect(g.finished, isFalse);
    payday(g);
    expect(g.stableMonths, 3);
    expect(g.finished, isTrue);
    expect(g.finishReason, 'freedom');
    expect(g.freedomMonth, 6, reason: 'свобода достигнута на 6-м месяце');
  });

  // ======================= КНДР: ЦЕЛЬ «ВЫЖИТЬ» =======================

  test('v1.0: КНДР — валюта ≥ 3× расходов и нет долгов: survival, иначе партия идёт', () {
    final g = newGame(byIso('PRK'), seed: 1);
    expect(g.survivalGoal, isTrue);
    expect(byIso('USA').specials.any((s) => s.id == 'survival_goal'), isFalse);
    final target = g.monthlyExpenses * Balance.survivalPillowMonths;
    expect(g.freedomTarget, closeTo(target, 0.01));

    // Меньше 3× расходов — цель не достигнута.
    g.gold = target * 0.9;
    expect(g.freedomProgress, closeTo(0.9, 0.01));
    payday(g);
    expect(g.finished, isFalse);
    expect(g.freedomProgress, lessThan(1.0), reason: 'валюта не индексируется вслед за расходами сама по себе');

    // Ровно подушка в валюте и никаких долгов — победа «выжить».
    final g2 = newGame(byIso('PRK'), seed: 1);
    final target2 = g2.monthlyExpenses * Balance.survivalPillowMonths;
    g2.gold = target2 * 1.05 + 10;
    expect(g2.totalDebt, closeTo(0, 1e-9));
    payday(g2);
    expect(g2.finished, isTrue);
    expect(g2.finishReason, 'survival');
    expect(g2.freedom, isTrue);
    expect(g2.bankrupt, isFalse);
    expect(g2.freedomMonth, 1);

    // Долг блокирует победу, даже если валюты достаточно.
    final g3 = newGame(byIso('PRK'), seed: 1);
    g3.gold = g3.monthlyExpenses * Balance.survivalPillowMonths * 2;
    g3.consumerDebt = 100;
    payday(g3);
    expect(g3.finished, isFalse, reason: 'с долгами цель «выжить» не закрывается');
    g3.consumerDebt = 0;
    payday(g3);
    expect(g3.finished, isTrue);
    expect(g3.finishReason, 'survival');
    expect(g3.freedomMonth, 2);
  });

  // ======================= ЭКОНОМИЧЕСКИЙ ЦИКЛ =======================

  test('v1.0: цикл — фазы по 20 мес (Рост → Пик → Спад → Дно) и множители дохода', () {
    final g = newGame(byIso('USA'), seed: 1);
    g.cash = 10000000;
    g.rentalValue = 120000;

    double baseRent() => g.rentalValue * g.c.realEstateYield / 100 / 12 * (1 - Balance.rentalVacancyPct / 100);

    // Месяц 0 — «Рост»: акции ×1.4, бизнес ×1.2, рента ×1.0, скидки на покупку нет.
    expect(g.month, 0);
    expect(g.cyclePhase, 0);
    expect(g.cyclePhaseName, 'Рост');
    expect(g.cycleStockReturnMult, closeTo(Balance.cycleGrowthStockMult, 1e-9));
    expect(g.cycleStockReturnMult, closeTo(1.4, 1e-9));
    expect(g.cycleBusinessMult, closeTo(Balance.cycleGrowthBusinessMult, 1e-9));
    expect(g.cycleBusinessMult, closeTo(1.2, 1e-9));
    expect(g.cycleRentMult, 1.0);
    expect(g.cycleBuyFactor, 1.0);
    expect(g.rentalMonthlyIncome, closeTo(baseRent(), 0.01));

    // Бизнес в «Росте» зарабатывает с множителем 1.2.
    final gBiz = newGame(byIso('USA'), seed: 1);
    gBiz.cash = 1000000;
    gBiz.buyBusiness(BusinessKind.vending);
    final b = gBiz.businesses.single;
    expect(gBiz.businessExpectedMonthly(b),
        closeTo(b.value * Balance.businessBaseMonthlyPct[BusinessKind.vending.index] / 100 * Balance.cycleGrowthBusinessMult, 0.01));

    // Месяц 20 — «Пик»: рента ×1.2, акции и бизнес без множителя.
    g.month = 19;
    payday(g);
    expect(g.month, 20);
    expect(g.cyclePhase, 1);
    expect(g.cyclePhaseName, 'Пик');
    expect(g.cycleMonth, 0);
    expect(g.cycleStockReturnMult, 1.0);
    expect(g.cycleBusinessMult, 1.0);
    expect(g.cycleRentMult, closeTo(Balance.cyclePeakRentalMult, 1e-9));
    expect(g.rentalMonthlyIncome, closeTo(baseRent() * Balance.cyclePeakRentalMult, 0.01));
    expect(g.log.any((e) => e.text.contains('Экономический цикл: фаза «Пик»')), isTrue);

    // Месяц 40 — «Спад»: бизнес ×0.75, акции ×0.6.
    g.month = 39;
    payday(g);
    expect(g.month, 40);
    expect(g.cyclePhase, 2);
    expect(g.cyclePhaseName, 'Спад');
    expect(g.cycleStockReturnMult, closeTo(Balance.cycleBustStockMult, 1e-9));
    expect(g.cycleStockReturnMult, closeTo(0.6, 1e-9));
    expect(g.cycleBusinessMult, closeTo(Balance.cycleBustBusinessMult, 1e-9));
    expect(g.cycleBusinessMult, closeTo(0.75, 1e-9));
    expect(g.cycleRentMult, 1.0);

    // Месяц 60 — «Дно»: скидка 25% на бизнес, жильё и арендную недвижимость.
    g.month = 59;
    payday(g);
    expect(g.month, 60);
    expect(g.cyclePhase, 3);
    expect(g.cyclePhaseName, 'Дно');
    final buy = 1 - Balance.cycleBottomBuyDiscountPct / 100;
    expect(g.cycleBuyFactor, closeTo(buy, 1e-9));
    expect(g.cycleBuyFactor, closeTo(0.75, 1e-9));
    expect(g.businessPriceOf(BusinessKind.vending),
        closeTo(g.monthlyIncome * Balance.businessPriceMonths[BusinessKind.vending.index] * buy, 0.01));
    expect(g.homeBuyPrice, closeTo(g.homePrice * buy, 0.01));
    expect(g.rentalPrice, closeTo(g.homePrice * buy, 0.01));

    // Месяц 80 — снова «Рост» (80 ~/ 20 = 4, 4 % 4 = 0).
    g.month = 79;
    payday(g);
    expect(g.month, 80);
    expect(g.cyclePhase, 0);
    expect(g.cyclePhaseName, 'Рост');
    expect(g.cycleBuyFactor, 1.0);
    expect(g.cycleBusinessMult, closeTo(1.2, 1e-9));

    // В «Спаде» бизнес приносит меньше: множитель применяется к ожидаемой прибыли.
    final gBust = newGame(byIso('USA'), seed: 1);
    gBust.cash = 1000000;
    gBust.buyBusiness(BusinessKind.vending);
    final bb = gBust.businesses.single;
    gBust.cyclePhase = 2;
    expect(gBust.businessExpectedMonthly(bb),
        closeTo(bb.value * Balance.businessBaseMonthlyPct[BusinessKind.vending.index] / 100 * 0.75, 0.01));
  });

  // ======================= СДЕЛКИ v1.0 =======================

  test('v1.0: продажа бизнеса — ≈90% вложения с потолком 95%, налог на прирост, бизнес уходит из портфеля', () {
    final g = newGame(byIso('USA'), seed: 1);
    g.cash = 1000000;
    g.buyBusiness(BusinessKind.repair);
    final b = g.businesses.single;
    g.skills[b.kind.skill] = Balance.skillMax; // прокачанный навык поднимает прибыль бизнеса
    final price = g.businessSalePriceOf(b);
    expect(price, lessThanOrEqualTo(b.value * Balance.dealsBusinessSaleMaxShare + 0.01),
        reason: 'B-4: цена не выше 95% вложения');
    // При потолке 95% вложения прибыли к вложенному нет — налога на прирост не возникает.
    final gain = price - b.value;
    expect(gain, lessThan(0), reason: 'B-4: «купил-продал» с убытком к покупной цене');
    final tax = gain > 0 ? gain * g.capitalGainsTaxRate : 0.0;
    final net = price - tax;
    final cashBefore = g.cash;

    final got = g.sellBusiness(0);
    expect(got, closeTo(net, 0.01));
    expect(g.cash, closeTo(cashBefore + net, 0.01));
    expect(g.businesses, isEmpty);
    expect(g.log.last.text, contains('Продан бизнес'));
    // Некорректный индекс — 0 и ничего не меняется.
    expect(g.sellBusiness(0), 0);
  });

  test('v1.0: венчурный раунд — оценка по нормализованной прибыли (B-3), 20% за оценку, доля инвестора уменьшает прибыль', () {
    final g = newGame(byIso('USA'), seed: 1);
    g.cash = 1000000;
    g.buyBusiness(BusinessKind.vending);
    final b = g.businesses.single;
    final profitBefore = g.businessExpectedMonthly(b, withBoost: false);
    // B-3: оценка = 18 × прибыль без цикла × (1 + (цикл − 1) × ventureCycleFactor).
    final cycle = g.cycleBusinessMult;
    final normalized = profitBefore / cycle;
    final cycleAdj = 1 + (cycle - 1) * Balance.dealsVentureCycleFactor;
    final valuation = Balance.dealsVentureProfitMultiple * normalized * cycleAdj;
    final cashBefore = g.cash;

    // Через событие (viaEvent) раунд бесплатен и не требует действия.
    final proceeds = g.raiseVenture(viaEvent: true);
    expect(proceeds, closeTo(valuation * Balance.dealsVentureStakeShare, 0.01));
    expect(g.cash, closeTo(cashBefore + proceeds, 0.01));
    expect(b.investorStake, closeTo(Balance.dealsVentureStakeShare, 1e-9));
    expect(g.businessExpectedMonthly(b, withBoost: false),
        closeTo(profitBefore * (1 - Balance.dealsVentureStakeShare), 0.01));
    expect(g.log.last.text, contains('Венчурный раунд'));

    // Ещё 4 раунда — доля инвестора доходит до 100%, шестой раунд невозможен.
    for (var i = 0; i < 4; i++) {
      expect(g.raiseVenture(viaEvent: true), greaterThan(0), reason: 'раунд ${i + 2}');
    }
    expect(b.investorStake, closeTo(1.0, 1e-9));
    expect(g.businessExpectedMonthly(b, withBoost: false), closeTo(0, 0.01));
    expect(g.raiseVenture(viaEvent: true), 0, reason: 'продать больше 100% нельзя');

    // Путь из UI тратит действие (P0-1).
    final ui = newGame(byIso('USA'), seed: 1);
    ui.cash = 1000000;
    ui.buyBusiness(BusinessKind.vending);
    final a0 = ui.actionsLeft;
    expect(ui.raiseVenture(), greaterThan(0), reason: 'раунд из UI проходит при наличии действия');
    expect(ui.actionsLeft, a0 - 1, reason: 'P0-1: раунд из UI стоит действие');

    // Без бизнеса раунд не проводится.
    final empty = newGame(byIso('USA'), seed: 1);
    expect(empty.raiseVenture(viaEvent: true), 0);
  });

  test('v1.0: франшиза — покупка по особой цене с временным бустом +20% на 2 мес', () {
    final g = newGame(byIso('USA'), seed: 1);
    g.cash = 1000000;
    final price = g.businessPriceOf(BusinessKind.coffee) * Balance.dealsFranchisePriceMult;
    expect(price, closeTo(g.monthlyIncome * Balance.businessPriceMonths[BusinessKind.coffee.index] * Balance.dealsFranchisePriceMult, 0.01));
    final cash0 = g.cash;
    final exp0 = g.monthlyExpenses;
    expect(g.buyBusinessDeal(BusinessKind.coffee, price, boostPct: 0.2, boostMonths: 2), isTrue);
    expect(g.businesses.length, 1);
    expect(g.cash, closeTo(cash0 - price, 0.01));
    expect(g.monthlyExpenses, closeTo(exp0, 0.01));
    final b = g.businesses.single;
    expect(b.boostPct, closeTo(0.2, 1e-9));
    expect(b.boostMonths, 2);
    final base = price * g.businessBaseRatePct(BusinessKind.coffee) / 100 * g.cycleBusinessMult;
    expect(g.businessExpectedMonthly(b), closeTo(base * 1.2, 0.01));

    // Буст действует 2 получки, затем снимается.
    payday(g);
    expect(b.boostMonths, 1);
    expect(g.businessExpectedMonthly(b), closeTo(base * 1.2, 0.01));
    payday(g);
    expect(b.boostMonths, 0);
    expect(b.boostPct, 0);
    expect(g.businessExpectedMonthly(b), closeTo(base, 0.01));

    // Без наличных сделка не проходит.
    final poor = newGame(byIso('USA'), seed: 1);
    poor.cash = 10;
    expect(poor.buyBusinessDeal(BusinessKind.coffee, price, boostPct: 0.2, boostMonths: 2), isFalse);
    expect(poor.businesses, isEmpty);
    // В КНДР бизнес недоступен.
    final prk = newGame(byIso('PRK'), seed: 1);
    prk.cash = 1000000;
    expect(prk.buyBusinessDeal(BusinessKind.coffee, 100), isFalse);
  });

  test('v1.0: флип недвижимости — дисконт 30%, продажа через 6 мес, прибыль случайна (B-6)', () {
    final g = newGame(byIso('USA'), seed: 1);
    g.cash = g.homePrice * 1.5;
    final price = g.homePrice * Balance.dealsFlipDiscountShare;
    final cash0 = g.cash;

    expect(g.startFlip(), isTrue);
    expect(g.cash, closeTo(cash0 - price, 0.01));
    // B-6: ожидаемая продажа — случайная величина около +18%, вложение сохранено для налога.
    final expected = g.flipValue;
    expect(expected, greaterThan(0));
    expect(g.flipCost, closeTo(price, 0.01));
    expect(g.flipMonths, Balance.dealsFlipHoldMonths);
    expect(g.startFlip(), isFalse, reason: 'второй флип поверх активного не берётся');

    for (var i = 0; i < Balance.dealsFlipHoldMonths - 1; i++) {
      payday(g);
      expect(g.flipMonths, Balance.dealsFlipHoldMonths - 1 - i);
      expect(g.flipValue, closeTo(expected, 0.01), reason: 'до срока деньги заморожены');
    }
    expect(g.finished, isFalse);

    payday(g);
    expect(g.flipMonths, 0);
    expect(g.flipValue, 0);
    expect(g.log.any((e) => e.text.contains('Флип продан')), isTrue);

    // Без денег флип не начать.
    final poor = newGame(byIso('USA'), seed: 1);
    poor.cash = poor.homePrice * Balance.dealsFlipDiscountShare * 0.5;
    expect(poor.startFlip(), isFalse);
    expect(poor.flipValue, 0);
    expect(poor.flipMonths, 0);
  });

  // ======================= ИПОТЕКА: LTV 80%, PTI, РЕФИНАНСИРОВАНИЕ =======================

  test('v1.0: ипотека — аннуитет по графику, PTI от платежа, нехватка взноса блокирует (P1-5)', () {
    final g = newGame(byIso('USA'), seed: 1);
    expect(g.c.realEstate, isTrue);
    final price = g.homeBuyPrice;
    // При взносе 20% аннуитет даже на 180 мес не укладывается в PTI — банк требует больший взнос.
    expect(g.homePtiAfter, greaterThan(g.maxPti), reason: 'взнос 20% не проходит по PTI в США');
    g.cash = price; // хватает на требуемый взнос
    final actions0 = g.actionsLeft;

    g.buyHome();
    expect(g.ownsHome, isTrue, reason: 'покупка проходит с увеличенным взносом');
    expect(g.homeValue, closeTo(price, 0.01));
    final down = price - g.mortgageDebt;
    expect(down, greaterThan(price * (1 - Balance.dealsMortgageLtvShare)),
        reason: 'взнос больше базовых 20% — под PTI');
    expect(g.mortgageDebt, lessThan(price * Balance.dealsMortgageLtvShare));
    expect(g.cash, closeTo(g.mortgageDebt, 0.01), reason: 'cash = цена − взнос = сумма долга');
    expect(g.actionsLeft, actions0 - 1);
    expect(g.mortgagePayment, greaterThan(0), reason: 'аннуитет назначен');
    expect(g.mortgageMonthsLeft, Balance.dealsMortgageTermMonths.last, reason: 'срок — самый длинный (180 мес)');
    expect(g.ptiNow, closeTo(g.mortgagePayment / g.monthlyIncome, 1e-9), reason: 'PTI считается от аннуитета');
    expect(g.ptiNow, lessThanOrEqualTo(g.maxPti + 1e-9), reason: 'платёж укладывается в лимит PTI');

    // Тело долга гасится с первой получкой (P1-5).
    final debt0 = g.mortgageDebt;
    payday(g);
    expect(g.mortgageDebt, lessThan(debt0), reason: 'P1-5: аннуитет гасит тело долга');

    // Не хватает на первый взнос — покупка не проходит, действие не тратится.
    final poor = newGame(byIso('USA'), seed: 1);
    final p2 = poor.homeBuyPrice;
    poor.cash = p2 * 0.1;
    final a2 = poor.actionsLeft;
    poor.buyHome();
    expect(poor.ownsHome, isFalse);
    expect(poor.mortgageDebt, 0);
    expect(poor.cash, closeTo(p2 * 0.1, 0.01));
    expect(poor.actionsLeft, a2);
  });

  test('v1.0: пересмотр ставки по ипотеке — рефинансирование за 1% или +1.5 п.п. навсегда', () {
    // Вариант «смириться»: ставка +1.5 п.п., платёж и PTI растут.
    final g = richV10(byIso('RUS'));
    final rate0 = g.effectiveMortgageRate;
    final pay0 = g.ptiNow;
    final ev = eventById(g, 'g_mortgage_reset');
    expect(ev.choices.length, 2);
    ev.choices[1].apply(g);
    expect(g.mortgageRateDelta, closeTo(1.5, 1e-9));
    expect(g.effectiveMortgageRate, closeTo(rate0 + 1.5, 1e-9));
    expect(g.ptiNow, greaterThan(pay0));

    // Вариант «рефинансировать»: комиссия 1% от долга наличными, ставка не меняется.
    final g2 = richV10(byIso('RUS'));
    final debt = g2.mortgageDebt;
    final fee = debt * Balance.dealsRefinanceFeeShare;
    final cash0 = g2.cash;
    eventById(g2, 'g_mortgage_reset').choices[0].apply(g2);
    expect(g2.cash, closeTo(cash0 - fee, 0.01));
    expect(g2.mortgageRateDelta, 0);
    expect(g2.effectiveMortgageRate, closeTo(g2.c.mortgageRate, 1e-9));

    // Без наличных комиссия добавляется к долгу.
    final g3 = richV10(byIso('RUS'));
    g3.cash = 0;
    final debt3 = g3.mortgageDebt;
    eventById(g3, 'g_mortgage_reset').choices[0].apply(g3);
    expect(g3.mortgageDebt, closeTo(debt3 + debt3 * Balance.dealsRefinanceFeeShare, 0.01));
    expect(g3.mortgageRateDelta, 0);

    // Без ипотеки карточки нет в колоде.
    final noMortgage = newGame(byIso('USA'), seed: 1);
    expect(noMortgage.availableEvents().any((e) => e.id == 'g_mortgage_reset'), isFalse);
  });

  // ======================= 16 НОВЫХ КАРТОЧЕК =======================

  test('v1.0: все 16 новых карточек доступны в подходящем состоянии и разрешаются любым выбором', () {
    final probe = newGame(byIso('RUS'), seed: 1);
    final ids = richV10(byIso('RUS')).availableEvents().map((e) => e.id).toSet();
    for (final id in v10Cards) {
      expect(ids.contains(id), isTrue, reason: '$id должна быть в колоде богатого состояния');
      final g = richV10(byIso('RUS'));
      final ev = eventById(g, id);
      expect(ev.title, isNotEmpty);
      expect(ev.choices, isNotEmpty, reason: id);
      for (var i = 0; i < ev.choices.length; i++) {
        final g2 = richV10(byIso('RUS'));
        expect(() => eventById(g2, id).choices[i].apply(g2), returnsNormally, reason: '$id / выбор $i');
      }
    }
    // В бедном состоянии часть карточек недоступна.
    probe.cash = 0;
    probe.deposit = 0;
    probe.stocks = 0;
    final poorIds = probe.availableEvents().map((e) => e.id).toSet();
    for (final id in ['g_rate_hike', 'g_market_crash', 'g_housing_bubble', 'g_dividend_cut', 'g_key_employee', 'g_lawsuit', 'g_franchise_offer', 'g_venture_round', 'g_ipo', 'g_flip', 'g_mortgage_reset']) {
      expect(poorIds.contains(id), isFalse, reason: '$id не должна появляться без активов/бизнеса/ипотеки');
    }
  });

  test('v1.0: эффекты новых карточек — ставка, обвал, пузырь, дивиденды, изъятие, сотрудник, суд, наследство, вычет, свадьба', () {
    // g_rate_hike: +1.5 п.п. навсегда, с потолком depositBonusCapPct; 20% наличных → вклад.
    final gRate = richV10(byIso('USA'));
    gRate.cash = 10000;
    final dep0 = gRate.deposit;
    eventById(gRate, 'g_rate_hike').choices[0].apply(gRate);
    expect(gRate.cash, closeTo(8000, 0.01));
    expect(gRate.deposit, closeTo(dep0 + 2000, 0.01));
    expect(gRate.depositBonus, closeTo(1.5, 1e-9));
    gRate.depositBonus = Balance.depositBonusCapPct;
    eventById(gRate, 'g_rate_hike').choices[1].apply(gRate);
    expect(gRate.depositBonus, closeTo(Balance.depositBonusCapPct, 1e-9), reason: 'бонус ставки ограничен потолком');

    // g_market_crash: −15% акций; докупка на 20% наличных.
    final gCrash = richV10(byIso('USA'));
    gCrash.stocks = 10000;
    gCrash.cash = 10000;
    eventById(gCrash, 'g_market_crash').choices[0].apply(gCrash);
    expect(gCrash.stocks, closeTo(8500, 0.01));
    expect(gCrash.cash, closeTo(10000, 0.01));
    final gCrash2 = richV10(byIso('USA'));
    gCrash2.stocks = 10000;
    gCrash2.cash = 10000;
    eventById(gCrash2, 'g_market_crash').choices[1].apply(gCrash2);
    expect(gCrash2.stocks, closeTo(8500 + 2000, 0.01));
    expect(gCrash2.cash, closeTo(8000, 0.01));

    // g_housing_bubble: своё жильё +10%, арендная недвижимость +12%.
    final gBubble = richV10(byIso('USA'));
    gBubble.homeValue = 100000;
    gBubble.rentalValue = 100000;
    eventById(gBubble, 'g_housing_bubble').choices.single.apply(gBubble);
    expect(gBubble.homeValue, closeTo(110000, 0.01));
    expect(gBubble.rentalValue, closeTo(112000, 0.01));

    // g_dividend_cut: урезанные дивиденды на счёт или продажа 20% портфеля со спредом.
    final gDiv = richV10(byIso('USA'));
    gDiv.stocks = 10000;
    final cashDiv = gDiv.cash;
    eventById(gDiv, 'g_dividend_cut').choices[0].apply(gDiv);
    expect(gDiv.stocks, closeTo(10000, 0.01));
    expect(gDiv.cash, greaterThan(cashDiv));
    final gDiv2 = richV10(byIso('USA'));
    gDiv2.stocks = 10000;
    final cashDiv2 = gDiv2.cash;
    eventById(gDiv2, 'g_dividend_cut').choices[1].apply(gDiv2);
    expect(gDiv2.stocks, closeTo(8000, 0.01));
    expect(gDiv2.cash, closeTo(cashDiv2 + 2000 * (1 - Balance.saleSpreadStocksPct / 100), 0.01));

    // g_expropriation: вклад −15%; со Связями ≥ 4.5 — вклад цел, Связи −0.2.
    final gExp = richV10(byIso('RUS'));
    gExp.deposit = 10000;
    eventById(gExp, 'g_expropriation').choices[1].apply(gExp);
    expect(gExp.deposit, closeTo(8500, 0.01));
    final gExp2 = richV10(byIso('RUS'));
    gExp2.deposit = 10000;
    gExp2.skills[Skill.network] = 5.0;
    eventById(gExp2, 'g_expropriation').choices[0].apply(gExp2);
    expect(gExp2.deposit, closeTo(10000, 0.01));
    expect(gExp2.skills[Skill.network], closeTo(4.8, 1e-9));

    // g_key_employee: премия 40% расходов или простой −30% на 2 мес.
    final gKey = richV10(byIso('USA'));
    final cashKey = gKey.cash;
    final prem = gKey.monthlyExpenses * 0.4;
    eventById(gKey, 'g_key_employee').choices[0].apply(gKey);
    expect(gKey.cash, closeTo(cashKey - prem, 0.01));
    expect(gKey.businesses.single.boostPct, 0);
    final gKey2 = richV10(byIso('USA'));
    eventById(gKey2, 'g_key_employee').choices[1].apply(gKey2);
    expect(gKey2.businesses.single.boostPct, closeTo(-0.3, 1e-9));
    expect(gKey2.businesses.single.boostMonths, 2);

    // g_lawsuit: иск 80% месячной прибыли бизнеса; Дисциплина ≥ 5.0 снижает до 30%.
    final gSuit = richV10(byIso('USA'));
    gSuit.skills[Skill.discipline] = 0;
    final claim = gSuit.businessMonthlyIncome * 0.8;
    final cashSuit = gSuit.cash;
    eventById(gSuit, 'g_lawsuit').choices[0].apply(gSuit);
    expect(gSuit.cash, closeTo(cashSuit - claim, 0.01));
    final gSuit2 = richV10(byIso('USA'));
    gSuit2.skills[Skill.discipline] = 5.0;
    final claim2 = gSuit2.businessMonthlyIncome * 0.8;
    final cashSuit2 = gSuit2.cash;
    eventById(gSuit2, 'g_lawsuit').choices[0].apply(gSuit2);
    expect(gSuit2.cash, closeTo(cashSuit2 - claim2 * 0.3, 0.01));

    // g_inheritance: 0.8 оклада после налогов; вариант «на вклад» кладёт сумму на вклад.
    final gInh = richV10(byIso('USA'));
    final cashInh = gInh.cash;
    eventById(gInh, 'g_inheritance').choices[0].apply(gInh);
    expect(gInh.cash, greaterThan(cashInh));
    expect(gInh.cash - cashInh, closeTo(gInh.monthlyIncome * 0.8, gInh.monthlyIncome * 0.8 * 0.15 + 1));
    final gInh2 = richV10(byIso('USA'));
    final depInh = gInh2.deposit;
    eventById(gInh2, 'g_inheritance').choices[1].apply(gInh2);
    expect(gInh2.deposit, closeTo(depInh + gInh2.monthlyIncome * 0.8, 0.01));

    // g_tax_refund: 30% расходов; Финграмотность ≥ 4.0 → +20%.
    final gTax = richV10(byIso('USA'));
    gTax.skills[Skill.literacy] = 0;
    final cashTax = gTax.cash;
    eventById(gTax, 'g_tax_refund').choices.single.apply(gTax);
    expect(gTax.cash, closeTo(cashTax + gTax.monthlyExpenses * 0.3, 0.01));
    final gTax2 = richV10(byIso('USA'));
    gTax2.skills[Skill.literacy] = 5.0;
    final cashTax2 = gTax2.cash;
    eventById(gTax2, 'g_tax_refund').choices.single.apply(gTax2);
    expect(gTax2.cash, closeTo(cashTax2 + gTax2.monthlyExpenses * 0.3 * 1.2, 0.01));

    // g_wedding: большая 1.5× расходов (стресс −12, Харизма +0.2), скромная 0.5×, без торжества — бесплатно.
    final gWed = richV10(byIso('USA'));
    gWed.stress = 50;
    final cashWed = gWed.cash;
    final expWed = gWed.monthlyExpenses;
    final charWed = gWed.skills[Skill.charisma]!;
    eventById(gWed, 'g_wedding').choices[0].apply(gWed);
    expect(gWed.cash, closeTo(cashWed - expWed * 1.5, 0.01));
    expect(gWed.stress, closeTo(38, 0.01));
    expect(gWed.skills[Skill.charisma], closeTo(charWed + 0.2, 1e-9));
    final gWed2 = richV10(byIso('USA'));
    final cashWed2 = gWed2.cash;
    final expWed2 = gWed2.monthlyExpenses;
    eventById(gWed2, 'g_wedding').choices[1].apply(gWed2);
    expect(gWed2.cash, closeTo(cashWed2 - expWed2 * 0.5, 0.01));
    final gWed3 = richV10(byIso('USA'));
    gWed3.cash = 0;
    final freeEv = eventById(gWed3, 'g_wedding');
    expect(freeEv.choices.length, 1, reason: 'без денег доступно только «без торжества»');
    freeEv.choices.single.apply(gWed3);
    expect(gWed3.cash, 0);
  });

  test('v1.0: эффекты сделок-карточек — готовый бизнес, франшиза, венчур, IPO, флип', () {
    // g_buy_existing_biz: бизнес со скидкой 25% от прайса.
    final gBuy = richV10(byIso('USA'));
    gBuy.businesses.clear();
    final evBuy = eventById(gBuy, 'g_buy_existing_biz');
    final kind = BusinessKind.values[(gBuy.month + gBuy.boardTurns + 2) % BusinessKind.values.length];
    final price = gBuy.businessPriceOf(kind) * 0.75;
    final cashBuy = gBuy.cash;
    evBuy.choices[0].apply(gBuy);
    expect(gBuy.businesses.length, 1);
    expect(gBuy.businesses.single.kind, kind);
    expect(gBuy.cash, closeTo(cashBuy - price, 0.01));
    expect(gBuy.businesses.single.value, closeTo(price, 0.01));
    // Отказ ничего не меняет.
    final gBuy2 = richV10(byIso('USA'));
    gBuy2.businesses.clear();
    final cashBuy2 = gBuy2.cash;
    eventById(gBuy2, 'g_buy_existing_biz').choices[1].apply(gBuy2);
    expect(gBuy2.businesses, isEmpty);
    expect(gBuy2.cash, closeTo(cashBuy2, 0.01));

    // g_franchise_offer: кофейня по цене ×1.15 с бустом +20% на 12 мес.
    final gFr = richV10(byIso('USA'));
    final frPrice = gFr.businessPriceOf(BusinessKind.coffee) * Balance.dealsFranchisePriceMult;
    final cashFr = gFr.cash;
    eventById(gFr, 'g_franchise_offer').choices[0].apply(gFr);
    expect(gFr.businesses.length, 2);
    final fr = gFr.businesses.last;
    expect(fr.kind, BusinessKind.coffee);
    expect(fr.value, closeTo(frPrice, 0.01));
    expect(fr.boostPct, closeTo(0.2, 1e-9));
    expect(fr.boostMonths, 12);
    expect(gFr.cash, closeTo(cashFr - frPrice, 0.01));

    // g_venture_round: доля инвестора 20% у лучшего бизнеса, деньги на счёт.
    final gVen = richV10(byIso('USA'));
    final best = gVen.bestBusinessIndex;
    final cashVen = gVen.cash;
    eventById(gVen, 'g_venture_round').choices[0].apply(gVen);
    expect(gVen.businesses[best].investorStake, closeTo(0.2, 1e-9));
    expect(gVen.cash, greaterThan(cashVen));
    // Отказ — без изменений.
    final gVen2 = richV10(byIso('USA'));
    final cashVen2 = gVen2.cash;
    eventById(gVen2, 'g_venture_round').choices[1].apply(gVen2);
    expect(gVen2.businesses.single.investorStake, 0);
    expect(gVen2.cash, closeTo(cashVen2, 0.01));

    // g_ipo: продажа бизнеса через sellBusiness.
    final gIpo = richV10(byIso('USA'));
    final cashIpo = gIpo.cash;
    eventById(gIpo, 'g_ipo').choices[0].apply(gIpo);
    expect(gIpo.businesses, isEmpty);
    expect(gIpo.cash, greaterThan(cashIpo));
    expect(gIpo.log.any((e) => e.text.contains('Продан бизнес')), isTrue);
    final gIpo2 = richV10(byIso('USA'));
    eventById(gIpo2, 'g_ipo').choices[1].apply(gIpo2);
    expect(gIpo2.businesses.length, 1);

    // g_flip: старт флипа со счёта, объект в работе (B-6: нужен запас наличных под лимит 60%).
    final gFlip = richV10(byIso('USA'));
    gFlip.cash = gFlip.homePrice * 2;
    final flipPrice = gFlip.homePrice * Balance.dealsFlipDiscountShare;
    final cashFlip = gFlip.cash;
    eventById(gFlip, 'g_flip').choices[0].apply(gFlip);
    expect(gFlip.flipMonths, Balance.dealsFlipHoldMonths);
    expect(gFlip.flipValue, greaterThan(0), reason: 'B-6: ожидаемая продажа случайна, но положительна');
    expect(gFlip.cash, closeTo(cashFlip - flipPrice, 0.01));
    // Пока флип активен, карточки флипа в колоде нет.
    expect(gFlip.availableEvents().any((e) => e.id == 'g_flip'), isFalse);
  });
}
