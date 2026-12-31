import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:finrun/data/balance_data.dart';
import 'package:finrun/data/countries_data.dart';
import 'package:finrun/game/engine.dart';
import 'package:finrun/game/events.dart';
import 'package:flutter_test/flutter_test.dart';

Country byIso(String iso) => kCountries.firstWhere((c) => c.iso == iso);

/// Прожить один месяц: встать на 8 и бросить 2 → получка на 10 (без карточки клетки).
void advanceMonth(GameState g) {
  g.boardPos = 5;
  g.rollBoardDice(forced: 2); // 8 → 10: клетка назначения сама «Получка», карточка не тянется
  if (g.boardCard != null) g.resolveBoardCard(1);
}

void main() {
  test('все 12 стран доходят до финала на доске; наличные не уходят в минус', () {
    for (final c in kCountries) {
      final g = newGame(c, seed: 7);
      var guard = 0;
      while (!g.finished && guard < 6000) {
        guard++;
        if (g.boardCard != null) {
          g.resolveBoardCard(0);
        } else if (g.month >= g.monthsTarget) {
          g.finishVoluntary();
        } else {
          g.rollBoardDice();
        }
        expect(g.cash, greaterThanOrEqualTo(-1e-9), reason: '${c.iso}: cash < 0');
      }
      expect(g.finished, isTrue, reason: '${c.iso} не завершилась');
      expect(g.month, lessThanOrEqualTo(g.monthsTarget), reason: c.iso);
      expect(g.log.isNotEmpty, isTrue);
      expect(g.stress, inInclusiveRange(0, Balance.stressMax), reason: c.iso);
    }
  });

  test('двухфазный бросок: rollDiceOnly не двигает фишку, advanceBoard двигает и разыгрывает клетку', () {
    final g = newGame(byIso('USA'), seed: 1);
    g.boardPos = 5;
    final steps = g.rollDiceOnly(forced: 3);
    expect(steps, 3);
    expect(g.boardPos, 5, reason: 'rollDiceOnly только бросает кубик');
    expect(g.month, 0);
    expect(g.boardCard, isNull);
    g.advanceBoard(steps);
    expect(g.boardPos, 8);
    expect(g.month, 1, reason: 'получка на 7 срабатывает при прохождении');
    expect(g.boardCard, isNotNull, reason: 'клетка 8 — сделка');
  });

  test('получка срабатывает и при остановке, и при прохождении мимо', () {
    final g = newGame(byIso('USA'), seed: 1);
    g.boardPos = 5;
    final cashBefore = g.cash;
    final res = g.rollBoardDice(forced: 3);
    expect(res, 3);
    expect(g.boardPos, 8);
    expect(g.month, 1, reason: 'получка должна сработать при прохождении');
    expect(g.cash, greaterThan(cashBefore));
    expect(g.boardCard, isNotNull, reason: 'клетка 8 — сделка');

    final g2 = newGame(byIso('USA'), seed: 1);
    g2.boardPos = 5;
    g2.rollBoardDice(forced: 2);
    expect(g2.boardPos, 7);
    expect(g2.month, 1);
    expect(g2.boardCard, isNull);

    final g3 = newGame(byIso('USA'), seed: 1);
    g3.rollBoardDice(forced: 1);
    expect(g3.month, 0);
    expect(g3.boardCard, isNotNull);
  });

  test('лимит действий: 3 в месяц, обучение тратит действие, получка обнуляет счётчик', () {
    final g = newGame(byIso('USA'), seed: 1);
    expect(g.actionsLeft, Balance.actionsPerMonth);
    expect(g.actionsLeft, 3);
    g.cash = 100000;
    final costHalf = g.studyCostFor(Skill.discipline, 0.5);
    expect(costHalf, closeTo(0.5 * Balance.studyPriceBase * g.monthlyExpenses, 0.01));

    expect(g.study(Skill.discipline, 0.5), isTrue);
    expect(g.actionsLeft, 2);
    expect(g.skills[Skill.discipline], closeTo(0.5, 1e-9));
    expect(g.study(Skill.discipline, 0.5), isTrue);
    expect(g.actionsLeft, 1);
    expect(g.skills[Skill.discipline], closeTo(1.0, 1e-9));
    expect(g.study(Skill.literacy, 0.5), isTrue);
    expect(g.actionsLeft, 0);
    expect(g.skills[Skill.literacy], closeTo(0.5, 1e-9));

    // Четвёртое действие в том же месяце невозможно.
    final cashBefore = g.cash;
    final litBefore = g.skills[Skill.literacy]!;
    expect(g.study(Skill.literacy, 0.5), isFalse);
    expect(g.skills[Skill.literacy], litBefore);
    expect(g.cash, cashBefore);
    expect(g.actionsLeft, 0);
    g.depositAdd(1000);
    expect(g.deposit, 0);
    expect(g.log.last.text, contains('Лимит действий'));

    // Новая получка возвращает 3 действия.
    advanceMonth(g);
    expect(g.month, 1);
    expect(g.actionsLeft, 3);
    expect(g.study(Skill.literacy, 0.5), isTrue);
    expect(g.actionsLeft, 2);
  });

  test('налоги: НДФЛ-прогрессия от брутто-оклада, холодная прогрессия, налог на пассив', () {
    final g = newGame(byIso('USA'), seed: 1);
    expect(g.grossIncome, closeTo(5000, 0.01));
    expect(g.monthlyIncome, closeTo(3900, 0.01));
    expect(g.effectiveTaxRate, closeTo(0.22, 1e-6));

    // Холодная прогрессия: рост оклада выше 1.25 × базы включает вторую ступень (+5 п.п.).
    g.raiseSalary(7000 / 5000);
    final expectedTax = 6250 * 0.22 + 750 * 0.27;
    expect(g.grossIncome, closeTo(7000, 0.01));
    expect(g.monthlyIncome, closeTo(7000 - expectedTax, 0.01));
    expect(g.effectiveTaxRate, closeTo(expectedTax / 7000, 1e-6));
    expect(g.effectiveTaxRate, greaterThan(0.22));

    // Пассивный доход облагается по ставке страны.
    final g2 = newGame(byIso('USA'), seed: 1);
    g2.deposit = 12000;
    expect(g2.passiveTaxRate, closeTo(0.22, 1e-9));
    final depMonthly = 12000 * g2.c.depositRate / 100 / 12;
    expect(g2.depositMonthlyInterest, closeTo(depMonthly, 0.001));
    expect(g2.passiveTaxMonthly, closeTo(depMonthly * 0.22, 0.001));
    expect(g2.passiveIncome, closeTo(depMonthly * (1 - 0.22), 0.001));

    // В Северной Корее налог 0%.
    final prk = newGame(byIso('PRK'), seed: 1);
    expect(prk.effectiveTaxRate, 0.0);
    expect(prk.grossIncome, closeTo(35, 0.001));
    expect(prk.monthlyIncome, closeTo(35, 0.001));
  });

  test('вклад даёт пассивный доход и растёт при получке', () {
    final g = newGame(byIso('CHE'), seed: 1);
    g.cash = 20000;
    g.depositAdd(10000);
    expect(g.deposit, closeTo(10000, 0.01));
    final depMonthlyChe = 10000 * g.c.depositRate / 100 / 12;
    expect(g.depositMonthlyInterest, closeTo(depMonthlyChe, 0.001));
    expect(g.passiveIncome, greaterThan(0));
    final before = g.deposit;
    advanceMonth(g);
    expect(g.deposit, closeTo(before + before * g.c.depositRate / 100 / 12, 0.01));
  });

  test('жильё: аннуитет и PTI ≤ 40%, взнос под PTI, владение 1.2%/год, ипотека не входит в DTI кредита', () {
    final g = newGame(byIso('USA'), seed: 2);
    final price = g.homePrice;
    expect(price, closeTo(g.rentMonthly * 12 / (g.c.realEstateYield / 100), 0.01));
    // PTI после покупки — аннуитет на самом длинном сроке при взносе 20% (P1-5).
    final k = annuityPayment(1, g.effectiveMortgageRate, Balance.dealsMortgageTermMonths.last);
    expect(g.homePtiAfter, closeTo(price * 0.8 * k / 3900, 0.0005));
    expect(g.homePtiAfter, greaterThan(g.maxPti), reason: 'при взносе 20% аннуитет не укладывается в PTI');
    g.cash = price + 1000;
    final cashBefore = g.cash;
    final expensesBefore = g.monthlyExpenses;
    g.buyHome();
    expect(g.ownsHome, isTrue, reason: 'покупка проходит с взносом под PTI');
    final down = price - g.mortgageDebt;
    expect(down, greaterThan(price * 0.2), reason: 'взнос больше базовых 20%');
    expect(g.mortgageDebt, closeTo(price - down, 1));
    expect(g.homeValue, closeTo(price, 1));
    expect(cashBefore - g.cash, closeTo(down, 0.01));
    expect(g.ptiNow, lessThanOrEqualTo(g.maxPti + 1e-9), reason: 'платёж по графику в лимите PTI');
    expect(g.monthlyExpenses, lessThan(expensesBefore));
    expect(g.homeOwnershipCostMonthly, closeTo(price * 0.012 / 12, 0.01));
    expect(g.monthlyExpenses, closeTo(g.baseExpenses + g.homeOwnershipCostMonthly, 0.01));

    // Ипотека не входит в DTI (он по потреб. долгу и кредитам банка), но её платёж
    // учитывается в правиле §7 «платежи по всем долгам после кредита ≤ 40% дохода»:
    // при аннуитете ~40% дохода крупный новый кредит отклоняется по нагрузке платежей.
    final offer = g.evaluateLoan(g.monthlyIncome * 2);
    expect(offer.dtiAfter, closeTo(7800 / 46800, 0.001));
    expect(offer.dtiAfter, lessThanOrEqualTo(offer.maxDti), reason: 'по DTI кредит проходит');
    expect(offer.approved, isFalse, reason: 'платежи по всем долгам превысят 40% дохода');
    expect(offer.reason, contains('платежи по всем долгам превысят'));
    expect(offer.debtServiceAfter, greaterThan(offer.maxDebtService));
    expect(g.takeLoan(g.monthlyIncome * 2), isFalse);
    expect(g.bankLoan, 0);
    expect(g.monthlyDebtService, greaterThan(0), reason: 'платёж по ипотеке входит в обслуживание долга');

    // В России ипотека при взносе 20% не проходит по PTI — с достаточным взносом
    // банк одобряет, без наличных на требуемый взнос — отказ.
    final rus = newGame(byIso('RUS'), seed: 2);
    rus.cash = rus.homePrice * 2;
    expect(rus.homePtiAfter, greaterThan(rus.maxPti));
    rus.buyHome();
    expect(rus.ownsHome, isTrue, reason: 'взнос под PTI одобряется');
    expect(rus.mortgageDebt, lessThan(rus.homePrice * 0.8));
    expect(rus.ptiNow, lessThanOrEqualTo(rus.maxPti + 1e-9));

    final rusPoor = newGame(byIso('RUS'), seed: 2);
    rusPoor.cash = rusPoor.homePrice * 0.1;
    final rusPoorCash = rusPoor.cash;
    rusPoor.buyHome();
    expect(rusPoor.ownsHome, isFalse);
    expect(rusPoor.mortgageDebt, 0);
    expect(rusPoor.cash, rusPoorCash);
    expect(rusPoor.log.last.text, contains('PTI'));
  });

  test('бизнес: каталог видов — цена, чистая прибыль после OPEX, риск и навык', () {
    final g = newGame(byIso('USA'), seed: 2);
    g.cash = 100000;
    // 7 видов бизнеса в каталоге, у каждого своя цена, прибыль, риск и навык.
    expect(BusinessKind.values.length, 7);
    expect(Balance.businessPriceMonths.length, 7);
    expect(Balance.businessBaseMonthlyPct.length, 7);
    expect(Balance.businessMonthlySigmaPct.length, 7);

    // Вендинг: цена = priceMonths × оклад, база = baseMonthlyPct, навык — Дисциплина.
    final price = g.businessPriceOf(BusinessKind.vending);
    expect(price, closeTo(g.monthlyIncome * Balance.businessPriceMonths[BusinessKind.vending.index], 0.01));
    expect(g.businessBaseRatePct(BusinessKind.vending), closeTo(Balance.businessBaseMonthlyPct[BusinessKind.vending.index], 1e-9));
    final cash0 = g.cash;
    final exp0 = g.monthlyExpenses;
    g.buyBusiness(BusinessKind.vending);
    expect(g.businesses.length, 1);
    expect(g.businessValue, closeTo(price, 0.01));
    expect(g.cash, closeTo(cash0 - price, 0.01));
    expect(g.actionsLeft, Balance.actionsPerMonth - 1);
    final expRate0 = g.businessBaseRatePct(BusinessKind.vending) / 100 * g.cycleBusinessMult;
    expect(g.businessExpectedMonthly(g.businesses.single), closeTo(price * expRate0, 0.01));
    // Прибыль показывается после операционных расходов: расходы месяца не растут.
    expect(g.monthlyExpenses, closeTo(exp0, 0.01));
    expect(g.businessMonthlyIncome, closeTo(price * expRate0, 0.01));
    expect(g.passiveIncome, closeTo(price * expRate0 * (1 - g.passiveTaxRate), 0.01));

    // Навык бизнеса повышает ожидаемую прибыль.
    g.skills[Skill.discipline] = 5.0;
    final rate5 = Balance.businessBaseMonthlyPct[BusinessKind.vending.index] +
        Balance.businessSkillBonusPct[BusinessKind.vending.index] * 5;
    expect(g.businessBaseRatePct(BusinessKind.vending), closeTo(rate5, 1e-9));
    expect(g.businessMonthlyIncome, closeTo(price * rate5 / 100 * g.cycleBusinessMult, 0.01));

    // Месяц: фактическая прибыль в пределах диапазона min…max, счётчик месяцев растёт.
    advanceMonth(g);
    expect(g.lastBusinessIncome,
        inInclusiveRange(price * Balance.businessMinMonthlyPct[BusinessKind.vending.index] / 100 * g.cycleBusinessMult,
            price * Balance.businessMaxMonthlyPct[BusinessKind.vending.index] / 100 * g.cycleBusinessMult));
    expect(g.businesses.single.monthsOwned, 1);
    expect(g.lastBusinessExpected, closeTo(price * rate5 / 100 * g.cycleBusinessMult, 0.01));

    // Рискованные виды: выше потенциал и выше разброс (σ), чем у низкорисковых.
    expect(Balance.businessMonthlySigmaPct[BusinessKind.digital.index], greaterThan(Balance.businessMonthlySigmaPct[BusinessKind.vending.index]));
    expect(Balance.businessMaxMonthlyPct[BusinessKind.foodtruck.index], greaterThan(Balance.businessMaxMonthlyPct[BusinessKind.storage.index]));

    // В КНДР частный бизнес недоступен.
    final prk = newGame(byIso('PRK'), seed: 1)..cash = 100000;
    prk.buyBusiness(BusinessKind.vending);
    expect(prk.businesses, isEmpty);
  });
  test('кредит: одобрение, отказ при нагрузке, влияние связей и харизмы', () {
    final usd = byIso('USA');
    final g = newGame(usd, seed: 3);
    final small = g.evaluateLoan(g.monthlyIncome * 2);
    expect(small.approved, isTrue);
    expect(small.rate, closeTo(12.0, 0.01));
    expect(g.takeLoan(g.monthlyIncome * 2), isTrue);
    expect(g.bankLoan, closeTo(7800, 0.01));
    expect(g.actionsLeft, Balance.actionsPerMonth - 1, reason: 'кредит тратит 1 действие');

    final g2 = newGame(usd, seed: 3);
    g2.consumerDebt = g2.monthlyIncome * 6;
    final big = g2.evaluateLoan(g2.monthlyIncome * 6);
    expect(big.approved, isFalse);
    expect(big.reason, contains('отказал'));
    expect(g2.takeLoan(g2.monthlyIncome * 6), isFalse);
    expect(g2.bankLoan, 0);

    // Чем выше нагрузка, тем дороже кредит (при одинаковых навыках).
    final g3 = newGame(usd, seed: 3);
    final lowLoad = g3.evaluateLoan(g3.monthlyIncome * 2); // DTI 16,7% → без премии
    final midLoad = g3.evaluateLoan(g3.monthlyIncome * 4.0); // DTI 33,3% → +26,7%
    expect(lowLoad.approved && midLoad.approved, isTrue);
    expect(midLoad.rate, greaterThan(lowLoad.rate));
    expect(midLoad.rate, closeTo(12 * (1 + (4 / 12 - 0.2) * 2), 0.05));

    // Связи и харизма (десятичные 0…10) повышают лимит и снижают ставку.
    final g4 = newGame(usd, seed: 3);
    g4.consumerDebt = g4.monthlyIncome * 4.5;
    final declined = g4.evaluateLoan(g4.monthlyIncome * 2); // DTI 54,2%
    expect(declined.approved, isFalse);
    g4.skills[Skill.network] = 9.0;
    g4.skills[Skill.charisma] = 9.0;
    final approved = g4.evaluateLoan(g4.monthlyIncome * 2);
    expect(approved.approved, isTrue);
    expect(approved.maxDti, greaterThan(declined.maxDti));
    expect(approved.maxDti, closeTo(0.665, 0.001));
    expect(approved.rate, closeTo(12 * (1 + (54.1667 / 100 - 0.2) * 2) * 0.55, 0.05));

    final g5 = newGame(usd, seed: 3);
    final rateLowSkill = g5.evaluateLoan(g5.monthlyIncome * 0.5).rate;
    g5.skills[Skill.network] = 9.0;
    g5.skills[Skill.charisma] = 9.0;
    final rateHighSkill = g5.evaluateLoan(g5.monthlyIncome * 0.5).rate;
    expect(rateLowSkill, closeTo(12.0, 0.01));
    // −50% за навыки, но ставка не ниже 0.6 × базовой (граница 0.6×…2.5×).
    expect(rateHighSkill, closeTo(12.0 * 0.6, 0.01));
    expect(rateHighSkill, lessThan(rateLowSkill));
  });

  test('навыки: старт 0.0, цена studyPriceBase–Max × расходов за +1.0, шаг +0.5/+1.0, потолок 10.0', () {
    final g = newGame(byIso('USA'), seed: 1);
    for (final s in Skill.values) {
      expect(g.skills[s], 0.0, reason: s.name);
    }
    final expenses = g.monthlyExpenses;
    expect(g.studyPricePerPoint(Skill.charisma), closeTo(Balance.studyPriceBase * expenses, 0.001));
    expect(g.studyCostFor(Skill.charisma, 0.5), closeTo(0.5 * Balance.studyPriceBase * expenses, 0.001));
    expect(g.studyCostFor(Skill.charisma, 1.0), closeTo(Balance.studyPriceBase * expenses, 0.001));

    g.cash = 100000;
    final c0 = g.cash;
    expect(g.study(Skill.charisma, 0.5), isTrue);
    expect(g.skills[Skill.charisma], closeTo(0.5, 1e-9));
    expect(c0 - g.cash, closeTo(0.5 * Balance.studyPriceBase * expenses, 0.001));
    expect(g.actionsLeft, Balance.actionsPerMonth - 1);

    // Цена растёт с уровнем: studyPriceBase + studyPricePerLevel × 0.5.
    final priceAtHalf = Balance.studyPriceBase + Balance.studyPricePerLevel * 0.5;
    expect(g.studyPricePerPoint(Skill.charisma), closeTo(priceAtHalf * expenses, 0.001));
    final c1 = g.cash;
    expect(g.study(Skill.charisma, 1.0), isTrue);
    expect(g.skills[Skill.charisma], closeTo(1.5, 1e-9));
    expect(c1 - g.cash, closeTo(priceAtHalf * expenses, 0.001));
    expect(g.actionsLeft, Balance.actionsPerMonth - 2);

    // Потолок 10.0 и цена на максимуме studyPriceMax × расходов.
    g.actionsLeft = 2;
    g.skills[Skill.career] = 10.0;
    expect(g.studyPricePerPoint(Skill.career), closeTo(Balance.studyPriceMax * expenses, 0.001));
    expect(g.study(Skill.career, 0.5), isFalse);
    expect(g.skills[Skill.career], 10.0);

    // Излишек сверх потолка не оплачивается.
    g.actionsLeft = 2;
    g.skills[Skill.literacy] = 9.8;
    final partialCost = g.studyCostFor(Skill.literacy, 1.0);
    expect(partialCost, closeTo(0.2 * (Balance.studyPriceBase + Balance.studyPricePerLevel * 9.8) * expenses, 0.01));
    final c2 = g.cash;
    expect(g.study(Skill.literacy, 1.0), isTrue);
    expect(g.skills[Skill.literacy], 10.0);
    expect(c2 - g.cash, closeTo(partialCost, 0.01));
  });

  test('обучение карьере: +3% оклада сразу и окупаемость ≤ 5 мес в любой стране и для любого пола', () {
    final g = newGame(byIso('USA'), seed: 1);
    g.cash = 100000;
    final cost = g.studyCostFor(Skill.career, 1.0);
    final before = g.monthlyIncome;
    expect(g.study(Skill.career, 1.0), isTrue);
    expect(g.grossIncome, closeTo(5000 * 1.03, 0.01));
    expect(g.monthlyIncome, closeTo(3900 * 1.03, 0.01));
    expect((g.monthlyIncome - before) / before, closeTo(0.03, 1e-6));
    expect(cost / (g.monthlyIncome - before), inInclusiveRange(1.0, 5.0));

    for (final c in kCountries) {
      for (final gender in Gender.values) {
        final gg = newGame(c, gender: gender, seed: 1);
        gg.cash = 1e9;
        final price = gg.studyCostFor(Skill.career, 1.0);
        final incBefore = gg.monthlyIncome;
        expect(gg.study(Skill.career, 1.0), isTrue, reason: '${c.iso} ${gender.name}');
        final raise = gg.monthlyIncome - incBefore;
        expect(raise, greaterThan(0), reason: '${c.iso} ${gender.name}');
        final payback = price / raise;
        expect(payback, inInclusiveRange(1.0, 5.0), reason: '${c.iso} ${gender.name}: $payback мес');
      }
    }
  });

  test('пол и равенство в стране влияют на оклад, карьерный рост и переговоры', () {
    final che = byIso('CHE');
    final egy = byIso('EGY');
    final maleChe = newGame(che, gender: Gender.male, seed: 1);
    final femaleChe = newGame(che, gender: Gender.female, seed: 1);
    final maleEgy = newGame(egy, gender: Gender.male, seed: 1);
    final femaleEgy = newGame(egy, gender: Gender.female, seed: 1);

    expect(maleChe.monthlyIncome, closeTo(che.netIncome, 0.01));
    expect(femaleChe.monthlyIncome, lessThan(maleChe.monthlyIncome));
    expect(femaleEgy.monthlyIncome, lessThan(femaleChe.monthlyIncome));
    expect(femaleChe.genderIncomeFactor, greaterThan(femaleEgy.genderIncomeFactor));
    expect(femaleChe.genderCareerFactor, greaterThan(femaleEgy.genderCareerFactor));

    expect(maleEgy.negotiateThreshold, 6.0);
    expect(femaleEgy.negotiateThreshold, greaterThan(6.0));
    expect(femaleChe.negotiateThreshold, lessThan(femaleEgy.negotiateThreshold));

    // Годовой пересмотр (раз в 12 получок): у женщины в Египте прирост меньше.
    double runYearBump(GameState s) {
      s.month = 12;
      s.skills[Skill.career] = 10.0;
      s.boardPos = 5;
      final before = s.monthlyIncome;
      s.rollBoardDice(forced: 2);
      return s.monthlyIncome / before;
    }

    final growthMale = runYearBump(maleEgy);
    final growthFemale = runYearBump(femaleEgy);
    expect(growthMale, greaterThan(growthFemale));
  });

  test('благотворительность: 15% дохода, кулдаун 6 мес, +0.1 харизмы, 2 кубика на 3 хода', () {
    final g = newGame(byIso('USA'), seed: 5);
    final amount = g.monthlyIncome * Balance.charityShareIncome;
    expect(amount, closeTo(585, 0.01));
    expect(g.canDonate, isTrue);
    g.donate();
    expect(g.actionsLeft, Balance.actionsPerMonth - 1);
    expect(g.charityTurns, 3);
    expect(g.charityCooldownLeft, 6);
    expect(g.skills[Skill.charisma], closeTo(0.1, 1e-9));
    expect(g.cash, closeTo(g.c.startingCash - 585, 0.01));

    // Повторно в том же месяце нельзя (кулдаун 6 мес), действие не тратится.
    g.donate();
    expect(g.cash, closeTo(g.c.startingCash - 585, 0.01));
    expect(g.skills[Skill.charisma], closeTo(0.1, 1e-9));
    expect(g.actionsLeft, Balance.actionsPerMonth - 1);
    expect(g.logContains('раз в 6'), isTrue);

    // Через 6 месяцев — снова можно.
    g.lastCharityMonth = -6;
    expect(g.charityCooldownLeft, 0);
    expect(g.canDonate, isTrue);
    g.actionsLeft = 2;
    g.donate();
    expect(g.charityTurns, 3);
    expect(g.skills[Skill.charisma], closeTo(0.2, 1e-9));

    final res = g.rollBoardDice();
    expect(res, greaterThanOrEqualTo(2));
    expect(g.lastDicePair, isNotNull, reason: 'должно выпасть два кубика');
    expect(g.lastDice, g.lastDicePair![0] + g.lastDicePair![1]);
    expect(g.charityTurns, 2);

    // Инвариант: благотворительность не дешевле обучения по цене очка харизмы.
    for (final c in kCountries) {
      final gg = newGame(c, seed: 1);
      final charityPointCost = gg.monthlyIncome * Balance.charityShareIncome / Balance.charityCharisma;
      final studyPointCost = gg.studyPricePerPoint(Skill.charisma);
      expect(charityPointCost, greaterThan(studyPointCost), reason: c.iso);
    }
  });

  test('балл: веса в сумме 1.00, компоненты 0…1, шкала навыков 0…10, пол/штрафы', () {
    expect(Balance.scoreWeights.length, 6);
    expect(Balance.scoreWeights.reduce((a, b) => a + b), closeTo(1.0, 1e-9));
    final keys = ['freedom', 'capital', 'cushion', 'skills', 'time', 'decisions'];

    final g = newGame(byIso('USA'), seed: 1);
    final comps = g.scoreComponents;
    expect(comps.keys.toList(), keys);
    for (final k in keys) {
      expect(comps[k], inInclusiveRange(0.0, 1.0), reason: k);
    }
    var manual = 0.0;
    for (var i = 0; i < keys.length; i++) {
      manual += comps[keys[i]]! * Balance.scoreWeights[i];
    }
    expect(g.score, (manual * 100).round().clamp(0, 100));

    for (final s in Skill.values) {
      g.skills[s] = Balance.skillMax;
    }
    expect(g.scoreComponents['skills'], closeTo(1.0, 1e-9));

    g.bankrupt = true;
    g.freedom = false;
    expect(g.score, lessThanOrEqualTo(Balance.bankruptCap));
    g.bankrupt = false;
    g.freedom = true;
    expect(g.score, greaterThanOrEqualTo(Balance.freedomFloor));
    expect(g.score, inInclusiveRange(0, 100));
  });

  test('инфляция асимметрична: доход 0.7×ia с лагом 2 мес, расходы 1.0×ia, аренда 0.8×ia', () {
    // B-7: гипер-доля расходов действует только при ia >100% и спец-механиках —
    // EGY их не имеет, здесь проверяется базовое правило.
    final g = newGame(byIso('EGY'), seed: 1);
    final ia = g.c.inflation;
    final gross0 = g.grossIncome;
    final base0 = g.baseExpenses;
    final rent0 = g.rentMonthly;

    advanceMonth(g); // месяц 1
    expect(g.grossIncome, closeTo(gross0, 0.001), reason: 'лаг 2 месяца: доход ещё не индексирован');
    expect(g.baseExpenses, closeTo(base0 * math.pow(1 + ia / 100, 1 / 12), 0.01));
    expect(g.rentMonthly, closeTo(rent0 * math.pow(1 + ia * 0.8 / 100, 1 / 12), 0.01));

    advanceMonth(g); // месяц 2
    expect(g.grossIncome, closeTo(gross0, 0.001), reason: 'лаг 2 месяца: доход ещё не индексирован');
    expect(g.baseExpenses, closeTo(base0 * math.pow(1 + ia / 100, 2 / 12), 0.01));

    advanceMonth(g); // месяц 3 — доход индексируется на 0.7 × ia
    final grossGrowth = math.pow(1 + ia * 0.7 / 100, 1 / 12);
    expect(g.grossIncome, closeTo(gross0 * grossGrowth, 0.05));
    expect(g.baseExpenses / base0, greaterThan(g.grossIncome / gross0));
    expect(g.cpi, closeTo(math.pow(1 + ia / 100, 3 / 12), 0.001));
    expect(g.realNetWorth, closeTo(g.netWorth / g.cpi, 0.01));
  });

  test('FX и золото: курс (ia − 2%), в Венесуэле золото защищает (B-7), в Швейцарии дешевеет', () {
    final ven = newGame(byIso('VEN'), seed: 1);
    ven.gold = 1000;
    advanceMonth(ven);
    final fxVen = math.pow((1 + 2.52) / 1.02, 1 / 12).toDouble();
    expect(ven.fxIndex, closeTo(fxVen, 0.001));
    // B-7: при гиперинфляции (ia >100%) золото индексируется сильнее — ×fx².
    expect(ven.gold, closeTo(1000 * fxVen * fxVen, 0.5),
        reason: 'B-7: золото обгоняет индексацию расходов в гиперинфляции');
    expect(ven.cpi, greaterThan(1.1), reason: 'гиперинфляция обесценивает местную валюту');
    expect(ven.realNetWorth, closeTo(ven.netWorth / ven.cpi, 0.01));

    final che = newGame(byIso('CHE'), seed: 1);
    che.gold = 1000;
    advanceMonth(che);
    final fxChe = math.pow((1 + 0.002) / 1.02, 1 / 12).toDouble();
    expect(che.fxIndex, closeTo(fxChe, 0.0005));
    expect(che.gold, closeTo(1000 * fxChe, 0.5));
    expect(che.fxIndex, lessThan(1.0));
  });

  test('ликвидность: спреды акций/золота, комиссия вклада, каскад spend без отрицательного кэша', () {
    final stockKeep = 1 - Balance.saleSpreadStocksPct / 100;
    final depKeep = 1 - Balance.depositWithdrawPenaltyPct / 100;
    final goldKeep = 1 - Balance.saleSpreadGoldPct / 100;
    final g = newGame(byIso('USA'), seed: 1);
    g.cash = 0;
    g.stocks = 1000;
    g.sellStocks(1000);
    expect(g.stocks, closeTo(0, 1e-9));
    expect(g.cash, closeTo(1000 * stockKeep, 0.01));
    expect(g.actionsLeft, Balance.actionsPerMonth - 1);

    g.deposit = 1000;
    g.depositWithdraw(1000);
    expect(g.deposit, closeTo(0, 1e-9));
    expect(g.cash, closeTo(1000 * stockKeep + 1000 * depKeep, 0.01));

    g.actionsLeft = 2; // два действия уже потрачены выше — обновляем лимит для третьего теста
    g.gold = 1000;
    g.sellGold(1000);
    expect(g.gold, closeTo(0, 1e-9));
    expect(g.cash, closeTo(1000 * stockKeep + 1000 * depKeep + 1000 * goldKeep, 0.01));

    // Принудительная продажа акций со спредом при нехватке наличных.
    final g2 = newGame(byIso('USA'), seed: 1);
    g2.cash = 0;
    g2.stocks = 1000;
    g2.spend(500);
    expect(g2.cash, closeTo(0, 1e-9));
    expect(g2.consumerDebt, closeTo(0, 1e-9));
    expect(g2.stocks, closeTo(1000 - 500 / stockKeep, 0.01));

    // Остаток уходит в потреб. долг, наличные остаются 0 (никогда не < 0).
    g2.spend(10000);
    expect(g2.cash, closeTo(0, 1e-9));
    expect(g2.consumerDebt, closeTo(10000 - (1000 - 500 / stockKeep) * stockKeep, 0.05));

    // Принудительное снятие вклада с комиссией.
    final g3 = newGame(byIso('USA'), seed: 1);
    g3.cash = 0;
    g3.deposit = 1000;
    g3.spend(500);
    expect(g3.cash, closeTo(0, 1e-9));
    expect(g3.deposit, closeTo(1000 - 500 / depKeep, 0.01));
    expect(g3.consumerDebt, closeTo(0, 1e-9));
  });

  test('владение активами: вакансия и ремонт у аренды, владение у жилья', () {
    final g = newGame(byIso('USA'), seed: 1);
    g.cash = 400000;
    final expenses0 = g.monthlyExpenses;
    final rentalPriceExpected = g.rentalPrice;
    g.buyRental();
    expect(g.rentalValue, closeTo(rentalPriceExpected, 1));
    expect(g.rentalMonthlyIncome,
        closeTo(rentalPriceExpected * g.c.realEstateYield / 100 / 12 * (1 - Balance.rentalVacancyPct / 100), 0.1));
    expect(g.rentalOwnershipCostMonthly, closeTo(rentalPriceExpected * Balance.rentalRepairPct / 100 / 12, 0.01));
    expect(g.monthlyExpenses, closeTo(expenses0 + g.rentalOwnershipCostMonthly, 0.01));
    expect(g.passiveIncome, closeTo(g.rentalMonthlyIncome * (1 - g.passiveTaxRate), 0.01));
    expect(g.actionsLeft, Balance.actionsPerMonth - 1);

    final expBeforeBiz = g.monthlyExpenses;
    g.buyBusiness(BusinessKind.vending);
    expect(g.businesses.length, 1);
    expect(g.businessValue, closeTo(g.businessPriceOf(BusinessKind.vending), 0.01));
    expect(g.monthlyExpenses, closeTo(expBeforeBiz, 0.01), reason: 'бизнес: прибыль уже после операционных расходов');
  });

  test('стресс и выгорание: порог 70, доход −20% на 2 месяца, устойчивость смягчает', () {
    final g = newGame(byIso('USA'), seed: 1);
    g.stress = 69;
    advanceMonth(g); // +2.5 → 71.5 > 70 → выгорание
    expect(g.burnoutMonths, 2);
    expect(g.stress, closeTo(Balance.stressBurnoutRecovery, 1e-9));
    expect(g.grossIncome, closeTo(4000, 0.01));
    expect(g.monthlyIncome, closeTo(3120, 0.01));

    advanceMonth(g); // месяц 2: доход ещё урезан, счётчик 2 → 1
    expect(g.burnoutMonths, 1);
    expect(g.monthlyIncome, closeTo(3120, 0.01));

    advanceMonth(g); // месяц 3: доход проиндексирован, затем восстановление 1 → 0
    expect(g.burnoutMonths, 0);
    final restoredGross = 5000 * math.pow(1 + 2.9 * 0.7 / 100, 1 / 12);
    expect(g.grossIncome, closeTo(restoredGross, 0.5));
    expect(g.monthlyIncome, closeTo(restoredGross * 0.78, 0.5));
    expect(g.logContains('Восстановление после выгорания'), isTrue);

    // Устойчивость смягчает прирост стресса: ×(1 − 0.04 × навык, не более 60%).
    final g2 = newGame(byIso('USA'), seed: 1);
    g2.stress = 20;
    g2.addStress(10);
    expect(g2.stress, closeTo(30, 1e-9));
    g2.skills[Skill.resilience] = 5.0;
    g2.addStress(10);
    expect(g2.stress, closeTo(38, 1e-9));
    g2.skills[Skill.resilience] = 10.0;
    g2.addStress(10);
    expect(g2.stress, closeTo(44, 1e-9));
    g2.addStress(-5);
    expect(g2.stress, closeTo(39, 1e-9));

    // Месячный дрейф: 2.5 − 0.2 × Устойчивость.
    final g3 = newGame(byIso('USA'), seed: 1);
    g3.skills[Skill.resilience] = 10.0;
    advanceMonth(g3);
    expect(g3.stress, closeTo(20 + 0.5, 0.01));
  });

  test('банкротство: долг > 12× дохода или просрочка 2 месяца подряд', () {
    final prk = newGame(byIso('PRK'), seed: 3);
    prk.consumerDebt = prk.maxConsumerDebt * 2;
    expect(prk.study(Skill.literacy, 0.5), isTrue);
    expect(prk.bankrupt, isTrue);
    expect(prk.finished, isTrue);
    expect(prk.finishReason, 'bankrupt');

    // Просрочка: обязательные расходы вдвое больше дохода, активов нет.
    final g = newGame(byIso('USA'), seed: 3);
    g.cash = 0;
    g.baseExpenses = g.monthlyIncome * 2;
    g.rentMonthly = 0;
    advanceMonth(g);
    expect(g.overdueMonths, 1);
    expect(g.bankrupt, isFalse);
    expect(g.finished, isFalse);
    advanceMonth(g);
    expect(g.overdueMonths, 2);
    expect(g.bankrupt, isTrue);
    expect(g.finished, isTrue);
    expect(g.finishReason, 'bankrupt_overdue');
  });

  test('пассивный доход больше расходов = финансовая свобода после 3 стабильных месяцев (v1.0)', () {
    final g = newGame(byIso('RUS'), seed: 4);
    g.deposit = 2000000;
    expect(g.passiveIncome, greaterThan(g.monthlyExpenses));
    advanceMonth(g);
    expect(g.stableMonths, 1);
    expect(g.freedom, isFalse, reason: 'нужен 1-й стабильный месяц');
    advanceMonth(g);
    expect(g.stableMonths, 2);
    expect(g.freedom, isFalse, reason: 'нужен 2-й стабильный месяц');
    advanceMonth(g);
    expect(g.stableMonths, 3);
    expect(g.freedom, isTrue);
    expect(g.finished, isTrue);
    expect(g.freedomMonth, 3);
    expect(g.finishReason, 'freedom');
  });

  test('повышение / премия (v0.9, §4A): кулдаун 12 мес, проверка Карьеры против порога 4, +5% или бонус 0.2 оклада', () {
    final g = newGame(byIso('USA'), seed: 1);
    expect(buildEventDeck(g).any((e) => e.id == 'g_raise'), isTrue);
    g.lastRaiseMonth = 0;
    expect(buildEventDeck(g).any((e) => e.id == 'g_raise'), isFalse, reason: 'кулдаун 12 мес');
    g.month = 12;
    expect(buildEventDeck(g).any((e) => e.id == 'g_raise'), isTrue);

    // Формула проверки: 35% + 10 п.п. за уровень выше порога 4, 15…85%.
    final probe = newGame(byIso('USA'), seed: 1);
    expect(probe.skillChance(Skill.career, Balance.cardRaiseCareerThreshold), closeTo(0.15, 1e-9));
    probe.skills[Skill.career] = 4.0;
    expect(probe.skillChance(Skill.career, Balance.cardRaiseCareerThreshold), closeTo(0.35, 1e-9));
    probe.skills[Skill.career] = 9.5;
    expect(probe.skillChance(Skill.career, Balance.cardRaiseCareerThreshold), closeTo(0.85, 1e-9), reason: 'потолок 85%');

    GameState raiseWith({required bool wantRaised}) {
      for (var seed = 1; seed < 300; seed++) {
        final g2 = newGame(byIso('USA'), seed: seed);
        g2.month = 12;
        g2.skills[Skill.career] = 9.5;
        final before = g2.monthlyIncome;
        final ev = buildEventDeck(g2).firstWhere((e) => e.id == 'g_raise');
        ev.choices.first.apply(g2);
        final raised = g2.monthlyIncome > before + 0.01;
        if (raised == wantRaised) return g2;
      }
      throw StateError('seed not found');
    }

    final baseIncome = newGame(byIso('USA'), seed: 1).monthlyIncome;

    // Успех: оклад +5% навсегда, Карьера +0.1, кулдаун запущен, действие не потрачено.
    final ok = raiseWith(wantRaised: true);
    expect(ok.monthlyIncome, closeTo(baseIncome * 1.05, 0.05));
    expect(ok.skills[Skill.career], closeTo(9.6, 1e-9));
    expect(ok.lastRaiseMonth, 12);
    expect(ok.actionsLeft, Balance.actionsPerMonth, reason: 'выбор в событии не тратит действия');
    expect(ok.goodDecisions, 1);
    expect(ok.windfallMonth, closeTo(0, 0.01), reason: 'при успехе разового бонуса нет');

    // Провал: оклад не меняется, разовый бонус 0.2 месячного оклада после налогов.
    final fail = raiseWith(wantRaised: false);
    expect(fail.monthlyIncome, closeTo(baseIncome, 0.01));
    expect(fail.skills[Skill.career], closeTo(9.5, 1e-9));
    expect(fail.lastRaiseMonth, 12);
    expect(fail.windfallMonth, closeTo(baseIncome * Balance.cardRaiseFailBonusIncomeShare, 0.01));
    expect(fail.goodDecisions, 0);
  });

  test('все страны имеют корректные параметры, навыков 7, β = расходы/доход в (0, 1]', () {
    expect(kCountries.length, 12);
    expect(Skill.values.length, 7);
    expect(Skill.values.contains(Skill.charisma), isTrue);
    for (final c in kCountries) {
      final g = newGame(c, seed: 9);
      expect(c.netIncome, greaterThan(0), reason: c.iso);
      expect(c.essentialExpenses, greaterThan(0), reason: c.iso);
      expect(c.difficulty, inInclusiveRange(1, 10), reason: c.iso);
      expect(c.specials, isNotEmpty, reason: c.iso);
      expect(c.genderEquality, inInclusiveRange(0, 100), reason: c.iso);
      expect(c.taxRate, inInclusiveRange(0, 60), reason: c.iso);
      final beta = c.essentialExpenses / c.netIncome;
      expect(beta, greaterThan(0), reason: c.iso);
      expect(beta, lessThanOrEqualTo(1.0), reason: c.iso);
      for (final s in Skill.values) {
        expect(g.skills[s], 0.0, reason: '${c.iso} ${s.name}');
      }
      expect(g.actionsLeft, Balance.actionsPerMonth);
      expect(g.stress, Balance.stressStart);
      expect(g.monthlyIncome, closeTo(c.netIncome, 0.01), reason: c.iso);
      expect(g.monthlyExpenses, closeTo(c.essentialExpenses, 0.01), reason: c.iso);
    }
  });

  test('инварианты: balance.json — единый источник, реестр зависимостей на месте и валиден', () {
    final bal = jsonDecode(File('../data/balance.json').readAsStringSync()) as Map<String, dynamic>;
    final time = bal['time'] as Map<String, dynamic>;
    final skills = bal['skills'] as Map<String, dynamic>;
    final credit = bal['credit'] as Map<String, dynamic>;
    final assets = bal['assets'] as Map<String, dynamic>;
    final score = bal['score'] as Map<String, dynamic>;
    final weights = score['weights'] as Map<String, dynamic>;

    expect(time['actionsPerMonth'], Balance.actionsPerMonth);
    expect(time['monthsTarget'], Balance.monthsTarget);
    expect((skills['studyPriceBase'] as num).toDouble(), Balance.studyPriceBase);
    expect((skills['studyPriceMax'] as num).toDouble(), Balance.studyPriceMax);
    final business = bal['business'] as Map<String, dynamic>;
    expect([for (final v in business['priceMonths'] as List) (v as num).toDouble()], Balance.businessPriceMonths);
    expect([for (final v in business['baseMonthlyPct'] as List) (v as num).toDouble()], Balance.businessBaseMonthlyPct);
    expect([for (final v in business['skillIndex'] as List) (v as num).toInt()], Balance.businessSkillIndex);
    expect(Balance.businessPriceMonths.length, BusinessKind.values.length);
    expect((credit['maxPti'] as num).toDouble(), Balance.maxPti);
    expect((credit['bankruptcyOverdueMonths'] as num).toInt(), Balance.bankruptcyOverdueMonths);
    expect([for (final v in credit['loanTermOptionsMonths'] as List) (v as num).toInt()], Balance.loanTermOptionsMonths);
    expect((assets['charityShareIncome'] as num).toDouble(), Balance.charityShareIncome);
    final wSum = weights.values.fold<double>(0, (a, b) => a + (b as num).toDouble());
    expect(wSum, closeTo(Balance.scoreWeights.reduce((a, b) => a + b), 1e-9));
    expect(wSum, closeTo(1.0, 1e-9));

    final csv = File('../data/dependencies.csv').readAsStringSync().trim().split('\n');
    expect(csv.first.trim(), 'id,from,to,formula,lag,condition');
    final rows = csv.skip(1).where((l) => l.trim().isNotEmpty).toList();
    expect(rows.length, greaterThanOrEqualTo(20));
    final ids = <String>{};
    for (final line in rows) {
      final parts = line.split(',');
      expect(parts.length, greaterThanOrEqualTo(6), reason: line);
      ids.add(parts[0].trim());
      expect(parts[1].trim(), isNotEmpty, reason: line);
      expect(parts[2].trim(), isNotEmpty, reason: line);
      expect(parts[3].trim(), isNotEmpty, reason: line);
    }
    for (var i = 1; i <= 10; i++) {
      expect(ids, contains('D${i.toString().padLeft(2, '0')}'));
    }
  });
}

extension on GameState {
  bool logContains(String needle) => log.any((e) => e.text.contains(needle));
}
