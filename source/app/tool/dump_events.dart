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
      final g = newGame(c, seed: 1, expanded: expanded);
      g.cash = 100000;
      g.deposit = 10000;
      g.stocks = 10000;
      g.gold = 5000;
      g.rentalValue = 20000;
      for (final k in BusinessKind.values) {
        g.addBusiness(k, 8000);
      }
      g.carValue = 12000;
      g.skills[Skill.career] = 5.0;
      g.skills[Skill.network] = 5.0;
      g.skills[Skill.literacy] = 5.0;
      if (expanded) g.insurancePolicies.add(InsuranceKind.health);
      for (final e in buildEventDeck(g)) {
        seen.putIfAbsent(e.id, () => e);
        modes.putIfAbsent(e.id, () => <String>{}).add(expanded ? 'expanded' : 'classic');
      }
    }
  }
  final ids = seen.keys.toList()..sort();
  final b = StringBuffer();
  b.writeln('# ФинБег — каталог событий и краткая спецификация (v0.8)');
  b.writeln();
  b.writeln('Сгенерировано из `app/lib/game/events.dart` командой `dart run tool/dump_events.dart` — не редактировать вручную.');
  b.writeln('Числа — из `data/balance.json` (секция `events`, ${Balance.eventCooldown}-розыгрышный кулдаун, '
      'запрет тяжёлых подряд: ${Balance.eventHeavyCooldown}, лимит серии негативных: ${Balance.eventNegativeRunLimit}).');
  b.writeln();
  b.writeln('## Общие правила');
  b.writeln();
  b.writeln('- **Доходы событий** — разовые, **после налогов** (сразу на наличные, `creditOneOff`), не входят в оклад, пассивный доход и цель свободы; '
      'в отчёте месяца идут отдельными строками: «разовые доходы» (работа/дивиденды/аренда/бизнес/прочее), «возвраты долгов», «страховые выплаты».');
  b.writeln('- **Расходы событий** — только явными вариантами: наличными (если хватает), с продажей активов (вклад 1%, акции 5%, золото 3% — один раз), '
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
  b.writeln('- **Веса карточек (v0.7):** у каждой карточки явный вес в `balance.json → events.cardWeights[id]` (в таблице — колонка «Вес»); '
      'доля карточки внутри категории = её вес / сумма весов доступных карточек этой категории (не на кулдауне). '
      'Столбец «Вес» — безразмерный вес внутри категории (6–18), не процент.');
  b.writeln('- **Проверки навыков (v0.7):** шанс успеха `p = clamp(35% + 10 п.п. × (уровень − порог), 15%, 85%)`; '
      'провал смягчается навыком: −5% ущерба за каждую 1.0 выше порога (максимум −25%). '
      'У каждой проверки есть безопасный/менее выгодный запасной вариант; результат пишется в журнал («Проверка „Навык“ … шанс N%: успех/неудача»).');
  b.writeln('- **Недоступные карточки** не добавляются в колоду: событие без подходящего объекта/актива/навыка не выпадает.');
  b.writeln('- **Бизнесы (v0.6):** 7 видов (вендинг, интернет-магазин, сервис ремонта, фудтрак/киоск, арендные кладовые, кофейня по франшизе, цифровой продукт). '
      'Прибыль в карточках и отчёте — **чистая, после операционных расходов и до личных налогов**; OPEX отдельной строкой в расходах месяца не начисляется. '
      'Цена = месячный оклад × `business.priceMonths`; ожидаемая прибыль = стоимость × (`baseMonthlyPct` + `skillBonusPct` × навык) × этап запуска × буст. '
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
  b.writeln('`app/test/events_smoke` (в `events_test.dart`) прогоняет **все варианты всех доступных карточек** для 12 стран × 2 режимов × '
      '«богатое состояние / без денег»: наличные не уходят в минус, долги и стресс в границах, навыки 0…10. '
      'Точечные тесты: явная оплата, доступность, проверки навыков (формула 35% + 10 п.п./ур.), веса карточек и Монте-Карло 100 000 розыгрышей на сложность, '
      'транзакции preview → confirm → apply once, явная оплата, КНДР, нейтральный гендерный режим, симуляции партий.');
  b.writeln();
  b.writeln('## Словарь понятий (для режима обучения)');
  b.writeln();
  b.writeln('Инфляция · ликвидность · спред · франшиза · долговая нагрузка (DTI) · аннуитет · процентная ставка · подушка безопасности · диверсификация — '
      'определения в игре: кнопка «СЛОВАРЬ» в дневнике и в диалогах (`ui/dialogs.dart`).');
  File('../docs/events.md').writeAsStringSync(b.toString());
  stdout.writeln('events: ${ids.length} карточек -> docs/events.md');
}
