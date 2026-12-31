// Генерирует docs/events.md — каталог событий с условиями доступности, весами
// и вариантами выбора (тексты подсказок = спецификация эффектов).
// Запуск из папки app: dart run tool/dump_events.dart
import 'dart:io';

import 'package:finrun/data/balance_data.dart';
import 'package:finrun/data/countries_data.dart';
import 'package:finrun/game/engine.dart';
import 'package:finrun/game/events.dart';

String _cell(String s) => s.replaceAll('|', r'\|').replaceAll('\n', ' ').trim();

String _toneRu(EventTone t) => switch (t) {
      EventTone.positive => 'positive (+)',
      EventTone.negative => 'negative (−)',
      EventTone.choice => 'choice (выбор)',
    };

void main() {
  final seen = <String, GameEvent>{};
  final modes = <String, Set<String>>{};
  for (final c in kCountries) {
    for (final expanded in [false, true]) {
      // Два состояния: богатое и без наличных (открывает g_credit_offer v0.9).
      for (final cash in [100000.0, 0.0]) {
        final g = newGame(c, seed: 1, expanded: expanded);
        g.cash = cash;
        g.deposit = 10000;
        g.stocks = 10000;
        g.gold = 5000;
        g.rentalValue = 20000;
        g.homeValue = 100000;
        g.mortgageDebt = 50000;
        for (final k in BusinessKind.values) {
          g.addBusiness(k, 8000);
        }
        g.carValue = 12000;
        g.skills[Skill.career] = 5.0;
        g.skills[Skill.network] = 5.0;
        g.skills[Skill.literacy] = 5.0;
        if (expanded) g.insurancePolicies.add(InsuranceKind.health);
        // Своё жильё и арендатор дают разные наборы карточек (g_rent только без своего жилья).
        for (final ownHome in [true, false]) {
          g.ownsHome = ownHome;
          for (final e in buildEventDeck(g)) {
            seen.putIfAbsent(e.id, () => e);
            modes.putIfAbsent(e.id, () => <String>{}).add(expanded ? 'expanded' : 'classic');
          }
        }
      }
    }
  }
  final ids = seen.keys.toList()..sort();
  final b = StringBuffer();
  b.writeln('# ФинБег — каталог событий и краткая спецификация (v${Balance.appVersion})');
  b.writeln();
  b.writeln('Сгенерировано из `app/lib/game/events.dart` командой `dart run tool/dump_events.dart` — не редактировать вручную.');
  b.writeln('Числа — из `data/balance.json` (секция `events`, ${Balance.eventCooldown}-розыгрышный кулдаун, '
      'запрет тяжёлых подряд: ${Balance.eventHeavyCooldown}, лимит серии негативных: ${Balance.eventNegativeRunLimit}).');
  b.writeln();
  b.writeln('## Общие правила');
  b.writeln();
  b.writeln('- **Доходы событий** — разовые, **после налогов** (сразу на наличные, `creditOneOff`), не входят в оклад, пассивный доход и цель свободы; '
      'в отчёте месяца идут отдельными строками: «разовые доходы» (работа/дивиденды/аренда/бизнес/прочее), «возвраты долгов», «страховые выплаты».');
  b.writeln('- **Расходы событий** — только явными вариантами: наличными (если хватает), с продажей активов (вклад ${Balance.depositWithdrawPenaltyPct}%, акции ${Balance.saleSpreadStocksPct}%, золото ${Balance.saleSpreadGoldPct}% — один раз), '
      'кредит банка на недостающую сумму (v0.8: вариант «Взять кредит банка и оплатить» в том же окне события, если банк одобрил по DTI и платежи по всем долгам ≤ 40% дохода; без траты действия), '
      'рассрочка (+15%, в США медицина +20%) в потребительский долг или неоплаченные счета (только expanded). `spend()` в событиях не используется; '
      'исключение — `loseToScam`: доля **только наличных и вклада** (акции, золото и долг не затрагиваются).');
  b.writeln('- **Кредит v0.8:** сроки 3/6/12 мес. (по умолчанию 12), аннуитет; отказ банка, если DTI > maxDti или платежи по всем долгам после кредита > ${(Balance.maxPti * 100).round()}% дохода. '
      'В окнах покупки при нехватке наличных — встроенный блок «Взять кредит и продолжить» (префилл недостающей суммы, −/+ и ползунок, срок, ставка, платёж, переплата, DTI, платежи по долгам, наличные после покупки); кредит и покупка проводятся одной транзакцией (2 действия), при ошибке откатываются оба изменения.');
  b.writeln('- **Выбор из колоды:** доступные (`available(g)`) → не на кулдауне → без тяжёлых после тяжёлого → без негативных после ${Balance.eventNegativeRunLimit} негативных подряд → '
      'категория по весам сложности страны (tier 1–4) → взвешенный выбор внутри категории. Веса категорий (positive / negative / choice): '
      'tier 1 — ${Balance.eventToneWeightPositive[0]}/${Balance.eventToneWeightNegative[0]}/${Balance.eventToneWeightChoice[0]}, '
      'tier 2 — ${Balance.eventToneWeightPositive[1]}/${Balance.eventToneWeightNegative[1]}/${Balance.eventToneWeightChoice[1]}, '
      'tier 3 — ${Balance.eventToneWeightPositive[2]}/${Balance.eventToneWeightNegative[2]}/${Balance.eventToneWeightChoice[2]}, '
      'tier 4 — ${Balance.eventToneWeightPositive[3]}/${Balance.eventToneWeightNegative[3]}/${Balance.eventToneWeightChoice[3]}. '
      'Фактическая доля негатива ниже номинала из-за защитных правил серий.');
  b.writeln('- **Веса карточек (v0.7, v0.9):** у каждой карточки явный вес в `balance.json → events.cardWeights[id]` (в таблице — колонка «Вес»); '
      'доля карточки внутри категории = её вес / сумма весов доступных карточек этой категории (не на кулдауне). '
      'Столбец «Вес» — безразмерный вес внутри категории (4–22), не процент. '
      'Карточки v1.0 (16 новых) весят 4–10. '
      'Ядро §4 (v0.9) в сумме даёт 100 в каждой категории: позитивные §4A 20/15/15/15/15/20, негативные §4B 22/20/18/15/15/10 '
      '(в США вместо `g_medical` — `us_medical` с тем же весом 20), выборы §4C 20/16/15/16/17/16; ситуативные карточки весят 4–8.');
  b.writeln('- **Проверки навыков (v0.7):** шанс успеха `p = clamp(35% + 10 п.п. × (уровень − порог), 15%, 85%)`; '
      'провал смягчается навыком: −5% ущерба за каждую 1.0 выше порога (максимум −25%). '
      'У каждой проверки есть безопасный/менее выгодный запасной вариант; результат пишется в журнал («Проверка „Навык“ … шанс N%: успех/неудача»).');
  b.writeln('- **Недоступные карточки** не добавляются в колоду: событие без подходящего объекта/актива/навыка не выпадает.');
  b.writeln('- **Карточки §4 (v0.9):** 18 ядровых карточек переработаны по документу (пороги/шансы/доли — в `balance.json → cards`, 55 констант): '
      'повышение (проверка Карьеры ≥ 4, +5% или бонус 0.2 оклада), грант на обучение (−50%/−25% на одно обучение), дивиденды 0.5% (реинвестирование при ФГ ≥ 5), '
      'вклад с промоставкой (+1.5 п.п. на 3 мес., комиссия 0.2% при ФГ < 4, кулдаун 6 мес.), заказ по рекомендации (0.25/0.4 оклада), скидка поставщика (−25% на один ремонт), '
      'фишинг (шанс потери 35/15/5% по ФГ), медицина 0.25× базовых расходов, сокращение (−15% на 2 мес., Карьера ≥ 5 → 1 мес., Связи ≥ 6 → подработка), '
      'просадка рынка (ФГ ≥ 5 — «не продавать панически»), рост расходов (+2% на 2 мес. или −1% навсегда при Дисциплине ≥ 5), поломка авто/оборудования (0.2× базовых расходов, простой или ремонт своими силами), '
      'сомнительный вклад (проверка лицензии при ФГ ≥ 4), друг (возврат через 1–3 мес., 70% + 5 п.п./уровень выше 4, максимум 90%), подработка на машине (1 действие), '
      'вложение в бизнес (0.5× расходов, 40/60% при Инициативе ≥ 5, возврат ×2), продажа актива или ожидание (спред и сценарии при ФГ ≥ 5), кредит сейчас или отказ (встроенный расчёт, Дисциплина ≥ 3 — стресс +3 вместо +6, ФГ ≥ 4.5 — полная переплата). '
      'Свободные 7 новых карточек: `g_supplier_discount`, `g_breakdown`, `g_deposit_offer`, `g_car_job`, `g_biz_invest`, `g_asset_choice`, `g_credit_offer`.');
  b.writeln('- **Карточки v1.0 (16 новых, всего 79):** `g_rate_hike` (+1.5 п.п. к ставке вклада навсегда, потолок +${Balance.depositBonusCapPct} п.п.), '
      '`g_market_crash` (−15% акций или докупка на 20% наличных), `g_housing_bubble` (жильё +10%, аренда +12%), '
      '`g_dividend_cut` (половинные дивиденды или продажа 20% портфеля), `g_expropriation` (страны контроля капитала: вклад −15% или Связи ≥ 4.5), '
      '`g_key_employee` (премия 40% расходов или простой −30% на 2 мес.), `g_lawsuit` (иск 80% месячной прибыли, Дисциплина ≥ 5 → 30%), '
      '`g_inheritance` (0.8 оклада после налогов), `g_tax_refund` (30% расходов, ФГ ≥ 4 → +20%), `g_wedding` (свадьба), '
      '`g_mortgage_reset` (рефинансирование за ${(Balance.dealsRefinanceFeeShare * 100).round()}% долга или ставка +1.5 п.п.), '
      '`g_buy_existing_biz` (готовый бизнес со скидкой 25%), `g_franchise_offer` (франшиза ×${Balance.dealsFranchisePriceMult} с бустом +20% на 12 мес.), '
      '`g_venture_round` (${(Balance.dealsVentureStakeShare * 100).round()}% инвестору за оценку ${Balance.dealsVentureProfitMultiple.toStringAsFixed(0)}× месячной прибыли), '
      '`g_ipo` (продажа бизнеса по цене ≈${((Balance.dealsBusinessSaleShare) * 100).round()}% вложения, потолок ${((Balance.dealsBusinessSaleMaxShare) * 100).round()}%), '
      '`g_flip` (флип недвижимости: дисконт ${((1 - Balance.dealsFlipDiscountShare) * 100).round()}%, продажа через ${Balance.dealsFlipHoldMonths} мес за +${Balance.dealsFlipProfitPct.round()}%).');
  b.writeln('- **Бизнесы (v0.6):** 7 видов (вендинг, интернет-магазин, сервис ремонта, фудтрак/киоск, арендные кладовые, кофейня по франшизе, цифровой продукт). '
      'Прибыль в карточках и отчёте — **чистая, после операционных расходов и до личных налогов**; OPEX отдельной строкой в расходах месяца не начисляется. '
      'Цена = месячный оклад × `business.priceMonths` × множитель цикла (на «дне» −${Balance.cycleBottomBuyDiscountPct.round()}%); '
      'ожидаемая прибыль = стоимость × (`baseMonthlyPct` + `skillBonusPct` × навык) × этап запуска × буст × множитель цикла × (1 − доля инвестора). '
      'Фактическая прибыль месяца = та же ставка ± `monthlySigmaPct` × z, в границах `minMonthlyPct…maxMonthlyPct`. '
      'Бизнес-события проверяют владение видом (`businessesOf`) и меняют прибыль временным бустом (`boostBusinesses`) или разовым доходом (`creditOneOff`, kind `business`).');
  b.writeln();
  b.writeln('## Каталог (${ids.length} карточек)');
  b.writeln();
  b.writeln('| ID | Название | Категория | Вес | Тяж. | Доступность (requires) | Понятие | Режимы | Варианты и эффекты |');
  b.writeln('|---|---|---|---:|:---:|---|---|---|---|');
  for (final id in ids) {
    final e = seen[id]!;
    final variants = e.choices
        .map((c) => '• ${_cell(c.label)}${c.hint != null ? ' — ${_cell(c.hint!)}' : ''}')
        .join('<br>');
    final modeStr = (modes[id]!.contains('classic') && modes[id]!.contains('expanded'))
        ? 'оба'
        : (modes[id]!.contains('expanded') ? 'expanded' : 'classic');
    b.writeln('| `${e.id}` | ${_cell(e.title)} | ${_toneRu(e.tone)} | ${e.weight.toStringAsFixed(1)} | ${e.heavy ? 'да' : ''} | '
        '${_cell(e.requires ?? 'всегда')} | ${_cell(e.concept ?? '—')} | $modeStr | $variants |');
  }
  b.writeln();
  b.writeln('## Что проверять в тестах для каждой карточки');
  b.writeln();
  b.writeln('`app/test/events_test.dart` прогоняет **все варианты всех доступных карточек** для 12 стран × 2 режимов × '
      '«богатое состояние / без денег»: наличные не уходят в минус, долги и стресс в границах, навыки 0…10. '
      'Точечные тесты: явная оплата, доступность, проверки навыков (формула 35% + 10 п.п./ур.), веса карточек §4 и Монте-Карло 100 000 розыгрышей на сложность, '
      '18 карточек §4 (`v09_board_cards_test.dart`), поле 28 клеток и клетка «Отдых», транзакции preview → confirm → apply once, КНДР, нейтральный гендерный режим, симуляции партий, '
      '16 новых карточек и сделки v1.0 (`v10_test.dart`).');
  b.writeln();
  b.writeln('## Словарь понятий (для режима обучения)');
  b.writeln();
  b.writeln('Инфляция · ликвидность · спред · франшиза · долговая нагрузка (DTI) · аннуитет · процентная ставка · подушка безопасности · диверсификация — '
      'определения в игре: кнопка «СЛОВАРЬ» в дневнике и в диалогах (`ui/dialogs.dart`).');
  File('../docs/events.md').writeAsStringSync(b.toString());
  stdout.writeln('events: ${ids.length} карточек -> docs/events.md');
}
