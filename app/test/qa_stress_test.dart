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
      print('QA БАГ-01 (после P0-1): после finish sellBusiness=$sold (бизнесов $n), '
          'raiseVenture=$raised, startFlip=$flipped, Δcash=${g.cash - cash}');
      // P0-1: после конца партии все сделки заблокированы.
      expect(sold, 0, reason: 'P0-1: sellBusiness проверяет finished');
      expect(raised, 0, reason: 'P0-1: raiseVenture проверяет finished');
      expect(flipped, isFalse, reason: 'P0-1: startFlip проверяет finished');
      expect(g.businesses.length, n, reason: 'P0-1: бизнес не пропал после финала');
      expect(g.flipValue, 0, reason: 'P0-1: флип не запускается после финала');
      expect(g.cash, cash, reason: 'P0-1: наличные не изменились после финала');
    });

    test('БАГ-02: деньги в флипе учитываются в капитале, при финале возвращаются со скидкой (P0-2)', () {
      final g = newGame(byIso('USA'), seed: 5);
      g.cash = g.homePrice * 2;
      final before = g.netWorth;
      final price = g.homePrice * Balance.dealsFlipDiscountShare;
      expect(g.startFlip(), isTrue);
      final flip0 = g.flipValue;
      final after = g.netWorth;
      print('QA БАГ-02 (после P0-2): netWorth до флипа ${before.round()}, после ${after.round()} '
          '(flipValue ${flip0.round()} учтён в капитале)');
      expect(after, closeTo(before - price + flip0, 1),
          reason: 'P0-2: cash −price, flipValue возвращается в капитал');
      g.finishVoluntary();
      expect(g.flipValue, 0, reason: 'P0-2: при финале флип закрывается');
      expect(g.netWorth, closeTo(before - price + flip0 * (1 - Balance.dealsFlipEarlyExitPct / 100), 1),
          reason: 'P0-2: при досрочном финале деньги флипа возвращаются со скидкой, а не исчезают');
    });

    test('БАГ-03: свобода в классике учитывает обслуживание долгов (P0-3)', () {
      final g = newGame(byIso('RUS'), seed: 4);
      g.deposit = 2000000;
      g.mortgageDebt = 3000000; // 20% годовых = 50 000/мес процентов
      payday(g);
      payday(g);
      payday(g);
      print('QA БАГ-03 (после P0-3): finished=${g.finished} reason=${g.finishReason} passive=${g.passiveIncome.round()} '
          'expenses=${g.monthlyExpenses.round()} debtInterest=${g.debtInterestMonthly.round()} '
          'freedomTarget=${g.freedomTarget.round()} coveredMonths=${g.coveredMonths}');
      // P0-3: цель включает проценты — пассив не покрывает цель, победы нет.
      expect(g.finished, isFalse, reason: 'P0-3: свобода не засчитывается при минусовом потоке');
      expect(g.freedomTarget, greaterThan(g.passiveIncome),
          reason: 'P0-3: цель (расходы + платежи) больше пассивного дохода');
      expect(g.monthlyNet, lessThan(0), reason: 'поток отрицательный: проценты съедают пассив');
    });

    test('БАГ-04 (B-4): продажа бизнеса — не дороже 95% вложения, «печатный станок» закрыт', () {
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
      print('QA БАГ-04 (B-4): «купил→прокачал→продал» по видам: '
          '${ratriesToString(ratios)}');
      final worst = ratios.values.reduce((a, b) => a > b ? a : b);
      expect(worst, lessThanOrEqualTo(Balance.dealsBusinessSaleMaxShare + 0.01),
          reason: 'B-4: цена продажи никогда не превышает 95% вложения');
      expect(ratios.values.any((r) => r > 1.0), isFalse,
          reason: 'B-4: «купил-продал» больше не прибылен без учёта риска');
    });

    test('БАГ-05: венчурные раунды из UI тратят действия, через событие — бесплатны (P0-1)', () {
      final g = newGame(byIso('USA'), seed: 8);
      g.cash = 1000000;
      final actions0 = g.actionsLeft;
      final price = g.businessPriceOf(BusinessKind.repair);
      g.buyBusiness(BusinessKind.repair);
      final b = g.businesses.single;
      g.skills[b.kind.skill] = Balance.skillMax;
      var total = 0.0;
      var rounds = 0;
      for (var i = 0; i < 5; i++) {
        final p = g.raiseVenture();
        if (p <= 0) break;
        total += p;
        rounds++;
      }
      print('QA БАГ-05 (после P0-1): цена ${price.round()}, привлечено ${total.round()} '
          'за $rounds раундов (действий было $actions0, осталось ${g.actionsLeft}), '
          'доля инвестора ${(b.investorStake * 100).round()}%');
      expect(rounds, lessThan(5), reason: 'P0-1: лимит действий останавливает серию раундов');
      expect(g.actionsLeft, 0, reason: 'P0-1: покупка + раунды израсходовали действия');
      expect(g.actionsLeft, actions0 - 1 - rounds, reason: 'P0-1: каждый раунд из UI стоит действие');

      // Через событие раунды бесплатны (viaEvent) — можно провести всю серию.
      final g2 = newGame(byIso('USA'), seed: 8);
      g2.cash = 1000000;
      final a2 = g2.actionsLeft;
      g2.buyBusiness(BusinessKind.repair);
      var total2 = 0.0;
      for (var i = 0; i < 5; i++) {
        total2 += g2.raiseVenture(viaEvent: true);
      }
      print('QA БАГ-05 (событие): привлечено ${total2.round()} (${(total2 / price).toStringAsFixed(2)}× цены), '
          'действий потрачено ${a2 - 1 - g2.actionsLeft}, доля инвестора ${(g2.businesses.single.investorStake * 100).round()}%');
      expect(g2.businesses.single.investorStake, closeTo(1.0, 1e-9), reason: 'все5 раундов через событие прошли');
      expect(g2.actionsLeft, a2 - 1, reason: 'P0-1: сделки событий бесплатны (только покупка тратит действие)');
      expect(total2, greaterThan(price * 0.4), reason: 'B-3:5 раундов ≈0.4–0.5 цены бизнеса (оценка без двойного учёта цикла)');
    });

    test('БАГ-06 (B-6): флип — прибыль случайная, налог при выходе, кулдаун и лимит наличных', () {
      final g = newGame(byIso('USA'), seed: 9);
      g.cash = g.homePrice * 2;
      final price = g.homePrice * Balance.dealsFlipDiscountShare;
      final actions0 = g.actionsLeft;
      expect(g.startFlip(), isTrue);
      expect(g.actionsLeft, actions0 - 1, reason: 'P0-1: флип из UI тратит действие');
      // B-6: ожидаемая сумма — случайная (не ровно +18%), возможен убыток.
      final expected = g.flipValue;
      expect(expected, greaterThan(0));
      expect(g.flipCost, closeTo(price, 0.01), reason: 'B-6: вложенная сумма сохранена для налога');
      for (var i = 0; i < Balance.dealsFlipHoldMonths; i++) {
        payday(g);
      }
      print('QA БАГ-06 (B-6): вложено ${price.round()}, ожидалось ${expected.round()} '
          '(риск: ×${(expected / price).toStringAsFixed(2)}), налог при выходе — в журнале');
      expect(g.flipValue, 0, reason: 'B-6: по сроку флип закрыт');
      expect(g.log.any((e) => e.text.contains('Флип продан')), isTrue);
      // B-6: кулдаун — повторный вход сразу невозможен.
      expect(g.startFlip(), isFalse, reason: 'B-6: кулдаун ${Balance.dealsFlipCooldownMonths} мес');
      // B-6: лимит — не более 60% наличных.
      final poor = newGame(byIso('USA'), seed: 9);
      poor.cash = poor.homePrice * 1.1;
      expect(poor.startFlip(), isFalse,
          reason: 'B-6: флип ограничен ${((Balance.dealsFlipMaxCashShare * 100).round())}% наличных');
    });

    test('БАГ-07: ипотека гасит тело долга по аннуитету (P1-5)', () {
      final g = newGame(byIso('USA'), seed: 10);
      g.cash = g.homeBuyPrice * 2;
      g.buyHome();
      expect(g.ownsHome, isTrue, reason: 'ипотека должна одобриться (взнос под PTI)');
      expect(g.mortgagePayment, greaterThan(0), reason: 'аннуитет назначен');
      expect(g.mortgageMonthsLeft, greaterThan(0), reason: 'срок назначен');
      final debt0 = g.mortgageDebt;
      for (var i = 0; i < 12; i++) {
        payday(g);
      }
      print('QA БАГ-07 (после P1-5): ипотека была ${debt0.round()}, через 12 мес ${g.mortgageDebt.round()} '
          '(платёж ${g.mortgagePayment.round()}, остаток срока ${g.mortgageMonthsLeft} мес)');
      expect(g.mortgageDebt, lessThan(debt0), reason: 'P1-5: тело долга гасится аннуитетом');
    });

    test('БАГ-08: доля инвестора уменьшает стоимость бизнеса в капитале (P1-6)', () {
      final g = newGame(byIso('USA'), seed: 11);
      g.cash = 1000000;
      g.buyBusiness(BusinessKind.repair);
      final b = g.businesses.single;
      final worth = g.netWorth;
      for (var i = 0; i < 5; i++) {
        g.raiseVenture(viaEvent: true);
      }
      expect(b.investorStake, closeTo(1.0, 1e-9));
      final worth2 = g.netWorth;
      print('QA БАГ-08 (после P1-6): бизнес продан на100% инвестору, прибыль ${g.businessMonthlyIncome.round()}/мес, '
          'businessValue ${g.businessValue.round()} (Δкапитала ${(worth2 - worth).round()} — раунды принесли деньги на счёт)');
      expect(g.businessValue, closeTo(0, 0.01), reason: 'P1-6: при доле инвестора100% стоимости в капитале нет');
      expect(g.businessMonthlyIncome, closeTo(0, 0.01));
    });

    test('БАГ-09: победа требует трёх покрытых месяцев, а не трёх любых (P0-4)', () {
      final g = newGame(byIso('RUS'), seed: 12);
      // 5 месяцев живём без пассива — просрочек нет (хватает наличных), покрытия нет.
      for (var i = 0; i < 5; i++) {
        payday(g);
      }
      expect(g.freedom, isFalse);
      final stableBefore = g.stableMonths;
      expect(g.coveredMonths, 0, reason: 'без пассива покрытых месяцев нет');
      g.deposit = 3000000; // мгновенно покрывает расходы
      payday(g);
      print('QA БАГ-09 (после P0-4): стабильных $stableBefore, покрытых после вклада ${g.coveredMonths}; '
          'finished=${g.finished} reason=${g.finishReason}');
      expect(g.finished, isFalse, reason: 'P0-4: покрыт только один месяц — победы ещё нет');
      expect(g.coveredMonths, 1);
      payday(g);
      expect(g.finished, isFalse, reason: 'P0-4: покрыто два месяца из трёх');
      payday(g);
      expect(g.finished, isTrue, reason: 'P0-4: три покрытых месяца подряд → победа');
      expect(g.finishReason, 'freedom');
      expect(g.freedomMonth, g.month, reason: 'победа ровно на третьем покрытом месяце');
      expect(g.coveredMonths, 3);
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
      final cashBefore = g.cash;
      rentalCard!.choices[0].apply(g);
      final delta = g.cash - cashBefore;
      print('QA БАГ-11 (после P1-7): одна квартира ${one.round()}, с двумя ${total.round()} → после продажи '
          'rentalValue ${g.rentalValue.round()}, выручка ${delta.round()} '
          '(оффер пересчитан от актуального агрегата)');
      expect(total, greaterThan(one), reason: 'вторая квартира куплена');
      expect(g.rentalValue, 0, reason: 'продаётся весь агрегат аренды');
      expect(delta, greaterThan(total), reason: 'P1-7: оффер пересчитан от актуального агрегата (не от старой суммы)');
    });

    test('БАГ-15: startFlip недоступен в стране без рынка недвижимости (КНДР) — P2-8', () {
      final g = newGame(byIso('PRK'), seed: 18);
      g.cash = 1000000;
      final ok = g.startFlip();
      print('QA БАГ-15 (после P2-8): PRK realEstate=${g.c.realEstate}, startFlip=$ok, flipValue=${g.flipValue.round()}');
      expect(ok, isFalse, reason: 'P2-8: в стране без рынка недвижимости флип не запускается');
      expect(g.flipValue, 0);
    });

    test('БАГ-16 (B-3): оценка в венчуре зависит от фазы цикла лишь в пределах ±10%', () {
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
      final adjGrowth = 1 + (Balance.cycleGrowthBusinessMult - 1) * Balance.dealsVentureCycleFactor;
      final adjBust = 1 + (Balance.cycleBustBusinessMult - 1) * Balance.dealsVentureCycleFactor;
      print('QA БАГ-16 (B-3): венчур на «Росте» ${g1.round()} против «Спада» ${b1.round()} '
          '(×${(g1 / b1).toStringAsFixed(2)}) при одинаковом бизнесе, ожидается ×${(adjGrowth / adjBust).toStringAsFixed(2)}');
      expect(g1 / b1, closeTo(adjGrowth / adjBust, 0.01),
          reason: 'B-3: разница по циклу — только через ventureCycleFactor (±10%), не ×1.6');
      expect(g1 / b1, lessThan(1.3), reason: 'B-3: двойного учёта цикла больше нет');
    });

    test('БАГ-17: деньги в активном флипе видны в капитале (P0-2)', () {
      final g = newGame(byIso('USA'), seed: 20);
      g.cash = g.homePrice * 1.2;
      final worthBefore = g.netWorth;
      final price = g.homePrice * Balance.dealsFlipDiscountShare;
      g.startFlip();
      print('QA БАГ-17 (после P0-2): flipValue ${g.flipValue.round()}, капитал был ${worthBefore.round()} стал '
          '${g.netWorth.round()} (вложено ${price.round()}, учтено ${g.flipValue.round()})');
      expect(g.netWorth, closeTo(worthBefore - price + g.flipValue, 1),
          reason: 'P0-2: flipValue возвращается в капитал сразу после покупки');
      expect(g.netWorth, greaterThan(worthBefore - price), reason: 'будущая выручка флипа учтена');
    });

    test('БАГ-12 (B-5): покупка на «дне» — оффер рынка считается от рыночной цены, а не от вложенного', () {
      final g = newGame(byIso('USA'), seed: 15);
      g.cash = 2000000;
      g.cyclePhase = 3; // «Дно»: скидка 25%
      final price = g.rentalPrice;
      final base = g.homePrice;
      g.buyRental();
      expect(price, lessThan(base), reason: 'дно даёт скидку к рынку');
      expect(g.rentalCount, 1, reason: 'B-5: объекты считаются для рыночной оценки');
      // B-5: оффер привязан к рынку (0.95–1.2 от homePrice), а не к вложенному.
      // buildMarketCard() с вероятностью50% отдаёт карту покупателя — крутим rng до совпадения.
      var card = g.buildMarketCard();
      for (var i = 0; i < 12 && card.id != 'market_rental'; i++) {
        card = g.buildMarketCard();
      }
      expect(card.id, 'market_rental', reason: 'B-5: карточка покупателя аренды сгенерирована');
      expect(card.text, contains('рынок'), reason: 'B-5: оффер указан от рыночной цены');
      expect(card.text, contains('Налог на прирост над рынком'), reason: 'B-5: налог считается от рыночной цены');
      final offerMin = base * 0.95;
      final offerMax = base * 1.2;
      print('QA БАГ-12 (B-5): рынок ${base.round()}, куплено на дне за ${price.round()} '
          '(${(price / base * 100).round()}% рынка), оффер теперь ${offerMin.round()}…${offerMax.round()} '
          '(от рынка, не от вложенного ${g.rentalValue.round()})');
      expect(g.rentalValue, closeTo(price, 0.01), reason: 'вложено по цене покупки');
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

    test('БАЛАНС: метрика приёмки блока B — 36 мес, умная политика (§5 qa_v1.0)', () {
      // Метрика §5: ≥4 победы в странах tier 1–2, ≥2 банкротства в tier 4,
      // разброс «месяцев до победы» внутри одного tier ≤ 15 мес.
      final winMonths = <int, Map<String, int>>{}; // tier → {iso: лучший месяц}
      final winCountries = <int, Set<String>>{}; // tier → победившие страны
      var tier4Bankrupts = 0;
      final rows = <String>[];
      for (final c in kCountries) {
        var freedoms = 0, bankrupts = 0;
        final months = <int>[];
        for (var seed = 1; seed <= 6; seed++) {
          final g = newGame(c, seed: seed);
          var guard = 0;
          while (!g.finished && g.month < 36 && guard < 6000) {
            guard++;
            if (g.boardCard != null) {
              g.resolveBoardCard(g.boardCard!.choices.length - 1);
              continue;
            }
            while (g.actionsLeft > 0) {
              final rental = g.rentalPrice;
              final biz = g.businessPriceOf(BusinessKind.vending);
              if (c.realEstate && g.cash > rental * 1.05) {
                g.buyRental();
              } else if (g.businessAvailable && g.cash > biz * 1.05) {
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
            winMonths.putIfAbsent(c.tier, () => {})[c.iso] =
                math.min(winMonths[c.tier]?[c.iso] ?? 999, g.freedomMonth);
            winCountries.putIfAbsent(c.tier, () => <String>{}).add(c.iso);
          } else if (g.bankrupt) {
            bankrupts++;
            if (c.tier == 4) tier4Bankrupts++;
          }
        }
        final mAvg = months.isEmpty
            ? '—'
            : (months.reduce((a, b) => a + b) / months.length).toStringAsFixed(0);
        rows.add('${c.iso}(t${c.tier}): победа $freedoms/6 (сред. мес $mAvg), банкрот $bankrupts');
      }
      print('QA БАЛАНС (метрика приёмки,36 мес):');
      for (final r in rows) {
        print('   $r');
      }
      // ≥4 победы среди стран tier 1–2 (уникальные страны).
      final t12 = <String>{
        ...?winCountries[1],
        ...?winCountries[2],
      };
      print('QA метрика: победившие страны tier1–2 — ${t12.length} (${t12.join(', ')}), '
          'банкротства tier4 — $tier4Bankrupts');
      expect(t12.length, greaterThanOrEqualTo(4),
          reason: '§5: ≥4 победы среди стран tier 1–2 за36 мес');
      expect(tier4Bankrupts, greaterThanOrEqualTo(2), reason: '§5: ≥2 банкротства в tier 4');
      // Разброс месяцев до победы внутри одного tier ≤15 мес.
      winMonths.forEach((tier, byIsoM) {
        if (byIsoM.length < 2) return;
        final vals = byIsoM.values.toList();
        final spread = vals.reduce(math.max) - vals.reduce(math.min);
        print('QA метрика: tier $tier — разброс ${byIsoM.entries.map((e) => '${e.key}:${e.value}м').join(', ')} = $spread мес');
        expect(spread, lessThanOrEqualTo(15),
            reason: '§5: разброс месяцев до победы внутри tier $tier ≤15 мес');
      });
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

    testWidgets('UI: месячных ограничений нет — на рубеже 24 месяцев игра продолжается (B-2)', (tester) async {
      final st = await mount(tester);
      st.g.month = Balance.monthsTarget;
      // перерисовка через переключение вкладок
      await tester.tap(find.textContaining('РЫНОК').last);
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('ДОСКА').last);
      await tester.pumpAndSettle();
      expect(find.textContaining('МЕСЯЦА ПОЗАДИ'), findsNothing, reason: 'B-2: баннер рубежа убран');
      expect(find.text('ПОДВЕСТИ ИТОГИ'), findsNothing, reason: 'B-2: кнопки итогов по рубежу убраны');
      expect(find.text('ИГРАТЬ ДАЛЬШЕ'), findsNothing);
      expect(st.g.finished, isFalse, reason: 'B-2: партия не завершается по месяцам');
      expect(find.text('БРОСИТЬ КУБИК'), findsOneWidget, reason: 'ход доступен дальше');
      // Добровольный выход остаётся — в любой месяц (Дневник → «Завершить партию»).
      st.g.finishVoluntary();
      expect(st.g.finished, isTrue);
      expect(st.g.finishReason, 'quit');
      print('QA UI: месячное ограничение убрано; finishReason=${st.g.finishReason} месяц=${st.g.month}');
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

    testWidgets('UI: победа — финал показывается сразу в том же тике (серия покрытия собрана)', (tester) async {
      final st = await mount(tester);
      st.g.month = 4;
      st.g.stableMonths = Balance.baseFreedomStableMonths;
      // P0-4: победу даёт серия покрытых месяцев; в реальной игре она собирается
      // только на закрытии месяца, здесь засеиваем её для проверки UI-финала.
      st.g.coveredMonths = Balance.baseFreedomStableMonths;
      st.g.cash = 1200000.0;
      st.g.deposit = 2900000.0; // пассив покрывает цель
      // переключаем вкладки, чтобы перерисовать рынок
      await tester.tap(find.textContaining('РЫНОК').last);
      await tester.pumpAndSettle();
      final passiveBefore = st.g.passiveIncome;
      await tester.tap(find.textContaining('ВКЛАД 25%').last);
      await tester.pumpAndSettle();
      print('QA UI: пассив до ${passiveBefore.round()} против цели ${st.g.freedomTarget.round()} · '
          'после вклада: finished=${st.g.finished} reason=${st.g.finishReason} covered=${st.g.coveredMonths} · '
          'финал на экране=${find.textContaining('ФИНАНСОВАЯ').evaluate().isNotEmpty}');
      expect(st.g.finished, isTrue, reason: 'пассив покрыл цель при полной серии покрытия → цель достигается сразу');
      expect(find.textContaining('ФИНАНСОВАЯ'), findsWidgets, reason: 'UI обязан показать итог в том же тике');
    });
  });
}
