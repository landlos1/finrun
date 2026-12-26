import 'package:finrun/data/balance_data.dart';
import 'package:finrun/data/countries_data.dart';
import 'package:finrun/game/engine.dart';
import 'package:finrun/game/events.dart';
import 'package:finrun/main.dart';
import 'package:finrun/ui/game_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Country byIso(String iso) => kCountries.firstWhere((c) => c.iso == iso);

/// Закрыть месяц: 5 → 7 («Получка»).
void payday(GameState g) {
  g.boardPos = 5;
  g.rollBoardDice(forced: 2);
}

GameEvent eventById(GameState g, String id) => buildEventDeck(g).firstWhere((e) => e.id == id);

/// Богатое состояние для проверки весов §4: без наличных (открывает кредитную
/// карточку), с бизнесом, машиной, вкладом, золотом и навыками 5.0.
GameState v09Rich(Country c, {bool expanded = false, int seed = 5}) {
  final g = newGame(c, seed: seed, expanded: expanded);
  g.cash = 0;
  g.deposit = 10000;
  g.stocks = c.stockMarket ? 10000 : 0;
  g.gold = 5000;
  g.rentalValue = 20000;
  g.addBusiness(BusinessKind.repair, 12000);
  g.carValue = 12000;
  for (final s in Skill.values) {
    g.skills[s] = 5.0;
  }
  return g;
}

