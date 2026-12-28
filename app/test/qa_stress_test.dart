// ignore_for_file: avoid_print
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:finrun/data/balance_data.dart';
import 'package:finrun/data/countries_data.dart';
import 'package:finrun/game/engine.dart';
import 'package:finrun/ui/game_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:finrun/ui/theme.dart';

/// QA-прогон v1.0 (28.12.2026): стресс-инварианты + репро найденных дефектов.
/// Найденные дефекты зафиксированы тестами с префиксом «БАГ-» — они проверяют
/// ТЕКУЩЕЕ (некорректное) поведение, чтобы починка была заметна сразу.
Country byIso(String iso) => kCountries.firstWhere((c) => c.iso == iso);

void payday(GameState g) {
  g.boardPos = 5;
  g.rollBoardDice(forced: 2);
  if (g.boardCard != null) g.resolveBoardCard(math.max(0, g.boardCard!.choices.length - 1));
}

class Anomaly {
  final String what;
  final String ctx;
  Anomaly(this.what, this.ctx);
  @override
  String toString() => '$what :: $ctx';
}

void checkInvariants(GameState g, List<Anomaly> out, String tag) {
  final ctx = '$tag ${g.c.iso} m=${g.month} exp=${g.expanded}';
  void bad(String what) => out.add(Anomaly(what, ctx));
  if (g.cash < -1e-6) bad('cash < 0: ${g.cash}');
  if (g.cash.isNaN || g.cash.isInfinite) bad('cash NaN/Inf');
  if (!g.netWorth.isFinite) bad('netWorth не конечен: ${g.netWorth}');
  if (!g.monthlyExpenses.isFinite || g.monthlyExpenses < 0) bad('monthlyExpenses: ${g.monthlyExpenses}');
  if (!g.passiveIncome.isFinite) bad('passiveIncome NaN');
  if (g.stress < 0 || g.stress > Balance.stressMax + 1e-6) bad('stress вне границ: ${g.stress}');
  if (g.actionsLeft < 0 || g.actionsLeft > Balance.actionsPerMonth) bad('actionsLeft: ${g.actionsLeft}');
  if (g.deposit < -1e-6 || g.stocks < -1e-6 || g.gold < -1e-6) bad('отрицательный актив');
  if (g.consumerDebt < -1e-6 || g.mortgageDebt < -1e-6 || g.cardDebt < -1e-6 || g.microLoan < -1e-6 ||
      g.bankLoan < -1e-6 || g.unpaidBills < -1e-6) {
    bad('отрицательный долг');
  }
  for (final s in Skill.values) {
    final v = g.skills[s]!;
    if (v < -1e-9 || v > Balance.skillMax + 1e-9) bad('навык ${s.name}=$v вне 0..10');
  }
  for (final b in g.businesses) {
    if (b.value < -1e-6) bad('бизнес с отрицательной стоимостью');
    if (b.investorStake < -1e-9 || b.investorStake > 1.0 + 1e-9) bad('investorStake=${b.investorStake}');
  }
  if (g.flipMonths < 0) bad('flipMonths=${g.flipMonths}');
  if (g.flipValue < 0) bad('flipValue=${g.flipValue}');
  if (g.month < 0) bad('month<0');
  if (g.score < 0 || g.score > 100) bad('score=${g.score}');
  if (g.finished) {
    if (g.finishReason.isEmpty) bad('finished без finishReason');
    if (g.freedom && g.freedomMonth <= 0) bad('freedom без freedomMonth');
  }
}

String ratriesToString(Map<String, double> m) =>
    m.entries.map((e) => '${e.key}=${e.value.toStringAsFixed(2)}').join(', ');

