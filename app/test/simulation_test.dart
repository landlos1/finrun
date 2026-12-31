import 'dart:math' as math;

import 'package:finrun/data/balance_data.dart';
import 'package:finrun/data/countries_data.dart';
import 'package:finrun/game/engine.dart';
import 'package:flutter_test/flutter_test.dart';

Country byIso(String iso) => kCountries.firstWhere((c) => c.iso == iso);

/// Богатое состояние, чтобы в колоде были доступны все категории и условные карточки.
GameState richState(Country c, {int seed = 7, bool expanded = true}) {
  final g = newGame(c, seed: seed, expanded: expanded);
  g.cash = 100000;
  g.deposit = 10000;
  g.stocks = 10000;
  g.gold = 5000;
  g.rentalValue = 20000;
  g.addBusiness(BusinessKind.repair, 12000);
  g.carValue = 15000;
  g.ownsHome = false;
  g.skills[Skill.career] = 5.0;
  g.skills[Skill.network] = 5.0;
  g.skills[Skill.literacy] = 5.0;
  g.skills[Skill.initiative] = 5.0;
  g.skills[Skill.charisma] = 5.0;
  return g;
}

void main() {
  test('симуляция: один seed воспроизводит одну и ту же последовательность событий и итог партии', () {
    // 1. Последовательность розыгрышей.
    List<String> sequence(int seed) {
      final g = richState(byIso('USA'), seed: seed, expanded: true);
      return [for (var i = 0; i < 120; i++) g.drawEvent()!.id];
    }

    expect(sequence(11), sequence(11));
    expect(sequence(11), isNot(sequence(12)));

    // 2. Полная партия с одной и той же политикой (выбор 0, бросок кубика).
    Map<String, Object> play(int seed, String iso, {bool expanded = true}) {
      final g = newGame(byIso(iso), seed: seed, expanded: expanded);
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
      }
      return {
        'month': g.month,
        'score': g.score,
        'netWorth': g.netWorth.round(),
        'reason': g.finishReason,
        'log': g.log.length,
      };
    }

    expect(play(5, 'CHE'), play(5, 'CHE'));
    expect(play(5, 'CHE', expanded: false), play(5, 'CHE', expanded: false));
  });

  test('симуляция: доли категорий соответствуют весам сложности (tier 1–4) и не зависят от размера колоды', () {
    const draws = 1500;
    final targets = <int, List<double>>{
      1: [Balance.eventToneWeightPositive[0], Balance.eventToneWeightNegative[0], Balance.eventToneWeightChoice[0]],
      2: [Balance.eventToneWeightPositive[1], Balance.eventToneWeightNegative[1], Balance.eventToneWeightChoice[1]],
      3: [Balance.eventToneWeightPositive[2], Balance.eventToneWeightNegative[2], Balance.eventToneWeightChoice[2]],
      4: [Balance.eventToneWeightPositive[3], Balance.eventToneWeightNegative[3], Balance.eventToneWeightChoice[3]],
    };
    final samples = <int, List<double>>{};
    // По одной стране каждого уровня: CHE (1), TUR (2), IND (3), VEN (4).
    for (final iso in ['CHE', 'TUR', 'IND', 'VEN']) {
      final g = richState(byIso(iso), seed: 21, expanded: true);
      final deckSize = g.availableEvents().length;
      final counts = <EventTone, int>{};
      for (var i = 0; i < draws; i++) {
        final ev = g.drawEvent()!;
        counts[ev.tone] = (counts[ev.tone] ?? 0) + 1;
      }
      final shares = [
        (counts[EventTone.positive] ?? 0) / draws,
        (counts[EventTone.negative] ?? 0) / draws,
        (counts[EventTone.choice] ?? 0) / draws,
      ];
      samples[g.c.tier] = shares;
      final target = targets[g.c.tier]!;
      // Номинал весов — вероятность выбора категории до защитных правил; из-за лимита
      // серии негативных и блокировки тяжёлых фактическая доля негатива ниже номинала.
      expect(shares[0], closeTo(target[0], 0.07), reason: '${g.c.iso} (tier ${g.c.tier}): positive ${shares[0].toStringAsFixed(3)} против ${target[0]} (колода $deckSize)');
      expect(shares[2], closeTo(target[2], 0.07), reason: '${g.c.iso} (tier ${g.c.tier}): choice ${shares[2].toStringAsFixed(3)} против ${target[2]} (колода $deckSize)');
      final wN = target[1];
      final expectedNegative = wN * (1 + wN) / (1 + wN + wN * wN); // стационарная доля при лимите «не больше 2 подряд»
      expect(shares[1], inInclusiveRange(expectedNegative - 0.06, wN + 0.02),
          reason: '${g.c.iso} (tier ${g.c.tier}): negative ${shares[1].toStringAsFixed(3)}, ожидание ≈ ${expectedNegative.toStringAsFixed(3)} (номинал $wN)');
      // Сумма долей = 1.
      expect(shares.fold<double>(0, (a, b) => a + b), closeTo(1.0, 1e-9));
    }
    // Чем выше сложность, тем больше доля негативных событий (0.30 → 0.40).
    expect(samples[4]![1], greaterThan(samples[1]![1] + 0.05), reason: 'tier 4 негативнее tier 1');
    expect(samples[4]![0], lessThan(samples[1]![0] - 0.03), reason: 'tier 4 позитива реже, чем tier 1');
  });

  test('симуляция v0.6: каталог бизнесов и аннуитетный кредит — инварианты и осмысленная статистика', () {
    var games = 0;
    var bought = 0;
    var loansTaken = 0;
    var bankrupt = 0;
    var withBusiness = 0;
    var maxBusinesses = 0;
    final reasons = <String, int>{};

    for (final c in kCountries) {
      for (final expanded in [false, true]) {
        for (var seed = 1; seed <= 3; seed++) {
          final g = newGame(c, seed: seed, expanded: expanded);
          var guard = 0;
          var loanTriedMonth = -1;
          while (!g.finished && guard < 8000) {
            guard++;
            final card = g.boardCard;
            if (card != null) {
              g.resolveBoardCard(0);
            } else if (g.month >= g.monthsTarget) {
              g.finishVoluntary();
            } else if (g.actionsLeft > 0) {
              // Политика: покупаем самый дешёвый доступный по наличным бизнес; если
              // банк доступен и кредита ещё нет — пробуем занять недостающее раз в месяц.
              final prices = {for (final k in BusinessKind.values) k: g.businessPriceOf(k)};
              final affordable = prices.entries.where((e) => g.businessAvailable && e.value <= g.cash + 1e-6).toList();
              if (affordable.isNotEmpty) {
                affordable.sort((a, b) => a.value.compareTo(b.value));
                final before = g.businesses.length;
                g.buyBusiness(affordable.first.key);
                if (g.businesses.length > before) bought++;
                if (g.businesses.length == before) g.rollBoardDice();
              } else if (g.bankAvailable && g.bankLoan <= 0.01 && g.maxLoanAmount > 1 && loanTriedMonth != g.month) {
                loanTriedMonth = g.month;
                final cheapest = prices.values.reduce(math.min);
                final need = (cheapest - g.cash).clamp(1.0, g.maxLoanAmount).toDouble();
                final beforeLoan = g.bankLoan;
                if (g.takeLoan(need, termMonths: 12) && g.bankLoan > beforeLoan) {
                  loansTaken++;
                } else {
                  g.rollBoardDice();
                }
              } else {
                g.rollBoardDice();
              }
            } else {
              g.rollBoardDice();
            }
            // Инварианты бизнесов и кредита на каждом шаге.
            expect(g.cash, greaterThanOrEqualTo(-1e-9), reason: '${c.iso} seed=$seed expanded=$expanded: cash < 0');
            expect(g.netWorth.isFinite, isTrue);
            expect(g.businessValue, greaterThanOrEqualTo(-1e-6));
            expect(g.bankLoan, greaterThanOrEqualTo(0));
            expect(g.bankMonthsLeft, inInclusiveRange(0, 24));
            if (g.bankLoan <= 0.01) {
              expect(g.bankMonthsLeft, 0, reason: 'без долга не остаётся платежей');
              expect(g.bankPayment, 0);
            } else {
              expect(g.bankMonthsLeft, greaterThan(0));
              expect(g.bankPayment, greaterThan(0));
              expect(g.bankPaymentMonthly, greaterThan(0));
            }
            for (final b in g.businesses) {
              expect(b.monthsOwned, greaterThanOrEqualTo(0));
              expect(b.boostMonths, greaterThanOrEqualTo(0));
              expect(b.boostPct.abs(), lessThanOrEqualTo(1.0), reason: 'буст прибыли в разумных пределах');
            }
          }
          expect(g.finished, isTrue, reason: '${c.iso} seed=$seed expanded=$expanded не завершилась');
          games++;
          if (g.bankrupt) bankrupt++;
          if (g.businesses.isNotEmpty && !g.bankrupt) withBusiness++;
          if (g.businesses.length > maxBusinesses) maxBusinesses = g.businesses.length;
          reasons[g.finishReason] = (reasons[g.finishReason] ?? 0) + 1;
        }
      }
    }

    // ignore: avoid_print
    print('СИМУЛЯЦИЯ v0.6: партий $games · куплено бизнесов $bought · кредитов взято $loansTaken · '
        'банкротств $bankrupt · с бизнесом к финалу $withBusiness · максимум бизнесов $maxBusinesses · причины $reasons');
    expect(games, 72);
    expect(bought, greaterThan(0), reason: 'политика должна покупать бизнесы хотя бы в части партий');
    expect(loansTaken, greaterThan(0), reason: 'банковский кредит должен выдаваться в странах с банком');
    expect(maxBusinesses, greaterThanOrEqualTo(1));
  });

  test('симуляция: серия партий — все доходят до финала, тяжёлые события не идут подряд, статистика осмысленна', () {
    final summary = <String>[];
    var totalGames = 0;
    var bankrupt = 0;
    var freedom = 0;
    var heavyChecks = 0;
    var heavyViolations = 0;
    final scores = <int>[];
    final netWorths = <double>[];

    for (final c in kCountries) {
      for (final expanded in [false, true]) {
        for (var seed = 1; seed <= 4; seed++) {
          final g = newGame(c, seed: seed, expanded: expanded);
          const boardCardIds = {'doodad', 'market_business', 'market_move', 'market_rate', 'market_rental',
            'market_stocks_buyer', 'opp_business', 'opp_deposit', 'opp_realty', 'opp_stocks', 'rest_pause'};
          var lastEventHeavy = false;
          var guard = 0;
          while (!g.finished && guard < 8000) {
            guard++;
            final card = g.boardCard;
            if (card != null) {
              if (!boardCardIds.contains(card.id)) {
                if (lastEventHeavy && card.heavy) heavyViolations++;
                heavyChecks++;
                lastEventHeavy = card.heavy;
              }
              g.resolveBoardCard(0);
            } else if (g.month >= g.monthsTarget) {
              g.finishVoluntary();
            } else {
              g.rollBoardDice();
            }
            expect(g.cash, greaterThanOrEqualTo(-1e-9), reason: '${c.iso} seed=$seed expanded=$expanded');
          }
          expect(g.finished, isTrue, reason: '${c.iso} seed=$seed expanded=$expanded не завершилась');
          totalGames++;
          if (g.bankrupt) bankrupt++;
          if (g.freedom) freedom++;
          scores.add(g.score);
          netWorths.add(g.netWorth);
          // Счётчики категорий в партии согласованы с журналом событий.
          final totalTones = g.eventToneCounts.values.fold<int>(0, (a, b) => a + b);
          expect(totalTones, lessThanOrEqualTo(heavyChecks));
        }
      }
    }

    final avgScore = scores.reduce((a, b) => a + b) / scores.length;
    final meanNw = netWorths.reduce((a, b) => a + b) / netWorths.length;
    final variance = netWorths.map((x) => math.pow(x - meanNw, 2)).reduce((a, b) => a + b) / netWorths.length;
    summary.add('партий: $totalGames · банкротств: $bankrupt (${(100 * bankrupt / totalGames).toStringAsFixed(0)}%) · '
        'свобода: $freedom · средний балл: ${avgScore.toStringAsFixed(1)} · разброс капитала (σ): ${math.sqrt(variance).round()}');
    // ignore: avoid_print
    print('СИМУЛЯЦИЯ: ${summary.join(' | ')} · проверок тяжёлых серий: $heavyChecks');

    expect(totalGames, 96);
    expect(heavyViolations, 0, reason: 'два тяжёлых события подряд в реальных партиях');
    expect(bankrupt / totalGames, lessThan(0.85), reason: 'стратегия «всегда выбор 0» не должна всегда приводить к банкротству');
    expect(avgScore, inInclusiveRange(5, 90));
    expect(math.sqrt(variance), greaterThan(0), reason: 'капитал к финалу должен различаться между странами/seed');
    expect(scores.every((s) => s >= 0 && s <= 100), isTrue);
  });
}
