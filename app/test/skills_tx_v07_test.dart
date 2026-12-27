import 'dart:convert';
import 'dart:io';

import 'package:finrun/data/balance_data.dart';
import 'package:finrun/data/countries_data.dart';
import 'package:finrun/game/engine.dart';
import 'package:flutter_test/flutter_test.dart';

Country byIso(String iso) => kCountries.firstWhere((c) => c.iso == iso);

void main() {
  group('проверки навыков v0.7: формула 35% + 10 п.п. × (уровень − порог), 15…85%', () {
    test('шанс успеха: ниже порога, на пороге, выше порога и пределы 15…85%', () {
      final g = newGame(byIso('USA'), seed: 1);
      const threshold = 4.0;
      final cases = <double, double>{
        0.0: 0.15, // 35% − 40 п.п. = −5% → нижний предел 15%
        1.0: 0.15,
        2.0: 0.15, // 35% − 20 п.п. = 15%
        2.5: 0.20,
        3.0: 0.25,
        4.0: 0.35, // на пороге — 35%
        5.0: 0.45,
        6.0: 0.55,
        8.0: 0.75,
        9.0: 0.85,
        10.0: 0.85, // верхний предел 85%
      };
      for (final e in cases.entries) {
        g.skills[Skill.literacy] = e.key;
        expect(g.skillChance(Skill.literacy, threshold), closeTo(e.value, 1e-9), reason: 'уровень ${e.key}');
      }
      // Порог не обязан быть целым: при уровне 4.5 и пороге 4.5 — снова 35%.
      g.skills[Skill.network] = 4.5;
      expect(g.skillChance(Skill.network, 4.5), closeTo(0.35, 1e-9));
      expect(g.skillChance(Skill.network, 5.0), closeTo(0.30, 1e-9));
      // Константы формулы — из balance.json.
      expect(Balance.skillCheckBaseChance, 0.35);
      expect(Balance.skillCheckPerLevelPp, 0.10);
      expect(Balance.skillCheckMinChance, 0.15);
      expect(Balance.skillCheckMaxChance, 0.85);
    });

    test('смягчение ущерба: 5% за 1.0 выше порога, максимум 25%, ниже порога — 0', () {
      final g = newGame(byIso('USA'), seed: 1);
      const t = 4.0;
      g.skills[Skill.literacy] = 2.0;
      expect(g.skillMitigation(Skill.literacy, t), 0.0);
      g.skills[Skill.literacy] = 4.0;
      expect(g.skillMitigation(Skill.literacy, t), 0.0);
      g.skills[Skill.literacy] = 5.0;
      expect(g.skillMitigation(Skill.literacy, t), closeTo(0.05, 1e-9));
      g.skills[Skill.literacy] = 6.5;
      expect(g.skillMitigation(Skill.literacy, t), closeTo(0.125, 1e-9));
      g.skills[Skill.literacy] = 9.0;
      expect(g.skillMitigation(Skill.literacy, t), closeTo(0.25, 1e-9));
      g.skills[Skill.literacy] = 10.0;
      expect(g.skillMitigation(Skill.literacy, t), closeTo(0.25, 1e-9), reason: 'потолок −25%');
      expect(Balance.skillMitigationPerLevelPct, 5.0);
      expect(Balance.skillMitigationMaxPct, 25.0);

      // Ущерб 1000: без навыка — 1000, +1.0 выше порога — 950, +2.0 — 900, потолок — 750.
      g.skills[Skill.literacy] = 3.0;
      expect(g.mitigatedLoss(1000, Skill.literacy, t), closeTo(1000, 1e-9));
      g.skills[Skill.literacy] = 5.0;
      expect(g.mitigatedLoss(1000, Skill.literacy, t), closeTo(950, 1e-9));
      g.skills[Skill.literacy] = 6.0;
      expect(g.mitigatedLoss(1000, Skill.literacy, t), closeTo(900, 1e-9));
      g.skills[Skill.literacy] = 10.0;
      expect(g.mitigatedLoss(1000, Skill.literacy, t), closeTo(750, 1e-9));
    });

    test('rollSkill: воспроизводимость по seed и соответствие шансу; результат пишется в журнал', () {
      // На уровне 6 против порога 4 шанс 55%: на 20 000 бросков доля успехов ≈ 55%.
      final g = newGame(byIso('USA'), seed: 123)..skills[Skill.literacy] = 6.0;
      const n = 20000;
      var wins = 0;
      for (var i = 0; i < n; i++) {
        if (g.rollSkill(Skill.literacy, 4.0)) wins++;
      }
      final share = wins / n;
      expect(share, closeTo(0.55, 0.015), reason: 'доля успехов $share при шансе 55%');

      // Воспроизводимость: одинаковый seed → одинаковая последовательность исходов.
      List<bool> seq(int seed) {
        final x = newGame(byIso('USA'), seed: seed)..skills[Skill.literacy] = 6.0;
        return [for (var i = 0; i < 200; i++) x.rollSkill(Skill.literacy, 4.0)];
      }

      expect(seq(7), seq(7));
      expect(seq(7), isNot(seq(8)));

      // Журнал результата проверки: навык, порог, шанс, успех/неудача.
      final g2 = newGame(byIso('USA'), seed: 1)..skills[Skill.network] = 6.5;
      g2.logSkillCheck(Skill.network, 4.5, true, 'удалось выторговать +14%');
      final entry = g2.log.last;
      expect(entry.text, contains('Проверка «Связи»'));
      expect(entry.text, contains('6.5'));
      expect(entry.text, contains('4.5'));
      expect(entry.text, contains('шанс 55%'));
      expect(entry.text, contains('успех'));
      expect(entry.text, contains('удалось выторговать +14%'));
      g2.logSkillCheck(Skill.network, 4.5, false, 'оффер остался +10%');
      expect(g2.log.last.text, contains('неудача'));
      expect(g2.log.last.text, contains('оффер остался +10%'));
    });
  });

  group('транзакционный API v0.7: preview → confirm → apply once → журнал', () {
    test('акции: предпросмотр совпадает с применением, повторное подтверждение невозможно', () {
      final g = newGame(byIso('USA'), seed: 1)..cash = 50000;
      final price = g.stockUnitPrice;
      final q = g.previewStockTrade(buy: true, steps: 5);
      expect(q.canApply, isTrue);
      expect(q.blockReason, isNull);
      expect(q.amount, closeTo(price * 5, 0.01));
      expect(q.cashBefore, 50000);
      expect(q.cashAfter, closeTo(50000 - price * 5, 0.01));
      expect(q.assetBefore, 0);
      expect(q.assetAfter, closeTo(price * 5, 0.01));
      expect(q.fee, 0);
      expect(q.actionCost, 1);
      expect(q.applied, isFalse);
      // Предпросмотр состояние не меняет.
      expect(g.cash, 50000);
      expect(g.stocks, 0);
      expect(g.actionsLeft, Balance.actionsPerMonth);

      final logBefore = g.log.length;
      expect(g.confirmTrade(q), isTrue);
      expect(q.applied, isTrue);
      expect(g.cash, closeTo(q.cashAfter, 0.01));
      expect(g.stocks, closeTo(q.assetAfter, 0.01));
      expect(g.actionsLeft, Balance.actionsPerMonth - 1);
      expect(g.log.length, logBefore + 1, reason: 'одна запись в журнал на сделку');
      expect(g.log.last.text, contains('Купил акции'));

      // Повторное подтверждение того же предложения: false и никаких изменений.
      final cashAfter = g.cash;
      final stocksAfter = g.stocks;
      expect(g.confirmTrade(q), isFalse);
      expect(g.cash, cashAfter);
      expect(g.stocks, stocksAfter);
      expect(g.actionsLeft, Balance.actionsPerMonth - 1);
      expect(g.log.length, logBefore + 1, reason: 'повторный confirm ничего не пишет и не списывает');

      // Продажа: сумма = min(портфель, steps × цена), спред 5% один раз.
      g.actionsLeft = 2;
      final steps = (g.stocks / g.stockUnitPrice).ceil();
      final sell = g.previewStockTrade(buy: false, steps: steps);
      expect(sell.canApply, isTrue);
      expect(sell.amount, closeTo(g.stocks, 0.01));
      expect(sell.fee, closeTo(sell.amount * Balance.saleSpreadStocksPct / 100, 0.01));
      expect(sell.cashAfter, closeTo(g.cash + sell.amount - sell.fee, 0.01));
      expect(sell.assetAfter, closeTo(0, 0.01));
      final cashBeforeSell = g.cash;
      expect(g.confirmTrade(sell), isTrue);
      expect(g.stocks, closeTo(0, 0.01));
      expect(g.cash, closeTo(cashBeforeSell + sell.amount - sell.fee, 0.01));
      expect(g.actionsLeft, 1);
      expect(g.confirmTrade(sell), isFalse, reason: 'второй раз та же продажа не проходит');
      expect(g.cash, closeTo(cashBeforeSell + sell.amount - sell.fee, 0.01));
    });

    test('акции и золото: причины блокировки и отказ без изменения состояния', () {
      final g = newGame(byIso('USA'), seed: 1)..cash = 50000;
      // 0 шагов — кнопка неактивна с понятной причиной.
      final zero = g.previewStockTrade(buy: true, steps: 0);
      expect(zero.canApply, isFalse);
      expect(zero.blockReason, contains('Выберите количество'));
      expect(g.confirmTrade(zero), isFalse);
      expect(g.cash, 50000);
      expect(g.actionsLeft, Balance.actionsPerMonth);
      expect(g.log.last.text, contains('Сделка не проведена'));

      // Недостаточно наличных.
      g.cash = 100;
      final poor = g.previewStockTrade(buy: true, steps: 1);
      expect(poor.canApply, isFalse);
      expect(poor.blockReason, contains('Недостаточно наличных'));
      expect(g.confirmTrade(poor), isFalse);
      expect(g.cash, 100);
      expect(g.actionsLeft, Balance.actionsPerMonth);

      // Нет действий.
      g.cash = 50000;
      g.actionsLeft = 0;
      final noAp = g.previewStockTrade(buy: true, steps: 1);
      expect(noAp.canApply, isFalse);
      expect(noAp.blockReason, contains('Действия в этом месяце закончились'));
      expect(g.confirmTrade(noAp), isFalse);
      expect(g.cash, 50000);
      expect(g.stocks, 0);
      g.actionsLeft = 2;

      // Нет рынка акций (Туркменистан).
      final tkm = newGame(byIso('TKM'), seed: 1)..cash = 50000;
      expect(byIso('TKM').stockMarket, isFalse);
      final noMarket = tkm.previewStockTrade(buy: true, steps: 1);
      expect(noMarket.canApply, isFalse);
      expect(noMarket.blockReason, contains('нет рынка акций'));
      expect(tkm.confirmTrade(noMarket), isFalse);
      expect(tkm.stocks, 0);

      // Золото: шаг 5% оклада, покупка/продажа, спред 3%.
      final gg = newGame(byIso('USA'), seed: 1)..cash = 50000;
      final step = gg.tradeStep;
      final gBuy = gg.previewGoldTrade(buy: true, steps: 2);
      expect(gBuy.canApply, isTrue);
      expect(gBuy.amount, closeTo(step * 2, 0.01));
      expect(gBuy.steps, 2);
      expect(gBuy.cashAfter, closeTo(50000 - step * 2, 0.01));
      expect(gBuy.fee, 0);
      expect(gg.confirmTrade(gBuy), isTrue);
      expect(gg.gold, closeTo(step * 2, 0.01));
      expect(gg.cash, closeTo(50000 - step * 2, 0.01));
      expect(gg.actionsLeft, Balance.actionsPerMonth - 1);
      expect(gg.confirmTrade(gBuy), isFalse, reason: 'повторное подтверждение покупки золота отклонено');
      expect(gg.gold, closeTo(step * 2, 0.01));

      final gSell = gg.previewGoldTrade(buy: false, steps: 2);
      expect(gSell.canApply, isTrue);
      expect(gSell.amount, closeTo(step * 2, 0.01));
      expect(gSell.fee, closeTo(step * 2 * Balance.saleSpreadGoldPct / 100, 0.01));
      expect(gSell.cashAfter, closeTo(gg.cash + gSell.amount - gSell.fee, 0.01));
      expect(gg.confirmTrade(gSell), isTrue);
      expect(gg.gold, closeTo(0, 0.01));
      expect(gg.cash, closeTo(50000 - gSell.amount * Balance.saleSpreadGoldPct / 100, 0.01));

      // Продавать нечего (действия ещё есть, но золота нет).
      gg.actionsLeft = 2;
      final gEmpty = gg.previewGoldTrade(buy: false, steps: 1);
      expect(gEmpty.canApply, isFalse);
      expect(gEmpty.blockReason, contains('Золота и валюты нет'));
    });

    test('бизнес: предпросмотр покупки, подтверждение ровно один раз, отказ без изменений', () {
      final g = newGame(byIso('USA'), seed: 1)..cash = 100000;
      final price = g.businessPriceOf(BusinessKind.vending);
      final q = g.previewBusinessPurchase(BusinessKind.vending);
      expect(q.asset, 'business');
      expect(q.businessKind, BusinessKind.vending);
      expect(q.canApply, isTrue);
      expect(q.amount, closeTo(price, 0.01));
      expect(q.cashAfter, closeTo(100000 - price, 0.01));
      expect(q.assetBefore, 0);
      expect(q.assetAfter, closeTo(price, 0.01));
      expect(q.steps, 0);
      expect(g.businesses, isEmpty);

      final logBefore = g.log.length;
      expect(g.confirmTrade(q), isTrue);
      expect(g.businesses.length, 1);
      expect(g.businesses.single.kind, BusinessKind.vending);
      expect(g.cash, closeTo(100000 - price, 0.01));
      expect(g.actionsLeft, Balance.actionsPerMonth - 1);
      expect(g.log.length, logBefore + 1);
      expect(q.applied, isTrue);

      // Повторное подтверждение того же предложения — нельзя (в т. ч. двойной клик).
      expect(g.confirmTrade(q), isFalse);
      expect(g.businesses.length, 1);
      expect(g.actionsLeft, Balance.actionsPerMonth - 1);
      expect(g.log.length, logBefore + 1);

      // Не хватает наличных: причина и отказ без списаний.
      final g2 = newGame(byIso('USA'), seed: 1)..cash = 100;
      final poor = g2.previewBusinessPurchase(BusinessKind.coffee);
      expect(poor.canApply, isFalse);
      expect(poor.blockReason, contains('Не хватает наличных'));
      expect(g2.confirmTrade(poor), isFalse);
      expect(g2.businesses, isEmpty);
      expect(g2.cash, 100);
      expect(g2.actionsLeft, Balance.actionsPerMonth);
      expect(g2.log.last.text, contains('Сделка не проведена'));

      // КНДР: частный бизнес недоступен.
      final prk = newGame(byIso('PRK'), seed: 1)..cash = 100000;
      final qPrk = prk.previewBusinessPurchase(BusinessKind.vending);
      expect(qPrk.canApply, isFalse);
      expect(qPrk.blockReason, contains('недоступен'));
      expect(prk.confirmTrade(qPrk), isFalse);
      expect(prk.businesses, isEmpty);
    });

    test('устаревшее предложение: после изменения состояния confirm отклоняется без списаний', () {
      final g = newGame(byIso('USA'), seed: 1)..cash = 50000;
      final q = g.previewStockTrade(buy: true, steps: 10);
      expect(q.canApply, isTrue);
      // Состояние изменилось (например, игрок успел положить наличные на вклад).
      final placed = g.cash;
      g.depositAdd(g.cash);
      expect(g.cash, closeTo(0, 0.01));
      final cashNow = g.cash;
      final stocksNow = g.stocks;
      final actionsNow = g.actionsLeft;
      expect(g.confirmTrade(q), isFalse, reason: 'старое предложение не должно списывать деньги');
      expect(g.cash, cashNow);
      expect(g.stocks, stocksNow);
      expect(g.actionsLeft, actionsNow);
      expect(g.deposit, closeTo(placed, 0.01));
      expect(g.log.last.text, contains('Сделка не проведена'));
      expect(q.applied, isFalse);
    });
  });

  group('единицы измерения v0.7: balance.json → генератор → Balance', () {
    test('units.map покрывает все числовые константы, коды описаны в legend', () {
      final raw = jsonDecode(File('../data/balance.json').readAsStringSync()) as Map<String, dynamic>;
      final units = raw['units'] as Map<String, dynamic>;
      final legend = (units['legend'] as Map<String, dynamic>).cast<String, String>();
      final map = (units['map'] as Map<String, dynamic>).cast<String, String>();
      expect(Balance.unitLegend, legend);
      expect(Balance.unitMap, map);

      // Все коды единиц описаны в легенде.
      for (final code in map.values.toSet()) {
        expect(legend.containsKey(code), isTrue, reason: 'нет описания единицы $code');
      }

      // Каждый числовой лист balance.json (кроме meta и units) описан в units.map.
      const flatMaps = {'events.cardWeights'};
      bool isNum(Object? v) => v is num;
      final leaves = <String>{};
      void walk(Object? o, String prefix) {
        if (o is List) {
          final flatNums = o.isNotEmpty && o.every(isNum);
          final flatMapsList = o.isNotEmpty && o.every((x) => x is Map && x.isNotEmpty && x.values.every(isNum));
          expect(flatNums || flatMapsList, isTrue, reason: 'неожиданный список в units-проверке: $prefix');
          leaves.add(prefix);
        } else if (o is Map) {
          if (flatMaps.contains(prefix)) {
            expect(o.values.every(isNum), isTrue, reason: 'карта весов должна быть числовой: $prefix');
            leaves.add(prefix);
          } else {
            for (final e in o.entries) {
              walk(e.value, prefix.isEmpty ? '${e.key}' : '$prefix.${e.key}');
            }
          }
        } else if (isNum(o)) {
          leaves.add(prefix);
        }
      }

      for (final e in raw.entries) {
        if (e.key == 'meta' || e.key == 'units') continue;
        walk(e.value, e.key);
      }

      expect(map.keys.toSet(), leaves, reason: 'units.map должен описывать ровно все числовые листья balance.json');

      // Ключевые ставки: период и база зафиксированы явно.
      const expected = {
        'assets.stockDividendPct': 'annual_pct',
        'assets.homeOwnershipCostPct': 'annual_pct',
        'assets.rentalRepairPct': 'annual_pct',
        'car.ownershipCostPct': 'annual_pct',
        'car.depreciationAnnualPct': 'annual_pct',
        'inflation.worldInflationAnchorPct': 'annual_pct',
        'expansion.cardAprPct': 'annual_pct',
        'expansion.mfiAprPct': 'annual_pct',
        'assets.depositBonusCapPct': 'annual_pp',
        'events.depositPromoBonusPct': 'annual_pp',
        'skills.careerAnnualGrowthPct': 'annual_pct',
        'business.baseMonthlyPct': 'monthly_pct',
        'business.priceMonths': 'months',
        'credit.maxDtiBase': 'share',
        'credit.maxPti': 'share',
        'assets.saleSpreadStocksPct': 'percent',
        'events.cardWeights': 'weight',
        'skills.checkBaseChance': 'share',
      };
      expected.forEach((k, v) => expect(map[k], v, reason: k));
    });
  });
}