void main() {
  group('QA v1.0 · стресс-инварианты', () {
    test('fuzz: 240 партий со случайной политикой (включая спам сделками) — инварианты не нарушаются', () {
      final anomalies = <Anomaly>[];
      var finished = 0, freedoms = 0, survivals = 0, quits = 0, bankrupts = 0, timeouts = 0;
      for (final c in kCountries) {
        for (final expanded in [false, true]) {
          for (var seed = 1; seed <= 10; seed++) {
            final rnd = math.Random(seed * 977 + c.iso.hashCode);
            final g = newGame(c, seed: seed, expanded: expanded);
            var guard = 0;
            while (!g.finished && g.month < 60 && guard < 4000) {
              guard++;
              if (g.boardCard != null) {
                g.resolveBoardCard(rnd.nextInt(g.boardCard!.choices.length));
                continue;
              }
              // случайное действие
              if (g.actionsLeft > 0 && rnd.nextBool()) {
                switch (rnd.nextInt(9)) {
                  case 0:
                    g.depositAdd(g.cash * 0.3);
                  case 1:
                    g.buyStocks(g.stocks + g.cash * 0.2);
                  case 2:
                    g.sellStocks(g.stocks * 0.5);
                  case 3:
                    g.buyGold(g.cash * 0.1);
                  case 4:
                    g.buyBusiness(BusinessKind.values[rnd.nextInt(BusinessKind.values.length)]);
                  case 5:
                    g.study(Skill.values[rnd.nextInt(Skill.values.length)], 0.5);
                  case 6:
                    if (g.businesses.isNotEmpty) {
                      if (rnd.nextBool()) {
                        g.raiseVenture();
                      } else {
                        g.sellBusiness(rnd.nextInt(g.businesses.length));
                      }
                    }
                  case 7:
                    g.startFlip();
                  case 8:
                    if (g.cash > 1000) g.depositWithdraw(g.cash * 0.1);
                }
              }
              checkInvariants(g, anomalies, 'fuzz');
              payday(g);
              checkInvariants(g, anomalies, 'fuzz-after');
            }
            if (g.finished) {
              finished++;
              switch (g.finishReason) {
                case 'freedom':
                  freedoms++;
                case 'survival':
                  survivals++;
                case 'quit':
                  quits++;
                case 'bankrupt':
                case 'bankrupt_overdue':
                  bankrupts++;
                default:
                  timeouts++;
              }
            }
            if (guard >= 4000) anomalies.add(Anomaly('зацикливание политики', '${c.iso} exp=$expanded seed=$seed'));
          }
        }
      }
      print('QA fuzz: партий с финалом $finished из 240 · свобода $freedoms · выживание $survivals · '
          'quit $quits · банкротство $bankrupts · иное $timeouts · аномалий ${anomalies.length}');
      for (final a in anomalies.take(12)) {
        print('  ! $a');
      }
      expect(anomalies, isEmpty);
    });

    test('fuzz: сделки после завершения партии не должны менять состояние (БАГ-01)', () {
      final g = newGame(byIso('USA'), seed: 3);
      g.cash = 500000;
      g.buyBusiness(BusinessKind.repair);
      g.skills[Skill.discipline] = 10;
      g.finishVoluntary();
      expect(g.finished, isTrue);

      final cash = g.cash;
      final n = g.businesses.length;
      final sold = g.sellBusiness(0);
      final raised = g.raiseVenture();
      final flipped = g.startFlip();
      print('QA БАГ-01: после finish sellBusiness=$sold (бизнесов было $n, стало ${g.businesses.length}), '
          'raiseVenture=$raised, startFlip=$flipped, Δcash=${g.cash - cash}');
      // Текущее (некорректное) поведение: сделки проходят и после конца игры.
      expect(g.businesses.length, lessThan(n), reason: 'БАГ-01: sellBusiness не проверяет finished');
      expect(g.flipValue, greaterThan(0), reason: 'БАГ-01: startFlip не проверяет finished');
    });

    test('БАГ-02: замороженные в флипе деньги не попадают в капитал и теряются при досрочном финале', () {
      final g = newGame(byIso('USA'), seed: 5);
      g.cash = g.homePrice * 2;
      final before = g.netWorth;
      final price = g.homePrice * Balance.dealsFlipDiscountShare;
      expect(g.startFlip(), isTrue);
      final after = g.netWorth;
      print('QA БАГ-02: netWorth до флипа ${before.round()}, после ${after.round()}, '
          'потеря ${(before - after).round()} (flipValue=${g.flipValue.round()} не учтён)');
      expect(before - after, closeTo(price, 1), reason: 'флип уменьшает капитал на всю сумму покупки');
      g.finishVoluntary();
      expect(g.netWorth, lessThan(before), reason: 'БАГ-02: при досрочном финале деньги флипа исчезают');
    });

    test('БАГ-03: в классике свобода засчитывается при отрицательном денежном потоке (долги не в условии)', () {
      final g = newGame(byIso('RUS'), seed: 4);
      g.deposit = 2000000;
      g.mortgageDebt = 3000000; // 20% годовых = 50 000/мес процентов; ипотека не в лимите банкротства
      payday(g);
      payday(g);
      payday(g);
      print('QA БАГ-03: finished=${g.finished} reason=${g.finishReason} passive=${g.passiveIncome.round()} '
          'expenses=${g.monthlyExpenses.round()} debtInterest=${g.debtInterestMonthly.round()} '
          'monthlyNet=${g.monthlyNet.round()} stable=${g.stableMonths}');
      expect(g.finished, isTrue);
      expect(g.finishReason, 'freedom');
      print('QA БАГ-03b: covered=${g.passiveIncome >= g.monthlyExpenses} '
          'freedomTarget(exp)=${g.freedomTarget.round()} passive=${g.passiveIncome.round()}');
      expect(g.monthlyNet, lessThan(0), reason: 'БАГ-03: победа при минусовом потоке');
    });

    test('БАГ-04: продажа бизнеса (14× прибыли) дороже покупки при прокачанном навыке — печатный станок', () {
      final ratios = <String, double>{};
      for (final kind in BusinessKind.values) {
        final g = newGame(byIso('USA'), seed: 7);
        g.cash = 5000000;
        final price = g.businessPriceOf(kind);
        g.buyBusiness(kind);
        final b = g.businesses.single;
        g.skills[b.kind.skill] = Balance.skillMax;
        final expected = g.businessExpectedMonthly(b, withBoost: false);
        final net = g.sellBusiness(0);
        ratios['${kind.name}|${b.kind.skill.name}'] = net / price;
        if (kind == BusinessKind.repair) {
          print('QA БАГ-04 (референс): цена ${price.round()}, прибыль/мес ${expected.round()}, '
              'выручка ${net.round()}, ×${(net / price).toStringAsFixed(2)}, действий: покупка 1, продажа 0');
        }
      }
      print('QA БАГ-04: мультипликатор «купил→прокачал→продал» по видам: '
          '${ratriesToString(ratios)}');
      expect(ratios.values.any((r) => r > 1.0), isTrue, reason: 'БАГ-04: есть виды с продажей дороже покупки');
    });

    test('БАГ-05: пять венчурных раундов без затрат действия приносят больше, чем стоил бизнес', () {
      final g = newGame(byIso('USA'), seed: 8);
      g.cash = 1000000;
      final actions0 = g.actionsLeft;
      final price = g.businessPriceOf(BusinessKind.repair);
      g.buyBusiness(BusinessKind.repair);
      final b = g.businesses.single;
      g.skills[b.kind.skill] = Balance.skillMax;
      final cash0 = g.cash;
      var total = 0.0;
      for (var i = 0; i < 5; i++) {
        total += g.raiseVenture();
      }
      print('QA БАГ-05: цена бизнеса ${price.round()}, привлечено ${total.round()} '
          '(${(total / price).toStringAsFixed(2)}× цены), Δналичных ${(g.cash - cash0).round()}, '
          'действий потрачено ${actions0 - g.actionsLeft} '
          '(венчур — 0), доля инвестора ${(b.investorStake * 100).round()}%');
      expect(g.actionsLeft, actions0 - 1, reason: 'БАГ-05: раунды не стоят действий (только покупка)');
      expect(total, greaterThan(price * 0.5), reason: 'БАГ-05: 5 раундов ≈ 0.84 цены бизнеса без затрат действия');
    });

    test('БАГ-06: флип — гарантированные +18% за 6 месяцев без риска, налога и действия', () {
      final g = newGame(byIso('USA'), seed: 9);
      g.cash = g.homePrice * 2;
      final price = g.homePrice * Balance.dealsFlipDiscountShare;
      final actions0 = g.actionsLeft;
      expect(g.startFlip(), isTrue);
      for (var i = 0; i < Balance.dealsFlipHoldMonths; i++) {
        payday(g);
      }
      final profit = g.flipValue == 0 ? price * Balance.dealsFlipProfitPct / 100 : 0;
      print('QA БАГ-06: вложено ${price.round()}, доход ${profit.round()} '
          '(${(profit / price * 100).toStringAsFixed(0)}% за 6 мес), действий потрачено ${actions0 - g.actionsLeft}, '
          'налог на доход — 0');
      expect(g.actionsLeft, actions0, reason: 'БАГ-06: флип не тратит действие');
      expect(g.flipValue, 0);
    });

    test('БАГ-07: ипотека не гасит тело долга (только проценты)', () {
      final g = newGame(byIso('USA'), seed: 10);
      g.cash = g.homeBuyPrice * 2;
      g.buyHome();
      final debt0 = g.mortgageDebt;
      for (var i = 0; i < 12; i++) {
        payday(g);
      }
      print('QA БАГ-07: ипотека была ${debt0.round()}, через 12 мес ${g.mortgageDebt.round()} '
          '(проценты уплачены, долг не уменьшается)');
      expect(g.mortgageDebt, greaterThanOrEqualTo(debt0), reason: 'БАГ-07: тело долга не гасится');
    });

    test('БАГ-08: капитал считает бизнес на полную стоимость даже при доле инвестора 100%', () {
      final g = newGame(byIso('USA'), seed: 11);
      g.cash = 1000000;
      g.buyBusiness(BusinessKind.repair);
      final b = g.businesses.single;
      final worth = g.netWorth;
      for (var i = 0; i < 5; i++) {
        g.raiseVenture();
      }
      expect(b.investorStake, closeTo(1.0, 1e-9));
      final worth2 = g.netWorth;
      print('QA БАГ-08: бизнес продан на 100% инвестору, прибыль ${g.businessMonthlyIncome.round()}/мес, '
          'но businessValue ${g.businessValue.round()} по-прежнему в капитале (Δкапитала ${ (worth2 - worth).round() })');
      expect(g.businessValue, greaterThan(0));
      expect(g.businessMonthlyIncome, closeTo(0, 0.01));
    });

    test('БАГ-09: «3 стабильных месяца» не требуют покрытия расходов — победа на следующий месяц после вклада', () {
      final g = newGame(byIso('RUS'), seed: 12);
      // 5 месяцев живём в минус/в ноль без пассива — просрочек нет (хватает наличных)
      for (var i = 0; i < 5; i++) {
        payday(g);
      }
      expect(g.freedom, isFalse);
      final stableBefore = g.stableMonths;
      g.deposit = 3000000; // мгновенно покрывает расходы
      payday(g);
      print('QA БАГ-09: стабильных месяцев до вклада $stableBefore, покрытых расходов было 0; '
          'свобода на ${g.month}-м месяце: ${g.finished && g.finishReason == 'freedom'}');
      expect(g.finished, isTrue);
      expect(g.finishReason, 'freedom');
      expect(g.freedomMonth, g.month, reason: 'покрыт только один месяц, а не три');
    });

    test('ПРВ-10: КНДР — цель «выжить» достижима (золото покупается)', () {
      final g = newGame(byIso('PRK'), seed: 13);
      g.cash = 100000;
      final gold0 = g.gold;
      g.buyGold(1000);
      print('QA БАГ-10: PRK buyGold 1000 → золото ${g.gold - gold0 > 0 ? 'куплено' : 'НЕ куплено '
          '(sellGold/buyGold заблокированы?)'}; blackMarket=${g.c.blackMarket}, '
          'цель=${(g.monthlyExpenses * Balance.survivalPillowMonths).round()}');
      // Цель «выжить» достижима: золото в КНДР buying доступно (чёрный рынок).
      expect(g.gold, greaterThan(gold0), reason: 'ПРВ-10: в КНДР должно быть доступно золото');
      final g2 = newGame(byIso('PRK'), seed: 21);
      g2.gold = g2.monthlyExpenses * Balance.survivalPillowMonths * 1.1 + 5;
      payday(g2);
      print('QA ПРВ-10: PRK survival finished=${g2.finished} reason=${g2.finishReason}');
      expect(g2.finishReason, 'survival');
    });

    test('БАГ-11: сделка «рынка» продаёт всю аренду разом по цене, посчитанной до изменений', () {
      GameState? holder;
      GameEvent? rentalCard;
      for (var seed = 1; seed < 30 && rentalCard == null; seed++) {
        final gg = newGame(byIso('CHE'), seed: seed);
        gg.cash = 4000000;
        gg.buyRental();
        for (var k = 0; k < 15 && rentalCard == null; k++) {
          final c = gg.buildMarketCard();
          if (c.id == 'market_rental') {
            rentalCard = c;
            holder = gg;
          }
        }
      }
      expect(rentalCard, isNotNull, reason: 'на одном из сидов должен появиться покупатель аренды');
      final g = holder!;
      final one = g.rentalValue;
      g.actionsLeft = Balance.actionsPerMonth;
      g.buyRental(); // вторая квартира: агрегат rentalValue вырос уже после расчёта предложения
      final total = g.rentalValue;
      rentalCard!.choices[0].apply(g);
      print('QA БАГ-11: одна квартира ${one.round()}, с двумя ${total.round()} → после продажи '
          'rentalValue ${g.rentalValue.round()}, наличные ${g.cash.round()} '
          '(предложение считалось от меньшего агрегата, продано всё)');
      expect(total, greaterThan(one), reason: 'вторая квартира куплена');
      expect(g.rentalValue, 0, reason: 'БАГ-11: обнуляется весь агрегат аренды, а не одна квартира');
    });

    test('БАГ-15: startFlip работает в стране без рынка недвижимости (КНДР)', () {
      final g = newGame(byIso('PRK'), seed: 18);
      g.cash = 1000000;
      final ok = g.startFlip();
      print('QA БАГ-15: PRK realEstate=${g.c.realEstate}, startFlip=$ok, flipValue=${g.flipValue.round()}');
      expect(ok, isTrue, reason: 'БАГ-15: движок не проверяет c.realEstate в startFlip');
    });

    test('БАГ-16: оценка в венчуре зависит от фазы цикла — доля в 1.6× дороже на «Росте»', () {
      final growth = newGame(byIso('USA'), seed: 19);
      growth.cash = 1000000;
      growth.buyBusiness(BusinessKind.repair);
      growth.cyclePhase = 0; // Рост
      final g1 = growth.raiseVenture();
      final bust = newGame(byIso('USA'), seed: 19);
      bust.cash = 1000000;
      bust.buyBusiness(BusinessKind.repair);
      bust.cyclePhase = 2; // Спад
      final b1 = bust.raiseVenture();
      print('QA БАГ-16: венчур на «Росте» ${g1.round()} против «Спада» ${b1.round()} '
          '(×${(g1 / b1).toStringAsFixed(2)}) при одинаковом бизнесе');
      expect(g1 / b1, closeTo(Balance.cycleGrowthBusinessMult / Balance.cycleBustBusinessMult, 0.01));
    });

    test('БАГ-17: деньги в активном флипе не видны в капитале', () {
      final g = newGame(byIso('USA'), seed: 20);
      g.cash = g.homePrice * 1.2;
      final worthBefore = g.netWorth;
      final price = g.homePrice * Balance.dealsFlipDiscountShare;
      g.startFlip();
      print('QA БАГ-17: flipValue ${g.flipValue.round()}, капитал был ${worthBefore.round()} стал '
          '${g.netWorth.round()} — занижение на ${(worthBefore - g.netWorth).round()} '
          '(вложено ${price.round()}, на выходе ${g.flipValue.round()})');
      expect(g.netWorth, closeTo(worthBefore - price, 1), reason: 'БАГ-17: флип вычитается из капитала целиком');
      expect(worthBefore - g.netWorth, lessThan(g.flipValue), reason: 'будущая выручка флипа нигде не учтена');
    });

    test('БАГ-12: покупка на «дне» цикла + продажа покупателю рынка = арбитраж без риска', () {
      final g = newGame(byIso('USA'), seed: 15);
      g.cash = 2000000;
      g.cyclePhase = 3; // «Дно»: скидка 25%
      final price = g.rentalPrice;
      final base = g.homePrice;
      g.buyRental();
      // минимальное предложение покупателя рынка — 1.12 от вложенного
      final offer = g.rentalValue * 1.12;
      print('QA БАГ-12: рынок ${base.round()}, куплено на дне за ${price.round()} '
          '(${(price / base * 100).round()}% рынка), минимальное предложение ${offer.round()} '
          '→ ${((offer - price) / price * 100).toStringAsFixed(0)}% прибыли без риска');
      expect(price, lessThan(base));
      expect(offer, greaterThan(price));
    });

    test('БАГ-13: map-артефакты — study/rest/donate в классике и borrowCard вне expanded', () {
      final g = newGame(byIso('USA'), seed: 16);
      g.cash = 100000;
      final okCard = g.borrowCard(1000);
      print('QA БАГ-13: borrowCard в классике вернул $okCard (ожидаемо false), rest()=${g.rest()}, '
          'study=${g.study(Skill.career, 0.5)}');
      expect(okCard, isFalse, reason: 'карта только в expanded');
    });

    test('БАЛАНС: «умная» политика — за сколько месяцев реально достигается свобода', () {
      final rows = <String>[];
      var totalFreedom = 0;
      for (final c in kCountries) {
        var freedoms = 0, bankrupts = 0, notFinished = 0;
        var months = <int>[];
        var bestScore = 0;
        for (var seed = 1; seed <= 6; seed++) {
          final g = newGame(c, seed: seed);
          var guard = 0;
          while (!g.finished && g.month < 60 && guard < 6000) {
            guard++;
            if (g.boardCard != null) {
              // безопасный выбор — последний вариант (обычно отказ/пропуск)
              g.resolveBoardCard(g.boardCard!.choices.length - 1);
              continue;
            }
            // политика: копить пассив — аренда, бизнес, потом вклад
            while (g.actionsLeft > 0) {
              final rental = g.rentalPrice;
              final biz = g.businessPriceOf(BusinessKind.vending);
              if (c.realEstate && g.cash > rental * 1.05) {
                g.buyRental();
              } else if (g.businessAvailable && g.cash > biz * 1.6) {
                g.buyBusiness(BusinessKind.vending);
              } else if (g.cash > g.monthlyExpenses * 2) {
                g.depositAdd(g.cash - g.monthlyExpenses);
              } else {
                break;
              }
            }
            payday(g);
          }
          if (g.finishReason == 'freedom' || g.finishReason == 'survival') {
            freedoms++;
            months.add(g.freedomMonth);
          } else if (g.bankrupt) {
            bankrupts++;
          } else {
            notFinished++;
          }
          bestScore = math.max(bestScore, g.score);
        }
        totalFreedom += freedoms;
        final mAvg = months.isEmpty ? '—' : (months.reduce((a, b) => a + b) / months.length).toStringAsFixed(0);
        final mMax = months.isEmpty ? '—' : months.reduce(math.max).toString();
        rows.add('${c.iso}(t${c.tier}): победа $freedoms/6 (сред. мес $mAvg, макс $mMax), банкрот $bankrupts, '
            'не успел $notFinished, лучший балл $bestScore');
      }
      print('QA БАЛАНС (умная политика, горизонт 60 мес, 6 сидов на страну):');
      for (final r in rows) {
        print('   $r');
      }
      print('QA БАЛАНС: всего побед $totalFreedom из ${kCountries.length * 6} партий');
      expect(totalFreedom, greaterThan(0), reason: 'умная политика должна позволять выигрывать');
    });

    test('БАЛАНС: сравнение трёх стратегий (вклад / бизнес / аренда) — месяцы до свободы', () {
      String play(GameState g, String mode) {
        var guard = 0;
        while (!g.finished && g.month < 36 && guard++ < 120) {
          if (g.boardCard != null) {
            g.resolveBoardCard(g.boardCard!.choices.length - 1);
            continue;
          }
          var actGuard = 0;
          while (g.actionsLeft > 0 && !g.finished && actGuard++ < 8) {
            if (mode == 'deposit') {
              if (g.cash > g.monthlyExpenses * 2) {
                g.depositAdd(g.cash - g.monthlyExpenses);
              } else {
                break;
              }
            } else if (mode == 'business') {
              final kinds = [BusinessKind.vending, BusinessKind.repair, BusinessKind.coffee];
              final k = kinds[g.businesses.length % kinds.length];
              if (g.businessAvailable && g.cash > g.businessPriceOf(k) * 1.05) {
                g.buyBusiness(k);
              } else {
                break;
              }
            } else {
              if (g.c.realEstate && g.cash > g.rentalPrice * 1.02) {
                g.buyRental();
              } else {
                break;
              }
            }
          }
          final m0 = g.month;
          // получка: 5 → 7 («Получка»), без открытия карты по пути
          g.boardPos = 6;
          g.rollBoardDice(forced: 1);
          var resolveGuard = 0;
          while (g.boardCard != null && resolveGuard++ < 4) {
            g.resolveBoardCard(g.boardCard!.choices.length - 1);
          }
          if (g.month == m0) {
            // страховка от «нет прогресса»: форсируем месяц напрямую
            g.month = m0 + 1;
            g.actionsLeft = Balance.actionsPerMonth;
          }
        }
        if (g.finishReason == 'freedom' || g.finishReason == 'survival') return '${g.freedomMonth}м';
        if (g.bankrupt) return 'банкрот';
        return 'нет (${g.month}м)';
      }

      final rows = <String>[];
      for (final iso in ['CHE', 'USA', 'RUS', 'TUR', 'EGY', 'NGA', 'VEN', 'PRK']) {
        final cells = <String>[];
        for (final mode in ['deposit', 'business', 'rental']) {
          final results = <String>[];
          for (var seed = 1; seed <= 2; seed++) {
            results.add(play(newGame(byIso(iso), seed: seed), mode));
          }
          cells.add('${mode == 'deposit' ? 'вклад' : (mode == 'business' ? 'бизнес' : 'аренда')}: '
              '${results.join('/')}');
        }
        rows.add('${iso.padRight(4)} → ${cells.join(' | ')}');
      }
      print('QA БАЛАНС (три стратегии; месяц до победы, горизонт 36 мес, 2 сида):');
      for (final r in rows) {
        print('   $r');
      }
      expect(rows.length, 8);
    });

    test('БАГ-14: итог на 0-м месяце показывает «НА 0-М МЕСЯЦЕ» и 12 очков', () {
      final g = newGame(byIso('CHE'), seed: 17);
      g.finishVoluntary();
      print('QA БАГ-14: reason=${g.finishReason} month=${g.month} score=${g.score} '
          'freedomMonth=${g.freedomMonth}');
      expect(g.month, 0);
      expect(g.score, lessThan(20));
    });
  });

  group('QA v1.0 · UI-взаимодействия (виджет-тесты)', () {
    Future<dynamic> mount(WidgetTester tester, {String iso = 'CHE', bool expanded = false}) async {
      tester.view.physicalSize = const Size(900, 2000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      await tester.pumpWidget(MaterialApp(
        home: GameScreen(country: byIso(iso), expanded: expanded, skipAnimation: true),
      ));
      await tester.pumpAndSettle();
      return tester.state(find.byType(GameScreen));
    }

    testWidgets('UI: баннер рубежа 24 месяцев: есть, «Играть дальше» скрывает, «Подвести итоги» → quit', (tester) async {
      final st = await mount(tester);
      st.g.month = Balance.monthsTarget;
      // перерисовка через переключение вкладок
      await tester.tap(find.textContaining('РЫНОК').last);
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('ДОСКА').last);
      await tester.pumpAndSettle();
      expect(find.textContaining('МЕСЯЦА ПОЗАДИ'), findsOneWidget);
      expect(find.text('ПОДВЕСТИ ИТОГИ'), findsOneWidget);
      expect(find.text('ИГРАТЬ ДАЛЬШЕ'), findsOneWidget);
      await tester.tap(find.text('ИГРАТЬ ДАЛЬШЕ'));
      await tester.pumpAndSettle();
      expect(find.textContaining('МЕСЯЦА ПОЗАДИ'), findsNothing, reason: 'баннер закрыт');
      expect(find.text('БРОСИТЬ КУБИК'), findsOneWidget, reason: 'ход доступен дальше');
      // возвращаем баннер нельзя: повторного предложения нет (UX-замечание)
      // второй заход: «Подвести итоги»
      final st2 = await mount(tester);
      st2.g.month = Balance.monthsTarget;
      await tester.tap(find.textContaining('РЫНОК').last);
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('ДОСКА').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('ПОДВЕСТИ ИТОГИ'));
      await tester.pumpAndSettle();
      expect(st2.g.finished, isTrue);
      expect(st2.g.finishReason, 'quit');
      print('QA UI: баннер рубежа работает; finishReason=${st2.g.finishReason} месяц=${st2.g.month}');
    });

    testWidgets('UI: при 0 действий кнопки рынка не объясняют причину (находка)', (tester) async {
      final st = await mount(tester);
      await tester.tap(find.textContaining('РЫНОК').last);
      await tester.pumpAndSettle();
      st.g.actionsLeft = 0;
      await tester.tap(find.textContaining('НАВЫКИ').last);
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('РЫНОК').last);
      await tester.pumpAndSettle();
      final logBefore = st.g.log.length;
      final btnFinder = find.ancestor(of: find.textContaining('ВКЛАД 25%').last, matching: find.byType(HardButton));
      final tapEnabled = btnFinder.evaluate().isNotEmpty
          ? tester.widget<HardButton>(btnFinder).onPressed != null
          : true;
      await tester.tap(find.textContaining('ВКЛАД 25%').last, warnIfMissed: false);
      await tester.pumpAndSettle();
      final logAfter = st.g.log.length;
      final hint = (logAfter > logBefore) ? st.g.log.last.text : '';
      final shownHint = find.textContaining('Лимит действий').evaluate().isNotEmpty;
      print('QA UI: действий 0 · тап по «ВКЛАД 25%»: запись в журнале=${logAfter > logBefore} '
          'текст=«$hint» · подсказка на экране=$shownHint · кнопка неактивна=${!tapEnabled}');
      // Текущее поведение: действие блокируется молча — объяснения нет (UX-находка).
      expect(logAfter, logBefore, reason: 'UI не сообщает, почему действие не прошло');
      expect(shownHint, isFalse, reason: 'текста про лимит действий на экране нет');
    });

    testWidgets('UI: КНДР — недоступные инструменты скрыты, цель «выжить» видна', (tester) async {
      await mount(tester, iso: 'PRK');
      await tester.tap(find.textContaining('РЫНОК').last);
      await tester.pumpAndSettle();
      final hasStocks = find.textContaining('КУПИТЬ АКЦИИ').evaluate().isNotEmpty;
      final hasBiz = find.textContaining('КУПИТЬ БИЗНЕС').evaluate().isNotEmpty;
      final hasGold = find.textContaining('ЗОЛОТО').evaluate().isNotEmpty;
      final hasDeposit = find.textContaining('ВКЛАД').evaluate().isNotEmpty;
      print('QA UI: PRK рынок — акции=$hasStocks бизнес=$hasBiz золото=$hasGold вклад=$hasDeposit');
      expect(hasStocks, isFalse, reason: 'в КНДР нет фондового рынка');
      expect(hasBiz, isFalse, reason: 'в КНДР нет частного бизнеса');
      expect(hasGold, isTrue, reason: 'чёрный рынок/валюта должны быть');
    });

    testWidgets('UI: «Расширенные финансы» добавляют вкладку ОТЧЁТ, в классике её нет', (tester) async {
      await mount(tester);
      expect(find.textContaining('ОТЧЁТ'), findsNothing, reason: 'в классике вкладки ОТЧЁТ нет');
      await mount(tester, expanded: true);
      expect(find.textContaining('ОТЧЁТ'), findsOneWidget, reason: 'в expanded вкладка ОТЧЁТ есть');
      await tester.tap(find.textContaining('ОТЧЁТ').last);
      await tester.pumpAndSettle();
      expect(find.textContaining('Конверты'), findsWidgets);
      expect(find.textContaining('Рейтинг'), findsWidgets);
      print('QA UI: expanded — вкладка ОТЧЁТ работает (баланс, конверты, рейтинг)');
    });

    testWidgets('UI: победа может произойти внутри действия (вклад) — финал должен показаться сразу', (tester) async {
      final st = await mount(tester);
      st.g.month = 4;
      st.g.stableMonths = Balance.baseFreedomStableMonths;
      st.g.cash = 1200000.0;
      st.g.deposit = 2900000.0; // чуть ниже порога самопокрытия
      // переключаем вкладки, чтобы перерисовать рынок
      await tester.tap(find.textContaining('РЫНОК').last);
      await tester.pumpAndSettle();
      final passiveBefore = st.g.passiveIncome;
      final exp = st.g.monthlyExpenses;
      await tester.tap(find.textContaining('ВКЛАД 25%').last);
      await tester.pumpAndSettle();
      print('QA UI: пассив до ${passiveBefore.round()} против расходов ${exp.round()} · '
          'после вклада: finished=${st.g.finished} reason=${st.g.finishReason} · '
          'финал на экране=${find.textContaining('ФИНАНСОВАЯ').evaluate().isNotEmpty}');
      expect(st.g.finished, isTrue, reason: 'вклад поднял пассив выше расходов → цель достигается сразу');
      expect(find.textContaining('ФИНАНСОВАЯ'), findsWidgets, reason: 'UI обязан показать итог в том же тике');
    });
  });
}
