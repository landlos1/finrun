import 'dart:math' as math;

import '../data/balance_data.dart';
import 'engine.dart';

String _claimKey(GameState g, String id) => '$id@${g.month}.${g.boardTurns}';

double _coveredFor(GameState g, InsuranceKind kind, double gross) {
  if (!g.isInsured(kind)) return 0;
  return math.min(g.insuranceLimit, math.max(0.0, gross - g.insuranceDeductible));
}

/// Счёт за лечение в режиме «Расширенные финансы»: выбор «лечиться» применяет
/// страховку (если полис «Здоровье» активен) и списывает остаток; альтернатива —
/// дорогая рассрочка в потребительский долг. Один проход по eventId.
GameEvent _healthEvent(GameState g,
    {required String id, required String title, required String lead, required double gross, bool allowInstallment = true}) {
  final key = _claimKey(g, id);
  final insured = g.isInsured(InsuranceKind.health);
  final covered = _coveredFor(g, InsuranceKind.health, gross);
  final net = gross - covered;
  final text = '$lead ${fmtUsd(gross)}. Полис «Здоровье»: ${insured ? 'активен — покроет ${fmtUsd(covered)} (франшиза ${fmtUsd(g.insuranceDeductible)}), на вас ${fmtUsd(net)}' : 'не активен — платить всё самим'}. '
      'Из наличных; нехватка уйдёт в неоплаченные счета и ударит по рейтингу.';
  final choices = <EventChoice>[
    EventChoice(
      'Лечиться (${fmtUsd(gross)})',
      (g) {
        g.insuranceLoss(key, InsuranceKind.health.name, gross);
      },
      hint: insured ? 'Полис покроет ${fmtUsd(covered)} · на вас ${fmtUsd(net)}' : 'Без полиса — весь счёт; нехватка станет долгом',
      result: 'Счёт за лечение обработан (страховка и наличные).',
    ),
  ];
  if (allowInstallment) {
    choices.add(EventChoice(
      'Оформить рассрочку (+15%)',
      (g) {
        g.consumerDebt += gross * 1.15;
        g.addStress(12, reason: 'болезнь в долг');
        g.badDecisions++;
      },
      hint: 'Долг ${fmtUsd(gross * 1.15)} · стресс +12',
      result: 'Лечение в рассрочку — потребительский долг вырос.',
    ));
  }
  return GameEvent(id: id, title: title, text: text, choices: choices);
}

/// Страховой случай имущества/авто/жизни в режиме «Расширенные финансы».
GameEvent _accidentEvent(GameState g,
    {required String id,
    required InsuranceKind kind,
    required String title,
    required String lead,
    required double gross,
    required double diyShare}) {
  final key = _claimKey(g, id);
  final insured = g.isInsured(kind);
  final covered = _coveredFor(g, kind, gross);
  final net = gross - covered;
  final diyCost = gross * diyShare;
  final text = '$lead ${fmtUsd(gross)}. Полис «${kind.ruName}»: ${insured ? 'активен — покроет ${fmtUsd(covered)} (франшиза ${fmtUsd(g.insuranceDeductible)}), на вас ${fmtUsd(net)}' : 'не активен — без выплаты'}. '
      'Выплата идёт из наличных; нехватка уйдёт в неоплаченные счета и ударит по рейтингу.';
  return GameEvent(
    id: id,
    title: title,
    text: text,
    choices: [
      EventChoice(
        'Оплатить счёт (${fmtUsd(gross)})',
        (g) {
          g.insuranceLoss(key, kind.name, gross);
        },
        hint: insured ? 'Полис покроет ${fmtUsd(covered)} · на вас ${fmtUsd(net)}' : 'Полиса нет — весь счёт на вас',
        result: 'Счёт оплачен (страховка и наличные).',
      ),
      if (diyShare > 0)
        EventChoice(
          'Решить своими силами (${fmtUsd(diyCost)})',
          (g) {
            g.spend(diyCost, reason: title);
            g.addStress(6, reason: title);
          },
          hint: 'Без страховой выплаты · дешевле, но хлопотно',
          result: 'Решили своими силами за ${fmtUsd(diyCost)}.',
        ),
    ],
  );
}

