import 'package:finrun/data/balance_data.dart';
import 'package:finrun/data/countries_data.dart';
import 'package:finrun/game/engine.dart';
import 'package:finrun/game/events.dart';
import 'package:flutter_test/flutter_test.dart';

Country byIso(String iso) => kCountries.firstWhere((c) => c.iso == iso);

/// Прожить один месяц: встать на 8 и бросить 2 → получка на 10 (без карточки клетки).
void advanceMonth(GameState g) {
  g.boardPos = 5;
  g.rollBoardDice(forced: 2);
  if (g.boardCard != null) g.resolveBoardCard(1);
}

GameEvent eventById(GameState g, String id) => buildEventDeck(g).firstWhere((e) => e.id == id);

Set<String> availIds(GameState g) => g.availableEvents().map((e) => e.id).toSet();

void main() {
  group('бизнесы v0.6: 7 видов, чистая прибыль после OPEX', () {
    test('каталог: цена, риск, навык и этап запуска у каждого вида свои', () {
      final g = newGame(byIso('USA'), seed: 1)..cash = 1000000;
      // 7 видов, массивы balance.json согласованы по длине.
      expect(BusinessKind.values.length, 7);
      expect(Balance.businessPriceMonths.length, 7);
      expect(Balance.businessBaseMonthlyPct.length, 7);
      expect(Balance.businessMonthlySigmaPct.length, 7);
      expect(Balance.businessMinMonthlyPct.length, 7);
      expect(Balance.businessMaxMonthlyPct.length, 7);
      expect(Balance.businessSkillBonusPct.length, 7);
      expect(Balance.businessSkillIndex.length, 7);
      expect(Balance.businessRampMonths.length, 7);
      expect(Balance.businessRampFactor.length, 7);

      // Цена каждого вида = месячный оклад × priceMonths.
      for (final k in BusinessKind.values) {
        expect(g.businessPriceOf(k), closeTo(g.monthlyIncome * Balance.businessPriceMonths[k.index], 0.01), reason: k.name);
        final r = g.businessMonthlyRange(k, g.businessPriceOf(k));
        expect(r[0], lessThan(r[1]), reason: '${k.name}: диапазон прибыли положительной ширины');
        expect(k.riskLabel, isNotEmpty);
        expect(k.skill, Skill.values[Balance.businessSkillIndex[k.index]]);
      }
      // Цены видов различаются (не один универсальный бизнес).
      final prices = BusinessKind.values.map(g.businessPriceOf).toSet();
      expect(prices.length, greaterThanOrEqualTo(6));
      // Рискованные виды: выше потенциал и выше разброс, чем у низкорисковых.
      expect(Balance.businessMonthlySigmaPct[BusinessKind.digital.index],
          greaterThan(Balance.businessMonthlySigmaPct[BusinessKind.vending.index]));
      expect(Balance.businessMaxMonthlyPct[BusinessKind.digital.index],
          greaterThan(Balance.businessMaxMonthlyPct[BusinessKind.storage.index]));

      // Цифровой продукт: первые 2 месяца — 35% прибыли, потом полная.
      final digital = BusinessKind.digital;
      final dPrice = g.businessPriceOf(digital);
      final dBaseRate = g.businessBaseRatePct(digital);
      expect(dBaseRate, closeTo(Balance.businessBaseMonthlyPct[digital.index], 1e-9));
      final expEarly = dPrice * dBaseRate / 100 * Balance.businessRampFactor[digital.index];
      final rEarly = g.businessMonthlyRange(digital, dPrice);
      expect(rEarly[1], closeTo(dPrice * Balance.businessMaxMonthlyPct[digital.index] / 100 * 0.35, 0.01));

      g.buyBusiness(digital);
      expect(g.businesses.length, 1);
      expect(g.businessExpectedMonthly(g.businesses.single), closeTo(expEarly * g.cycleBusinessMult, 0.01), reason: 'запуск: 35% прибыли × цикл');
      expect(g.businessMonthlyRange(digital, dPrice, monthsOwned: 2)[0],
          closeTo(dPrice * Balance.businessMinMonthlyPct[digital.index] / 100, 0.01));

      // Навык вида (Инициативность) повышает ставку прибыли.
      g.skills[Skill.initiative] = 5.0;
      final dRate5 = (Balance.businessBaseMonthlyPct[digital.index] + Balance.businessSkillBonusPct[digital.index] * 5)
          .clamp(Balance.businessMinMonthlyPct[digital.index], Balance.businessMaxMonthlyPct[digital.index]).toDouble();
      expect(g.businessBaseRatePct(digital), closeTo(dRate5, 1e-9));
      expect(g.businessExpectedMonthly(g.businesses.single),
          closeTo(dPrice * dRate5 / 100 * Balance.businessRampFactor[digital.index] * g.cycleBusinessMult, 0.01));

      // Прибыль уже после операционных расходов: расходы месяца от бизнеса не растут.
      final exp0 = g.monthlyExpenses;
      g.buyBusiness(BusinessKind.vending);
      expect(g.businesses.length, 2);
      expect(g.monthlyExpenses, closeTo(exp0, 0.01), reason: 'OPEX не отдельная строка расходов');

      // Навык упирается в границы диапазона вида (кладовые: 5.8 + 0.12×10 = 7.0 → max 6.8).
      g.skills[Skill.literacy] = 10.0;
      expect(g.businessBaseRatePct(BusinessKind.storage), closeTo(Balance.businessMaxMonthlyPct[BusinessKind.storage.index], 1e-9));

      // В КНДР частный бизнес недоступен.
      final prk = newGame(byIso('PRK'), seed: 1)..cash = 100000;
      prk.buyBusiness(BusinessKind.vending);
      expect(prk.businesses, isEmpty);
      expect(prk.businessAvailable, isFalse);
    });

    test('цифровой продукт: два месяца запуска по 35%, затем полная прибыль', () {
      final g = newGame(byIso('USA'), seed: 3)..cash = 1000000;
      final price = g.businessPriceOf(BusinessKind.digital);
      g.buyBusiness(BusinessKind.digital);
      final b = g.businesses.single;
      final rate = g.businessBaseRatePct(BusinessKind.digital);
      expect(b.monthsOwned, 0);

      // Месяц 1: запуск (×0.35), счётчик месяцев = 1.
      advanceMonth(g);
      expect(b.monthsOwned, 1);
      final cyc = g.cycleBusinessMult;
      expect(g.lastBusinessIncome,
          inInclusiveRange(price * Balance.businessMinMonthlyPct[b.kind.index] / 100 * 0.35 * cyc, price * Balance.businessMaxMonthlyPct[b.kind.index] / 100 * 0.35 * cyc));
      expect(g.lastBusinessExpected, closeTo(price * rate / 100 * 0.35 * cyc, 0.01));

      // Месяц 2: ещё запуск (monthsOwned был 1 < 2), после получки — 2.
      advanceMonth(g);
      expect(b.monthsOwned, 2);
      expect(g.lastBusinessExpected, closeTo(price * rate / 100 * 0.35 * g.cycleBusinessMult, 0.01), reason: 'второй месяц ещё этап запуска');
      expect(g.lastBusinessIncome, lessThanOrEqualTo(price * Balance.businessMaxMonthlyPct[b.kind.index] / 100 * 0.35 * g.cycleBusinessMult + 0.01));

      // Месяц 3: полная прибыль (с множителем цикла).
      advanceMonth(g);
      expect(g.lastBusinessExpected, closeTo(price * rate / 100 * g.cycleBusinessMult, 0.01));
      expect(g.businessExpectedMonthly(b), closeTo(price * rate / 100 * g.cycleBusinessMult, 0.01));
      expect(g.lastBusinessIncome, inInclusiveRange(price * Balance.businessMinMonthlyPct[b.kind.index] / 100 * g.cycleBusinessMult, price * Balance.businessMaxMonthlyPct[b.kind.index] / 100 * g.cycleBusinessMult + 0.01));
      expect(g.businessMonthlyRange(BusinessKind.digital, price, monthsOwned: 2)[0],
          closeTo(price * Balance.businessMinMonthlyPct[BusinessKind.digital.index] / 100, 0.01));
    });

    test('бусты прибыли: +% и −% действуют заданное число месяцев и снимаются', () {
      final g = newGame(byIso('USA'), seed: 5)..cash = 1000000;
      final price = g.businessPriceOf(BusinessKind.vending);
      g.buyBusiness(BusinessKind.vending);
      final b = g.businesses.single;
      final base = g.businessExpectedMonthly(b);

      g.boostBusinesses({BusinessKind.vending}, 0.5, 2);
      expect(b.boostPct, 0.5);
      expect(b.boostMonths, 2);
      expect(g.businessExpectedMonthly(b), closeTo(base * 1.5, 0.01));
      expect(g.expectedMonthlyOf({BusinessKind.vending}, withBoost: false), closeTo(base, 0.01));

      // Месяц 1: прибыль с бустом, счётчик буста 2 → 1.
      advanceMonth(g);
      expect(b.boostMonths, 1);
      expect(b.boostPct, 0.5);
      expect(g.lastBusinessIncome, inInclusiveRange(price * Balance.businessMinMonthlyPct[b.kind.index] / 100 * 1.5, price * Balance.businessMaxMonthlyPct[b.kind.index] / 100 * 1.5 + 0.01));
      expect(g.lastBusinessIncome, greaterThanOrEqualTo(price * Balance.businessMinMonthlyPct[b.kind.index] / 100 * 1.5 * g.cycleBusinessMult - 0.01));
      expect(g.lastBusinessExpected, greaterThanOrEqualTo(base * 1.5 - 0.01));

      // Месяц 2: последний месяц буста.
      advanceMonth(g);
      expect(b.boostMonths, 0);
      expect(b.boostPct, 0.0);
      expect(g.lastBusinessExpected, greaterThanOrEqualTo(base * 1.5 - 0.01), reason: 'второй месяц прошёл с бустом');

      // Месяц 3: буст снят, прибыль в обычном диапазоне.
      advanceMonth(g);
      expect(g.lastBusinessExpected, closeTo(base, 0.01));
      expect(g.lastBusinessIncome, lessThanOrEqualTo(price * Balance.businessMaxMonthlyPct[b.kind.index] / 100 + 0.01));

      // Спад (сезон): −25% на 1 месяц.
      g.boostBusinesses({BusinessKind.vending}, -0.25, 1);
      expect(b.boostPct, -0.25);
      expect(g.businessExpectedMonthly(b), closeTo(base * 0.75, 0.01));
      advanceMonth(g);
      expect(b.boostMonths, 0);
      expect(b.boostPct, 0.0);
      expect(g.lastBusinessExpected, closeTo(base * 0.75, 0.01));
    });

    test('убыток бизнеса не уводит наличные в минус: классика → потреб. долг, expanded → неоплаченные счета', () {
      // Крупный цифровой бизнес: в плохой месяц убыток до 5% стоимости.
      // Ищем сид, где первый месяц закрывается с убытком.
      for (final expanded in [false, true]) {
        GameState? found;
        for (var seed = 1; seed <= 220 && found == null; seed++) {
          final g = newGame(byIso('USA'), seed: seed, expanded: expanded);
          g.cash = 0;
          g.deposit = 0;
          g.stocks = 0;
          g.gold = 0;
          g.addBusiness(BusinessKind.digital, g.monthlyIncome * 60);
          advanceMonth(g);
          if (g.lastBusinessIncome < -0.01) found = g;
        }
        expect(found, isNotNull, reason: 'expanded=$expanded: должен найтись сид с убытком цифрового бизнеса');
        final g = found!;
        expect(g.lastBusinessIncome, lessThan(0));
        expect(g.cash, greaterThanOrEqualTo(0), reason: 'наличные не уходят в минус');
        if (expanded) {
          expect(g.unpaidBills + g.lastUnpaid, greaterThan(0), reason: 'убыток ушёл в неоплаченные счета');
          expect(g.log.any((e) => e.text.contains('Убыток бизнеса') && e.text.contains('неоплаченные счета')), isTrue);
        } else {
          expect(g.consumerDebt, greaterThan(0), reason: 'убыток покрыт потребительским долгом');
          expect(g.log.any((e) => e.text.contains('Убыток бизнеса') && e.text.contains('потребительским долгом')), isTrue);
        }
        expect(g.netWorth.isFinite, isTrue);
      }
    });
  });

  group('события бизнесов v0.6: доступность по видам и эффекты', () {
    const bizEvents = [
      'g_business_contract',
      'g_business_breakdown',
      'g_biz_viral',
      'g_biz_location',
      'g_biz_ads',
      'g_biz_bulk_order',
      'g_biz_season',
      'g_biz_supplier_delay',
      'g_biz_inspection',
      'g_biz_equipment',
    ];

    test('без бизнеса бизнес-события недоступны; вид открывает только свои карточки', () {
      final g = newGame(byIso('USA'), seed: 1)..cash = 1000000;
      for (final id in bizEvents) {
        expect(availIds(g).contains(id), isFalse, reason: 'без бизнеса нет $id');
      }

      // Только сервис ремонта: общие + оборудование + поставщик.
      g.addBusiness(BusinessKind.repair, 10000);
      var ids = availIds(g);
      expect(ids.containsAll(['g_business_contract', 'g_business_breakdown', 'g_biz_equipment', 'g_biz_supplier_delay', 'g_biz_inspection']), isTrue);
      expect(ids.contains('g_biz_viral'), isFalse);
      expect(ids.contains('g_biz_location'), isFalse);
      expect(ids.contains('g_biz_ads'), isFalse);
      expect(ids.contains('g_biz_bulk_order'), isFalse);
      expect(ids.contains('g_biz_season'), isFalse);

      // Фудтрак: локация, сезон, опт, оборудование; реклама не его.
      final truck = newGame(byIso('USA'), seed: 1)..addBusiness(BusinessKind.foodtruck, 10000);
      ids = availIds(truck);
      expect(ids.containsAll(['g_biz_location', 'g_biz_season', 'g_biz_bulk_order', 'g_biz_equipment']), isTrue);
      expect(ids.contains('g_biz_ads'), isFalse);
      expect(ids.contains('g_biz_viral'), isFalse);

      // Кофейня: реклама, сезон, опт, оборудование.
      final coffee = newGame(byIso('USA'), seed: 1)..addBusiness(BusinessKind.coffee, 10000);
      ids = availIds(coffee);
      expect(ids.containsAll(['g_biz_ads', 'g_biz_season', 'g_biz_bulk_order', 'g_biz_equipment']), isTrue);
      expect(ids.contains('g_biz_viral'), isFalse);

      // Онлайн: интернет-магазин + цифровой — вирусная публикация и реклама.
      final online = newGame(byIso('USA'), seed: 1)..addBusiness(BusinessKind.ecommerce, 10000);
      ids = availIds(online);
      expect(ids.containsAll(['g_biz_viral', 'g_biz_ads', 'g_biz_bulk_order', 'g_biz_supplier_delay']), isTrue);
      expect(ids.contains('g_biz_location'), isFalse);
      online.addBusiness(BusinessKind.digital, 10000);
      online.addBusiness(BusinessKind.vending, 10000);
      online.addBusiness(BusinessKind.storage, 10000);
      online.addBusiness(BusinessKind.repair, 10000);
      online.addBusiness(BusinessKind.foodtruck, 10000);
      online.addBusiness(BusinessKind.coffee, 10000);
      ids = availIds(online);
      expect(ids.containsAll(bizEvents), isTrue, reason: 'все 7 видов открывают все бизнес-события');
    });

    test('вирусная публикация: +60% на 1 мес или платное удержание +70% на 2 мес', () {
      final g = newGame(byIso('USA'), seed: 1)..cash = 50000;
      g.addBusiness(BusinessKind.ecommerce, 20000);
      final b = g.businesses.single;
      final base = g.businessExpectedMonthly(b, withBoost: false);
      final ev = eventById(g, 'g_biz_viral');
      expect(ev.choices.length, 2);

      // Вариант 1: принять поток заказов — +60% на 1 месяц, стресс +4.
      final stress0 = g.stress;
      ev.choices[0].apply(g);
      expect(b.boostPct, closeTo(0.6, 1e-9));
      expect(b.boostMonths, 1);
      expect(g.businessExpectedMonthly(b), closeTo(base * 1.6, 0.01));
      expect(g.stress, closeTo(stress0 + 4, 0.01));
      expect(g.goodDecisions, 1);

      // Вариант 2: вложить 30% месячной прибыли — +70% на 2 месяца.
      final g2 = newGame(byIso('USA'), seed: 1)..cash = 50000;
      g2.addBusiness(BusinessKind.digital, 20000);
      final b2 = g2.businesses.single;
      final base2 = g2.businessExpectedMonthly(b2, withBoost: false);
      final cash0 = g2.cash;
      final ev2 = eventById(g2, 'g_biz_viral');
      ev2.choices[1].apply(g2);
      expect(g2.cash, closeTo(cash0 - base2 * 0.3, 0.01));
      expect(b2.boostPct, closeTo(0.7, 1e-9));
      expect(b2.boostMonths, 2);
      expect(g2.goodDecisions, 1);

      // Без наличных на удержание остаётся только бесплатный вариант.
      final g3 = newGame(byIso('USA'), seed: 1)..cash = 0;
      g3.addBusiness(BusinessKind.ecommerce, 20000);
      expect(eventById(g3, 'g_biz_viral').choices.length, 1);
    });

    test('локация фудтрака: переезд за 0.5 мес. прибыли даёт +30% на 3 мес', () {
      final g = newGame(byIso('USA'), seed: 1)..cash = 50000;
      g.addBusiness(BusinessKind.foodtruck, 20000);
      final b = g.businesses.single;
      final base = g.businessExpectedMonthly(b, withBoost: false);
      final cost = base * 0.5;
      final cash0 = g.cash;
      final ev = eventById(g, 'g_biz_location');
      expect(ev.choices.length, 2);
      ev.choices[0].apply(g);
      expect(g.cash, closeTo(cash0 - cost, 0.01));
      expect(b.boostPct, closeTo(0.3, 1e-9));
      expect(b.boostMonths, 3);
      expect(g.businessExpectedMonthly(b), closeTo(base * 1.3, 0.01));
      expect(g.goodDecisions, 1);

      // Без наличных переезд не предлагается — только остаться.
      final g2 = newGame(byIso('USA'), seed: 1)..cash = 0;
      g2.addBusiness(BusinessKind.foodtruck, 20000);
      final ev2 = eventById(g2, 'g_biz_location');
      expect(ev2.choices.length, 1);
      expect(ev2.choices.single.label, contains('Остаться'));
    });

    test('реклама: платная кампания с шансом 60% на +50% (2 мес) и провалом', () {
      final g = newGame(byIso('USA'), seed: 1)..cash = 50000;
      g.addBusiness(BusinessKind.coffee, 20000);
      final b = g.businesses.single;
      final base = g.businessExpectedMonthly(b, withBoost: false);
      final cost = base * 0.4;
      final cash0 = g.cash;
      final ev = eventById(g, 'g_biz_ads');
      expect(ev.choices.length, 2);
      ev.choices[0].apply(g);
      expect(g.cash, closeTo(cash0 - cost, 0.01));
      final success = b.boostMonths == 2 && (b.boostPct - 0.5).abs() < 1e-9 && g.goodDecisions == 1 && g.badDecisions == 0;
      final fail = b.boostMonths == 0 && g.goodDecisions == 0 && g.badDecisions == 1;
      expect(success || fail, isTrue, reason: 'исход кампании — либо успех, либо провал');

      // На разных сидах встречаются оба исхода.
      var sawSuccess = false, sawFail = false;
      for (var seed = 1; seed <= 80 && !(sawSuccess && sawFail); seed++) {
        final x = newGame(byIso('USA'), seed: seed)..cash = 50000;
        x.addBusiness(BusinessKind.coffee, 20000);
        eventById(x, 'g_biz_ads').choices[0].apply(x);
        if (x.businesses.single.boostMonths == 2) sawSuccess = true;
        if (x.badDecisions == 1) sawFail = true;
      }
      expect(sawSuccess && sawFail, isTrue, reason: 'оба исхода рекламы достижимы');
    });

    test('оптовый заказ: закупка из наличных и разовый доход после налогов', () {
      final g = newGame(byIso('USA'), seed: 1)..cash = 50000;
      g.addBusiness(BusinessKind.ecommerce, 20000);
      final base = g.businessExpectedMonthly(g.businesses.single, withBoost: false);
      final cost = base * 0.5;
      final pay = base * 1.25;
      final cash0 = g.cash;
      final passive0 = g.passiveIncome;
      final ev = eventById(g, 'g_biz_bulk_order');
      ev.choices[0].apply(g);
      expect(g.cash, closeTo(cash0 - cost + pay, 0.01));
      expect(g.windfallMonth, closeTo(pay, 0.01));
      expect(g.windfallByKindMonth['business'], closeTo(pay, 0.01));
      expect(g.passiveIncome, closeTo(passive0, 0.01), reason: 'разовый доход не входит в пассив');
      expect(g.goodDecisions, 1);

      // Без наличных на закупку заказ не предлагается.
      final g2 = newGame(byIso('USA'), seed: 1)..cash = 0;
      g2.addBusiness(BusinessKind.ecommerce, 20000);
      expect(eventById(g2, 'g_biz_bulk_order').choices.length, 1);
    });

    test('мёртвый сезон: −25% на 2 мес или акция за 0.25 мес. прибыли (−10% на 1 мес)', () {
      final g = newGame(byIso('USA'), seed: 1)..cash = 50000;
      g.addBusiness(BusinessKind.foodtruck, 20000);
      final b = g.businesses.single;
      final base = g.businessExpectedMonthly(b, withBoost: false);
      final stress0 = g.stress;
      final ev = eventById(g, 'g_biz_season');
      // Первая опция (наличных хватает) — акция.
      ev.choices[0].apply(g);
      expect(g.cash, closeTo(50000 - base * 0.25, 0.01));
      expect(b.boostPct, closeTo(-0.1, 1e-9));
      expect(b.boostMonths, 1);
      expect(g.businessExpectedMonthly(b), closeTo(base * 0.9, 0.01));

      // Вторая опция — переждать: −25% на 2 мес, стресс +3.
      final g2 = newGame(byIso('USA'), seed: 1)..cash = 50000;
      g2.addBusiness(BusinessKind.coffee, 20000);
      final b2 = g2.businesses.single;
      final base2 = g2.businessExpectedMonthly(b2, withBoost: false);
      final ev2 = eventById(g2, 'g_biz_season');
      final wait = ev2.choices.firstWhere((c) => c.label.contains('Переждать'));
      wait.apply(g2);
      expect(b2.boostPct, closeTo(-0.25, 1e-9));
      expect(b2.boostMonths, 2);
      expect(g2.businessExpectedMonthly(b2), closeTo(base2 * 0.75, 0.01));
      expect(g2.stress, closeTo(stress0 + 3, 0.01));

      // Без наличных акция недоступна — только переждать.
      final g3 = newGame(byIso('USA'), seed: 1)..cash = 0;
      g3.addBusiness(BusinessKind.coffee, 20000);
      expect(eventById(g3, 'g_biz_season').choices.length, 1);
    });

    test('задержка поставщика: срочная закупка 0.4 мес. прибыли или простой −50% на 1 мес', () {
      final g = newGame(byIso('USA'), seed: 1)..cash = 50000;
      g.addBusiness(BusinessKind.ecommerce, 20000);
      final b = g.businesses.single;
      final base = g.businessExpectedMonthly(b, withBoost: false);
      final ev = eventById(g, 'g_biz_supplier_delay');
      expect(ev.choices.length, 2);
      ev.choices[0].apply(g);
      expect(g.cash, closeTo(50000 - base * 0.4, 0.01));
      expect(b.boostMonths, 0);
      expect(g.goodDecisions, 1);

      final g2 = newGame(byIso('USA'), seed: 1)..cash = 50000;
      g2.addBusiness(BusinessKind.repair, 20000);
      final b2 = g2.businesses.single;
      final base2 = g2.businessExpectedMonthly(b2, withBoost: false);
      eventById(g2, 'g_biz_supplier_delay').choices[1].apply(g2);
      expect(b2.boostPct, closeTo(-0.5, 1e-9));
      expect(b2.boostMonths, 1);
      expect(g2.businessExpectedMonthly(b2), closeTo(base2 * 0.5, 0.01));
    });

    test('проверка бизнеса: Дисциплина ≥ 4.5 снимает штраф, иначе — явная оплата', () {
      // Дисциплина ниже порога: только варианты оплаты штрафа (без тихого списания).
      final g = newGame(byIso('USA'), seed: 1)..cash = 0;
      g.addBusiness(BusinessKind.storage, 20000);
      final fine = g.expectedMonthlyOf(BusinessKind.values.toSet(), withBoost: false) * 0.3;
      final low = eventById(g, 'g_biz_inspection');
      expect(low.choices.any((c) => c.label.contains('Навести порядок')), isFalse);
      expect(low.choices.any((c) => c.label.contains('рассрочку')), isTrue);
      expect(low.choices.any((c) => c.label.contains('наличными')), isFalse);
      low.choices.firstWhere((c) => c.label.contains('рассрочку')).apply(g);
      expect(g.consumerDebt, closeTo(fine * 1.15, 0.01));
      expect(g.cash, 0);
      expect(g.badDecisions, 1);

      // С наличными — явная оплата наличными.
      final gc = newGame(byIso('USA'), seed: 1)..cash = 50000;
      gc.addBusiness(BusinessKind.storage, 20000);
      final cash0 = gc.cash;
      final evCash = eventById(gc, 'g_biz_inspection');
      evCash.choices.firstWhere((c) => c.label.contains('наличными')).apply(gc);
      expect(gc.cash, closeTo(cash0 - fine, 0.01));
      expect(gc.log.last.text, contains('Оплачено наличными'));

      // Дисциплина ≥ 4.5: штрафа нет, Дисциплина +0.1.
      final gh = newGame(byIso('USA'), seed: 1)..cash = 50000;
      gh.addBusiness(BusinessKind.storage, 20000);
      gh.skills[Skill.discipline] = 4.5;
      final hi = eventById(gh, 'g_biz_inspection');
      expect(hi.choices.length, 1);
      expect(hi.choices.single.label, contains('Навести порядок'));
      hi.choices.single.apply(gh);
      expect(gh.cash, 50000);
      expect(gh.consumerDebt, 0);
      expect(gh.skills[Skill.discipline], closeTo(4.6, 1e-9));
      expect(gh.goodDecisions, 1);
    });

    test('поломка оборудования: платный ремонт или бесплатный мастер с риском 40%', () {
      final g = newGame(byIso('USA'), seed: 1)..cash = 50000;
      g.addBusiness(BusinessKind.vending, 20000);
      final b = g.businesses.single;
      final repair = 20000 * 0.03;
      final ev = eventById(g, 'g_biz_equipment');
      expect(ev.choices.any((c) => c.label.contains('наличными')), isTrue);
      expect(ev.choices.any((c) => c.label.contains('бесплатно')), isTrue);
      ev.choices.firstWhere((c) => c.label.contains('наличными')).apply(g);
      expect(g.cash, closeTo(50000 - repair, 0.01));
      expect(b.boostMonths, 0);
      expect(g.log.last.text, contains('Оплачено наличными'));

      // Бесплатный ремонт: на разных сидах встречаются удача (60%) и провал (40%).
      var sawLuck = false, sawFail = false;
      for (var seed = 1; seed <= 80 && !(sawLuck && sawFail); seed++) {
        final x = newGame(byIso('USA'), seed: seed)..cash = 50000;
        x.addBusiness(BusinessKind.vending, 20000);
        final bx = x.businesses.single;
        final ex = eventById(x, 'g_biz_equipment');
        ex.choices.firstWhere((c) => c.label.contains('бесплатно')).apply(x);
        if (bx.boostMonths == 0) {
          sawLuck = true;
          expect(x.goodDecisions, 1);
          expect(x.cash, 50000, reason: 'бесплатный ремонт ничего не списал');
        } else {
          sawFail = true;
          expect(bx.boostPct, closeTo(-0.4, 1e-9));
          expect(bx.boostMonths, 1);
          expect(x.badDecisions, 1);
          expect(x.businessExpectedMonthly(bx), closeTo(x.businessExpectedMonthly(bx, withBoost: false) * 0.6, 0.01));
        }
      }
      expect(sawLuck && sawFail, isTrue, reason: 'оба исхода бесплатного ремонта достижимы');
    });

    test('новый контракт и сбой в работе бизнеса работают от портфеля', () {
      final g = newGame(byIso('USA'), seed: 1)..cash = 1000;
      g.addBusiness(BusinessKind.repair, 15000);
      g.addBusiness(BusinessKind.storage, 5000);
      final expected = g.businessMonthlyExpected;
      final cash0 = g.cash;
      eventById(g, 'g_business_contract').choices.single.apply(g);
      expect(g.windfallByKindMonth['business'], closeTo(expected * 1.5, 0.01));
      expect(g.cash, closeTo(cash0 + expected * 1.5, 0.01));

      final g2 = newGame(byIso('USA'), seed: 1)..cash = 100000;
      g2.addBusiness(BusinessKind.repair, 15000);
      g2.addBusiness(BusinessKind.storage, 5000);
      final cost = 20000 * 0.02;
      final cash2 = g2.cash;
      eventById(g2, 'g_business_breakdown').choices.firstWhere((c) => c.label.contains('наличными')).apply(g2);
      expect(g2.cash, closeTo(cash2 - cost, 0.01));
      expect(g2.stress, greaterThan(Balance.stressStart));
    });
  });

  group('кредит банка v0.6: аннуитет, срок 6/12/24, платёж и досрочное погашение', () {
    test('аннуитет: формула, равные платежи, переплата', () {
      // 12 000 под 12% на 12 мес: 1066.19/мес.
      expect(annuityPayment(12000, 12, 12), closeTo(1066.19, 0.01));
      // Нулевая ставка — равные доли основного долга.
      expect(annuityPayment(1200, 0, 12), closeTo(100, 1e-9));
      expect(annuityPayment(0, 12, 12), 0);
      expect(annuityPayment(12000, 12, 0), 0);
      // Полная выплата по аннуитету больше суммы; переплата растёт со сроком.
      double total(double p, double r, int n) => annuityPayment(p, r, n) * n;
      expect(total(12000, 12, 24), greaterThan(total(12000, 12, 12)));
      expect(total(12000, 12, 12), greaterThan(total(12000, 12, 6)));
      expect(annuityPayment(12000, 12, 6), greaterThan(annuityPayment(12000, 12, 12)));
    });

    test('evaluateLoan: сроки 6/12/24, платёж, переплата, доля платежа в доходе и DTI', () {
      final g = newGame(byIso('USA'), seed: 1);
      final amount = g.maxLoanAmount * 0.5;
      expect(amount, greaterThan(0));

      final o6 = g.evaluateLoan(amount, termMonths: 6);
      final o12 = g.evaluateLoan(amount, termMonths: 12);
      final o24 = g.evaluateLoan(amount, termMonths: 24);
      for (final o in [o6, o12, o24]) {
        expect(o.approved, isTrue);
        expect(o.rate, greaterThan(0));
        expect(o.monthlyPayment, closeTo(annuityPayment(amount, o.rate, o.termMonths), 1e-6));
        expect(o.totalPaid, closeTo(o.monthlyPayment * o.termMonths, 1e-6));
        expect(o.overpayment, closeTo(o.totalPaid - amount, 1e-6));
        expect(o.paymentToIncome, closeTo(o.monthlyPayment / g.monthlyIncome, 1e-9));
        expect(o.dtiAfter, closeTo(amount / (g.monthlyIncome * 12), 1e-9));
        expect(o.dtiAfter, lessThanOrEqualTo(o.maxDti + 1e-9));
      }
      expect([o6.termMonths, o12.termMonths, o24.termMonths], [6, 12, 24]);
      expect(o6.monthlyPayment, greaterThan(o12.monthlyPayment));
      expect(o12.monthlyPayment, greaterThan(o24.monthlyPayment));
      expect(o6.overpayment, lessThan(o12.overpayment));
      expect(o12.overpayment, lessThan(o24.overpayment));
      // По умолчанию — срок loanDefaultTermMonths (12).
      expect(g.evaluateLoan(amount).termMonths, Balance.loanDefaultTermMonths);

      // Сумма выше лимита DTI — отказ, состояние не меняется.
      final tooMuch = g.maxLoanAmount * 1.2 + 1;
      final bad = g.evaluateLoan(tooMuch, termMonths: 12);
      expect(bad.approved, isFalse);
      expect(bad.rate, 0);
      expect(bad.monthlyPayment, 0);
      expect(bad.reason, contains('выше лимита'));
      final cashBefore = g.cash;
      expect(g.actionsLeft, Balance.actionsPerMonth);
      expect(g.takeLoan(tooMuch), isFalse);
      expect(g.cash, cashBefore, reason: 'отказ не выдаёт деньги');
      expect(g.actionsLeft, Balance.actionsPerMonth, reason: 'отказ не тратит действие');
      expect(g.badDecisions, 1);

      // Сумма ≤ 0 — отказ.
      expect(g.evaluateLoan(0).approved, isFalse);

      // Страна без банковской системы: кредит недоступен.
      final prk = newGame(byIso('PRK'), seed: 1);
      expect(prk.bankAvailable, isFalse);
      expect(prk.evaluateLoan(1000).approved, isFalse);
      expect(prk.evaluateLoan(1000).reason, contains('недоступен'));
    });

    test('выдача кредита: 1 действие, запрет второго кредита, журнал', () {
      final g = newGame(byIso('USA'), seed: 1);
      final amount = g.maxLoanAmount * 0.4;
      final offer = g.evaluateLoan(amount, termMonths: 24);
      final cash0 = g.cash;
      expect(g.takeLoan(amount, termMonths: 24), isTrue);
      expect(g.cash, closeTo(cash0 + amount, 0.01));
      expect(g.bankLoan, closeTo(amount, 0.01));
      expect(g.bankRate, closeTo(offer.rate, 1e-9));
      expect(g.bankPayment, closeTo(offer.monthlyPayment, 0.01));
      expect(g.bankMonthsLeft, 24);
      expect(g.bankPaymentMonthly, closeTo(offer.monthlyPayment, 0.01));
      expect(g.actionsLeft, Balance.actionsPerMonth - 1);
      expect(g.totalBorrowed, closeTo(amount, 0.01));
      expect(g.log.last.text, contains('Кредит в банке'));
      expect(g.log.last.text, contains('24 мес'));
      expect(g.log.last.text, contains('Платёж'));
      expect(g.log.last.text, contains('переплата'));

      // Пока кредит активен, второй не выдают (даже если DTI позволяет).
      final second = g.evaluateLoan(g.monthlyIncome * 0.2, termMonths: 6);
      expect(second.approved, isFalse);
      expect(second.reason, contains('действующий кредит'));
      final cash1 = g.cash;
      expect(g.takeLoan(g.monthlyIncome * 0.2, termMonths: 6), isFalse);
      expect(g.cash, cash1);
      expect(g.bankLoan, closeTo(amount, 0.01));
      expect(g.actionsLeft, Balance.actionsPerMonth - 1, reason: 'отказ не тратит действие');
      expect(g.badDecisions, 1);

      // Кредит недоступен в стране без банков: takeLoan отказ.
      final prk = newGame(byIso('PRK'), seed: 1);
      expect(prk.takeLoan(1000), isFalse);
      expect(prk.bankLoan, 0);
    });

    test('график 24 мес.: ежемесячный платёж уменьшает долг, через 24 получки кредит закрыт', () {
      final g = newGame(byIso('USA'), seed: 7);
      g.cash = 10000000;
      final amount = g.maxLoanAmount * 0.5;
      final offer = g.evaluateLoan(amount, termMonths: 24);
      expect(g.takeLoan(amount, termMonths: 24), isTrue);
      final payment = g.bankPayment;
      final loan0 = g.bankLoan;
      expect(loan0, closeTo(amount, 0.01));

      // Первая получка: долг уменьшается на основной долг (платёж − проценты), срок 24 → 23.
      final interest1 = loan0 * g.bankRate / 100 / 12;
      advanceMonth(g);
      expect(g.bankMonthsLeft, 23);
      expect(g.bankLoan, closeTo(loan0 - (payment - interest1), 0.01));
      expect(g.bankLoan, lessThan(loan0));
      expect(g.bankPayment, closeTo(payment, 0.01), reason: 'аннуитетный платёж не меняется по графику');

      // Ещё 22 получки: остался 1 платёж, долг ещё положителен.
      for (var i = 0; i < 22; i++) {
        advanceMonth(g);
      }
      expect(g.bankMonthsLeft, 1);
      expect(g.bankLoan, greaterThan(0.01));
      expect(g.bankPayment, closeTo(payment, 0.01));

      // 24-я получка закрывает кредит.
      advanceMonth(g);
      expect(g.bankLoan, 0);
      expect(g.bankPayment, 0);
      expect(g.bankMonthsLeft, 0);
      expect(g.bankPaymentMonthly, 0);
      expect(g.log.any((e) => e.text.contains('Кредит банка погашен полностью')), isTrue);
      expect(g.month, 24);
      // Переплата ≈ offer.overpayment (с точностью до округления последнего платежа).
      final paidTotal = payment * 24;
      expect(paidTotal - amount, closeTo(offer.overpayment, 0.01));
      expect(paidTotal, greaterThan(amount), reason: 'кредит платный: всего выплат больше суммы');

      // После закрытия можно взять новый кредит.
      g.actionsLeft = Balance.actionsPerMonth;
      expect(g.evaluateLoan(g.monthlyIncome * 0.3, termMonths: 12).approved, isTrue);
      expect(g.takeLoan(g.monthlyIncome * 0.3, termMonths: 12), isTrue);
      expect(g.bankMonthsLeft, 12);
    });

    test('досрочное погашение: частичное пересчитывает платёж (срок тот же), полное закрывает кредит', () {
      final g = newGame(byIso('USA'), seed: 1);
      g.cash = 10000000;
      final amount = g.maxLoanAmount * 0.5;
      expect(g.takeLoan(amount, termMonths: 24), isTrue);
      final pay0 = g.bankPayment;
      final cash0 = g.cash;
      final half = amount / 2;

      // Частичное досрочное погашение: 1 действие, долг и платёж меньше, срок 24 мес.
      g.payDebt(half);
      expect(g.bankLoan, closeTo(amount - half, 0.01));
      expect(g.bankMonthsLeft, 24, reason: 'срок сохраняется');
      expect(g.bankPayment, lessThan(pay0));
      expect(g.bankPayment, closeTo(annuityPayment(amount - half, g.bankRate, 24), 0.01));
      expect(g.cash, closeTo(cash0 - half, 0.01));
      expect(g.actionsLeft, Balance.actionsPerMonth - 2, reason: 'кредит и частичное погашение — по 1 действию');
      expect(g.log.any((e) => e.text.contains('Погасил долг')), isTrue);

      // Полное досрочное погашение остатка закрывает кредит (в следующем действии).
      final rest = g.bankLoan;
      g.actionsLeft = 1;
      g.payDebt(rest);
      expect(g.bankLoan, 0);
      expect(g.bankPayment, 0);
      expect(g.bankMonthsLeft, 0);
      expect(g.log.any((e) => e.text.contains('Кредит банка погашен полностью')), isTrue);

      // Частичное погашение не меньше планового платежа не создаёт проблем.
      final g2 = newGame(byIso('USA'), seed: 1);
      g2.cash = 10000000;
      expect(g2.takeLoan(g2.maxLoanAmount * 0.3, termMonths: 12), isTrue);
      final loanBefore = g2.bankLoan;
      g2.payDebt(loanBefore * 0.25);
      expect(g2.bankLoan, closeTo(loanBefore * 0.75, 0.01));
      expect(g2.bankMonthsLeft, 12);
    });

    test('выплата по графику в классике: деньги списываются, наличные не уходят в минус', () {
      final g = newGame(byIso('USA'), seed: 2);
      final amount = g.maxLoanAmount * 0.4;
      expect(g.takeLoan(amount, termMonths: 6), isTrue);
      g.cash = 0;
      g.deposit = 0;
      g.stocks = 0;
      g.gold = 0;
      // Доход меньше расходов + платежа: spend уходит в потреб. долг, но наличные не минус.
      g.baseExpenses = g.monthlyIncome * 1.3;
      g.rentMonthly = 0;
      advanceMonth(g);
      expect(g.cash, greaterThanOrEqualTo(0));
      expect(g.bankMonthsLeft, 5, reason: 'платёж по графику прошёл (каскадом), срок уменьшился');
      expect(g.bankLoan, lessThan(amount));
      expect(g.bankLoan, closeTo(amount - (g.bankPayment - amount * g.bankRate / 100 / 12), 0.01));
    });
  });

  group('кредит банка в expanded: платёж в месячном балансе и просрочки', () {
    test('банковский платёж входит в monthlyNet и freedomTarget, но не в debtInterestMonthly', () {
      final g = newGame(byIso('USA'), seed: 1, expanded: true);
      final net0 = g.monthlyNet;
      final target0 = g.freedomTarget;
      final interest0 = g.debtInterestMonthly;
      final amount = g.maxLoanAmount * 0.4;
      final offer = g.evaluateLoan(amount, termMonths: 12);
      expect(g.takeLoan(amount, termMonths: 12), isTrue);
      expect(g.bankPaymentMonthly, closeTo(offer.monthlyPayment, 0.01));
      expect(g.debtInterestMonthly, closeTo(interest0, 0.01), reason: 'проценты банка уже внутри аннуитета');
      expect(g.monthlyNet, closeTo(net0 - offer.monthlyPayment, 0.01));
      expect(g.freedomTarget, closeTo(target0 + offer.monthlyPayment, 0.01));
      expect(g.dtiNow, greaterThan(0));
    });

    test('нехватка наличных на платёж банка — просрочка, два месяца подряд → банкротство', () {
      final g = newGame(byIso('USA'), seed: 1, expanded: true);
      expect(g.takeLoan(g.maxLoanAmount * 0.5, termMonths: 6), isTrue);
      g.cash = 0;
      g.deposit = 0;
      g.stocks = 0;
      g.gold = 0;
      // Обязательные счета съедают весь оклад: на платёж банка наличных не остаётся.
      g.baseExpenses = g.monthlyIncome * 2.2;
      g.rentMonthly = 0;
      final loan0 = g.bankLoan;

      advanceMonth(g);
      expect(g.bankMonthsLeft, 6, reason: 'при просрочке срок не уменьшается');
      expect(g.bankLoan, greaterThan(loan0), reason: 'непогашенные проценты капитализируются');
      expect(g.overdueMonths, 1);
      final paydayLog = g.log.lastWhere((e) => e.text.startsWith('Получка'));
      expect(paydayLog.text, contains('ПРОСРОЧКА'));
      expect(paydayLog.text, contains('bank'), reason: 'просрочен именно платёж по кредиту банка');
      expect(g.cash, greaterThanOrEqualTo(0));
      expect(g.finished, isFalse);

      advanceMonth(g);
      expect(g.overdueMonths, 2);
      expect(g.bankrupt, isTrue);
      expect(g.finished, isTrue);
      expect(g.finishReason, 'bankrupt_overdue');
    });
  });

  test('рынок: покупатель выкупает одно конкретное предприятие из портфеля', () {
    GameEvent? card;
    late GameState g;
    for (var seed = 1; seed <= 60; seed++) {
      g = newGame(byIso('USA'), seed: seed)..cash = 0;
      g.addBusiness(BusinessKind.vending, 10000);
      g.addBusiness(BusinessKind.digital, 20000);
      final c = g.buildMarketCard();
      if (c.id == 'market_business') {
        card = c;
        break;
      }
    }
    expect(card, isNotNull, reason: 'на одном из сидов выпадает покупатель на бизнес');
    expect(card!.text, contains('«'));
    expect(g.businesses.length, 2);
    final cash0 = g.cash;
    card.choices[0].apply(g);
    expect(g.businesses.length, 1, reason: 'продан ровно один бизнес');
    expect(g.cash, greaterThan(cash0));
    expect(g.goodDecisions, 1);
    expect(g.log.last.text, contains('продан'));
  });
}
