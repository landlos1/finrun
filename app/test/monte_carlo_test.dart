import 'package:finrun/data/balance_data.dart';
import 'package:finrun/data/countries_data.dart';
import 'package:finrun/game/engine.dart';
import 'package:finrun/game/events.dart';
import 'package:flutter_test/flutter_test.dart';

Country byIso(String iso) => kCountries.firstWhere((c) => c.iso == iso);

/// Богатое состояние: доступны все категории и условные карточки.
GameState richState(Country c, {int seed = 21, bool expanded = true}) {
  final g = newGame(c, seed: seed, expanded: expanded);
  g.cash = 100000;
  g.deposit = 10000;
  g.stocks = 10000;
  g.gold = 5000;
  g.rentalValue = 20000;
  for (final k in BusinessKind.values) {
    g.addBusiness(k, 8000);
  }
  g.carValue = 15000;
  for (final s in Skill.values) {
    g.skills[s] = 5.0;
  }
  if (c.stockMarket == false) g.stocks = 0;
  if (expanded) g.insurancePolicies.add(InsuranceKind.health);
  return g;
}

GameEvent _card(String id, double weight, EventTone tone, {int cooldown = 0}) => GameEvent(
      id: id,
      title: id,
      text: '',
      tone: tone,
      weight: weight,
      cooldown: cooldown,
      choices: [EventChoice('Ок', (g) {}, result: 'ок')],
    );

