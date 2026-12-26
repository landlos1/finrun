import 'dart:convert';
import 'dart:io';

import 'package:finrun/data/balance_data.dart';
import 'package:finrun/data/countries_data.dart';
import 'package:finrun/game/engine.dart';
import 'package:finrun/game/events.dart';
import 'package:flutter_test/flutter_test.dart';

Country byIso(String iso) => kCountries.firstWhere((c) => c.iso == iso);

/// Закрыть месяц без карточки: 8 → 10 («Получка»).
void payday(GameState g) {
  g.boardPos = 8;
  g.rollBoardDice(forced: 2);
}

GameEvent eventById(GameState g, String id) => buildEventDeck(g).firstWhere((e) => e.id == id);

void main() {
  test('классика: счёт в событии оплачивается явно — наличными, с продажей активов или в рассрочку', () {
    final c = byIso('CHE');

    // а) наличных хватает: «наличными» + «рассрочка», без продажи активов.
    final g1 = newGame(c, seed: 1)..cash = 20000;
    var ev = eventById(g1, 'g_medical');
    final cost1 = g1.monthlyExpenses * 0.7;
    expect(ev.choices.any((ch) => ch.label.contains('наличными')), isTrue);
    expect(ev.choices.any((ch) => ch.label.contains('с продажей активов')), isFalse);
    expect(ev.choices.any((ch) => ch.label.contains('рассрочку')), isTrue);
    ev.choices[0].apply(g1);
    expect(g1.cash, closeTo(20000 - cost1, 0.01));
    expect(g1.consumerDebt, 0);
    expect(g1.deposit, 0);

    // б) наличных мало, вклад покрывает: явный вариант «с продажей активов»;
    //    рассрочка не трогает вклад (раньше spend() молча продавал активы).
    final g2 = newGame(c, seed: 1)..cash = 100;
    g2.deposit = 50000;
    ev = eventById(g2, 'g_medical');
    expect(ev.choices.any((ch) => ch.label.contains('наличными')), isFalse);
    expect(ev.choices.first.label, contains('с продажей активов'));
    expect(ev.choices.any((ch) => ch.label.contains('рассрочку')), isTrue);
    final cost2 = g2.monthlyExpenses * 0.7;
    ev.choices.firstWhere((ch) => ch.label.contains('рассрочку')).apply(g2);
    expect(g2.deposit, closeTo(50000, 0.01), reason: 'рассрочка не должна тихо продавать вклад');
    expect(g2.cash, closeTo(100, 0.01));
    expect(g2.consumerDebt, closeTo(cost2 * 1.15, 0.01));

    // в) выбираем явную продажу активов: вклад списывается с комиссией 1%, долга нет.
    final g3 = newGame(c, seed: 1)..cash = 100;
    g3.deposit = 50000;
    ev = eventById(g3, 'g_medical');
    final cost3 = g3.monthlyExpenses * 0.7;
    ev.choices.firstWhere((ch) => ch.label.contains('с продажей активов')).apply(g3);
    expect(g3.consumerDebt, 0);
    expect(g3.cash, closeTo(0, 0.02));
    final keep = 1 - Balance.depositWithdrawPenaltyPct / 100;
    expect(g3.deposit, closeTo(50000 - (cost3 - 100) / keep, 0.05));

    // г) нет ни наличных, ни ликвидных активов: рассрочка и (в стране с банком) кредит банка.
    final g4 = newGame(c, seed: 1)..cash = 0;
    ev = eventById(g4, 'g_medical');
    expect(ev.choices.any((ch) => ch.label.contains('рассрочку')), isTrue);
    final loanChoice = ev.choices.where((ch) => ch.label.contains('кредит банка')).toList();
    expect(loanChoice.length, 1, reason: 'в Швейцарии банк одобряет небольшой кредит на счёт');
    expect(loanChoice.single.label, contains('мес.'));
    expect(loanChoice.single.hint, contains('платёж'));
    // Оплата кредитом банка: счёт оплачен, кредит оформлен, действие не потрачено.
    final cost4 = g4.monthlyExpenses * 0.7;
    final actions0 = g4.actionsLeft;
    loanChoice.single.apply(g4);
    expect(g4.bankLoan, closeTo(cost4, 0.01));
    expect(g4.cash, closeTo(0, 0.01));
    expect(g4.actionsLeft, actions0, reason: 'оплата счёта в событии не тратит действие');
    expect(g4.log.any((e) => e.text.contains('Кредит в банке')), isTrue);

    // Без банка (КНДР) остаётся только рассрочка.
    final gPrk = newGame(byIso('PRK'), seed: 1)..cash = 0;
    final evPrk = eventById(gPrk, 'g_medical');
    expect(evPrk.choices.length, 1);
    expect(evPrk.choices.single.label, contains('рассрочку'));

    // д) необязательная покупка (курс) при нехватке наличных не предлагается.
    final g5 = newGame(c, seed: 1)..cash = 0;
    final course = eventById(g5, 'g_course');
    expect(course.choices.length, 1);
    expect(course.choices.single.label, 'Пропустить');

    // е) payFromAssets не трогает активы, если их не хватает.
    final g6 = newGame(c, seed: 1)..cash = 10;
    g6.deposit = 50;
    final liquid0 = g6.liquidAssets;
    expect(g6.payFromAssets(1000, reason: 'тест'), isFalse);
    expect(g6.cash, 10);
    expect(g6.deposit, 50);
    expect(g6.liquidAssets, closeTo(liquid0, 1e-9));

    // ж) обязательный платёж spend() по-прежнему каскадирует (это не событие).
    final g7 = newGame(c, seed: 1)..cash = 100;
    g7.deposit = 1000;
    g7.spend(500, reason: 'обязательный платёж');
    expect(g7.cash, 0);
    expect(g7.deposit, lessThan(1000));
  });

  test('условия доступности: события не занимают колоду без объекта, актива или навыка', () {
    Set<String> avail(GameState g) => g.availableEvents().map((e) => e.id).toSet();

    // USA expanded, старт (арендатор без авто, активов и навыков):
    // x_home доступен как жильцу, x_auto — нет; карточки активов скрыты.
    final g = newGame(byIso('USA'), seed: 1, expanded: true);
    var ids = avail(g);
    expect(ids.contains('x_auto'), isFalse);
    expect(ids.contains('x_home'), isTrue, reason: 'арендатор тоже может затопить соседей');
    expect(ids.contains('x_life'), isTrue);
    expect(ids.contains('g_dividends'), isFalse);
    expect(ids.contains('g_stock_drop'), isFalse);
    expect(ids.contains('g_rent_repair'), isFalse);
    expect(ids.contains('g_rent_vacancy'), isFalse);
    expect(ids.contains('g_business_contract'), isFalse);
    expect(ids.contains('g_business_breakdown'), isFalse);
    expect(ids.contains('g_deposit_promo'), isFalse);
    expect(ids.contains('g_deposit_fee'), isFalse);
    expect(ids.contains('g_rent_vacancy'), isFalse);
    expect(ids.contains('g_job_bonus'), isFalse, reason: 'Карьера 0.0 < 2.0');
    expect(ids.contains('x_policy_review'), isFalse, reason: 'нет активных полисов');

    // Роли по жилью: арендатор / собственник своего жилья / арендодатель.
    final tenant = newGame(byIso('USA'), seed: 1, expanded: true);
    expect(tenant.ownsHome, isFalse);
    expect(avail(tenant).contains('g_rent'), isTrue, reason: 'арендатору могут поднять аренду');
    expect(avail(tenant).contains('x_home'), isTrue);
    expect(avail(tenant).contains('g_rent_repair'), isFalse);
    expect(avail(tenant).contains('g_landlord_good'), isFalse);

    final owner = newGame(byIso('USA'), seed: 1, expanded: true)..ownsHome = true;
    owner.homeValue = 50000;
    expect(avail(owner).contains('g_rent'), isFalse, reason: 'собственник своего жилья не арендатор');
    expect(avail(owner).contains('x_home'), isTrue, reason: 'протечка в своём жилье');
    expect(avail(owner).contains('g_rent_repair'), isFalse);
    expect(avail(owner).contains('g_landlord_good'), isFalse);
    final ownerHome = owner.availableEvents().firstWhere((e) => e.id == 'x_home');
    expect(ownerHome.text, contains('Прорвало трубу'));

    final landlord = newGame(byIso('USA'), seed: 1, expanded: true)..rentalValue = 20000;
    expect(avail(landlord).contains('g_rent'), isTrue, reason: 'арендодатель сам снимает жильё');
    expect(avail(landlord).contains('g_rent_repair'), isTrue);
    expect(avail(landlord).contains('g_rent_vacancy'), isTrue);
    expect(avail(landlord).contains('g_landlord_good'), isTrue);
    final landlordRepair = landlord.availableEvents().firstWhere((e) => e.id == 'g_rent_repair');
    expect(landlordRepair.title, contains('арендной квартире'));
    expect(avail(tenant).contains('g_rent_repair'), isFalse);
    final tenantHome = tenant.availableEvents().firstWhere((e) => e.id == 'x_home');
    expect(tenantHome.text, contains('Затопили соседей'));

    // Авто: без него полис «Авто» недоступен и ДТП не выпадает.
    final g2 = newGame(byIso('USA'), seed: 1, expanded: true)..cash = 50000;
    expect(g2.toggleInsurance(InsuranceKind.auto), isFalse);
    expect(g2.log.last.text, contains('без автомобиля'));
    final worth0 = g2.netWorth;
    final exp0 = g2.monthlyExpenses;
    g2.buyCar();
    expect(g2.hasCar, isTrue);
    expect(g2.actionsLeft, Balance.actionsPerMonth - 1);
    expect(g2.netWorth, closeTo(worth0, 0.01), reason: 'наличные → авто, капитал не меняется');
    expect(g2.monthlyExpenses - exp0, closeTo(g2.carValue * Balance.carOwnershipCostPct / 100 / 12, 0.01));
    ids = avail(g2);
    expect(ids.contains('x_auto'), isTrue);
    expect(g2.toggleInsurance(InsuranceKind.auto), isTrue);
    expect(avail(g2).contains('x_policy_review'), isTrue, reason: 'есть активный полис');

    // Активы, недвижимость, бизнес и навыки открывают свои карточки.
    final g4 = newGame(byIso('USA'), seed: 1, expanded: true);
    g4.stocks = 5000;
    g4.deposit = 5000;
    g4.rentalValue = 20000;
    g4.addBusiness(BusinessKind.repair, 10000);
    g4.skills[Skill.career] = 2.0;
    ids = avail(g4);
    expect(
        ids.containsAll([
          'g_dividends',
          'g_stock_drop',
          'g_deposit_promo',
          'g_deposit_fee',
          'g_rent_repair',
          'g_rent_vacancy',
          'g_landlord_good',
          'g_business_contract',
          'g_business_breakdown',
          'g_job_bonus',
          'g_job_offer',
          'g_pyramid'
        ]),
        isTrue);

    // Классика тоже уважает доступность: без акций нет дивидендов и просадки.
    final c1 = newGame(byIso('USA'), seed: 1);
    expect(avail(c1).contains('g_stock_drop'), isFalse);
    c1.stocks = 5000;
    expect(avail(c1).contains('g_stock_drop'), isTrue);
    expect(avail(c1).contains('g_dividends'), isTrue);
    // Полис «Жильё» доступен и арендатору, и владельцу; x_home остаётся доступным.
    expect(c1.toggleInsurance(InsuranceKind.home), isFalse, reason: 'полисы только в expanded');
  });

  test('дубль медицины в США убран: us_medical вместо g_medical (классика и expanded)', () {
    for (final expanded in [false, true]) {
      final usa = newGame(byIso('USA'), seed: 1, expanded: expanded);
      final u = usa.availableEvents().map((e) => e.id).toSet();
      expect(u.contains('us_medical'), isTrue, reason: 'expanded=$expanded');
      expect(u.contains('g_medical'), isFalse, reason: 'expanded=$expanded');
      final che = newGame(byIso('CHE'), seed: 1, expanded: expanded);
      final ch = che.availableEvents().map((e) => e.id).toSet();
      expect(ch.contains('g_medical'), isTrue, reason: 'expanded=$expanded');
      expect(ch.contains('us_medical'), isFalse, reason: 'expanded=$expanded');
    }
  });

  test('мошенничество: безопасная проверка без потерь, рискованный вариант зависит от Финграмотности', () {
    // g_scam: безопасный вариант — без потерь, +0.1 Финграмотности.
    final g = newGame(byIso('CHE'), seed: 1)..cash = 1000;
    g.deposit = 1000;
    var ev = eventById(g, 'g_scam');
    ev.choices[0].apply(g);
    expect(g.cash, 1000);
    expect(g.deposit, 1000);
    expect(g.skills[Skill.literacy], closeTo(0.1, 1e-9));

    // Рискованный вариант при низкой грамотности: −15% наличных и вклада;
    // акции и золото не трогаются, долг не растёт.
    final g2 = newGame(byIso('CHE'), seed: 1)..cash = 1000;
    g2.deposit = 1000;
    g2.stocks = 5000;
    g2.gold = 2000;
    ev = eventById(g2, 'g_scam');
    final stress0 = g2.stress;
    ev.choices[1].apply(g2);
    expect(g2.cash, closeTo(850, 0.01), reason: '15% наличных = 150');
    expect(g2.deposit, closeTo(850, 0.01), reason: '15% вклада = 150');
    expect(g2.stocks, 5000, reason: 'акции не продаются');
    expect(g2.gold, 2000, reason: 'золото не продаётся');
    expect(g2.consumerDebt, 0);
    expect(g2.stress, closeTo(stress0 + 8, 0.01));
    expect(g2.badDecisions, 1);

    // Только вклад: списывается ровно 15% вклада напрямую (без комиссии за снятие).
    final g2b = newGame(byIso('CHE'), seed: 1)..cash = 0;
    g2b.deposit = 2000;
    ev = eventById(g2b, 'g_scam');
    ev.choices[1].apply(g2b);
    expect(g2b.cash, closeTo(0, 0.01));
    expect(g2b.deposit, closeTo(1700, 0.01));
    expect(g2b.consumerDebt, 0);

    // При достаточной грамотности: без потерь, +0.2.
    final g3 = newGame(byIso('CHE'), seed: 1)..cash = 1000;
    g3.deposit = 1000;
    g3.skills[Skill.literacy] = Balance.scamThreshold;
    ev = eventById(g3, 'g_scam');
    ev.choices[1].apply(g3);
    expect(g3.cash, 1000);
    expect(g3.deposit, 1000);
    expect(g3.skills[Skill.literacy], closeTo(Balance.scamThreshold + 0.2, 1e-9));

    // in_scam (Индия): безопасная проверка в приложении; рискованный провал — через spend.
    final ind = newGame(byIso('IND'), seed: 1)..cash = 1000;
    ev = eventById(ind, 'in_scam');
    expect(ev.choices.first.label, contains('приложении'));
    ev.choices.first.apply(ind);
    expect(ind.cash, 1000);
    expect(ind.skills[Skill.literacy], closeTo(0.1, 1e-9));

    final ind2 = newGame(byIso('IND'), seed: 1)..cash = 1000;
    ev = eventById(ind2, 'in_scam');
    ind2.skills[Skill.literacy] = Balance.scamHardThreshold;
    ev.choices.firstWhere((ch) => ch.label.contains('Разобраться самому')).apply(ind2);
    expect(ind2.cash, 1000, reason: 'при Финграмотности ≥ порога обман раскрыт');
    expect(ind2.skills[Skill.literacy], closeTo(Balance.scamHardThreshold + 0.2, 1e-9));

    final ind3 = newGame(byIso('IND'), seed: 1)..cash = 1000;
    ind3.stocks = 5000;
    ev = eventById(ind3, 'in_scam');
    ind3.skills[Skill.literacy] = 0;
    ev.choices.firstWhere((ch) => ch.label.contains('Разобраться самому')).apply(ind3);
    expect(ind3.cash, closeTo(850, 0.01));
    expect(ind3.stocks, 5000, reason: 'акции не трогаются');
    expect(ind3.badDecisions, 1);
  });

  test('друг: отказ без штрафа, возврат долга на получке зависит от Связей', () {
    // Отказ не штрафует Связи.
    final g = newGame(byIso('CHE'), seed: 1);
    final cashStart = g.cash;
    var ev = eventById(g, 'g_friend');
    final net0 = g.skills[Skill.network]!;
    ev.choices.firstWhere((ch) => ch.label.contains('Вежливо отказать')).apply(g);
    expect(g.skills[Skill.network], net0);
    expect(g.cash, cashStart);

    // Дали в долг при низких Связях: +0.1, но на получке деньги не возвращаются.
    final g2 = newGame(byIso('CHE'), seed: 1);
    final cash20 = g2.cash;
    ev = eventById(g2, 'g_friend');
    final sum = g2.monthlyIncome * Balance.friendLoanShare;
    ev.choices.firstWhere((ch) => ch.label.contains('Дать в долг')).apply(g2);
    expect(g2.cash, closeTo(cash20 - sum, 0.01));
    expect(g2.friendLoan, closeTo(sum, 0.01));
    expect(g2.skills[Skill.network], 0.0, reason: 'заём другу не повышает навык — нет бесплатной прокачки');
    payday(g2);
    expect(g2.friendLoan, 0);
    expect(g2.log.any((e) => e.text.contains('не смог вернуть долг')), isTrue);
    expect(g2.lastLoanReturns, 0, reason: 'невозвращённый долг не считается возвратом');

    // Связи 4.5: долг возвращается на ближайшей получке и попадает в «возвраты долгов», а не в доход.
    final g3 = newGame(byIso('CHE'), seed: 1);
    g3.skills[Skill.network] = Balance.friendReturnNetwork;
    final cashBefore = g3.cash;
    ev = eventById(g3, 'g_friend');
    ev.choices.firstWhere((ch) => ch.label.contains('Дать в долг')).apply(g3);
    expect(g3.skills[Skill.network], closeTo(Balance.friendReturnNetwork, 1e-9));
    expect(g3.cash, closeTo(cashBefore - sum, 0.01));
    payday(g3);
    expect(g3.friendLoan, 0);
    expect(g3.log.any((e) => e.text.contains('вернул долг')), isTrue);
    expect(g3.lastLoanReturns, closeTo(sum, 0.01), reason: 'возврат долга — отдельная строка отчёта');
    final passiveAndSalary = g3.lastIncome;
    expect(passiveAndSalary, lessThan(cashBefore)); // доход месяца — только оклад+пассив, без возврата долга
    expect(g3.lastWindfallIncome, 0, reason: 'возврат долга не входит в разовые доходы');

    // Сравнение с той же получкой без долга: вернувшаяся сумма действительно пришла.
    final g4 = newGame(byIso('CHE'), seed: 1);
    g4.skills[Skill.network] = 4.5;
    g4.cash = cashBefore - sum;
    payday(g4);
    expect(g3.cash, closeTo(g4.cash + sum, 0.05));

    // Наличных не хватает — варианта «Дать в долг» нет.
    final g5 = newGame(byIso('CHE'), seed: 1)..cash = 0;
    ev = eventById(g5, 'g_friend');
    expect(ev.choices.length, 1);
    expect(ev.choices.single.label, contains('Вежливо отказать'));
  });

  test('рост цен: «Пересмотреть бюджет» снижает постоянные расходы, «Жить как раньше» — повышает', () {
    final g = newGame(byIso('CHE'), seed: 1);
    final base0 = g.baseExpenses;
    var ev = eventById(g, 'g_inflation');
    final stress0 = g.stress;
    ev.choices[0].apply(g);
    expect(g.baseExpenses, closeTo(base0 * 0.97, 0.01));
    expect(g.stress, closeTo(stress0 + 4, 0.01));
    expect(g.skills[Skill.discipline], closeTo(0.1, 1e-9));

    final g2 = newGame(byIso('CHE'), seed: 1);
    final base20 = g2.baseExpenses;
    ev = eventById(g2, 'g_inflation');
    ev.choices[1].apply(g2);
    expect(g2.baseExpenses, closeTo(base20 * 1.04, 0.01));
  });

  test('КНДР «Рынок закрыли»: связи сохраняют сбережения, без связей — конкретный актив или ограничения', () {
    // Связи ≥ 4.5: договориться — золото целое, Связи −0.2.
    final g = newGame(byIso('PRK'), seed: 1);
    g.skills[Skill.network] = 4.5;
    g.gold = 1000;
    var ev = eventById(g, 'kp_market');
    expect(ev.choices.first.label, contains('через связи'));
    ev.choices.first.apply(g);
    expect(g.gold, 1000);
    expect(g.skills[Skill.network], closeTo(4.3, 1e-9));

    // Без связей и с золотом: «Отдать 30% золота/валюты».
    final g2 = newGame(byIso('PRK'), seed: 1);
    g2.gold = 1000;
    final cash20 = g2.cash;
    ev = eventById(g2, 'kp_market');
    expect(ev.choices.any((ch) => ch.label.contains('через связи')), isFalse);
    expect(ev.choices.single.label, contains('30% золота/валюты'));
    ev.choices.single.apply(g2);
    expect(g2.gold, closeTo(700, 0.01));
    expect(g2.cash, closeTo(cash20, 0.01));

    // Без связей и золота, но с наличными и вкладом: 15% наличных и вклада.
    final g3 = newGame(byIso('PRK'), seed: 1)..cash = 1000;
    g3.deposit = 1000;
    ev = eventById(g3, 'kp_market');
    expect(ev.choices.single.label, contains('15% наличных и вклада'));
    ev.choices.single.apply(g3);
    expect(g3.cash, closeTo(850, 0.01));
    expect(g3.deposit, closeTo(850, 0.01));

    // Без связей, золота, наличных и вклада: временные ограничения (стресс), а не пустой исход.
    final g4 = newGame(byIso('PRK'), seed: 1)..cash = 0;
    ev = eventById(g4, 'kp_market');
    expect(ev.choices.single.label, contains('Пережить проверки'));
    final st0 = g4.stress;
    ev.choices.single.apply(g4);
    expect(g4.stress, closeTo(st0 + 8, 0.01));
  });

  test('выбор событий: категории по весам, тяжёлые не выпадают дважды подряд, кулдаун', () {
    final g = newGame(byIso('USA'), seed: 7, expanded: true);
    g.cash = 50000;
    g.deposit = 8000;
    g.stocks = 8000;
    g.gold = 4000;
    g.rentalValue = 20000;
    g.addBusiness(BusinessKind.repair, 12000);
    g.ownsHome = true;
    g.homeValue = 50000;
    g.carValue = 12000;
    g.skills[Skill.career] = 5.0;
    g.skills[Skill.network] = 5.0;

    final counts = <EventTone, int>{};
    final history = <GameEvent>[];
    for (var i = 0; i < 900; i++) {
      final ev = g.drawEvent()!;
      counts[ev.tone] = (counts[ev.tone] ?? 0) + 1;
      history.add(ev);
    }
    final allowed = g.availableEvents().map((e) => e.id).toSet();
    expect(history.every((e) => allowed.contains(e.id)), isTrue);

    // Тяжёлые негативные события не идут два раза подряд.
    expect(history.where((e) => e.heavy).length, greaterThan(10));
    for (var i = 1; i < history.length; i++) {
      expect(history[i - 1].heavy && history[i].heavy, isFalse, reason: 'два тяжёлых события подряд на шагах ${i - 1}, $i');
    }

    // Веса категорий для tier 1: positive 0.36 / negative 0.30 / choice 0.34.
    final tierIdx = g.c.tier - 1;
    expect((counts[EventTone.positive] ?? 0) / history.length,
        inInclusiveRange(Balance.eventToneWeightPositive[tierIdx] - 0.09, Balance.eventToneWeightPositive[tierIdx] + 0.09));
    expect((counts[EventTone.negative] ?? 0) / history.length,
        inInclusiveRange(Balance.eventToneWeightNegative[tierIdx] - 0.09, Balance.eventToneWeightNegative[tierIdx] + 0.09));
    expect((counts[EventTone.choice] ?? 0) / history.length,
        inInclusiveRange(Balance.eventToneWeightChoice[tierIdx] - 0.09, Balance.eventToneWeightChoice[tierIdx] + 0.09));

    // Серия негативных: не больше events.negativeRunLimit подряд (проверяем limit+1).
    for (var i = Balance.eventNegativeRunLimit; i < history.length; i++) {
      final allNeg = List.generate(Balance.eventNegativeRunLimit + 1, (k) => history[i - k].tone == EventTone.negative).every((x) => x);
      expect(allNeg, isFalse, reason: 'серия негативных длиннее лимита на шаге $i');
    }

    // Debug-счётчики категорий совпадают с историей розыгрышей.
    final statsTotal = g.eventToneCounts.values.fold<int>(0, (a, b) => a + b);
    expect(statsTotal, history.length);
    for (final t in EventTone.values) {
      expect(g.eventToneCounts[t] ?? 0, counts[t] ?? 0);
    }
    expect(g.eventToneStatsText(), contains('n=900'));

    // Кулдаун: один и тот же ID не повторяется в пределах events.cooldown розыгрышей.
    final lastSeen = <String, int>{};
    for (var i = 0; i < history.length; i++) {
      final prev = lastSeen[history[i].id];
      if (prev != null) {
        expect(i - prev, greaterThan(Balance.eventCooldown), reason: '${history[i].id} повторилось через ${i - prev} розыгрышей');
      }
      lastSeen[history[i].id] = i;
    }
  });

  test('авто, промо-вклад, сокращение оклада, дивиденды и просадка: механики и таймеры', () {
    // Авто: покупка за наличные (1 действие), содержание в расходах, капитал не меняется.
    final g = newGame(byIso('USA'), seed: 1, expanded: true)..cash = 20000;
    final price = g.carPrice;
    expect(price, closeTo(g.monthlyIncome * Balance.carPriceIncomeMult, 0.01));
    g.buyCar();
    expect(g.hasCar, isTrue);
    expect(g.cash, closeTo(20000 - price, 0.01));
    expect(g.actionsLeft, 1);
    expect(g.carValue, closeTo(price, 0.01));
    expect(g.toggleInsurance(InsuranceKind.auto), isTrue);
    expect(g.insuranceCount, 1);

    // Промо-ставка: +1.5 п.п. на 3 получки, затем возврат к базовой.
    final gp = newGame(byIso('USA'), seed: 1)..deposit = 10000;
    final baseRate = gp.depositRateNow;
    eventById(gp, 'g_deposit_promo').choices.first.apply(gp);
    expect(gp.depositRateNow, closeTo(baseRate + Balance.depositPromoBonusPct, 1e-9));
    expect(gp.depositPromoMonths, Balance.depositPromoMonths);
    payday(gp);
    expect(gp.depositPromoMonths, 2);
    expect(gp.depositRateNow, closeTo(baseRate + Balance.depositPromoBonusPct, 1e-9));
    payday(gp);
    expect(gp.depositPromoMonths, 1);
    payday(gp);
    expect(gp.depositPromoMonths, 0);
    expect(gp.depositRateNow, closeTo(baseRate, 1e-9));
    expect(gp.log.any((e) => e.text.contains('Промо-ставка')), isTrue);

    // Временное снижение оклада: −15% на 2 получки, затем восстановление.
    final gc = newGame(byIso('USA'), seed: 1)..cash = 50000;
    final income0 = gc.monthlyIncome;
    eventById(gc, 'g_paycut').choices.first.apply(gc);
    expect(gc.monthlyIncome, closeTo(income0 * (1 - Balance.payCutPct / 100), 0.05));
    expect(gc.payCutMonths, Balance.payCutMonths);
    payday(gc);
    expect(gc.payCutMonths, 1);
    expect(gc.monthlyIncome, closeTo(income0 * (1 - Balance.payCutPct / 100), 5));
    payday(gc);
    expect(gc.payCutMonths, 0);
    expect(gc.monthlyIncome, closeTo(income0, 5));
    expect(gc.log.any((e) => e.text.contains('Оклад восстановлен')), isTrue);

    // «Отстоять оклад»: с Карьерой 5.0 сокращение не вводится.
    final gc2 = newGame(byIso('USA'), seed: 1);
    gc2.skills[Skill.career] = 5.0;
    eventById(gc2, 'g_paycut').choices[1].apply(gc2);
    expect(gc2.payCutMonths, 0);
    expect(gc2.skills[Skill.career], closeTo(5.1, 1e-9));

    // Дивиденды: +2% портфеля на счёт, портфель не меняется.
    final gd = newGame(byIso('USA'), seed: 1)..stocks = 10000;
    final cash0 = gd.cash;
    eventById(gd, 'g_dividends').choices.single.apply(gd);
    expect(gd.cash, closeTo(cash0 + 10000 * Balance.stockDividendPct / 100, 0.01));
    expect(gd.stocks, 10000);

    // Просадка портфеля: наличные не списываются, стоимость бумаг падает.
    final gs = newGame(byIso('USA'), seed: 1)..stocks = 10000;
    final cashS = gs.cash;
    eventById(gs, 'g_stock_drop').choices.first.apply(gs);
    expect(gs.cash, cashS, reason: 'просадка не трогает наличные');
    expect(gs.stocks, inInclusiveRange(10000 * (1 - Balance.stockDropMaxPct / 100), 10000 * (1 - Balance.stockDropMinPct / 100)));

    // Комиссия банка: спор при Финграмотности ≥ 4.5 отменяет списание, иначе вклад −1%.
    final gf = newGame(byIso('USA'), seed: 1)..deposit = 10000;
    gf.skills[Skill.literacy] = 5.0;
    eventById(gf, 'g_deposit_fee').choices.first.apply(gf);
    expect(gf.deposit, 10000);
    expect(gf.skills[Skill.literacy], closeTo(5.1, 1e-9));
    final gf2 = newGame(byIso('USA'), seed: 1)..deposit = 10000;
    eventById(gf2, 'g_deposit_fee').choices.first.apply(gf2);
    expect(gf2.deposit, closeTo(10000 * (1 - Balance.depositFeeShare), 0.01));
  });

  test('инварианты событий: balance.json → events, генератор синхронен, реестр D48–D77', () {
    final bal = jsonDecode(File('../data/balance.json').readAsStringSync()) as Map<String, dynamic>;
    final ev = bal['events'] as Map<String, dynamic>;
    expect(Balance.eventCooldown, ev['cooldown']);
    expect(Balance.eventHeavyCooldown, ev['heavyCooldown']);
    expect(Balance.eventNegativeRunLimit, ev['negativeRunLimit']);
    final tiers = (ev['toneWeights'] as List).cast<Map<String, dynamic>>();
    expect(tiers.length, 4, reason: 'веса категорий заданы для каждой сложности (tier 1–4)');
    expect(Balance.eventToneWeightPositive, [for (final t in tiers) (t['positive'] as num).toDouble()]);
    expect(Balance.eventToneWeightNegative, [for (final t in tiers) (t['negative'] as num).toDouble()]);
    expect(Balance.eventToneWeightChoice, [for (final t in tiers) (t['choice'] as num).toDouble()]);
    for (var i = 0; i < tiers.length; i++) {
      final sum = Balance.eventToneWeightPositive[i] + Balance.eventToneWeightNegative[i] + Balance.eventToneWeightChoice[i];
      expect(sum, closeTo(1.0, 1e-9), reason: 'tier ${i + 1}: сумма весов категорий = 1');
    }
    expect(Balance.scamLossShare, (ev['scamLossShare'] as num).toDouble());
    expect(Balance.friendReturnNetwork, (ev['friendReturnNetwork'] as num).toDouble());
    final car = bal['car'] as Map<String, dynamic>;
    expect(Balance.carPriceIncomeMult, (car['priceIncomeMult'] as num).toDouble());
    expect(Balance.carOwnershipCostPct, (car['ownershipCostPct'] as num).toDouble());
    expect(Balance.carTaxiGrossIncomeShare, (car['taxiGrossIncomeShare'] as num).toDouble());
    expect([for (final v in car['depreciationAnnualPct'] as List) (v as num).toDouble()], Balance.carDepreciationAnnualPct);
    expect(Balance.payCutPct, (ev['payCutPct'] as num).toDouble());
    expect(Balance.payCutKeepCareer, (ev['payCutKeepCareer'] as num).toDouble());
    expect(Balance.jobBonusBaseShare, (ev['jobBonusBaseShare'] as num).toDouble());
    expect(Balance.pyramidRecognizeLiteracy, (ev['pyramidRecognizeLiteracy'] as num).toDouble());

    // CI-проверка генератора: повторная генерация не меняет файлы и не теряет константы.
    // (Если node недоступен в окружении — тест помечается пропущенным, но не падает.)
    ProcessResult gen;
    try {
      gen = Process.runSync('node', ['../tools/gen-balance.mjs', '--check'], workingDirectory: Directory.current.path, runInShell: true);
    } on ProcessException {
      markTestSkipped('node недоступен — проверка gen-balance.mjs --check пропущена');
      gen = ProcessResult(0, 0, '', '');
    }
    expect(gen.exitCode, 0, reason: 'gen-balance.mjs --check: ${gen.stdout}\n${gen.stderr}');
    expect('${gen.stdout}', contains('balance: OK'));

    final csv = File('../data/dependencies.csv').readAsStringSync().trim().split('\n');
    final ids = csv.skip(1).where((l) => l.trim().isNotEmpty).map((l) => l.split(',').first.trim()).toSet();
    for (var i = 48; i <= 94; i++) {
      expect(ids, contains('D$i'), reason: 'в реестре нет ребра D$i');
    }
    for (final line in csv.skip(1).where((l) => l.trim().isNotEmpty)) {
      expect(line.split(',').length, 6, reason: 'ровно 6 полей: $line');
    }

    // У каждой карточки всех стран и режимов есть тон, вес > 0 и хотя бы один вариант.
    for (final c in kCountries) {
      for (final expanded in [false, true]) {
        final g = newGame(c, seed: 5, expanded: expanded);
        for (final e in buildEventDeck(g)) {
          expect(e.choices, isNotEmpty, reason: '${c.iso} ${e.id}');
          expect(e.weight, greaterThan(0), reason: '${c.iso} ${e.id}');
          expect(e.tone, isNotNull, reason: '${c.iso} ${e.id}');
        }
      }
    }
  });

  test('все доступные события разрешаются в любом выборе: богатый и без денег, классика и expanded', () {
    void check(String iso, bool expanded, void Function(GameState g) setup, String label) {
      final probe = newGame(byIso(iso), seed: 3, expanded: expanded);
      setup(probe);
      final ids = probe.availableEvents().map((e) => e.id).toList();
      expect(ids, isNotEmpty, reason: label);
      for (final id in ids) {
        final probe2 = newGame(byIso(iso), seed: 3, expanded: expanded);
        setup(probe2);
        final ev = probe2.availableEvents().firstWhere((e) => e.id == id);
        for (var i = 0; i < ev.choices.length; i++) {
          final g = newGame(byIso(iso), seed: 3, expanded: expanded);
          setup(g);
          final e2 = g.availableEvents().firstWhere((e) => e.id == id);
          final ch = e2.choices[i.clamp(0, e2.choices.length - 1)];
          ch.apply(g);
          expect(g.cash, greaterThanOrEqualTo(-1e-9), reason: '$label $id/$i: cash < 0');
          expect(g.consumerDebt, greaterThanOrEqualTo(0), reason: '$label $id/$i');
          expect(g.unpaidBills, greaterThanOrEqualTo(0), reason: '$label $id/$i');
          expect(g.friendLoan, greaterThanOrEqualTo(0), reason: '$label $id/$i');
          expect(g.stress, inInclusiveRange(0, Balance.stressMax), reason: '$label $id/$i');
          for (final s in Skill.values) {
            expect(g.skills[s], inInclusiveRange(0, Balance.skillMax), reason: '$label $id/$i ${s.name}');
          }
        }
      }
    }

    void rich(GameState g) {
      g.cash = 100000;
      g.deposit = 8000;
      g.stocks = 8000;
      g.gold = 4000;
      g.rentalValue = 20000;
      g.addBusiness(BusinessKind.repair, 12000);
      g.carValue = 12000;
      g.skills[Skill.career] = 5.0;
      g.skills[Skill.network] = 5.0;
      g.skills[Skill.literacy] = 5.0;
      g.skills[Skill.initiative] = 5.0;
      g.skills[Skill.charisma] = 5.0;
    }

    void broke(GameState g) {
      g.cash = 0;
    }

    for (final iso in ['USA', 'CHE', 'RUS', 'PRK', 'EGY', 'IND', 'NGA', 'TKM', 'VEN', 'TUR', 'CHN', 'JPN']) {
      for (final expanded in [false, true]) {
        check(iso, expanded, rich, '$iso rich expanded=$expanded');
        check(iso, expanded, broke, '$iso broke expanded=$expanded');
      }
    }
  });
}
