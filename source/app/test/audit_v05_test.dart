import 'package:finrun/data/balance_data.dart';
import 'package:finrun/data/countries_data.dart';
import 'package:finrun/game/engine.dart';
import 'package:finrun/game/events.dart';
import 'package:finrun/main.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

Country byIso(String iso) => kCountries.firstWhere((c) => c.iso == iso);

void payday(GameState g) {
  g.boardPos = 5;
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
    final expected = income0 * Balance.cardOrderIncomeShare; // Инициативность/Связи 0 < 5 → 25% оклада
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
    expect(gd.cash, closeTo(cashD + 10000 * Balance.cardDividendEventShare, 0.01));
    expect(gd.windfallByKindMonth['dividends'], closeTo(10000 * Balance.cardDividendEventShare, 0.01));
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

  test('карточки v0.5: оффер, простой у арендодателя, пирамида, пересмотр полиса (проверки навыков v0.7)', () {
    // Оффер: безопасный вариант +10%; торг о +14% — проверка Связей против порога 4.5
    // (шанс 35% + 10 п.п. × (уровень − 4.5)): успех +14%, неудача +10% и стресс +2 сверху.
    final gLow = newGame(byIso('USA'), seed: 1);
    final incLow = gLow.monthlyIncome;
    final offerLow = eventById(gLow, 'g_job_offer');
    expect(offerLow.text, contains('+10%'));
    expect(offerLow.choices.length, 3);
    offerLow.choices.first.apply(gLow);
    expect(gLow.grossIncome, closeTo(incLow / 0.78 * 1.10, 1.0));
    expect(gLow.skills[Skill.career], closeTo(0.1, 1e-9));
    expect(gLow.stress, closeTo(Balance.stressStart + 4, 0.01));

    // Торг: и успех, и неудача достижимы на разных seed; шанс на пороге 4.5 — 35%.
    final probe = newGame(byIso('USA'), seed: 1)..skills[Skill.network] = 4.5;
    expect(probe.skillChance(Skill.network, 4.5), closeTo(0.35, 1e-9));
    GameState? haggleWin, haggleLose;
    for (var seed = 1; seed <= 80 && (haggleWin == null || haggleLose == null); seed++) {
      final x = newGame(byIso('USA'), seed: seed)..skills[Skill.network] = 4.5;
      final gross0 = x.grossIncome;
      final stress0 = x.stress;
      final ev = eventById(x, 'g_job_offer');
      expect(ev.choices[1].label, contains('+14%'));
      ev.choices[1].apply(x);
      if ((x.grossIncome - gross0 * 1.14).abs() < 0.01) {
        expect(x.stress, closeTo(stress0 + 4, 0.01));
        expect(x.log.any((e) => e.text.contains('Проверка «Связи»') && e.text.contains('успех')), isTrue);
        haggleWin ??= x;
      } else {
        expect(x.grossIncome, closeTo(gross0 * 1.10, 0.01), reason: 'при неудаче остаётся +10%');
        expect(x.stress, closeTo(stress0 + 6, 0.01), reason: '+4 за переход и +2 за неудачный торг');
        expect(x.log.any((e) => e.text.contains('Проверка «Связи»') && e.text.contains('неудача')), isTrue);
        haggleLose ??= x;
      }
    }
    expect(haggleWin, isNotNull, reason: 'успешный торг достижим');
    expect(haggleLose, isNotNull, reason: 'неудачный торг достижим');

    // Простой у арендодателя: стоимость 0.5 месячной ренты, оплата наличными, вклад не трогается.
    final gl = newGame(byIso('USA'), seed: 1)..rentalValue = 200000;
    gl.cash = 20000;
    final vac = eventById(gl, 'g_rent_vacancy');
    expect(vac.title, contains('Арендатор съехал'));
    final cost = gl.rentalMonthlyIncome * 0.5;
    final cashL = gl.cash;
    vac.choices.firstWhere((ch) => ch.label.contains('наличными')).apply(gl);
    expect(gl.cash, closeTo(cashL - cost, 0.01));

    // Пирамида: проверка Финграмотности против порога 6.0; без навыка шанс 15% (нижний предел).
    // При неудаче теряется сумма вложения (навык выше порога смягчает ущерб на 5% за 1.0, max 25%).
    final gp = newGame(byIso('USA'), seed: 1)..cash = 10000;
    expect(gp.skillChance(Skill.literacy, Balance.pyramidRecognizeLiteracy), closeTo(0.15, 1e-9));
    final invest = gp.monthlyIncome * Balance.pyramidInvestIncomeShare;
    GameState? pyrLose;
    for (var seed = 1; seed <= 60 && pyrLose == null; seed++) {
      final x = newGame(byIso('USA'), seed: seed)..cash = 10000;
      final ev = eventById(x, 'g_pyramid');
      expect(ev.choices.first.label, contains('Вложить'));
      ev.choices.first.apply(x);
      if (x.cash < 10000 - 0.01) {
        expect(x.cash, closeTo(10000 - invest, 0.01));
        expect(x.badDecisions, 1);
        expect(x.log.any((e) => e.text.contains('Проверка «Финграмотность»') && e.text.contains('неудача')), isTrue);
        pyrLose = x;
      }
    }
    expect(pyrLose, isNotNull, reason: 'при Финграмотности 0 потеря достижима');

    // На пороге 6.0 шанс 35%; и успех (деньги целы, +0.2), и неудача достижимы.
    GameState? pyrWin62;
    for (var seed = 1; seed <= 80 && pyrWin62 == null; seed++) {
      final x = newGame(byIso('USA'), seed: seed)..cash = 10000;
      x.skills[Skill.literacy] = Balance.pyramidRecognizeLiteracy;
      expect(x.skillChance(Skill.literacy, Balance.pyramidRecognizeLiteracy), closeTo(0.35, 1e-9));
      eventById(x, 'g_pyramid').choices.first.apply(x);
      if (x.cash > 9999.99) {
        pyrWin62 = x;
        expect(x.skills[Skill.literacy], closeTo(Balance.pyramidRecognizeLiteracy + 0.2, 1e-6));
        expect(x.goodDecisions, 1);
      }
    }
    expect(pyrWin62, isNotNull, reason: 'при Финграмотности 6.0 распознавание достижимо');

    // Смягчение ущерба: Финграмотность 8.5 (выше порога на 2.5 → −12.5% ущерба).
    final gm = newGame(byIso('USA'), seed: 1);
    gm.skills[Skill.literacy] = 8.5;
    expect(gm.skillMitigation(Skill.literacy, Balance.pyramidRecognizeLiteracy), closeTo(0.125, 1e-9));
    expect(gm.mitigatedLoss(invest, Skill.literacy, Balance.pyramidRecognizeLiteracy), closeTo(invest * 0.875, 0.01));
    expect(gm.skillChance(Skill.literacy, Balance.pyramidRecognizeLiteracy), closeTo(0.60, 1e-9));

    // Без наличных варианта «Вложить» нет, но безопасный отказ остаётся.
    final gp3 = newGame(byIso('USA'), seed: 1)..cash = 0;
    final pyr3 = eventById(gp3, 'g_pyramid');
    expect(pyr3.choices.length, 1);
    expect(pyr3.choices.single.label, contains('Отказаться'));

    // Пересмотр полиса: спор — проверка Финграмотности против порога 4.5;
    // при провале полис исключается, при успехе сохраняется (+0.1); согласие — исключает всегда.
    // При Финграмотности 0 спор чаще проигрывается: полис исключается, badDecisions +1.
    var sawRevLose = false;
    for (var seed = 1; seed <= 30 && !sawRevLose; seed++) {
      final x = newGame(byIso('USA'), seed: seed, expanded: true)..cash = 50000;
      expect(x.toggleInsurance(InsuranceKind.health), isTrue);
      final rev = x.availableEvents().firstWhere((e) => e.id == 'x_policy_review');
      expect(rev.text, contains('Здоровье'));
      expect(rev.text, contains('шанс'));
      rev.choices.first.apply(x);
      if (!x.isInsured(InsuranceKind.health)) {
        sawRevLose = true;
        expect(x.badDecisions, 1);
        expect(x.log.any((e) => e.text.contains('Проверка «Финграмотность»') && e.text.contains('неудача')), isTrue);
      }
    }
    expect(sawRevLose, isTrue, reason: 'при Финграмотности 0 проигранный спор достижим');

    // На пороге 4.5 шанс 35%: успешный спор сохраняет полис и даёт +0.1 Финграмотности.
    GameState? revWin;
    for (var seed = 1; seed <= 80 && revWin == null; seed++) {
      final x = newGame(byIso('USA'), seed: seed, expanded: true)..cash = 50000;
      x.skills[Skill.literacy] = Balance.scamThreshold;
      expect(x.toggleInsurance(InsuranceKind.health), isTrue);
      final rev = x.availableEvents().firstWhere((e) => e.id == 'x_policy_review');
      rev.choices.first.apply(x);
      if (x.isInsured(InsuranceKind.health)) {
        revWin = x;
        expect(x.skills[Skill.literacy], closeTo(Balance.scamThreshold + 0.1, 1e-9));
        expect(x.goodDecisions, 1);
        expect(x.log.any((e) => e.text.contains('Проверка «Финграмотность»') && e.text.contains('успех')), isTrue);
      }
    }
    expect(revWin, isNotNull, reason: 'выигранный спор достижим на одном из seed');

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
    expect(gd.cash, closeTo(cash0 + 10000 * Balance.cardDividendEventShare, 0.01));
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