void main() {
  test('Монте-Карло: 100 000 розыгрышей на каждую сложность — категории по toneWeights, веса и защитные правила', () {
    const draws = 100000;
    // По одной стране каждого уровня: CHE (1), TUR (2), IND (3), VEN (4).
    for (final iso in ['CHE', 'TUR', 'IND', 'VEN']) {
      final g = richState(byIso(iso));
      final tier = g.c.tier;
      final deck = g.availableEvents();
      final wP = Balance.eventToneWeightPositive[tier - 1];
      final wN = Balance.eventToneWeightNegative[tier - 1];
      final wC = Balance.eventToneWeightChoice[tier - 1];
      // Стационарные доли с учётом лимита negativeRunLimit = 2: после двух негативных
      // подряд следующий выбор идёт только среди не-негативных с весами wP : wC.
      final pi0 = 1 / (1 + wN + wN * wN);
      final pi1 = pi0 * wN;
      final pi2 = pi0 * wN * wN;
      final nonNeg = wP + wC;
      final expN = (pi0 + pi1) * wN;
      final expP = (pi0 + pi1) * wP + pi2 * (wP / nonNeg);
      final expC = (pi0 + pi1) * wC + pi2 * (wC / nonNeg);
      expect(expN + expP + expC, closeTo(1.0, 1e-9));

      final obs = {EventTone.positive: 0, EventTone.negative: 0, EventTone.choice: 0};
      final nom = {EventTone.positive: 0, EventTone.negative: 0, EventTone.choice: 0};
      var nominalSteps = 0;
      final history = <EventTone>[];
      var lastWasHeavy = false;
      var heavyCount = 0;
      var heavyViolations = 0;
      final recentIds = <String>[];
      var cooldownViolations = 0;
      var runViolations = 0;

      for (var i = 0; i < draws; i++) {
        final forced = history.length >= 2 &&
            history[history.length - 1] == EventTone.negative &&
            history[history.length - 2] == EventTone.negative;
        final e = g.drawEvent(deck: deck)!;
        final rc = e.cooldown >= 0 ? e.cooldown : Balance.eventCooldown;
        if (rc > 0 && recentIds.length >= rc && recentIds.sublist(recentIds.length - rc).contains(e.id)) {
          cooldownViolations++;
        }
        if (lastWasHeavy && e.heavy) heavyViolations++;
        if (forced && e.tone == EventTone.negative) runViolations++;
        if (!forced) {
          nominalSteps++;
          nom[e.tone] = nom[e.tone]! + 1;
        }
        obs[e.tone] = obs[e.tone]! + 1;
        history.add(e.tone);
        if (e.heavy) {
          lastWasHeavy = true;
          heavyCount++;
        } else {
          lastWasHeavy = false;
        }
        recentIds.add(e.id);
        if (recentIds.length > 12) recentIds.removeAt(0);
      }

      double share(int v) => v / draws;
      final pObs = share(obs[EventTone.positive]!);
      final nObs = share(obs[EventTone.negative]!);
      final cObs = share(obs[EventTone.choice]!);
      // 1. Фактические доли категорий (после защитных правил) — ±1 п.п. от стационарных.
      expect(pObs, closeTo(expP, 0.01), reason: '$iso tier $tier positive: $pObs vs $expP');
      expect(nObs, closeTo(expN, 0.01), reason: '$iso tier $tier negative: $nObs vs $expN');
      expect(cObs, closeTo(expC, 0.01), reason: '$iso tier $tier choice: $cObs vs $expC');
      // 2. На шагах без ограничений сырой выбор категории равен toneWeights (±1 п.п.).
      expect(nom[EventTone.positive]! / nominalSteps, closeTo(wP, 0.01), reason: '$iso tier $tier raw positive');
      expect(nom[EventTone.negative]! / nominalSteps, closeTo(wN, 0.01), reason: '$iso tier $tier raw negative');
      expect(nom[EventTone.choice]! / nominalSteps, closeTo(wC, 0.01), reason: '$iso tier $tier raw choice');
      // 3. Защитные правила не нарушаются.
      expect(cooldownViolations, 0, reason: '$iso: карточка выпала внутри кулдауна');
      expect(heavyViolations, 0, reason: '$iso: два тяжёлых подряд');
      expect(runViolations, 0, reason: '$iso: три негативных подряд');
      expect(heavyCount, greaterThan(0), reason: '$iso: в колоде есть тяжёлые карточки');
    }
  }, timeout: const Timeout(Duration(minutes: 5)));

  test('веса карточек: доли внутри категории равны weight / Σweight, кулдаун перенормирует пул', () {
    const draws = 60000;
    final g = richState(byIso('CHE'));
    final deck = [
      _card('a', 2, EventTone.choice),
      _card('b', 3, EventTone.choice),
      _card('c', 5, EventTone.choice),
    ];
    final counts = <String, int>{'a': 0, 'b': 0, 'c': 0};
    for (var i = 0; i < draws; i++) {
      final e = g.drawEvent(deck: deck)!;
      counts[e.id] = counts[e.id]! + 1;
    }
    expect(counts['a']! / draws, closeTo(0.20, 0.01));
    expect(counts['b']! / draws, closeTo(0.30, 0.01));
    expect(counts['c']! / draws, closeTo(0.50, 0.01));

    // Кулдаун 1 у карточки A: сразу после A она исключается, пул перенормируется на B:C = 1:2.
    final g2 = richState(byIso('CHE'));
    final deck2 = [
      _card('a', 1, EventTone.choice, cooldown: 1),
      _card('b', 1, EventTone.choice),
      _card('c', 2, EventTone.choice),
    ];
    var prev = '';
    var afterA = 0;
    var nextB = 0;
    var nextC = 0;
    var aRepeats = 0;
    for (var i = 0; i < draws; i++) {
      final e = g2.drawEvent(deck: deck2)!;
      if (prev == 'a') {
        afterA++;
        if (e.id == 'b') nextB++;
        if (e.id == 'c') nextC++;
        if (e.id == 'a') aRepeats++;
      }
      prev = e.id;
    }
    expect(aRepeats, 0, reason: 'после A карточка A на кулдауне');
    expect(afterA, greaterThan(1000));
    expect(nextB / afterA, closeTo(1 / 3, 0.02), reason: 'перенормировка B:C = 1:2');
    expect(nextC / afterA, closeTo(2 / 3, 0.02), reason: 'перенормировка B:C = 1:2');
  });

  test('малый пул: при полном кулдауне берётся самая давняя карточка, повторов подряд нет', () {
    final g = richState(byIso('CHE'));
    final deck = [
      _card('a', 1, EventTone.choice, cooldown: 6),
      _card('b', 1, EventTone.choice, cooldown: 6),
      _card('c', 1, EventTone.choice, cooldown: 6),
    ];
    final ids = [for (var i = 0; i < 30; i++) g.drawEvent(deck: deck)!.id];
    for (var i = 1; i < ids.length; i++) {
      expect(ids[i], isNot(ids[i - 1]), reason: 'одна и та же карточка не должна выпадать подряд');
    }
    expect(ids.toSet(), {'a', 'b', 'c'}, reason: 'кулдаун ослабляется ступенчато, а не блокирует колоду');
    // Первые три розыгрыша — все три карточки без повторов.
    expect(ids.take(3).toSet().length, 3);
  });

  test('инвариант: у каждой карточки явный вес из balance.json (events.cardWeights), все id покрыты', () {
    final seen = <String, GameEvent>{};
    for (final c in kCountries) {
      for (final expanded in [false, true]) {
        // Богатое состояние + состояние без наличных (открывает g_credit_offer).
        for (final g in [
          richState(c, expanded: expanded),
          richState(c, expanded: expanded)..cash = 0,
          richState(c, expanded: expanded)..mortgageDebt = 50000,
        ]) {
          for (final e in buildEventDeck(g)) {
            expect(e.weight, greaterThan(0), reason: '${e.id}: вес должен быть положительным');
            expect(Balance.eventCardWeights.containsKey(e.id), isTrue, reason: '${e.id}: нет явного веса в balance.json → events.cardWeights');
            expect(e.weight, closeTo(Balance.eventCardWeights[e.id]!, 1e-9), reason: '${e.id}: вес карточки должен совпадать с balance.json');
            seen[e.id] = e;
          }
        }
      }
    }
    expect(seen.length, 79, reason: 'все 79 карточек каталога (63 v0.9 + 16 v1.0) имеют явный вес');
    expect(Balance.eventCardWeights.keys.toSet(), seen.keys.toSet(), reason: 'в events.cardWeights нет лишних или забытых id');
    for (final tone in EventTone.values) {
      final cards = seen.values.where((e) => e.tone == tone).toList();
      expect(cards, isNotEmpty);
      final total = cards.fold<double>(0, (a, e) => a + e.weight);
      expect(total, greaterThan(0), reason: 'сумма весов категории $tone положительна');
      for (final e in cards) {
        expect(e.weight / total, inExclusiveRange(0.0, 1.0), reason: '${e.id}: доля внутри категории');
      }
    }
  });
}
