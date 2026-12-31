import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:finrun/data/balance_data.dart';
import 'package:finrun/data/countries_data.dart';
import 'package:finrun/game/engine.dart';
import 'package:flutter_test/flutter_test.dart';

Country byIso(String iso) => kCountries.firstWhere((c) => c.iso == iso);

/// Закрыть месяц: встать на 8 и бросить 2 → получка на 10 (без карточки клетки).
void payday(GameState g) {
  g.boardPos = 5;
  g.rollBoardDice(forced: 2);
}

void main() {
  test('режим: классика по умолчанию, expanded включает механики v3', () {
    final classic = newGame(byIso('USA'), seed: 1);
    expect(classic.expanded, isFalse);
    expect(classic.mode, 'classic');
    expect(classic.rulesetVersion, Balance.rulesetVersion);
    expect(classic.envelopes.values.every((v) => v == 0), isTrue);
    expect(classic.cardLimit, greaterThan(0));

    final g = newGame(byIso('USA'), seed: 1, expanded: true);
    expect(g.expanded, isTrue);
    expect(g.mode, 'expanded');
    expect(g.seed, 1);
    expect(g.creditRating, Balance.ratingStart);
    expect(g.cardLimit, closeTo(g.monthlyIncome * (Balance.cardLimitBaseShare + Balance.ratingStart / 100), 0.01));
    expect(g.insurancePremiumMonthly, 0);
    expect(g.financePlusDebt, 0);
    expect(g.reservedTotal, 0);

    // В классике получка не заполняет отчёт расширенного режима.
    final c2 = newGame(byIso('USA'), seed: 1);
    payday(c2);
    expect(c2.lastReportMonth, -1);
    expect(c2.lastIncome, 0);
    expect(c2.stableMonths, 1, reason: 'v1.0: стабильные месяцы считаются и в классике');
  });

  test('расширенный режим: получка, отчёт, автоправила на свободный остаток и рейтинг', () {
    final g = newGame(byIso('USA'), seed: 1, expanded: true);
    g.cash = 20000;
    g.autoReserve = true;
    g.autoInvest = true;
    g.skills[Skill.discipline] = 4.0;

    payday(g);
    expect(g.month, 1);
    expect(g.actionsLeft, Balance.actionsPerMonth);
    expect(g.lastReportMonth, 1);
    final salary = g.monthlyIncome;
    expect(g.lastSalary, closeTo(3900, 0.01));
    expect(salary, closeTo(3900, 0.01));
    expect(g.lastIncome, closeTo(3900, 0.01));
    expect(g.lastChargedCosts, closeTo(g.monthlyExpenses, 0.01));
    expect(g.lastInterest, 0);
    expect(g.lastUnpaid, 0);
    expect(g.lastDebtPaid, 0);

    // 10% оклада в подушку; до 5% во вклад, оставляя расходы месяца наличными.
    expect(g.envelopes[EnvelopeGoal.reserve], closeTo(390, 0.01));
    expect(g.deposit, closeTo(195, 0.01));
    expect(g.lastAutoTransfers, closeTo(585, 0.01));
    expect(g.cash, closeTo(20000 + 3900 - g.lastChargedCosts - 585, 0.05));
    expect(g.cash, greaterThan(g.monthlyExpenses), reason: 'на вклад уходит только свободный остаток');

    // Рейтинг: +1 базовый + floor(4/4) = +1; бонуса за подушку нет (390 < расходов).
    expect(g.creditRating, closeTo(57, 1e-9));
    expect(g.stableMonths, 1);
    expect(g.overdueMonths, 0);
    expect(g.arrearsMonthsTotal, 0);

    // Капитал = наличные + конверты + активы − долги (перевод в конверт его не меняет).
    expect(g.netWorth, closeTo(g.cash + g.reservedTotal + g.deposit, 0.01));

    // Второй месяц: подушка ещё меньше месячных расходов → снова +1 (база) +1 (дисциплина).
    payday(g);
    expect(g.creditRating, closeTo(57 + 1 + 1, 1e-9));
    expect(g.stableMonths, 2);

    // Копим подушку ≥ расходов: третий месяц даёт +1 базовый +1 дисциплина +2 за подушку.
    expect(g.stash(EnvelopeGoal.reserve, 4000), isTrue);
    payday(g);
    expect(g.creditRating, closeTo(59 + 1 + 1 + 2, 1e-9));
    expect(g.stableMonths, 3);
  });

  test('расширенный режим: неоплаченные счета не трогают конверты, рейтинг −8, 2 просрочки → банкротство', () {
    final g = newGame(byIso('USA'), seed: 1, expanded: true);
    g.cash = 1000;
    expect(g.stash(EnvelopeGoal.reserve, 1000), isTrue);
    expect(g.cash, 0);
    expect(g.actionsLeft, Balance.actionsPerMonth, reason: 'перевод в конверт не тратит действие');
    g.autoReserve = true;
    g.autoInvest = true;
    // Обнуляем доход: на счетах остаётся только конверт, который обычные траты не видят.
    g.grossIncome = 0;
    g.monthlyIncome = 0;
    g.baseExpenses = 600;
    g.rentMonthly = 0;

    payday(g);
    expect(g.month, 1);
    expect(g.cash, closeTo(0, 0.01));
    expect(g.unpaidBills, closeTo(g.lastChargedCosts, 0.01));
    expect(g.unpaidBills, greaterThan(600));
    expect(g.envelopes[EnvelopeGoal.reserve], closeTo(1000, 0.01), reason: 'конверт неприкосновенен');
    expect(g.overdueMonths, 1);
    expect(g.arrearsMonthsTotal, 1);
    expect(g.stableMonths, 0);
    expect(g.creditRating, closeTo(Balance.ratingStart - Balance.ratingMissPenalty, 1e-9));
    expect(g.lastAutoTransfers, 0, reason: 'при просрочке автоправила не срабатывают');
    expect(g.deposit, 0);
    expect(g.lastUnpaid, closeTo(g.unpaidBills, 0.01));
    expect(g.finished, isFalse);
    expect(g.netWorth, closeTo(1000 - g.unpaidBills, 0.01));

    // Второй месяц подряд без оплаты → банкротство (без порога «12 окладов»).
    payday(g);
    expect(g.overdueMonths, 2);
    expect(g.arrearsMonthsTotal, 2);
    expect(g.bankrupt, isTrue);
    expect(g.finished, isTrue);
    expect(g.finishReason, 'bankrupt_overdue');
    expect(g.envelopes[EnvelopeGoal.reserve], closeTo(1000, 0.01));
  });

  test('расширенный режим: карта — лимит от рейтинга, грейс 0%, затем 5% и 32% годовых', () {
    final g = newGame(byIso('USA'), seed: 1, expanded: true);
    expect(g.cardLimit, closeTo(3900 * 0.80, 0.01));
    final draw = g.cardDrawAmount;
    expect(draw, closeTo(3900 * Balance.cardDrawShare, 0.01));

    expect(g.borrowCard(draw), isTrue);
    expect(g.cash, closeTo(g.c.startingCash + draw, 0.01));
    expect(g.cardDebt, closeTo(draw, 0.01));
    expect(g.actionsLeft, Balance.actionsPerMonth - 1);
    expect(g.creditDebt, closeTo(draw, 0.01), reason: 'карта входит в DTI');
    expect(g.dtiNow, greaterThan(0));

    // Полное погашение до первой получки → грейс, 0% процентов.
    expect(g.repayExpandedDebts(), isTrue);
    expect(g.cardDebt, 0);
    expect(g.cash, closeTo(g.c.startingCash, 0.01));
    expect(g.actionsLeft, Balance.actionsPerMonth - 2);
    payday(g);
    expect(g.lastInterest, closeTo(0, 0.001));
    expect(g.overdueMonths, 0);

    // Снова занимаем и не гасим до получки: 5% минимум, затем 32% годовых на остаток.
    expect(g.borrowCard(draw), isTrue);
    payday(g);
    final interest = draw * (1 - Balance.cardMinPaymentShare) * Balance.cardAprPct / 100 / 12;
    expect(g.cardDebt, closeTo(draw * (1 - Balance.cardMinPaymentShare) + interest, 0.05));
    expect(g.lastInterest, closeTo(interest, 0.05));
    expect(g.overdueMonths, 0, reason: 'минимальный платёж прошёл — это не просрочка');

    // Лимит: сверх лимита нельзя, действие не тратится.
    final g2 = newGame(byIso('USA'), seed: 1, expanded: true);
    final limit = g2.cardLimit;
    expect(g2.borrowCard(limit + 1), isFalse);
    expect(g2.actionsLeft, Balance.actionsPerMonth);
    expect(g2.borrowCard(limit), isTrue);
    expect(g2.cardDebt, closeTo(limit, 0.01));
    expect(g2.borrowCard(1), isFalse);
    expect(g2.actionsLeft, Balance.actionsPerMonth - 1);
    // При неоплаченных счетах карта недоступна.
    g2.unpaidBills = 50;
    expect(g2.borrowCard(10), isFalse);
  });

  test('расширенный режим: МФО — до 25% оклада, один заём, 20%/мес, гасится на получке', () {
    final g = newGame(byIso('USA'), seed: 1, expanded: true);
    expect(g.mfiMax, closeTo(3900 * Balance.mfiMaxIncomeShare, 0.01));
    expect(g.mfiDrawAmount, closeTo(3900 * Balance.mfiDrawShare, 0.01));

    // Больше лимита — отказ, действие не тратится.
    expect(g.borrowMfi(g.mfiMax + 1), isFalse);
    expect(g.actionsLeft, Balance.actionsPerMonth);
    expect(g.borrowMfi(g.mfiMax), isTrue);
    expect(g.microLoan, closeTo(g.mfiMax, 0.01));
    expect(g.actionsLeft, Balance.actionsPerMonth - 1);

    payday(g);
    expect(g.microLoan, 0, reason: 'МФО гасится на ближайшей получке');
    expect(g.lastInterest, closeTo(g.mfiMax * Balance.mfiAprPct / 100 / 12, 0.05));
    expect(g.lastDebtPaid, closeTo(g.mfiMax * (1 + Balance.mfiAprPct / 100 / 12), 0.05));
    expect(g.overdueMonths, 0);

    // Не хватило наличных на погашение → остаток долга, просрочка и рейтинг −8.
    final g2 = newGame(byIso('USA'), seed: 1, expanded: true);
    expect(g2.borrowMfi(g2.mfiMax), isTrue); // 975 → на получке 1170
    g2.cash = 0;
    g2.baseExpenses = g2.monthlyIncome - g2.rentMonthly - 100; // на счета уходит почти весь оклад — МФО нечем гасить
    payday(g2);
    expect(g2.microLoan, greaterThan(0));
    expect(g2.overdueMonths, 1);
    expect(g2.creditRating, closeTo(Balance.ratingStart - Balance.ratingMissPenalty, 1e-9));
    expect(g2.unpaidBills, closeTo(0, 0.01), reason: 'счета оплачены из оклада');
    // Второй заём поверх действующего МФО не выдаётся.
    expect(g2.borrowMfi(10), isFalse);
    expect(g2.microLoan, greaterThan(0));
    expect(g2.log.last.text, contains('второй заём'));
  });

  test('расширенный режим: страховка — взнос 1%, франшиза 5%, лимит 1 оклад, случай один раз', () {
    final g = newGame(byIso('USA'), seed: 1, expanded: true);
    expect(g.insurancePremiumPerKind, closeTo(39, 1e-9));
    expect(g.insurancePremiumMonthly, 0);
    expect(g.insuranceDeductible, closeTo(195, 1e-9));
    expect(g.insuranceLimit, closeTo(3900, 1e-9));

    expect(g.toggleInsurance(InsuranceKind.health), isTrue);
    expect(g.cash, closeTo(g.c.startingCash - 39, 0.01), reason: 'первый взнос списан сразу');
    expect(g.insurancePremiumMonthly, closeTo(39, 0.01));
    expect(g.isInsured(InsuranceKind.health), isTrue);

    // Ущерб 3000: покрытие min(3900; 3000 − 195) = 2805, на игрока 195.
    final net = g.insuranceLoss('evt-1@0.0', 'health', 3000);
    expect(net, closeTo(195, 0.01));
    expect(g.cash, closeTo(g.c.startingCash - 39 - 195, 0.01));
    // Повторная обработка того же eventId ничего не списывает.
    expect(g.insuranceLoss('evt-1@0.0', 'health', 3000), 0);
    expect(g.cash, closeTo(g.c.startingCash - 39 - 195, 0.01));

    // Взнос начисляется на получке: расходы месяца + премия 39.
    payday(g);
    expect(g.lastChargedCosts - g.monthlyExpenses, closeTo(39, 0.01));
    expect(g.overdueMonths, 0);

    // Без полиса весь счёт: наличные → 0, нехватка → неоплаченные счета.
    final g2 = newGame(byIso('USA'), seed: 1, expanded: true);
    g2.cash = 100;
    final net2 = g2.insuranceLoss('evt-2@0.0', 'home', 500);
    expect(net2, closeTo(500, 0.01));
    expect(g2.cash, closeTo(0, 0.01));
    expect(g2.unpaidBills, closeTo(400, 0.01));

    // Полис «Жильё»: первый взнос требуется наличными.
    g2.cash = 20;
    expect(g2.toggleInsurance(InsuranceKind.home), isFalse);
    expect(g2.isInsured(InsuranceKind.home), isFalse);
    expect(g2.cash, closeTo(20, 0.01));
    g2.cash = 100;
    expect(g2.toggleInsurance(InsuranceKind.home), isTrue);
    expect(g2.cash, closeTo(61, 0.01));
    // Ущерб 500 с полисом: покрытие 500 − 195 = 305, на игрока 195 (61 из наличных + 134 в счета).
    final net3 = g2.insuranceLoss('evt-3@0.0', 'home', 500);
    expect(net3, closeTo(195, 0.01));
    expect(g2.cash, closeTo(0, 0.01));
    expect(g2.unpaidBills, closeTo(400 + 134, 0.01));

    // Выключение полиса бесплатно и действует на будущие месяцы.
    expect(g2.toggleInsurance(InsuranceKind.home), isTrue);
    expect(g2.isInsured(InsuranceKind.home), isFalse);
    expect(g2.cash, closeTo(0, 0.01));
  });

  test('расширенный режим: конверты и отпуск — стресс −30, счета и spend не видят конверт', () {
    final g = newGame(byIso('USA'), seed: 1, expanded: true);
    expect(g.restCost, closeTo(g.monthlyExpenses * Balance.restCostShare, 0.01));
    g.cash = 1500;
    expect(g.stash(EnvelopeGoal.vacation, 500), isTrue);
    expect(g.cash, closeTo(1000, 0.01));
    expect(g.envelopes[EnvelopeGoal.vacation], closeTo(500, 0.01));
    expect(g.stash(EnvelopeGoal.vacation, 5000), isFalse, reason: 'больше наличных не отложить');
    expect(g.reservedTotal, closeTo(500, 0.01));
    expect(g.netWorth, closeTo(1500, 0.01), reason: 'перевод в конверт не меняет капитал');
    expect(g.pillowMonths, closeTo(1000 / g.monthlyExpenses, 0.001), reason: 'отпускной конверт — не подушка');

    // spend не трогает конверт: при нехватке наличных остаток уходит в неоплаченные счета.
    g.spend(1200, reason: 'тест');
    expect(g.envelopes[EnvelopeGoal.vacation], closeTo(500, 0.01));
    expect(g.unpaidBills, closeTo(200, 0.01));
    expect(g.cash, closeTo(0, 0.01));
    g.cash = 1000;

    // Отпуск: стоимость = 20% расходов; 500 ₣ из отпускного конверта, остаток наличными, стресс −30, 1 действие.
    g.stress = 75;
    expect(g.rest(), isTrue);
    expect(g.envelopes[EnvelopeGoal.vacation], closeTo(0, 0.01));
    expect(g.cash, closeTo(1000, 0.01), reason: 'отпуск 500 ₣ полностью покрыт конвертом');
    expect(g.stress, closeTo(45, 0.01));
    expect(g.actionsLeft, Balance.actionsPerMonth - 1);

    // Без действий отпуск недоступен; при нехватке денег — тоже.
    g.actionsLeft = 0;
    g.stress = 75;
    expect(g.rest(), isFalse);
    expect(g.stress, 75);
    g.actionsLeft = 2;
    g.cash = 10;
    expect(g.rest(), isFalse);
    expect(g.stress, 75);

    // Конверт «Подушка» входит в подушку безопасности.
    final g2 = newGame(byIso('USA'), seed: 1, expanded: true);
    g2.cash = 0;
    g2.envelopes[EnvelopeGoal.reserve] = g2.monthlyExpenses;
    expect(g2.pillowMonths, closeTo(1.0, 1e-9));
  });

  test('расширенный режим: подписки 2% оклада, переключатель меняет будущие начисления', () {
    final g = newGame(byIso('USA'), seed: 1, expanded: true);
    g.setSubscription(true);
    expect(g.subscriptionMonthly, closeTo(78, 1e-9));
    payday(g);
    expect(g.lastChargedCosts - g.monthlyExpenses, closeTo(78, 0.01));
    g.setSubscription(false);
    expect(g.subscriptionMonthly, 0);
    payday(g);
    expect(g.lastChargedCosts - g.monthlyExpenses, closeTo(0, 0.01));
  });

  test('расширенный режим: свобода — пассив ≥ расходов и платежей и 3 стабильных месяца', () {
    final g = newGame(byIso('USA'), seed: 1, expanded: true);
    g.deposit = 5000000;
    g.setSubscription(true);
    // B-1: цель свободы — доля расходов по tier (USA — tier 1 → 0.6).
    final share = Balance.freedomTargetShareByTier[g.c.tier - 1];
    expect(g.freedomTarget, closeTo(g.monthlyExpenses * share + g.subscriptionMonthly, 0.01));
    g.cardDebt = 1000;
    expect(g.freedomTarget,
        closeTo(g.monthlyExpenses * share + g.subscriptionMonthly + g.cardInterestMonthly, 0.01));
    g.cardDebt = 0;

    payday(g);
    expect(g.stableMonths, 1);
    expect(g.finished, isFalse, reason: 'нужен 1-й стабильный месяц');
    payday(g);
    expect(g.stableMonths, 2);
    expect(g.finished, isFalse);
    payday(g);
    expect(g.stableMonths, 3);
    expect(g.freedom, isTrue);
    expect(g.finished, isTrue);
    expect(g.finishReason, 'freedom');

    // Просрочка сбрасывает серию стабильных месяцев.
    final g2 = newGame(byIso('USA'), seed: 1, expanded: true);
    g2.deposit = 5000000;
    g2.baseExpenses = 50000000; // счёт больше доходов и пассива → просрочка
    payday(g2);
    expect(g2.stableMonths, 0);
    expect(g2.overdueMonths, 1);
    expect(g2.finished, isFalse);
  });

  test('расширенный режим: рейтинг двигает ставку банка, DTI включает карту/МФО/счета', () {
    final classic = newGame(byIso('USA'), seed: 1);
    final exp = newGame(byIso('USA'), seed: 1, expanded: true);
    final offerClassic = classic.evaluateLoan(1000);
    final offerExp = exp.evaluateLoan(1000);
    expect(offerClassic.approved, isTrue);
    expect(offerExp.approved, isTrue);
    expect(offerExp.rate, closeTo(offerClassic.rate, 0.01), reason: 'рейтинг 55 → множитель 1.0');

    exp.creditRating = 100;
    final better = exp.evaluateLoan(1000);
    expect(better.rate, lessThan(offerClassic.rate));
    expect(better.rate, closeTo(offerClassic.rate * (1 + (55 - 100) / 200), 0.01));
    exp.creditRating = 0;
    final worse = exp.evaluateLoan(1000);
    expect(worse.rate, greaterThan(offerClassic.rate));

    final g = newGame(byIso('USA'), seed: 1, expanded: true);
    final dti0 = g.dtiNow;
    expect(g.borrowCard(585), isTrue);
    expect(g.dtiNow, greaterThan(dti0));
    g.unpaidBills = 100;
    expect(g.creditDebt, closeTo(685, 0.01));
    expect(g.totalDebt, closeTo(685, 0.01));
  });

  test('расширенный режим: страховые случаи в колоде только по доступности (жильё, авто, жизнь)', () {
    final classic = newGame(byIso('CHE'), seed: 1);
    final classicDeck = classic.availableEvents();
    expect(classicDeck.any((e) => e.id == 'x_home' || e.id == 'x_auto' || e.id == 'x_life'), isFalse);
    expect(classicDeck.firstWhere((e) => e.id == 'g_medical').choices.first.label, contains('Оплатить лечение наличными'));

    // CHE, expanded, арендатор без авто и полисов: доступны медицина, x_life и x_home
    // (затопить соседей может и арендатор), а x_auto нет — автомобиля нет.
    final g = newGame(byIso('CHE'), seed: 1, expanded: true);
    g.cash = 50000;
    final avail = g.availableEvents().map((e) => e.id).toSet();
    expect(avail.containsAll(['g_medical', 'x_life', 'x_home']), isTrue);
    expect(avail.contains('x_auto'), isFalse, reason: 'нет автомобиля');
    final tenantHome = g.availableEvents().firstWhere((e) => e.id == 'x_home');
    expect(tenantHome.text, contains('Затопили соседей'), reason: 'у арендатора свой текст протечки');

    // С автомобилем появляется x_auto; с полисом «Жильё» x_home остаётся доступным.
    final gIns = newGame(byIso('CHE'), seed: 1, expanded: true);
    gIns.cash = 50000;
    expect(gIns.toggleInsurance(InsuranceKind.home), isTrue);
    expect(gIns.availableEvents().any((e) => e.id == 'x_home'), isTrue);
    gIns.carValue = gIns.carPrice;
    expect(gIns.availableEvents().any((e) => e.id == 'x_auto'), isTrue);

    final deck = g.availableEvents();
    final medical = deck.firstWhere((e) => e.id == 'g_medical');
    expect(medical.text, contains('не активен'));
    expect(medical.choices.first.label, contains('Лечиться наличными'));

    // Без полиса «Оплатить счёт наличными» списывает весь ущерб (x_home доступен как владельцу жилья).
    final owner = newGame(byIso('CHE'), seed: 1, expanded: true);
    owner.cash = 50000;
    owner.ownsHome = true;
    final cashBefore = owner.cash;
    final home = owner.availableEvents().firstWhere((e) => e.id == 'x_home');
    final gross = owner.monthlyExpenses * 0.8;
    home.choices[0].apply(owner);
    expect(owner.cash, closeTo(cashBefore - gross, 0.01));
    // Повторное применение того же события (тот же eventId) не списывает второй раз.
    final afterOnce = owner.cash;
    home.choices[0].apply(owner);
    expect(owner.cash, closeTo(afterOnce, 0.01));

    // С полисом «Жильё»: списывается только франшиза (если ущерб выше неё).
    final g2 = newGame(byIso('CHE'), seed: 1, expanded: true);
    g2.cash = 50000;
    g2.ownsHome = true;
    final home2 = g2.availableEvents().firstWhere((e) => e.id == 'x_home');
    expect(g2.toggleInsurance(InsuranceKind.home), isTrue);
    final cash2 = g2.cash;
    final gross2 = g2.monthlyExpenses * 0.8;
    final covered = math.min(g2.insuranceLimit, math.max(0.0, gross2 - g2.insuranceDeductible));
    home2.choices[0].apply(g2);
    expect(covered, greaterThan(0));
    expect(g2.cash, closeTo(cash2 - (gross2 - covered), 0.01));
    // Страховой случай добавил стресс (с учётом устойчивости).
    expect(g2.stress, greaterThan(Balance.stressStart));

    // Классическое событие «Болезнь или травма» (не США) не использует страховку v3.
    final g3 = newGame(byIso('JPN'), seed: 1);
    g3.cash = 10000;
    final medClassic = g3.availableEvents().firstWhere((e) => e.id == 'g_medical');
    medClassic.choices[0].apply(g3);
    expect(g3.cash, closeTo(10000 - g3.baseExpenses * Balance.cardMedicalBillBaseShare, 0.01));
    expect(g3.unpaidBills, 0);
  });

  test('расширенный режим: все 12 стран доходят до финала; наличные и долги не уходят в минус', () {
    for (final c in kCountries) {
      final g = newGame(c, seed: 11, expanded: true);
      var guard = 0;
      while (!g.finished && guard < 8000) {
        guard++;
        if (g.boardCard != null) {
          g.resolveBoardCard(0);
        } else if (g.month >= g.monthsTarget) {
          g.finishVoluntary();
        } else {
          g.rollBoardDice();
        }
        expect(g.cash, greaterThanOrEqualTo(-1e-9), reason: '${c.iso}: cash < 0');
        expect(g.unpaidBills, greaterThanOrEqualTo(0), reason: c.iso);
        expect(g.cardDebt, greaterThanOrEqualTo(0), reason: c.iso);
        expect(g.microLoan, greaterThanOrEqualTo(0), reason: c.iso);
        expect(g.creditRating, inInclusiveRange(0, Balance.ratingMax), reason: c.iso);
        expect(g.stress, inInclusiveRange(0, Balance.stressMax), reason: c.iso);
      }
      expect(g.finished, isTrue, reason: '${c.iso} не завершилась');
      expect(g.month, lessThanOrEqualTo(g.monthsTarget), reason: c.iso);
      expect(g.log.isNotEmpty, isTrue);
    }
  });

  test('инварианты expansion: balance.json — единый источник, веса и лимиты согласованы', () {
    final bal = jsonDecode(File('../data/balance.json').readAsStringSync()) as Map<String, dynamic>;
    final exp = bal['expansion'] as Map<String, dynamic>;
    expect(Balance.rulesetVersion, exp['rulesetVersion']);
    expect(Balance.ratingStart, (exp['ratingStart'] as num).toDouble());
    expect(Balance.cardLimitBaseShare, (exp['cardLimitBaseShare'] as num).toDouble());
    expect(Balance.cardAprPct, (exp['cardAprPct'] as num).toDouble());
    expect(Balance.cardMinPaymentShare, (exp['cardMinPaymentShare'] as num).toDouble());
    expect(Balance.mfiAprPct, (exp['mfiAprPct'] as num).toDouble());
    expect(Balance.mfiMaxIncomeShare, (exp['mfiMaxIncomeShare'] as num).toDouble());
    expect(Balance.insurancePremiumPct, (exp['insurancePremiumPct'] as num).toDouble());
    expect(Balance.insuranceDeductibleShare, (exp['insuranceDeductibleShare'] as num).toDouble());
    expect(Balance.autoReserveShare, (exp['autoReserveShare'] as num).toDouble());
    expect(Balance.autoInvestShare, (exp['autoInvestShare'] as num).toDouble());
    expect(Balance.subscriptionPct, (exp['subscriptionPct'] as num).toDouble());
    expect(Balance.restCostShare, (exp['restCostShare'] as num).toDouble());
    expect(Balance.restStressRelief, (exp['restStressRelief'] as num).toDouble());
    expect(Balance.freedomStableMonths, exp['freedomStableMonths']);

    final csv = File('../data/dependencies.csv').readAsStringSync().trim().split('\n');
    final ids = csv.skip(1).where((l) => l.trim().isNotEmpty).map((l) => l.split(',').first.trim()).toSet();
    for (var i = 33; i <= 47; i++) {
      expect(ids, contains('D$i'), reason: 'в реестре нет ребра D$i');
    }
    for (final line in csv.skip(1).where((l) => l.trim().isNotEmpty)) {
      expect(line.split(',').length, 6, reason: 'ровно 6 полей: $line');
    }

    expect(Balance.cardLimitBaseShare + Balance.ratingStart / 100 * Balance.cardLimitRatingShare, closeTo(0.80, 1e-9));
    expect(Balance.mfiAprPct / 12, closeTo(20.0, 1e-9));
    expect(Balance.insurancePremiumPct, 1.0);
    expect(Balance.freedomStableMonths, 3);
    expect(Balance.rulesetVersion, 4);
    final g = newGame(byIso('USA'), seed: 1, expanded: true);
    // Стартовые условия стран не меняются флагом расширенного режима.
    final c = newGame(byIso('USA'), seed: 1);
    expect(g.cash, c.cash);
    expect(g.monthlyIncome, c.monthlyIncome);
    expect(g.monthlyExpenses, c.monthlyExpenses);
  });
}
