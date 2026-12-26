import 'package:finrun/data/balance_data.dart';
import 'package:finrun/data/countries_data.dart';
import 'package:finrun/game/engine.dart';
import 'package:finrun/game/events.dart';
import 'package:finrun/main.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

Country byIso(String iso) => kCountries.firstWhere((c) => c.iso == iso);

void payday(GameState g) {
  g.boardPos = 8;
  g.rollBoardDice(forced: 2);
}

GameEvent eventById(GameState g, String id) => buildEventDeck(g).firstWhere((e) => e.id == id);

void main() {
  test('импульсивная покупка: оплата только явная — наличными или в рассрочку, без тихой продажи активов', () {
    // Наличных хватает: вариант «наличными», вклад не трогается.
    final g = newGame(byIso('USA'), seed: 1)..cash = 5000;
    g.deposit = 5000;
    final card = g.buildDoodadCard();
    final cost = 5000 - g.cash;
    expect(cost, 0, reason: 'до выбора наличные не меняются');
    expect(card.choices.first.label, contains('наличными'));
    expect(card.choices.any((ch) => ch.label.contains('рассрочку')), isFalse);
    final label = card.choices.first.label;
    // Извлекаем сумму из подписи «Купить сейчас наличными ($X)».
    final amount = double.parse(RegExp(r'\$([0-9 ]+)').firstMatch(label)!.group(1)!.replaceAll(' ', ''));
    card.choices.first.apply(g);
    expect(g.cash, closeTo(5000 - amount, 1.0), reason: 'сумма в подписи округлена, списано точно');
    expect(g.deposit, 5000, reason: 'вклад не тронут');
    expect(g.consumerDebt, 0);

    // Наличных нет: только рассрочка (+15%), активы не продаются.
    final g2 = newGame(byIso('USA'), seed: 1)..cash = 0;
    g2.deposit = 5000;
    final card2 = g2.buildDoodadCard();
    expect(card2.choices.first.label, contains('рассрочку'));
    expect(card2.choices.any((ch) => ch.label.contains('наличными')), isFalse);
    card2.choices.first.apply(g2);
    expect(g2.deposit, 5000, reason: 'активы не продаются автоматически');
    expect(g2.cash, 0);
    expect(g2.consumerDebt, greaterThan(0));
    expect(g2.badDecisions, 1);
    expect(g2.skills[Skill.discipline], 0.0, reason: '0 − 0.2 ограничено нулём');
  });

  test('разовые доходы: creditOneOff — после налогов, одна запись в журнал, отдельные строки отчёта', () {
    final g = newGame(byIso('CHE'), seed: 1);
    final cash0 = g.cash;
    final income0 = g.monthlyIncome;
    final ev = eventById(g, 'g_sidejob');
    ev.choices.first.apply(g);
    final expected = income0 * 0.15; // Инициативность 0 < 4.5
    expect(g.cash, closeTo(cash0 + expected, 0.01));
    expect(g.windfallMonth, closeTo(expected, 0.01));
    expect(g.windfallByKindMonth['work'], closeTo(expected, 0.01));
    expect(g.log.where((e) => e.text.contains('Разовый доход')).length, 1, reason: 'одна запись, без дублей');
    expect(g.monthlyIncome, income0, reason: 'разовый доход не меняет оклад');
    expect(g.passiveIncome, 0, reason: 'разовый доход не входит в пассив');

    // После получки — в отчёте месяца, счётчик месяца обнулён.
    payday(g);
    expect(g.lastWindfallIncome, closeTo(expected, 0.01));
    expect(g.lastWindfallByKind['work'], closeTo(expected, 0.01));
    expect(g.windfallMonth, 0);
    expect(g.lastCashAfterPayday, closeTo(g.cash, 0.01));

    // Дивиденды — отдельная категория; страховка — отдельная строка «страховые выплаты».
    final gd = newGame(byIso('USA'), seed: 1, expanded: true)..stocks = 10000;
    final cashD = gd.cash;
    eventById(gd, 'g_dividends').choices.single.apply(gd);
    expect(gd.cash, closeTo(cashD + 10000 * Balance.stockDividendPct / 100, 0.01));
    expect(gd.windfallByKindMonth['dividends'], closeTo(10000 * Balance.stockDividendPct / 100, 0.01));
    payday(gd);
    expect(gd.lastWindfallByKind['dividends'], greaterThan(0));

    final gi = newGame(byIso('USA'), seed: 1, expanded: true)..cash = 50000;
    expect(gi.toggleInsurance(InsuranceKind.health), isTrue);
    final gross = 5000.0;
    final covered = (gi.insuranceLimit < gross - gi.insuranceDeductible ? gi.insuranceLimit : gross - gi.insuranceDeductible);
    gi.insuranceLoss('ev@0.0', 'health', gross);
    expect(gi.insuranceCoveredMonth, closeTo(covered, 0.01));
    payday(gi);
    expect(gi.lastInsuranceCovered, closeTo(covered, 0.01));
    expect(gi.lastWindfallIncome, 0, reason: 'страховка не считается разовым доходом');
  });

  test('новые карточки: оффер, простой у арендодателя, пирамида, пересмотр полиса', () {
    // Оффер: Связи < 4.5 → +10%, Связи ≥ 4.5 → +14%; Карьера +0.1, стресс +4.
    final gLow = newGame(byIso('USA'), seed: 1);
    final incLow = gLow.monthlyIncome;
    final offerLow = eventById(gLow, 'g_job_offer');
    expect(offerLow.text, contains('+10%'));
    offerLow.choices.first.apply(gLow);
    expect(gLow.grossIncome, closeTo(incLow / 0.78 * 1.10, 1.0));
    expect(gLow.skills[Skill.career], closeTo(0.1, 1e-9));
    expect(gLow.stress, closeTo(Balance.stressStart + 4, 0.01));

    final gHigh = newGame(byIso('USA'), seed: 1)..skills[Skill.network] = 4.5;
    final offerHigh = eventById(gHigh, 'g_job_offer');
    expect(offerHigh.text, contains('+14%'));
    final grossBefore = gHigh.grossIncome;
    offerHigh.choices.first.apply(gHigh);
    expect(gHigh.grossIncome, closeTo(grossBefore * 1.14, 0.01));

    // Простой у арендодателя: стоимость 0.5 месячной ренты, оплата наличными, вклад не трогается.
    final gl = newGame(byIso('USA'), seed: 1)..rentalValue = 200000;
    gl.cash = 20000;
    final vac = eventById(gl, 'g_rent_vacancy');
    expect(vac.title, contains('Арендатор съехал'));
    final cost = gl.rentalMonthlyIncome * 0.5;
    final cashL = gl.cash;
    vac.choices.firstWhere((ch) => ch.label.contains('наличными')).apply(gl);
    expect(gl.cash, closeTo(cashL - cost, 0.01));

    // Пирамида: без грамотности деньги теряются; с Финграмотностью ≥ 6.0 — распознаём до вложения.
    final gp = newGame(byIso('USA'), seed: 1)..cash = 10000;
    final pyr = eventById(gp, 'g_pyramid');
    final invest = 10000 * 0.3 * 0 + gp.monthlyIncome * Balance.pyramidInvestIncomeShare;
    expect(pyr.choices.first.label, contains('Вложить'));
    pyr.choices.first.apply(gp);
    expect(gp.cash, closeTo(10000 - invest, 0.01));
    expect(gp.badDecisions, 1);

    final gp2 = newGame(byIso('USA'), seed: 1)..cash = 10000;
    gp2.skills[Skill.literacy] = Balance.pyramidRecognizeLiteracy;
    eventById(gp2, 'g_pyramid').choices.first.apply(gp2);
    expect(gp2.cash, 10000, reason: 'распознал пирамиду до вложения');
    expect(gp2.skills[Skill.literacy], closeTo(Balance.pyramidRecognizeLiteracy + 0.2, 1e-9));

    // Без наличных варианта «Вложить» нет.
    final gp3 = newGame(byIso('USA'), seed: 1)..cash = 0;
    final pyr3 = eventById(gp3, 'g_pyramid');
    expect(pyr3.choices.length, 1);
    expect(pyr3.choices.single.label, contains('Отказаться'));

    // Пересмотр полиса: спор с Финграмотностью ≥ 4.5 сохраняет полис, иначе исключает.
    final gi1 = newGame(byIso('USA'), seed: 1, expanded: true)..cash = 50000;
    expect(gi1.toggleInsurance(InsuranceKind.health), isTrue);
    final rev1 = gi1.availableEvents().firstWhere((e) => e.id == 'x_policy_review');
    expect(rev1.text, contains('Здоровье'));
    rev1.choices.first.apply(gi1);
    expect(gi1.isInsured(InsuranceKind.health), isFalse, reason: 'Финграмотность 0 — полис исключён');
    expect(gi1.badDecisions, 1);

    final gi2 = newGame(byIso('USA'), seed: 1, expanded: true)..cash = 50000;
    gi2.skills[Skill.literacy] = Balance.scamThreshold;
    expect(gi2.toggleInsurance(InsuranceKind.health), isTrue);
    final rev2 = gi2.availableEvents().firstWhere((e) => e.id == 'x_policy_review');
    rev2.choices.first.apply(gi2);
    expect(gi2.isInsured(InsuranceKind.health), isTrue, reason: 'спор выигран');
    expect(gi2.skills[Skill.literacy], closeTo(Balance.scamThreshold + 0.1, 1e-9));

    final gi3 = newGame(byIso('USA'), seed: 1, expanded: true)..cash = 50000;
    expect(gi3.toggleInsurance(InsuranceKind.life), isTrue);
    final rev3 = gi3.availableEvents().firstWhere((e) => e.id == 'x_policy_review');
    rev3.choices[1].apply(gi3);
    expect(gi3.isInsured(InsuranceKind.life), isFalse, reason: 'принял новые условия — полис исключён');
  });

  test('эксплойты закрыты: конвертация 1:1, спред один раз, потолок бонуса вклада, без повторов', () {
    // Конвертация вклада в золото — 1:1, без мгновенного бонуса.
    final g = newGame(byIso('RUS'), seed: 1)..deposit = 1000;
    g.gold = 0;
    final fx = eventById(g, 'ru_fx');
    fx.choices.first.apply(g);
    expect(g.deposit, closeTo(700, 0.01));
    expect(g.gold, closeTo(300, 0.01), reason: '30% вклада 1:1, без множителя 1.05 — нет гарантированной прибыли');

    // Продажа 30% на просадке: спред 5% применяется ровно один раз.
    final gs = newGame(byIso('USA'), seed: 1)..stocks = 10000;
    gs.cash = 1000;
    final drop = eventById(gs, 'g_stock_drop');
    drop.choices[1].apply(gs);
    final stocksAfter = gs.stocks;
    final dropPct = 1 - stocksAfter / 7000.0;
    expect(dropPct, inInclusiveRange(Balance.stockDropMinPct / 100 - 1e-9, Balance.stockDropMaxPct / 100 + 1e-9));
    final expectedProceeds = 10000 * 0.30 * (1 - dropPct) * (1 - Balance.saleSpreadStocksPct / 100);
    expect(gs.cash, closeTo(1000 + expectedProceeds, 0.05));

    // Потолок бонуса к ставке вклада: +2 п.п. не складываются бесконечно.
    final gr = newGame(byIso('RUS'), seed: 1)..depositBonus = Balance.depositBonusCapPct;
    eventById(gr, 'ru_rate').choices.single.apply(gr);
    expect(gr.depositBonus, closeTo(Balance.depositBonusCapPct, 1e-9));

    // Промо-ставка не выдаётся повторно, пока активна.
    final gp = newGame(byIso('USA'), seed: 1)..deposit = 10000;
    eventById(gp, 'g_deposit_promo').choices.first.apply(gp);
    expect(gp.availableEvents().any((e) => e.id == 'g_deposit_promo'), isFalse, reason: 'промо уже активно');

    // Сокращение оклада не выдаётся повторно, пока действует.
    final gc = newGame(byIso('USA'), seed: 1);
    eventById(gc, 'g_paycut').choices.first.apply(gc);
    expect(gc.availableEvents().any((e) => e.id == 'g_paycut'), isFalse, reason: 'сокращение уже активно');

    // Дивиденды не дублируются: ровно одна запись и одно начисление.
    final gd = newGame(byIso('USA'), seed: 1)..stocks = 10000;
    final cash0 = gd.cash;
    eventById(gd, 'g_dividends').choices.single.apply(gd);
    expect(gd.cash, closeTo(cash0 + 10000 * Balance.stockDividendPct / 100, 0.01));
    expect(gd.log.where((e) => e.text.contains('дивиденды')).length, 1);
  });

  test('гендерные поправки: нейтральный режим (genderAdjust=false) уравнивает старт и карьеру', () {
    for (final iso in ['EGY', 'CHE', 'USA']) {
      final c = byIso(iso);
      final m = newGame(c, seed: 1);
      final f = newGame(c, gender: Gender.female, seed: 1, genderAdjust: false);
      expect(f.genderIncomeFactor, 1.0, reason: iso);
      expect(f.genderCareerFactor, 1.0, reason: iso);
      expect(f.negotiateThreshold, Balance.negotiationBaseThreshold, reason: iso);
      expect(f.monthlyIncome, closeTo(m.monthlyIncome, 0.01), reason: iso);
      expect(f.monthlyExpenses, closeTo(m.monthlyExpenses, 0.01), reason: iso);
      expect(f.skills[Skill.career], 0.0);
      expect(f.log.first.text, contains('Нейтральный режим'), reason: iso);
      // В обычном режиме поправка сохраняется (для проверки, что настройка работает).
      final fAdj = newGame(c, gender: Gender.female, seed: 1);
      expect(fAdj.monthlyIncome, lessThanOrEqualTo(m.monthlyIncome), reason: iso);
    }
  });

  testWidgets('узкий экран 320×640 и шрифт ×1.2: главная → персонаж → доска → отчёт без переполнений', (tester) async {
    tester.view.physicalSize = const Size(640, 1280);
    tester.view.devicePixelRatio = 2.0;
    tester.platformDispatcher.textScaleFactorTestValue = 1.2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await tester.pumpWidget(const FinRunApp());
    await tester.pumpAndSettle();
    expect(find.text('ФИНБЕГ'), findsOneWidget);
    await tester.tap(find.text('ДАЛЕЕ →'));
    await tester.pumpAndSettle();
    expect(find.text('ВЫБОР ПЕРСОНАЖА'), findsOneWidget);

    await tester.ensureVisible(find.text('РАСШИРЕННЫЕ ФИНАНСЫ'));
    await tester.pump();
    await tester.tap(find.text('РАСШИРЕННЫЕ ФИНАНСЫ'));
    await tester.pump();
    await tester.tap(find.text('НАЧАТЬ ИГРУ'));
    await tester.pumpAndSettle();
    expect(find.text('ОТЧЁТ'), findsOneWidget);
    await tester.tap(find.text('ОТЧЁТ'));
    await tester.pumpAndSettle();
    expect(find.text('ФИНАНСОВЫЙ ОТЧЁТ'), findsOneWidget);
    // Прокручиваем отчёт до конца — ни одного переполнения.
    await tester.drag(find.byType(Scrollable).last, const Offset(0, -3000));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(Scrollable).last, const Offset(0, -3000));
    await tester.pumpAndSettle();
  });
}