void main() {
  // ======================= ЭТАП 7: ПОЛЕ 28 КЛЕТОК =======================

  test('поле 28 клеток (§9): 8×8 по периметру, углы — получка, доли клеток и равномерность событий', () {
    expect(GameState.boardSize, 28);
    const t = GameState.tileTypes;
    expect(t.length, 28);
    final counts = <String, int>{};
    for (final x in t) {
      counts[x] = (counts[x] ?? 0) + 1;
    }
    expect(counts['payday'], 4);
    expect(counts['event'], 8);
    expect(counts['opportunity'], 4);
    expect(counts['doodad'], 4);
    expect(counts['market'], 4);
    expect(counts['rest'], 4);
    expect(counts.values.fold<int>(0, (a, b) => a + b), 28);

    // Углы сетки 8×8 (0, 7, 14, 21) — «Получка»; между ними ровно 7 шагов.
    expect([for (var i = 0; i < 28; i++) if (t[i] == 'payday') i], [0, 7, 14, 21]);

    // 8 событий из 28 клеток = 28.6% (цель «около 30%»).
    expect(counts['event']! / 28, closeTo(0.286, 0.001));

    // Каждый сегмент из 7 клеток между углами: 2 события + по одной сделке/трате/рынку/отдыху.
    for (var q = 0; q < 4; q++) {
      final seg = t.sublist(q * 7, q * 7 + 7);
      expect(seg.where((x) => x == 'event').length, 2, reason: 'сегмент $q');
      expect(seg.where((x) => x == 'opportunity').length, 1, reason: 'сегмент $q');
      expect(seg.where((x) => x == 'doodad').length, 1, reason: 'сегмент $q');
      expect(seg.where((x) => x == 'market').length, 1, reason: 'сегмент $q');
      expect(seg.where((x) => x == 'rest').length, 1, reason: 'сегмент $q');
      expect(seg.where((x) => x == 'payday').length, 1, reason: 'сегмент $q');
    }

    // Нет двух одинаковых клеток подряд (в том числе на стыке 27→0).
    for (var i = 0; i < 28; i++) {
      expect(t[i], isNot(t[(i + 1) % 28]), reason: 'соседние клетки $i и ${(i + 1) % 28}');
    }

    // События распределены равномерно: шаг между соседними событиями по кругу 2–5 клеток,
    // событий подряд нет.
    final evIdx = [for (var i = 0; i < 28; i++) if (t[i] == 'event') i];
    expect(evIdx.length, 8);
    for (var k = 0; k < evIdx.length; k++) {
      final gap = (evIdx[(k + 1) % evIdx.length] - evIdx[k] + 28) % 28;
      expect(gap, inInclusiveRange(2, 5), reason: 'шаг от события ${evIdx[k]} к следующему');
    }

    // Подписи клеток, включая новую «Отдых».
    expect(GameState.tileLabel('rest'), 'Отдых');
    expect(GameState.tileIcon('rest'), '☾');
  });

  test('движение по полю 28 клеток: получки на углах, переход через 7 и 21, карточка клетки назначения', () {
    final g = newGame(byIso('CHE'), seed: 1);
    expect(g.boardPos, 0);
    // 0 → 7: ровно одна получка (угол 7), карточки нет.
    g.rollBoardDice(forced: 7);
    expect(g.boardPos, 7);
    expect(g.month, 1);
    expect(g.boardCard, isNull);
    // 7 → 15 (шаг 8): проходит угол 14 → вторая получка, остановка на «Сделке» (15).
    g.rollBoardDice(forced: 8);
    expect(g.boardPos, 15);
    expect(g.month, 2);
    expect(GameState.tileTypes[15], 'opportunity');
    expect(g.boardCard, isNotNull);
    g.resolveBoardCard(1);
    expect(g.boardCard, isNull);
    // 0 → 28 ≡ 0: проходит все 4 получки и возвращается на старт.
    final g2 = newGame(byIso('CHE'), seed: 1);
    g2.rollBoardDice(forced: 2);
    if (g2.boardCard != null) g2.resolveBoardCard(1);
    g2.boardPos = 27;
    g2.rollBoardDice(forced: 1);
    expect(g2.boardPos, 0);
    expect(g2.month, 1, reason: 'переход 27 → 0 запускает получку на угле 0');
  });

  test('клетка «Отдых» (§9): карточка «Передышка» — стресс −10 и Устойчивость +0.1 или пропуск', () {
    final g = newGame(byIso('CHE'), seed: 1);
    g.boardPos = 5;
    g.rollBoardDice(forced: 1);
    expect(g.boardPos, 6);
    expect(GameState.tileTypes[g.boardPos], 'rest');
    final card = g.boardCard;
    expect(card, isNotNull);
    expect(card!.id, 'rest_pause');
    expect(card.title, 'Передышка');
    expect(card.choices.length, 2);
    final stress0 = g.stress;
    final res0 = g.skills[Skill.resilience]!;
    g.resolveBoardCard(0);
    expect(g.stress, closeTo(stress0 - 10, 0.01));
    expect(g.skills[Skill.resilience], closeTo(res0 + 0.1, 1e-9));
    expect(g.boardCard, isNull);

    // Пропуск — без изменений; стресс не уходит ниже нуля.
    final g2 = newGame(byIso('CHE'), seed: 1);
    g2.boardPos = 19;
    g2.rollBoardDice(forced: 1);
    expect(g2.boardPos, 20);
    expect(g2.boardCard!.id, 'rest_pause');
    final stress20 = g2.stress;
    final res20 = g2.skills[Skill.resilience]!;
    g2.resolveBoardCard(1);
    expect(g2.stress, stress20);
    expect(g2.skills[Skill.resilience], res20);
    expect(g2.boardCard, isNull);

    final g3 = newGame(byIso('CHE'), seed: 1)..stress = 4;
    g3.boardPos = 26;
    g3.rollBoardDice(forced: 1);
    expect(g3.boardPos, 27);
    expect(g3.boardCard!.id, 'rest_pause');
    g3.resolveBoardCard(0);
    expect(g3.stress, 0, reason: 'стресс ограничен снизу нулём');
  });

  // ======================= ЭТАП 8: 18 КАРТОЧЕК §4 =======================

  test('грант на обучение (§4A): −50% при ФГ/Карьере ≥ 3 (иначе −25%) на одно обучение', () {
    final g = newGame(byIso('CHE'), seed: 1)..cash = 50000;
    g.skills[Skill.literacy] = 2.5;
    var ev = eventById(g, 'g_grant');
    expect(ev.title, 'Грант на обучение');
    expect(ev.choices.first.label, contains('−25%'));
    ev.choices.first.apply(g);
    expect(g.studyDiscountPct, closeTo(Balance.cardGrantDiscountLowPct / 100, 1e-9));
    expect(g.availableEvents().any((e) => e.id == 'g_grant'), isFalse, reason: 'грант уже активен');

    // Обучение: стоимость × 0.75, скидка тратится один раз.
    final cost1 = g.studyPricePerPoint(Skill.literacy) * 0.5;
    final actions0 = g.actionsLeft;
    final cash0 = g.cash;
    expect(g.study(Skill.literacy, 0.5), isTrue);
    expect(g.cash, closeTo(cash0 - cost1 * 0.75, 0.01));
    expect(g.studyDiscountPct, 0);
    expect(g.actionsLeft, actions0 - 1);
    final cash1 = g.cash;
    final cost2 = g.studyPricePerPoint(Skill.literacy) * 0.5;
    expect(g.study(Skill.literacy, 0.5), isTrue);
    expect(g.cash, closeTo(cash1 - cost2, 0.01), reason: 'вторая учёба — по полной');
    expect(g.availableEvents().any((e) => e.id == 'g_grant'), isTrue, reason: 'после траты скидки грант снова доступен');

    // ФГ или Карьера ≥ 3 → −50%.
    final g2 = newGame(byIso('CHE'), seed: 1)..cash = 50000;
    g2.skills[Skill.career] = Balance.cardGrantSkillThreshold;
    ev = eventById(g2, 'g_grant');
    expect(ev.choices.first.label, contains('−50%'));
    ev.choices.first.apply(g2);
    expect(g2.studyDiscountPct, closeTo(Balance.cardGrantDiscountHighPct / 100, 1e-9));
  });

  test('скидка поставщика (§4A): −25% на один ремонт; навык ≥ 3 — гарантированно, иначе шанс', () {
    // Без бизнеса и машины карточки нет.
    final plain = newGame(byIso('CHE'), seed: 1);
    expect(plain.availableEvents().any((e) => e.id == 'g_supplier_discount'), isFalse);

    // Навык ≥ 3 — гарантированный вариант.
    final g = newGame(byIso('CHE'), seed: 1)..carValue = 12000;
    g.skills[Skill.discipline] = Balance.cardSupplierDiscountSkillThreshold;
    final ev = eventById(g, 'g_supplier_discount');
    expect(ev.title, 'Скидка поставщика / ремонт');
    expect(ev.choices.length, 2);
    expect(ev.choices.first.label, contains('навык ≥ 3'));
    ev.choices.first.apply(g);
    expect(g.repairDiscountPct, closeTo(Balance.cardRepairDiscountPct / 100, 1e-9));
    expect(g.goodDecisions, 1);
    expect(g.availableEvents().any((e) => e.id == 'g_supplier_discount'), isFalse, reason: 'пока скидка активна, повторно не предлагается');

    // Счёт за ремонт применяет скидку и тратит её один раз (g_breakdown: 0.2 базовых расходов).
    final gross = g.baseExpenses * Balance.cardBreakdownBillBaseShare;
    expect(g.repairBill(gross), closeTo(gross * (1 - Balance.cardRepairDiscountPct / 100), 1e-9));
    final gt = newGame(byIso('CHE'), seed: 1)..carValue = 12000;
    gt.cash = 50000;
    gt.skills[Skill.discipline] = Balance.cardSupplierDiscountSkillThreshold;
    eventById(gt, 'g_supplier_discount').choices.first.apply(gt);
    final repairCard = eventById(gt, 'g_breakdown');
    expect(repairCard.text, contains('Скидка поставщика'));
    final bill = gt.baseExpenses * Balance.cardBreakdownBillBaseShare * (1 - Balance.cardRepairDiscountPct / 100);
    final cashBefore = gt.cash;
    repairCard.choices.firstWhere((ch) => ch.label.contains('наличными')).apply(gt);
    expect(gt.cash, closeTo(cashBefore - bill, 0.05));
    expect(gt.repairDiscountPct, 0, reason: 'скидка израсходована');
    expect(gt.consumeRepairDiscount(), isFalse);

    // Навык < 3 — случайный шанс по формуле (уровень 0 против порога 3: 35 − 30 = 5% → минимум 15%).
    final gl = newGame(byIso('CHE'), seed: 1)..carValue = 12000;
    final evLow = eventById(gl, 'g_supplier_discount');
    final lowPct = (gl.skillChance(Skill.discipline, Balance.cardSupplierDiscountSkillThreshold) * 100).round();
    expect(lowPct, 15, reason: 'нижняя граница формулы проверки 15%');
    expect(evLow.choices.length, 2, reason: 'попросить скидку или отказаться');
    expect(evLow.choices.first.label, contains('шанс $lowPct%'));
    var got = 0, missed = 0;
    for (var seed = 1; seed < 80 && (got == 0 || missed == 0); seed++) {
      final p = newGame(byIso('CHE'), seed: seed)..carValue = 12000;
      final e = eventById(p, 'g_supplier_discount');
      e.choices.first.apply(p);
      if (p.repairDiscountPct > 0.01) {
        got++;
        expect(p.goodDecisions, 1);
      } else {
        missed++;
      }
    }
    expect(got, greaterThan(0), reason: 'шанс срабатывает');
    expect(missed, greaterThan(0), reason: 'шанс не гарантирован при навыке < 3');
  });

  test('поломка авто / оборудования (§4B): 0.2× базовых расходов, простой или ремонт своими силами при навыке ≥ 5', () {
    // Машина, навыки < 5: отложить ремонт → carBrokenMonths = 1, подработки заблокированы.
    final g = newGame(byIso('CHE'), seed: 1)..carValue = 12000;
    g.cash = 0;
    final ev = eventById(g, 'g_breakdown');
    expect(ev.title, 'Поломка автомобиля');
    expect(ev.text, contains('20% базовых расходов'));
    final stress0 = g.stress;
    final defer = ev.choices.firstWhere((ch) => ch.label.contains('Отложить ремонт'));
    defer.apply(g);
    expect(g.carBrokenMonths, Balance.cardBreakdownDowntimeMonths);
    expect(g.stress, closeTo(stress0 + 3, 0.01));
    expect(g.actionsLeft, Balance.actionsPerMonth);
    expect(g.runTaxi(), 0, reason: 'машина в ремонте');
    expect(g.actionsLeft, Balance.actionsPerMonth, reason: 'неудачная попытка не тратит действие');
    expect(g.log.any((e) => e.text.contains('Автомобиль в ремонте')), isTrue);
    payday(g);
    expect(g.carBrokenMonths, 0, reason: 'простой 1 мес. закончился на получке');
    expect(g.runTaxi(), greaterThan(0));

    // Навык ≥ 5: починить своими силами — без трат и простоя.
    final g2 = newGame(byIso('CHE'), seed: 1)..carValue = 12000;
    g2.skills[Skill.initiative] = Balance.cardBreakdownSkillThreshold;
    final ev2 = eventById(g2, 'g_breakdown');
    final cash2 = g2.cash;
    ev2.choices.firstWhere((ch) => ch.label.contains('своими силами')).apply(g2);
    expect(g2.carBrokenMonths, 0);
    expect(g2.cash, cash2);
    expect(g2.goodDecisions, 1);

    // Ремонт за наличные: ровно 0.2 × базовых расходов.
    final g3 = newGame(byIso('CHE'), seed: 1)..carValue = 12000;
    g3.cash = 50000;
    final ev3 = eventById(g3, 'g_breakdown');
    final bill = g3.baseExpenses * Balance.cardBreakdownBillBaseShare;
    ev3.choices.firstWhere((ch) => ch.label.contains('наличными')).apply(g3);
    expect(g3.cash, closeTo(50000 - bill, 0.01));
    expect(g3.carBrokenMonths, 0);

    // Только бизнес: отложить ремонт → прибыль бизнеса −50% на 1 мес.
    final g4 = newGame(byIso('CHE'), seed: 1);
    g4.addBusiness(BusinessKind.repair, 10000);
    final ev4 = eventById(g4, 'g_breakdown');
    expect(ev4.title, 'Поломка оборудования');
    ev4.choices.firstWhere((ch) => ch.label.contains('Отложить ремонт')).apply(g4);
    expect(g4.businesses.single.boostPct, closeTo(-Balance.cardBreakdownBusinessDropPct / 100, 1e-9));
    expect(g4.businesses.single.boostMonths, Balance.cardBreakdownDowntimeMonths);

    // Без машины и бизнеса карточки нет.
    expect(newGame(byIso('CHE'), seed: 1).availableEvents().any((e) => e.id == 'g_breakdown'), isFalse);
  });

  test('подработка на машине (§4C): такси 0.19× и курьер 0.17× оклада, 1 действие, Инициатива ≥ 5 → +20%', () {
    final g = newGame(byIso('USA'), seed: 1)..carValue = 12000;
    final inc = g.monthlyIncome;
    var ev = eventById(g, 'g_car_job');
    expect(ev.title, 'Подработка на машине');
    final base = Balance.carTaxiGrossIncomeShare - Balance.carTaxiCostsIncomeShare;
    final courier = Balance.carCourierGrossIncomeShare - Balance.carCourierCostsIncomeShare;
    expect(base, closeTo(0.19, 1e-9));
    expect(courier, closeTo(0.17, 1e-9));
    final cash0 = g.cash;
    final a0 = g.actionsLeft;
    ev.choices.firstWhere((ch) => ch.label.contains('такси')).apply(g);
    expect(g.actionsLeft, a0 - 1);
    expect(g.cash, closeTo(cash0 + inc * base, 0.01));
    expect(g.windfallMonth, closeTo(inc * base, 0.01));
    expect(g.passiveIncome, 0, reason: 'разовый доход не входит в пассив');
    final cash1 = g.cash;
    ev.choices.firstWhere((ch) => ch.label.contains('курьером')).apply(g);
    expect(g.actionsLeft, a0 - 2);
    expect(g.cash, closeTo(cash1 + inc * courier, 0.01));

    // Инициатива ≥ 5 → +20% к чистому.
    final g2 = newGame(byIso('USA'), seed: 1)..carValue = 12000;
    g2.skills[Skill.initiative] = Balance.carSidejobInitiativeThreshold;
    ev = eventById(g2, 'g_car_job');
    final cash20 = g2.cash;
    ev.choices.firstWhere((ch) => ch.label.contains('такси')).apply(g2);
    expect(g2.cash, closeTo(cash20 + g2.monthlyIncome * base * (1 + Balance.carSidejobInitiativeBonusShare), 0.01));

    // Без машины / без действия / в ремонте карточка недоступна.
    expect(newGame(byIso('USA'), seed: 1).availableEvents().any((e) => e.id == 'g_car_job'), isFalse);
    final noAct = newGame(byIso('USA'), seed: 1)..carValue = 12000;
    noAct.actionsLeft = 0;
    expect(noAct.availableEvents().any((e) => e.id == 'g_car_job'), isFalse);
    final broken = newGame(byIso('USA'), seed: 1)..carValue = 12000;
    broken.carBrokenMonths = 1;
    expect(broken.availableEvents().any((e) => e.id == 'g_car_job'), isFalse);
  });

  test('предложение вклада / сомнительная ставка (§4C): проверка лицензии при ФГ ≥ 4, рискнуть можно всегда', () {
    final gLow = newGame(byIso('CHE'), seed: 1)..deposit = 5000;
    gLow.cash = 1000;
    var ev = eventById(gLow, 'g_deposit_offer');
    expect(ev.title, 'Предложение вклада / сомнительная ставка');
    expect(ev.choices.length, 2, reason: 'ФГ 0 < 4: только рискнуть или отказаться');
    expect(ev.choices.any((ch) => ch.label.contains('Проверить лицензию')), isFalse);
    expect(ev.text, contains('35%'));

    // ФГ ≥ 4: безопасная проверка лицензии — потерь нет, ФГ +0.1.
    final gLit = newGame(byIso('CHE'), seed: 1)..deposit = 5000;
    gLit.cash = 1000;
    gLit.skills[Skill.literacy] = Balance.cardSuspiciousCheckThreshold;
    ev = eventById(gLit, 'g_deposit_offer');
    expect(ev.choices.length, 3);
    final cashL = gLit.cash;
    ev.choices.first.apply(gLit);
    expect(gLit.deposit, 5000);
    expect(gLit.cash, cashL);
    expect(gLit.skills[Skill.literacy], closeTo(Balance.cardSuspiciousCheckThreshold + 0.1, 1e-9));
    expect(gLit.goodDecisions, 1);

    int seedOffer({required bool hit}) {
      for (var seed = 1; seed < 400; seed++) {
        final p = newGame(byIso('CHE'), seed: seed)..deposit = 5000;
        p.cash = 1000;
        final e = eventById(p, 'g_deposit_offer');
        e.choices.firstWhere((ch) => ch.label.contains('Рискнуть')).apply(p);
        final lost = p.cash < 999.99;
        if (lost == hit) return seed;
      }
      throw StateError('seed not found');
    }

    // Риск сработал: −15% наличных и вклада, стресс +6.
    final gj = newGame(byIso('CHE'), seed: seedOffer(hit: true))..deposit = 5000;
    gj.cash = 1000;
    ev = eventById(gj, 'g_deposit_offer');
    final stressJ = gj.stress;
    ev.choices.firstWhere((ch) => ch.label.contains('Рискнуть')).apply(gj);
    expect(gj.cash, closeTo(850, 0.01));
    expect(gj.deposit, closeTo(4250, 0.01));
    expect(gj.stress, closeTo(stressJ + 6, 0.01));
    expect(gj.badDecisions, 1);

    // Риск не сработал: «банк» оказался настоящим — промо +2 п.п. на 3 мес.
    final gOk = newGame(byIso('CHE'), seed: seedOffer(hit: false))..deposit = 5000;
    gOk.cash = 1000;
    final baseRate = gOk.depositRateNow;
    ev = eventById(gOk, 'g_deposit_offer');
    ev.choices.firstWhere((ch) => ch.label.contains('Рискнуть')).apply(gOk);
    expect(gOk.cash, 1000);
    expect(gOk.deposit, 5000);
    expect(gOk.depositPromoBonus, closeTo(Balance.cardSuspiciousBonusShare * 100, 1e-9));
    expect(gOk.depositPromoMonths, Balance.depositPromoMonths);
    expect(gOk.depositRateNow, closeTo(baseRate + Balance.cardSuspiciousBonusShare * 100, 1e-9));
    expect(gOk.goodDecisions, 1);
  });

  test('вложить в бизнес или оставить резерв (§4C): 0.5× расходов, успех 40% / 60% при Инициативе ≥ 5, возврат ×2', () {
    expect(newGame(byIso('CHE'), seed: 1).availableEvents().any((e) => e.id == 'g_biz_invest'), isFalse);

    final g = newGame(byIso('CHE'), seed: 1);
    g.addBusiness(BusinessKind.repair, 10000);
    g.cash = 50000;
    var ev = eventById(g, 'g_biz_invest');
    expect(ev.title, 'Вложить в бизнес или оставить резерв');
    expect(ev.choices.length, 2);
    final invest = g.monthlyExpenses * Balance.cardBizInvestExpenseShare;
    final back = invest * Balance.cardBizInvestPaybackMult;

    // Отказ без риска: наличные, стресс и решения не меняются.
    final cashR = g.cash;
    final stressR = g.stress;
    ev.choices[1].apply(g);
    expect(g.cash, cashR);
    expect(g.stress, stressR);
    expect(g.windfallMonth, 0);

    int seedInvest({required double initiative, required bool success}) {
      for (var seed = 1; seed < 500; seed++) {
        final p = newGame(byIso('CHE'), seed: seed);
        p.addBusiness(BusinessKind.repair, 10000);
        p.cash = 50000;
        p.skills[Skill.initiative] = initiative;
        final e = eventById(p, 'g_biz_invest');
        e.choices.first.apply(p);
        final got = p.windfallMonth > 1;
        if (got == success) return seed;
      }
      throw StateError('seed not found');
    }

    // Успех при Инициативе 0 (шанс 40%): вложение списано, возврат ×2 после налогов.
    final gWin = newGame(byIso('CHE'), seed: seedInvest(initiative: 0, success: true));
    gWin.addBusiness(BusinessKind.repair, 10000);
    gWin.cash = 50000;
    ev = eventById(gWin, 'g_biz_invest');
    expect(ev.choices.first.label, contains('шанс 40%'));
    ev.choices.first.apply(gWin);
    expect(gWin.cash, closeTo(50000 - invest + back, 0.01));
    expect(gWin.windfallMonth, closeTo(back, 0.01));
    expect(gWin.goodDecisions, 1);

    // Провал: деньги списаны, дохода нет, стресс +6.
    final gLose = newGame(byIso('CHE'), seed: seedInvest(initiative: 0, success: false));
    gLose.addBusiness(BusinessKind.repair, 10000);
    gLose.cash = 50000;
    ev = eventById(gLose, 'g_biz_invest');
    final stressL = gLose.stress;
    ev.choices.first.apply(gLose);
    expect(gLose.cash, closeTo(50000 - invest, 0.01));
    expect(gLose.windfallMonth, 0);
    expect(gLose.stress, closeTo(stressL + 6, 0.01));
    expect(gLose.badDecisions, 1);

    // Инициатива ≥ 5: шанс 60% (оба исхода достижимы на разных сидах).
    final gSk = newGame(byIso('CHE'), seed: 1);
    gSk.addBusiness(BusinessKind.repair, 10000);
    gSk.cash = 50000;
    gSk.skills[Skill.initiative] = Balance.cardBizInvestSkillThreshold;
    ev = eventById(gSk, 'g_biz_invest');
    expect(ev.choices.first.label, contains('шанс 60%'));
    expect(seedInvest(initiative: Balance.cardBizInvestSkillThreshold, success: true), greaterThan(0));
    expect(seedInvest(initiative: Balance.cardBizInvestSkillThreshold, success: false), greaterThan(0));

    // Наличных меньше вложения — остаётся только безопасный резерв.
    final gPoor = newGame(byIso('CHE'), seed: 1);
    gPoor.addBusiness(BusinessKind.repair, 10000);
    gPoor.cash = 0;
    expect(eventById(gPoor, 'g_biz_invest').choices.length, 1);
    expect(eventById(gPoor, 'g_biz_invest').choices.single.label, 'Оставить резерв');
  });

  test('продать актив или переждать (§4C): цена со спредом, сценарии только при ФГ ≥ 5', () {
    // Акции: продажа 30% со спредом 5% → на счёт; стресс +1.
    final g = newGame(byIso('USA'), seed: 1)..stocks = 10000;
    g.cash = 1000;
    g.skills[Skill.literacy] = Balance.cardAssetChoiceLiteracy;
    var ev = eventById(g, 'g_asset_choice');
    expect(ev.title, 'Продать актив или переждать');
    expect(ev.text, contains('Сценарии через месяц'));
    expect(ev.text, contains('не прогноз'));
    final cash0 = g.cash;
    final stress0 = g.stress;
    ev.choices.first.apply(g);
    final sold = 10000 * Balance.cardAssetChoiceSellShare;
    expect(g.stocks, closeTo(10000 - sold, 0.01));
    expect(g.cash, closeTo(cash0 + sold * (1 - Balance.saleSpreadStocksPct / 100), 0.01));
    expect(g.stress, closeTo(stress0 + 1, 0.01));

    // ФГ < 5: сценарии скрыты; «Переждать» ничего не меняет.
    final g2 = newGame(byIso('USA'), seed: 1)..gold = 5000;
    ev = eventById(g2, 'g_asset_choice');
    expect(ev.text, contains('покажет сценарные последствия'));
    expect(ev.text, isNot(contains('Сценарии через месяц')));
    final cash2 = g2.cash;
    ev.choices[1].apply(g2);
    expect(g2.gold, 5000);
    expect(g2.cash, cash2);

    // Золото: продажа 30% со спредом 3%.
    final g3 = newGame(byIso('USA'), seed: 1)..gold = 5000;
    ev = eventById(g3, 'g_asset_choice');
    final cash3 = g3.cash;
    ev.choices.first.apply(g3);
    expect(g3.gold, closeTo(5000 * (1 - Balance.cardAssetChoiceSellShare), 0.01));
    expect(g3.cash, closeTo(cash3 + 5000 * Balance.cardAssetChoiceSellShare * (1 - Balance.saleSpreadGoldPct / 100), 0.01));

    // Вклад: снятие 30% с комиссией 1%.
    final g4 = newGame(byIso('USA'), seed: 1)..deposit = 5000;
    ev = eventById(g4, 'g_asset_choice');
    final cash4 = g4.cash;
    ev.choices.first.apply(g4);
    expect(g4.deposit, closeTo(5000 * (1 - Balance.cardAssetChoiceSellShare), 0.01));
    expect(g4.cash, closeTo(cash4 + 5000 * Balance.cardAssetChoiceSellShare * (1 - Balance.depositWithdrawPenaltyPct / 100), 0.01));

    // Без акций, золота и вклада карточки нет.
    final plain = newGame(byIso('USA'), seed: 1);
    plain.gold = 0;
    expect(plain.availableEvents().any((e) => e.id == 'g_asset_choice'), isFalse);
  });

  test('кредит сейчас или отказаться (§4C): встроенный расчёт, переплата — при ФГ ≥ 4.5, дисциплина снижает стресс', () {
    final g = newGame(byIso('USA'), seed: 1)..cash = 500;
    g.actionsLeft = 2;
    var ev = eventById(g, 'g_credit_offer');
    expect(ev.title, 'Взять кредит сейчас или отказаться');
    expect(ev.text, contains('Встроенный расчёт'));
    expect(ev.text, contains('покажет полную переплату'));
    expect(ev.text, isNot(contains('Полная выплата')));
    final amount = g.monthlyIncome * Balance.cardCreditOfferIncomeShare;
    final offer = g.evaluateLoan(amount, termMonths: Balance.loanDefaultTermMonths);
    expect(offer.approved, isTrue);

    // Взятие: без траты действия, кредит выдан, при Дисциплине < 3 стресс +6 и риск просрочки выше.
    final cash0 = g.cash;
    final stress0 = g.stress;
    ev.choices.first.apply(g);
    expect(g.bankLoan, closeTo(amount, 0.01));
    expect(g.cash, closeTo(cash0 + amount, 0.01));
    expect(g.actionsLeft, 2, reason: 'событие не тратит действие');
    expect(g.stress, closeTo(stress0 + Balance.cardCreditOfferStress * 2, 0.01));
    expect(g.badDecisions, 1);
    expect(g.bankMonthsLeft, offer.termMonths);
    expect(g.bankRate, closeTo(offer.rate, 1e-9));

    // ФГ ≥ 4.5 показывает полную переплату; Дисциплина ≥ 3 → стресс +3 и хорошее решение.
    final g2 = newGame(byIso('USA'), seed: 1)..cash = 500;
    g2.skills[Skill.literacy] = Balance.cardCreditOfferLiteracy;
    g2.skills[Skill.discipline] = Balance.cardCreditOfferDisciplineRisk;
    ev = eventById(g2, 'g_credit_offer');
    expect(ev.text, contains('Полная выплата'));
    expect(ev.text, contains('переплата'));
    final stress20 = g2.stress;
    final offer2 = g2.evaluateLoan(g2.monthlyIncome, termMonths: Balance.loanDefaultTermMonths);
    expect(offer2.overpayment, greaterThan(0));
    ev.choices.first.apply(g2);
    expect(g2.stress, closeTo(stress20 + Balance.cardCreditOfferStress, 0.01));
    expect(g2.goodDecisions, 1);

    // Отказ — без изменений и без долга.
    final g3 = newGame(byIso('USA'), seed: 1)..cash = 500;
    ev = eventById(g3, 'g_credit_offer');
    ev.choices[1].apply(g3);
    expect(g3.bankLoan, 0);
    expect(g3.cash, 500);

    // Недоступно при действующем кредите, при достатке наличных и без банка (КНДР).
    final g4 = newGame(byIso('USA'), seed: 1)..cash = 500;
    g4.bankLoan = 100;
    expect(g4.availableEvents().any((e) => e.id == 'g_credit_offer'), isFalse);
    final g5 = newGame(byIso('USA'), seed: 1);
    g5.cash = g5.monthlyIncome * 2;
    expect(g5.availableEvents().any((e) => e.id == 'g_credit_offer'), isFalse);
    final g6 = newGame(byIso('PRK'), seed: 1)..cash = 0;
    expect(g6.availableEvents().any((e) => e.id == 'g_credit_offer'), isFalse);
  });

  test('веса карточек §4 (v0.9): ядро категорий набирает 100, ситуативные — меньше', () {
    const corePositive = ['g_raise', 'g_grant', 'g_dividends', 'g_deposit_promo', 'g_sidejob', 'g_supplier_discount'];
    const coreChoice = ['g_deposit_offer', 'g_friend', 'g_car_job', 'g_biz_invest', 'g_asset_choice', 'g_credit_offer'];
    for (final c in kCountries) {
      for (final expanded in [false, true]) {
        final g = v09Rich(c, expanded: expanded);
        final deck = g.availableEvents();
        double sum(Iterable<String> ids) => deck.where((e) => ids.contains(e.id)).fold(0.0, (a, e) => a + e.weight);
        final stockOk = c.stockMarket;
        expect(sum(corePositive), closeTo(stockOk ? 100 : 85, 1e-9), reason: '${c.iso}/$expanded позитивные §4A');
        final coreNeg = ['g_scam', c.iso == 'USA' ? 'us_medical' : 'g_medical', 'g_paycut', 'g_stock_drop', 'g_inflation', 'g_breakdown'];
        expect(sum(coreNeg), closeTo(stockOk ? 100 : 85, 1e-9), reason: '${c.iso}/$expanded негативные §4B');
        expect(sum(coreChoice), closeTo(g.bankAvailable ? 100 : 84, 1e-9), reason: '${c.iso}/$expanded выборы §4C');
        // Все ядровые карточки, доступные в стране, присутствуют в колоде.
        expect(deck.any((e) => e.id == 'g_raise'), isTrue);
        expect(deck.any((e) => e.id == 'g_friend'), isTrue);
        expect(deck.any((e) => e.id == 'g_breakdown'), isTrue);
        expect(deck.any((e) => e.id == 'g_supplier_discount'), isTrue);
        // Ситуативные карточки весят меньше ядровых.
        for (final e in deck) {
          if (corePositive.contains(e.id) || coreNeg.contains(e.id) || coreChoice.contains(e.id)) continue;
          expect(e.weight, lessThanOrEqualTo(10), reason: '${c.iso}: ситуативная ${e.id}');
        }
      }
    }
  });

  // ======================= UI: АНИМАЦИЯ ХОДА И ПРОПУСК =======================

  Future<dynamic> pumpGame(WidgetTester tester, {required bool skip}) async {
    tester.view.physicalSize = const Size(900, 2000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    // Сбрасываем прошлое дерево, чтобы экран игры создавался заново (новый GameState).
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    await tester.pumpWidget(MaterialApp(
      home: GameScreen(country: byIso('CHE'), skipAnimation: skip),
    ));
    await tester.pumpAndSettle();
    return tester.state(find.byType(GameScreen));
  }

  testWidgets('анимация хода (§9): бросок → шаг → пауза, кнопка «Пропустить», режим skipAnimation', (tester) async {
    // 1. Обычный режим: анимация идёт этапами, «ПРОПУСТИТЬ» завершает ход сразу.
    final st = await pumpGame(tester, skip: false);
    expect(find.text('БРОСИТЬ КУБИК'), findsOneWidget);
    expect(find.textContaining('ПРОПУСТИТЬ'), findsNothing);
    await tester.tap(find.text('БРОСИТЬ КУБИК'));
    await tester.pump();
    expect(find.text('БРОСАЕМ…'), findsWidgets);
    expect(find.textContaining('ПРОПУСТИТЬ'), findsOneWidget);
    expect(st.g.boardTurns, 0, reason: 'до конца броска ход не засчитан');
    // Через 450 мс кубик брошен, фишка пошла по клеткам (150 мс на шаг).
    await tester.pump(const Duration(milliseconds: 460));
    expect(find.text('ФИШКА ИДЁТ…'), findsWidgets);
    expect(find.text('БРОСАЕМ…'), findsNothing);
    expect(st.g.boardTurns, 1);
    expect(GameState.tileTypes[st.g.boardPos], isNotNull);
    // «Пропустить» мгновенно завершает движение и применяет клетку.
    await tester.tap(find.textContaining('ПРОПУСТИТЬ'));
    await tester.pump();
    expect(find.text('ФИШКА ИДЁТ…'), findsNothing);
    expect(find.text('БРОСАЕМ…'), findsNothing);
    expect(find.textContaining('ПРОПУСТИТЬ'), findsNothing);
    expect(st.g.boardTurns, 1);
    await tester.pump(const Duration(seconds: 3));

    // 2. Режим «ПРОПУСКАТЬ АНИМАЦИЮ ХОДА»: ход завершается сразу, без промежуточных надписей.
    final st2 = await pumpGame(tester, skip: true);
    expect(find.text('БРОСИТЬ КУБИК'), findsOneWidget);
    expect(st2.g.boardTurns, 0, reason: 'новая партия, состояние сброшено');
    await tester.tap(find.text('БРОСИТЬ КУБИК'));
    await tester.pump();
    expect(find.text('БРОСАЕМ…'), findsNothing);
    expect(find.text('ФИШКА ИДЁТ…'), findsNothing);
    expect(find.textContaining('ПРОПУСТИТЬ'), findsNothing);
    expect(st2.g.boardTurns, 1, reason: 'ход сразу завершён');
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('экран персонажа: тумблер «ПРОПУСКАТЬ АНИМАЦИЮ ХОДА» включает быстрый ход', (tester) async {
    tester.view.physicalSize = const Size(900, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const FinRunApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text('ДАЛЕЕ →'));
    await tester.pumpAndSettle();

    final skipToggle = find.text('ПРОПУСКАТЬ АНИМАЦИЮ ХОДА');
    await tester.ensureVisible(skipToggle);
    await tester.pumpAndSettle();
    expect(skipToggle, findsOneWidget);
    await tester.tap(skipToggle);
    await tester.pump();

    final startBtn = find.text('НАЧАТЬ ИГРУ');
    await tester.ensureVisible(startBtn);
    await tester.pumpAndSettle();
    await tester.tap(startBtn);
    await tester.pumpAndSettle();

    final dynamic st = tester.state(find.byType(GameScreen));
    expect(st.widget.skipAnimation, isTrue, reason: 'тумблер передал skipAnimation в GameScreen');
    expect(find.text('БРОСИТЬ КУБИК'), findsOneWidget);
    await tester.tap(find.text('БРОСИТЬ КУБИК'), warnIfMissed: false);
    await tester.pump();
    expect(find.text('БРОСАЕМ…'), findsNothing);
    expect(find.text('ФИШКА ИДЁТ…'), findsNothing);
    expect(st.g.boardTurns, 1, reason: 'быстрый ход сработал');
    await tester.pump(const Duration(seconds: 3));
  });
}