/// Колода событий: общие + национальные (привязаны к iso страны).
/// Навыки — десятичные 0.0…10.0; события также меняют стресс и оклад.
List<GameEvent> buildEventDeck(GameState g) {
  final c = g.c;
  final deck = <GameEvent>[];

  // ---------- ОБЩИЕ ----------
  if (g.expanded) {
    deck.add(_healthEvent(g,
        id: 'g_medical',
        title: 'Болезнь или травма',
        lead: 'Внезапно понадобилась помощь врача. Счёт — около',
        gross: g.monthlyExpenses * 0.7));
  } else {
  deck.add(GameEvent(
    id: 'g_medical',
    title: 'Болезнь или травма',
    text: 'Внезапно понадобилась помощь врача. Счёт — около ${fmtUsd(g.monthlyExpenses * 0.7)}.',
    choices: [
      EventChoice(
        'Оплатить из накоплений',
        (g) {
          g.spend(g.monthlyExpenses * 0.7, reason: 'лечение');
          g.addStress(8, reason: 'болезнь');
        },
        result: 'Оплачено лечение.',
      ),
      EventChoice(
        'Оформить рассрочку (+15%)',
        (g) {
          g.consumerDebt += g.monthlyExpenses * 0.7 * 1.15;
          g.addStress(12, reason: 'болезнь в долг');
          g.badDecisions++;
        },
        result: 'Лечение в рассрочку — долг вырос.',
      ),
    ],
  ));
  }

  deck.add(GameEvent(
    id: 'g_sidejob',
    title: 'Предложение подработки',
    text: 'Знакомый ищет человека на подработку. Твоя инициативность: ${g.skills[Skill.initiative]!.toStringAsFixed(1)} из 10.',
    choices: [
      EventChoice(
        'Взяться за подработку',
        (g) {
          final k = g.skills[Skill.initiative]! >= 4.5 ? 0.3 : 0.15;
          final earn = g.monthlyIncome * k;
          g.cash += earn;
          g.skills[Skill.initiative] = math.min(10, g.skills[Skill.initiative]! + 0.1);
          g.skills[Skill.resilience] = math.max(0, g.skills[Skill.resilience]! - 0.1);
          g.addStress(6, reason: 'подработка');
          g.log.add(GameLogEntry(g.month, 'Подработка принесла ${fmtUsd(earn)}.', 'income'));
        },
        result: 'Подработка оплачена.',
      ),
      EventChoice('Отдохнуть', (g) {
        g.skills[Skill.resilience] = math.min(10, g.skills[Skill.resilience]! + 0.1);
        g.addStress(-6, reason: 'отдых');
      }, result: 'Выбрал отдых.'),
    ],
  ));

  if (g.skills[Skill.career]! >= 4.0 && g.month - g.lastRaiseMonth >= Balance.negotiationCooldownMonths) {
    final talent = (g.skills[Skill.career]! + g.skills[Skill.charisma]!) / 2;
    final threshold = g.negotiateThreshold;
    deck.add(GameEvent(
      id: 'g_raise',
      title: 'Повышение зарплаты',
      text: 'Начальник оценил твою работу: предлагают рост дохода на 8%. '
          'Можно попросить +12% — порог переговоров ${threshold.toStringAsFixed(1)} (карьера + харизма: ${talent.toStringAsFixed(1)}). '
          'Следующее предложение — не раньше чем через ${Balance.negotiationCooldownMonths} мес.',
      choices: [
        EventChoice(
          'Согласиться (+8%)',
          (g) {
            g.lastRaiseMonth = g.month;
            g.raiseSalary(1.08);
            g.skills[Skill.career] = math.min(10, g.skills[Skill.career]! + 0.2);
            g.addStress(-2, reason: 'повышение');
            g.goodDecisions++;
          },
          result: 'Доход вырос на 8%.',
        ),
        EventChoice('Попросить больше (+12%)', (g) {
          g.lastRaiseMonth = g.month;
          final t = (g.skills[Skill.career]! + g.skills[Skill.charisma]!) / 2;
          if (t >= g.negotiateThreshold) {
            g.raiseSalary(1.12);
            g.goodDecisions++;
          } else {
            g.skills[Skill.career] = math.max(0, g.skills[Skill.career]! - 0.2);
            g.skills[Skill.charisma] = math.max(0, g.skills[Skill.charisma]! - 0.1);
            g.addStress(8, reason: 'неудачные переговоры');
            g.badDecisions++;
          }
        }, result: 'Итог переговоров о зарплате (карьера + харизма против порога).'),
      ],
    ));
  }

  deck.add(GameEvent(
    id: 'g_course',
    title: 'Курс повышения квалификации',
    text: 'Можно пройти курс за ${fmtUsd(g.monthlyExpenses * 0.35)}: финансовая грамотность +0.5.',
    choices: [
      EventChoice('Оплатить курс', (g) {
        g.spend(g.monthlyExpenses * 0.35, reason: 'курс');
        g.skills[Skill.literacy] = math.min(10, g.skills[Skill.literacy]! + 0.5);
        g.goodDecisions++;
      }, result: 'Курс пройден: финграмотность +0.5.'),
      EventChoice('Пропустить', (g) {}, result: 'Курс пропущен.'),
    ],
  ));

  deck.add(GameEvent(
    id: 'g_networking',
    title: 'Нетворкинг-встреча',
    text: 'Приглашают на деловую встречу: вход ${fmtUsd(g.monthlyExpenses * 0.15)}. Новые знакомства и навык общения.',
    choices: [
      EventChoice('Пойти', (g) {
        g.spend(g.monthlyExpenses * 0.15, reason: 'нетворкинг');
        g.skills[Skill.network] = math.min(10, g.skills[Skill.network]! + 0.3);
        g.skills[Skill.charisma] = math.min(10, g.skills[Skill.charisma]! + 0.3);
        g.goodDecisions++;
      }, result: 'Новые знакомства: связи +0.3, харизма +0.3.'),
      EventChoice('Остаться дома', (g) {
        g.addStress(-2, reason: 'отдых');
      }, result: 'Пропустил встречу.'),
    ],
  ));

  deck.add(GameEvent(
    id: 'g_scam',
    title: 'Звонок «из банка»',
    text: 'Незнакомец представляется сотрудником банка и просит перевести деньги «на безопасный счёт».',
    choices: [
      EventChoice('Проверить в банке', (g) {
        if (g.skills[Skill.literacy]! >= Balance.scamThreshold) {
          g.skills[Skill.literacy] = math.min(10, g.skills[Skill.literacy]! + 0.2);
          g.goodDecisions++;
        } else {
          g.cash -= g.cash * 0.15;
          g.addStress(8, reason: 'мошенники');
          g.badDecisions++;
        }
      }, result: 'Проверка звонка.'),
      EventChoice('Положить трубку', (g) {}, result: 'Мошенник остался ни с чем.'),
    ],
  ));

  deck.add(GameEvent(
    id: 'g_friend',
    title: 'Друг просит в долг',
    text: 'Друг просит ${fmtUsd(g.monthlyIncome * 0.1)} до зарплаты.',
    choices: [
      EventChoice('Дать в долг', (g) {
        final sum = g.monthlyIncome * 0.1;
        g.spend(sum, reason: 'долг другу');
        if (g.skills[Skill.network]! >= 4.5) {
          g.cash += sum;
          g.skills[Skill.network] = math.min(10, g.skills[Skill.network]! + 0.3);
        } else {
          g.skills[Skill.network] = math.min(10, g.skills[Skill.network]! + 0.2);
        }
      }, result: 'Долг другу.'),
      EventChoice('Вежливо отказать', (g) {
        g.skills[Skill.network] = math.max(0, g.skills[Skill.network]! - 0.1);
      }, result: 'Отказал другу.'),
    ],
  ));

  deck.add(GameEvent(
    id: 'g_inflation',
    title: 'Цены выросли',
    text: 'Инфляция ускорилась: расходы подросли. Можно пересмотреть бюджет и урезать лишнее.',
    choices: [
      EventChoice('Пересмотреть бюджет', (g) {
        g.baseExpenses *= 1.01;
        g.skills[Skill.discipline] = math.min(10, g.skills[Skill.discipline]! + 0.1);
      }, result: 'Бюджет пересмотрен.'),
      EventChoice('Жить как раньше', (g) {
        g.baseExpenses *= 1.04;
      }, result: 'Расходы выросли.'),
    ],
  ));

  if (!g.ownsHome) {
    deck.add(GameEvent(
      id: 'g_rent',
      title: 'Арендодатель поднял аренду',
      text: 'Аренда может вырасти на 7%. Можно переехать: переезд обойдётся в ${fmtUsd(g.rentMonthly * 0.5)}.',
      choices: [
        EventChoice('Согласиться', (g) {
          g.rentMonthly *= 1.07;
          g.addStress(2, reason: 'аренда выросла');
        }, result: 'Аренда +7%.'),
        EventChoice('Переехать', (g) {
          g.spend(g.rentMonthly * 0.5, reason: 'переезд');
          g.rentMonthly *= 1.02;
          g.addStress(5, reason: 'переезд');
        }, result: 'Переезд: аренда почти не выросла.'),
      ],
    ));
  }

  deck.add(GameEvent(
    id: 'g_festival',
    title: 'Праздники и подарки',
    text: 'Сезон праздников: подарки и застолье обойдутся примерно в ${fmtUsd(g.monthlyExpenses * 0.1)}.',
    choices: [
      EventChoice('Отметить', (g) {
        g.spend(g.monthlyExpenses * 0.1, reason: 'праздники');
        g.addStress(-5, reason: 'праздники');
      }, result: 'Праздники оплачены.'),
      EventChoice('Скромный бюджет', (g) {
        g.spend(g.monthlyExpenses * 0.04, reason: 'праздники');
        g.skills[Skill.discipline] = math.min(10, g.skills[Skill.discipline]! + 0.1);
        g.addStress(-2, reason: 'праздники');
      }, result: 'Скромные праздники.'),
    ],
  ));

  // ---------- НАЦИОНАЛЬНЫЕ ----------
  if (c.iso == 'USA') {
    if (g.expanded) {
      deck.add(_healthEvent(g,
          id: 'us_medical',
          title: 'Медицинская страховка не всё покрыла',
          lead: 'Счёт за лечение —',
          gross: g.monthlyIncome * 1.2));
    } else {
    deck.add(GameEvent(
      id: 'us_medical',
      title: 'Медицинская страховка не всё покрыла',
      text: 'Счёт за лечение — ${fmtUsd(g.monthlyIncome * 1.2)}. В США медицина — главный источник долгов.',
      choices: [
        EventChoice('Оплатить', (g) {
          g.spend(g.monthlyIncome * 1.2, reason: 'медицинский счёт');
          g.addStress(10, reason: 'медицинский счёт');
        }, result: 'Счёт оплачен — подушка похудела.'),
        EventChoice('Рассрочка (+20%)', (g) {
          g.consumerDebt += g.monthlyIncome * 1.2 * 1.2;
          g.addStress(12, reason: 'долг за лечение');
          g.badDecisions++;
        }, result: 'Долг за лечение вырос.'),
      ],
    ));
    }
    deck.add(GameEvent(
      id: 'us_401k',
      title: 'Взнос в 401(k)',
      text: 'Работодатель предлагает отложить ${fmtUsd(g.monthlyIncome * 0.5)} на пенсионный счёт с бонусом 10%.',
      choices: [
        EventChoice('Внести', (g) {
          final sum = math.min(g.cash, g.monthlyIncome * 0.5);
          g.cash -= sum;
          g.deposit += sum * 1.1;
          g.goodDecisions++;
        }, result: 'Взнос в 401(k) с бонусом.'),
        EventChoice('Отказаться', (g) {}, result: 'Без взноса.'),
      ],
    ));
  }
  if (c.iso == 'JPN') {
    deck.add(GameEvent(
      id: 'jp_bonus',
      title: 'Летний бонус',
      text: 'Компания выплатила сезонный бонус — ${fmtUsd(g.monthlyIncome * 0.6)}.',
      choices: [EventChoice('Получить', (g) {
        g.cash += g.monthlyIncome * 0.6;
        g.skills[Skill.career] = math.min(10, g.skills[Skill.career]! + 0.1);
        g.addStress(-4, reason: 'бонус');
      }, result: 'Бонус получен.')],
    ));
    deck.add(GameEvent(
      id: 'jp_overwork',
      title: 'Переработки',
      text: 'Просят остаться сверхурочно. Доплата — ${fmtUsd(g.monthlyIncome * 0.15)}.',
      choices: [
        EventChoice('Работать сверхурочно', (g) {
          g.cash += g.monthlyIncome * 0.15;
          g.skills[Skill.resilience] = math.max(0, g.skills[Skill.resilience]! - 0.4);
          g.addStress(14, reason: 'переработки');
        }, result: 'Переработка оплачена, но силы ушли.'),
        EventChoice('Уйти вовремя', (g) {
          g.skills[Skill.career] = math.max(0, g.skills[Skill.career]! - 0.1);
          g.skills[Skill.resilience] = math.min(10, g.skills[Skill.resilience]! + 0.1);
          g.addStress(-5, reason: 'баланс работы и жизни');
        }, result: 'Баланс работы и жизни.'),
      ],
    ));
  }
  if (c.iso == 'CHE') {
    deck.add(GameEvent(
      id: 'ch_insurance',
      title: 'Медстраховка подорожала',
      text: 'Обязательная страховка в Швейцарии выросла в цене.',
      choices: [EventChoice('Ок', (g) {
        g.baseExpenses *= 1.03;
      }, result: 'Страховка +3% к постоянным расходам.')],
    ));
  }
  if (c.iso == 'CHN') {
    deck.add(GameEvent(
      id: 'cn_property',
      title: 'Рынок недвижимости остыл',
      text: 'Цены на жильё в Китае продолжают снижаться.',
      choices: [EventChoice('Принять', (g) {
        if (g.ownsHome) g.homeValue *= 0.92;
        if (g.rentalValue > 0) g.rentalValue *= 0.9;
        g.addStress(4, reason: 'рынок недвижимости');
      }, result: 'Стоимость недвижимости снизилась.')],
    ));
    deck.add(GameEvent(
      id: 'cn_hukou',
      title: 'Прописка (хукоу)',
      text: 'Из-за отсутствия городской прописки услуги обходятся дороже. Связи (${g.skills[Skill.network]!.toStringAsFixed(1)}) могут помочь.',
      choices: [EventChoice('Решить вопрос', (g) {
        if (g.skills[Skill.network]! >= 4.5) {
          g.cash += g.monthlyIncome * 0.05;
        } else {
          g.baseExpenses *= 1.04;
          g.addStress(6, reason: 'прописка');
        }
      }, result: 'Вопрос с пропиской улажен.')],
    ));
  }
  if (c.iso == 'RUS') {
    deck.add(GameEvent(
      id: 'ru_fx',
      title: 'Рубль ослаб',
      text: 'Курс рубля резко упал. Вклады в рублях теряют реальную стоимость, а валюта и золото дорожают.',
      choices: [
        EventChoice('Перевести 30% вклада в валюту', (g) {
          final part = g.deposit * 0.3;
          g.deposit -= part;
          g.gold += part * 1.05;
          g.addStress(6, reason: 'девальвация');
          g.goodDecisions++;
        }, result: 'Часть сбережений переведена в валюту.'),
        EventChoice('Оставить в рублях', (g) {
          g.deposit *= 0.9;
          g.addStress(6, reason: 'девальвация');
        }, result: 'Рублёвые сбережения обесценились.'),
      ],
    ));
    deck.add(GameEvent(
      id: 'ru_rate',
      title: 'Ключевая ставка выросла',
      text: 'Банки подняли ставки по вкладам: твои деньги на вкладе теперь работают лучше.',
      choices: [EventChoice('Отлично', (g) {
        g.depositBonus += 2;
        g.addStress(-3, reason: 'ставка выросла');
      }, result: 'Ставка по вкладу +2 п.п.')],
    ));
  }
  if (c.iso == 'TUR') {
    deck.add(GameEvent(
      id: 'tr_inflation',
      title: 'Инфляция 40%',
      text: 'Цены снова ускорились. Вклад в лире обесценивается, золото и валюта — защита.',
      choices: [
        EventChoice('Перевести 40% вклада в золото/валюту', (g) {
          final part = g.deposit * 0.4;
          g.deposit -= part;
          g.gold += part * 1.06;
          g.baseExpenses *= 1.02;
          g.addStress(8, reason: 'инфляция');
        }, result: 'Сбережения частично защищены от инфляции.'),
        EventChoice('Оставить в лире', (g) {
          g.deposit *= 0.88;
          g.baseExpenses *= 1.03;
          g.addStress(8, reason: 'инфляция');
        }, result: 'Лира продолжила таять.'),
      ],
    ));
  }
  if (c.iso == 'IND') {
    deck.add(GameEvent(
      id: 'in_offer',
      title: 'Оффер из IT-компании',
      text: 'Тебе предлагают новую работу. С финграмотностью ${g.skills[Skill.literacy]!.toStringAsFixed(1)} из 10 можно претендовать на лучшие условия.',
      choices: [
        EventChoice('Принять оффер', (g) {
          g.raiseSalary(g.skills[Skill.literacy]! >= 4.5 ? 1.15 : 1.08);
          g.skills[Skill.career] = math.min(10, g.skills[Skill.career]! + 0.2);
          g.addStress(-3, reason: 'новая работа');
          g.goodDecisions++;
        }, result: 'Новая работа: доход вырос.'),
        EventChoice('Остаться на месте', (g) {}, result: 'Остался на прежней работе.'),
      ],
    ));
    deck.add(GameEvent(
      id: 'in_scam',
      title: 'Мошенник в UPI',
      text: 'Приходит запрос «подтвердите возврат» — на самом деле это списание. Проверять или отклонить?',
      choices: [
        EventChoice('Проверить', (g) {
          if (g.skills[Skill.literacy]! >= Balance.scamHardThreshold) {
            g.goodDecisions++;
          } else {
            g.cash -= g.cash * 0.15;
            g.addStress(8, reason: 'мошенник в UPI');
            g.badDecisions++;
          }
        }, result: 'Проверка платежа.'),
        EventChoice('Отклонить', (g) {
          g.skills[Skill.discipline] = math.min(10, g.skills[Skill.discipline]! + 0.1);
        }, result: 'Запрос отклонён.'),
      ],
    ));
  }
  if (c.iso == 'EGY') {
    deck.add(GameEvent(
      id: 'eg_subsidy',
      title: 'Реформа субсидий',
      text: 'Правительство сокращает субсидии на топливо и хлеб — базовые расходы растут.',
      choices: [
        EventChoice('Ужаться', (g) {
          g.baseExpenses *= 1.02;
          g.skills[Skill.discipline] = math.min(10, g.skills[Skill.discipline]! + 0.1);
          g.addStress(4, reason: 'реформа субсидий');
        }, result: 'Расходы выросли умеренно.'),
        EventChoice('Жить как раньше', (g) {
          g.baseExpenses *= 1.06;
          g.addStress(6, reason: 'реформа субсидий');
        }, result: 'Расходы заметно выросли.'),
      ],
    ));
    deck.add(GameEvent(
      id: 'eg_devalue',
      title: 'Фунт девальвирован',
      text: 'Египетский фунт снова слабеет. Золото и валюта защищают сбережения.',
      choices: [
        EventChoice('Перевести 30% вклада в золото', (g) {
          final part = g.deposit * 0.3;
          g.deposit -= part;
          g.gold += part * 1.05;
          g.addStress(6, reason: 'девальвация фунта');
          g.goodDecisions++;
        }, result: 'Часть вклада переведена в золото.'),
        EventChoice('Оставить в фунтах', (g) {
          g.deposit *= 0.87;
          g.addStress(6, reason: 'девальвация фунта');
        }, result: 'Фунтовые сбережения подешевели.'),
      ],
    ));
  }
  if (c.iso == 'NGA') {
    deck.add(GameEvent(
      id: 'ng_generator',
      title: 'Генератор сломался',
      text: 'Без электричества бизнес и дом встают. Новый генератор стоит ${fmtUsd(g.monthlyIncome * 0.35)}.',
      choices: [
        EventChoice('Купить новый', (g) {
          g.spend(g.monthlyIncome * 0.35, reason: 'генератор');
          g.addStress(8, reason: 'поломка генератора');
        }, result: 'Куплен новый генератор.'),
        EventChoice('Починить', (g) {
          g.spend(g.monthlyIncome * 0.15, reason: 'ремонт генератора');
          g.skills[Skill.resilience] = math.min(10, g.skills[Skill.resilience]! + 0.1);
          g.addStress(8, reason: 'ремонт генератора');
        }, result: 'Генератор починен.'),
      ],
    ));
    deck.add(GameEvent(
      id: 'ng_naira',
      title: 'Найра упала',
      text: 'Курс найры снова рухнул. Крипта (P2P) и доллары — защита, но с риском.',
      choices: [
        EventChoice('Перевести 40% вклада в USDT', (g) {
          final part = g.deposit * 0.4;
          g.deposit -= part;
          g.gold += part * 1.04;
          g.addStress(6, reason: 'падение найры');
        }, result: 'Часть сбережений переведена в USDT.'),
        EventChoice('Оставить в найре', (g) {
          g.deposit *= 0.8;
          g.addStress(6, reason: 'падение найры');
        }, result: 'Сбережения в найре обесценились.'),
      ],
    ));
  }
  if (c.iso == 'TKM') {
    deck.add(GameEvent(
      id: 'tm_dual',
      title: 'Двойной курс маната',
      text: 'Чёрный курс валюты снова разошёлся с официальным. Наличные доллары и золото дорожают.',
      choices: [EventChoice('Ок', (g) {
        if (g.gold > 0) {
          g.gold *= 1.1;
        } else {
          g.baseExpenses *= 1.03;
        }
        g.addStress(5, reason: 'двойной курс');
      }, result: 'Двойной курс сыграл свою роль.')],
    ));
  }
  if (c.iso == 'VEN') {
    deck.add(GameEvent(
      id: 've_hyper',
      title: 'Гиперинфляция',
      text: 'Боливары тают за недели. Вклад в местной валюте обесценивается, доллары и крипта — спасают.',
      choices: [
        EventChoice('Перевести 50% вклада в доллары', (g) {
          final part = g.deposit * 0.5;
          g.deposit -= part;
          g.gold += part * 1.08;
          g.addStress(10, reason: 'гиперинфляция');
        }, result: 'Половина вклада спасена в долларах.'),
        EventChoice('Оставить в боливарах', (g) {
          g.deposit *= 0.5;
          g.addStress(10, reason: 'гиперинфляция');
        }, result: 'Боливары обесценились вдвое.'),
      ],
    ));
  }
  if (c.iso == 'PRK') {
    deck.add(GameEvent(
      id: 'kp_plan',
      title: 'Плановая кампания',
      text: 'Объявлена обязательная трудовая мобилизация. Можно выйти на работы или «откупиться».',
      choices: [
        EventChoice('Выйти на работы', (g) {
          g.skills[Skill.resilience] = math.max(0, g.skills[Skill.resilience]! - 0.2);
          g.addStress(10, reason: 'трудовая мобилизация');
          g.goodDecisions++;
        }, result: 'Отработал кампанию.'),
        EventChoice('Откупиться', (g) {
          g.spend(g.monthlyIncome * 0.5, reason: 'откуп от работ');
          g.addStress(5, reason: 'откуп от работ');
        }, result: 'Откупился от работ.'),
      ],
    ));
    deck.add(GameEvent(
      id: 'kp_market',
      title: 'Рынок закрыли',
      text: 'Власти ужесточили контроль над рынком. Связи (${g.skills[Skill.network]!.toStringAsFixed(1)}) помогут сохранить сбережения.',
      choices: [EventChoice('Ок', (g) {
        if (g.skills[Skill.network]! >= 4.5) {
          g.skills[Skill.network] = math.max(0, g.skills[Skill.network]! - 0.2);
        } else {
          g.gold *= 0.7;
        }
        g.addStress(6, reason: 'рынок закрыли');
      }, result: 'Проверка рынка.')],
    ));
  }

  // ---------- РАСШИРЕННЫЕ ФИНАНСЫ (v3): страховые случаи имущества, авто и жизни ----------
  if (g.expanded) {
    deck.add(_accidentEvent(g,
        id: 'x_home',
        kind: InsuranceKind.home,
        title: 'Протечка и ремонт',
        lead: 'Прорвало трубу — нужен сантехник и ремонт. Счёт — около',
        gross: g.monthlyExpenses * 0.8,
        diyShare: 0.4));
    deck.add(_accidentEvent(g,
        id: 'x_auto',
        kind: InsuranceKind.auto,
        title: 'ДТП на дороге',
        lead: 'Небольшая авария: ремонт и разбирательства. Счёт — около',
        gross: g.monthlyIncome * 0.6,
        diyShare: 0.5));
    deck.add(_accidentEvent(g,
        id: 'x_life',
        kind: InsuranceKind.life,
        title: 'Серьёзное заболевание',
        lead: 'Врачи нашли серьёзную болезнь — нужно дорогое лечение. Счёт — около',
        gross: g.monthlyIncome * 1.2,
        diyShare: 0));
  }

  return deck;
}
