import 'dart:math' as math;

import '../data/balance_data.dart';
import 'engine.dart';

// =====================================================================
// Вспомогательные конструкторы событий (v0.4)
// - оплата счетов в событиях только явная: наличными / с продажей активов /
//   рассрочка / неоплаченные счета (в expanded); spend() в событиях не используется,
//   кроме явно выбранного игроком проигрыша мошенникам;
// - у каждого события есть категория (tone), вес, флаг heavy и условие available.
// =====================================================================

String _claimKey(GameState g, String id) => '$id@${g.month}.${g.boardTurns}';

/// Явные варианты оплаты счёта [amount] в классике: наличными (если хватает) или
/// с продажей активов (если наличных мало, но ликвидных активов достаточно),
/// плюс рассрочка (+installmentPct%) в потребительский долг. Автокаскада нет.
List<EventChoice> _billChoices(
  GameState g, {
  required String payLabel,
  required double amount,
  required String reason,
  required void Function(GameState g) onPaid,
  double installmentPct = 0.15,
}) {
  final out = <EventChoice>[];
  if (amount <= 0.01) {
    out.add(EventChoice(payLabel, onPaid, result: '$payLabel: платить нечего.'));
    return out;
  }
  if (g.cash + 1e-6 >= amount) {
    out.add(EventChoice(
      '$payLabel наличными (${fmtUsd(amount)})',
      (g2) {
        g2.payFromCash(amount, reason: reason);
        onPaid(g2);
      },
      hint: 'Только наличные · активы не трогаем',
      result: '$payLabel: оплачено наличными ${fmtUsd(amount)}.',
    ));
  } else if (g.liquidAssets + 1e-6 >= amount) {
    out.add(EventChoice(
      '$payLabel с продажей активов (${fmtUsd(amount)})',
      (g2) {
        g2.payFromAssets(amount, reason: reason);
        onPaid(g2);
      },
      hint: 'Наличных не хватает: спишем вклад (комиссия ${Balance.depositWithdrawPenaltyPct.round()}%), '
          'затем акции (спред ${Balance.saleSpreadStocksPct.round()}%) и золото (${Balance.saleSpreadGoldPct.round()}%)',
      result: '$payLabel: оплачено ${fmtUsd(amount)} с продажей части активов.',
    ));
  }
  out.add(EventChoice(
    'Оформить рассрочку (+${(installmentPct * 100).round()}%)',
    (g2) {
      g2.consumerDebt += amount * (1 + installmentPct);
      g2.addStress(12, reason: 'долг: $reason');
      g2.badDecisions++;
    },
    hint: 'Долг ${fmtUsd(amount * (1 + installmentPct))} в потребительский долг · стресс +12',
    result: 'Счёт в рассрочку: потребительский долг +${fmtUsd(amount * (1 + installmentPct))}.',
  ));
  return out;
}

double _coveredFor(GameState g, InsuranceKind kind, double gross) {
  if (!g.isInsured(kind)) return 0;
  return math.min(g.insuranceLimit, math.max(0.0, gross - g.insuranceDeductible));
}

/// Варианты оплаты страхового случая в expanded. Полис учитывается один раз по
/// eventKey (через insuranceLoss); наличные, продажа активов, неоплаченные счета,
/// рассрочка и «своими силами» выбираются явно.
List<EventChoice> _insuredBillChoices(
  GameState g, {
  required String key,
  required InsuranceKind kind,
  required double gross,
  required double net,
  required double covered,
  required String payLabel,
  String? diyLabel,
  double diyCost = 0,
  String? diyReason,
}) {
  final out = <EventChoice>[];
  final insured = g.isInsured(kind);
  final coverageHint = insured
      ? 'Полис «${kind.ruName}»: покрытие ${fmtUsd(covered)} · на вас ${fmtUsd(net)}'
      : 'Полиса нет — весь счёт на вас';

  EventChoice viaInsurance({required String label, required String hint, bool sellAssets = false}) {
    return EventChoice(
      label,
      (g2) {
        if (sellAssets) g2.raiseCash(math.max(0.0, net - g2.cash));
        g2.insuranceLoss(key, kind.name, gross);
      },
      hint: hint,
      result: 'Страховой случай урегулирован (полис и наличные).',
    );
  }

  if (net <= 0.01) {
    out.add(viaInsurance(label: '$payLabel по полису (0)', hint: coverageHint));
    return out;
  }
  if (g.cash + 1e-6 >= net) {
    out.add(viaInsurance(label: '$payLabel наличными (${fmtUsd(net)})', hint: '$coverageHint · только наличные'));
  } else if (g.liquidAssets + 1e-6 >= net) {
    out.add(viaInsurance(
      label: '$payLabel с продажей активов (${fmtUsd(net)})',
      hint: '$coverageHint · наличных мало: продадим вклад/акции/золото со спредами',
      sellAssets: true,
    ));
  } else {
    out.add(viaInsurance(
      label: '$payLabel в неоплаченные счета (${fmtUsd(net)})',
      hint: '$coverageHint · наличных и активов не хватает: долг спишется на ближайшей получке, просрочка ударит по рейтингу',
    ));
  }
  out.add(EventChoice(
    'Оформить рассрочку (+15%)',
    (g2) {
      g2.consumerDebt += gross * 1.15;
      g2.addStress(12, reason: 'долг: $payLabel');
      g2.badDecisions++;
    },
    hint: 'Долг ${fmtUsd(gross * 1.15)} в потребительский долг · стресс +12 · полис не используется',
    result: 'Счёт в рассрочку: потребительский долг +${fmtUsd(gross * 1.15)}.',
  ));
  if (diyLabel != null && diyCost > 0.01 && g.cash + 1e-6 >= diyCost) {
    out.add(EventChoice(
      '$diyLabel (${fmtUsd(diyCost)})',
      (g2) {
        g2.payFromCash(diyCost, reason: diyReason ?? payLabel);
        g2.addStress(6, reason: diyReason ?? payLabel);
      },
      hint: 'Без страховой выплаты · только наличные · стресс +6',
      result: '$diyLabel: потрачено ${fmtUsd(diyCost)}.',
    ));
  }
  return out;
}

/// Счёт за лечение в expanded: полис «Здоровье» + явный выбор оплаты.
GameEvent _healthEvent(GameState g, {required String id, required String title, required String lead, required double gross}) {
  final key = _claimKey(g, id);
  final insured = g.isInsured(InsuranceKind.health);
  final covered = _coveredFor(g, InsuranceKind.health, gross);
  final net = gross - covered;
  final text = '$lead ${fmtUsd(gross)}. Полис «Здоровье»: ${insured ? 'активен — покроет ${fmtUsd(covered)} (франшиза ${fmtUsd(g.insuranceDeductible)}), на вас ${fmtUsd(net)}' : 'не активен — платить всё самим'}. '
      'Варианты оплаты показывают, что именно спишется: наличные, продажа активов, рассрочка или неоплаченные счета.';
  return GameEvent(
    id: id,
    title: title,
    text: text,
    tone: EventTone.negative,
    heavy: true,
    choices: _insuredBillChoices(
      g,
      key: key,
      kind: InsuranceKind.health,
      gross: gross,
      net: net,
      covered: covered,
      payLabel: 'Лечиться',
    ),
  );
}

/// Страховой случай имущества/авто/жизни в expanded.
GameEvent _accidentEvent(GameState g,
    {required String id,
    required InsuranceKind kind,
    required String title,
    required String lead,
    required double gross,
    required double diyShare,
    String? diyLabel,
    String? diyReason,
    bool Function(GameState g)? available}) {
  final key = _claimKey(g, id);
  final insured = g.isInsured(kind);
  final covered = _coveredFor(g, kind, gross);
  final net = gross - covered;
  final diyCost = gross * diyShare;
  final text = '$lead ${fmtUsd(gross)}. Полис «${kind.ruName}»: ${insured ? 'активен — покроет ${fmtUsd(covered)} (франшиза ${fmtUsd(g.insuranceDeductible)}), на вас ${fmtUsd(net)}' : 'не активен — без выплаты'}. '
      'Выбирайте оплату осознанно: наличные, продажа активов, рассрочка или неоплаченные счета.';
  return GameEvent(
    id: id,
    title: title,
    text: text,
    tone: EventTone.negative,
    heavy: true,
    available: available,
    choices: _insuredBillChoices(
      g,
      key: key,
      kind: kind,
      gross: gross,
      net: net,
      covered: covered,
      payLabel: 'Оплатить счёт',
      diyLabel: diyLabel,
      diyCost: diyCost,
      diyReason: diyReason,
    ),
  );
}

/// Колода событий: общие + национальные + расширенные (страховые случаи).
/// Доступность по состоянию проверяется в [GameState.drawEvent] через [GameEvent.available].
List<GameEvent> buildEventDeck(GameState g) {
  final c = g.c;
  final deck = <GameEvent>[];

  // ---------- ОБЩИЕ ----------
  // Медицина: в США отдельная национальная карточка us_medical — общую не дублируем.
  if (c.iso != 'USA') {
    if (g.expanded) {
      deck.add(_healthEvent(g,
          id: 'g_medical',
          title: 'Болезнь или травма',
          lead: 'Внезапно понадобилась помощь врача. Счёт — около',
          gross: g.monthlyExpenses * 0.7));
    } else {
      final cost = g.monthlyExpenses * 0.7;
      deck.add(GameEvent(
        id: 'g_medical',
        title: 'Болезнь или травма',
        text: 'Внезапно понадобилась помощь врача. Счёт — около ${fmtUsd(cost)}. '
            'Оплата — наличными, с продажей активов (вклад/акции/золото со спредами) или в рассрочку (+15%).',
        tone: EventTone.negative,
        heavy: true,
        choices: _billChoices(
          g,
          payLabel: 'Оплатить лечение',
          amount: cost,
          reason: 'лечение',
          onPaid: (g2) => g2.addStress(8, reason: 'болезнь'),
        ),
      ));
    }
  }

  deck.add(GameEvent(
    id: 'g_sidejob',
    title: 'Предложение подработки',
    text: 'Знакомый ищет человека на подработку. Твоя инициативность: ${g.skills[Skill.initiative]!.toStringAsFixed(1)} из 10. '
        'Оплата — ${fmtUsd(g.monthlyIncome * (g.skills[Skill.initiative]! >= 4.5 ? 0.3 : 0.15))}.',
    tone: EventTone.choice,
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
        hint: 'На счёт ${fmtUsd(g.monthlyIncome * (g.skills[Skill.initiative]! >= 4.5 ? 0.3 : 0.15))} · Инициативность +0.1 · Устойчивость −0.1 · стресс +6',
        result: 'Подработка оплачена.',
      ),
      EventChoice('Отдохнуть', (g) {
        g.skills[Skill.resilience] = math.min(10, g.skills[Skill.resilience]! + 0.1);
        g.addStress(-6, reason: 'отдых');
      }, hint: 'Стресс −6 · Устойчивость +0.1', result: 'Выбрал отдых.'),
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
      tone: EventTone.positive,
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
          hint: 'Оклад +8% навсегда · Карьера +0.2 · стресс −2',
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
        }, hint: 'Успех при (Карьера+Харизма)/2 ≥ ${threshold.toStringAsFixed(1)}: оклад +12% · провал: Карьера −0.2, Харизма −0.1, стресс +8', result: 'Итог переговоров о зарплате (карьера + харизма против порога).'),
      ],
    ));
  }

  // Курс за наличные: если наличных не хватает — вариант оплаты не предлагается.
  final courseCost = g.monthlyExpenses * 0.35;
  deck.add(GameEvent(
    id: 'g_course',
    title: 'Курс повышения квалификации',
    text: 'Можно пройти курс за ${fmtUsd(courseCost)} наличными: финансовая грамотность +0.5.',
    tone: EventTone.choice,
    choices: [
      if (g.cash + 1e-6 >= courseCost)
        EventChoice('Оплатить курс наличными (${fmtUsd(courseCost)})', (g) {
          g.payFromCash(courseCost, reason: 'курс');
          g.skills[Skill.literacy] = math.min(10, g.skills[Skill.literacy]! + 0.5);
          g.goodDecisions++;
        }, hint: 'Только наличные · Финграмотность +0.5', result: 'Курс пройден: финграмотность +0.5.'),
      EventChoice('Пропустить', (g) {}, result: 'Курс пропущен.'),
    ],
  ));

  final networkingCost = g.monthlyExpenses * 0.15;
  deck.add(GameEvent(
    id: 'g_networking',
    title: 'Нетворкинг-встреча',
    text: 'Приглашают на деловую встречу: вход ${fmtUsd(networkingCost)} наличными. Новые знакомства и навык общения.',
    tone: EventTone.choice,
    choices: [
      if (g.cash + 1e-6 >= networkingCost)
        EventChoice('Пойти (${fmtUsd(networkingCost)} наличными)', (g) {
          g.payFromCash(networkingCost, reason: 'нетворкинг');
          g.skills[Skill.network] = math.min(10, g.skills[Skill.network]! + 0.3);
          g.skills[Skill.charisma] = math.min(10, g.skills[Skill.charisma]! + 0.3);
          g.goodDecisions++;
        }, hint: 'Только наличные · Связи +0.3 · Харизма +0.3', result: 'Новые знакомства: связи +0.3, харизма +0.3.'),
      EventChoice('Остаться дома', (g) {
        g.addStress(-2, reason: 'отдых');
      }, hint: 'Бесплатно · стресс −2', result: 'Пропустил встречу.'),
    ],
  ));

  // Мошенничество: безопасная проверка всегда доступна, навык влияет только на рискованный вариант.
  deck.add(GameEvent(
    id: 'g_scam',
    title: 'Звонок «из банка»',
    text: 'Незнакомец представляется сотрудником банка и просит перевести деньги «на безопасный счёт». '
        'Можно перезвонить в банк по официальному номеру (безопасно) или попробовать распознать уловку самому по разговору: '
        'при Финграмотности ≥ ${Balance.scamThreshold.toStringAsFixed(1)} обман раскроется; иначе спишется ${(Balance.scamLossShare * 100).round()}% накоплений (наличные и вклад) через общий механизм расходов.',
    tone: EventTone.choice,
    choices: [
      EventChoice(
        'Перезвонить в банк по официальному номеру',
        (g) {
          g.skills[Skill.literacy] = math.min(10, g.skills[Skill.literacy]! + 0.1);
          g.goodDecisions++;
        },
        hint: 'Безопасно · Финграмотность +0.1 · без потерь',
        result: 'В банке подтвердили: звонок был мошенническим. Финграмотность +0.1.',
      ),
      EventChoice(
        'Распознать мошенника самому (Финграмотность ≥ ${Balance.scamThreshold.toStringAsFixed(1)})',
        (g) {
          if (g.skills[Skill.literacy]! >= Balance.scamThreshold) {
            g.skills[Skill.literacy] = math.min(10, g.skills[Skill.literacy]! + 0.2);
            g.goodDecisions++;
          } else {
            final loss = (g.cash + g.deposit) * Balance.scamLossShare;
            g.spend(loss, reason: 'мошенники');
            g.addStress(8, reason: 'мошенники');
            g.badDecisions++;
          }
        },
        hint: 'Успех: Финграмотность +0.2 · провал: −${(Balance.scamLossShare * 100).round()}% накоплений (наличные/вклад), стресс +8',
        result: 'Итог разговора с «сотрудником банка» (проверка Финграмотности).',
      ),
    ],
  ));

  // Друг просит в долг: отказ без штрафа; возврат — на следующей получке при Связях ≥ порога.
  final friendSum = g.monthlyIncome * Balance.friendLoanShare;
  final canLendFriend = friendSum > 0.01 && g.cash + 1e-6 >= friendSum;
  deck.add(GameEvent(
    id: 'g_friend',
    title: 'Друг просит в долг',
    text: 'Друг просит ${fmtUsd(friendSum)} до зарплаты и обещает вернуть на ближайшей получке. '
        'Вернут, только если к тому моменту Связи будут ≥ ${Balance.friendReturnNetwork.toStringAsFixed(1)} (сейчас ${g.skills[Skill.network]!.toStringAsFixed(1)}). '
        'Отказ не штрафуется.',
    tone: EventTone.choice,
    choices: [
      if (canLendFriend)
        EventChoice(
          'Дать в долг (${fmtUsd(friendSum)} наличными)',
          (g) {
            g.payFromCash(friendSum, reason: 'долг другу');
            g.friendLoan = friendSum;
            g.skills[Skill.network] = math.min(10, g.skills[Skill.network]! + 0.1);
          },
          hint: 'Возврат на следующей получке при Связях ≥ ${Balance.friendReturnNetwork.toStringAsFixed(1)}, иначе долг пропадёт · Связи +0.1',
          result: 'Дал в долг до ближайшей получки.',
        ),
      EventChoice(
        'Вежливо отказать',
        (g) {},
        hint: 'Без штрафа для навыков · деньги остаются у вас',
        result: 'Отказал вежливо — без последствий для Связей.',
      ),
    ],
  ));

  // Цены выросли: первый вариант реально снижает постоянные расходы, но повышает стресс.
  deck.add(GameEvent(
    id: 'g_inflation',
    title: 'Цены выросли',
    text: 'Инфляция ускорилась: продукты и транспорт дорожают. Можно пересмотреть бюджет и ужаться '
        'или жить как раньше. Эффект постоянный: расходы меняются до конца партии.',
    tone: EventTone.negative,
    choices: [
      EventChoice('Пересмотреть бюджет (расходы −3% навсегда)', (g) {
        g.baseExpenses *= 0.97;
        g.addStress(4, reason: 'жёсткая экономия');
        g.skills[Skill.discipline] = math.min(10, g.skills[Skill.discipline]! + 0.1);
      }, hint: 'Постоянные расходы −3% навсегда · стресс +4 · Дисциплина +0.1', result: 'Бюджет пересмотрен: постоянные расходы −3% навсегда (стресс +4).'),
      EventChoice('Жить как раньше', (g) {
        g.baseExpenses *= 1.04;
      }, hint: 'Постоянные расходы +4% навсегда · без стресса', result: 'Расходы выросли на 4% навсегда.'),
    ],
  ));

  if (!g.ownsHome) {
    final moveCost = g.rentMonthly * 0.5;
    final canMove = g.cash + 1e-6 >= moveCost;
    deck.add(GameEvent(
      id: 'g_rent',
      title: 'Арендодатель поднял аренду',
      text: 'Аренда может вырасти на 7% навсегда. Можно переехать: переезд обойдётся в ${fmtUsd(moveCost)} наличными, '
          'а новая аренда вырастет лишь на 2% (тоже навсегда).',
      tone: EventTone.negative,
      choices: [
        EventChoice('Согласиться (+7% аренды)', (g) {
          g.rentMonthly *= 1.07;
          g.addStress(2, reason: 'аренда выросла');
        }, hint: 'Аренда +7% навсегда · стресс +2', result: 'Аренда +7% навсегда.'),
        if (canMove)
          EventChoice('Переехать (${fmtUsd(moveCost)} наличными)', (g) {
            g.payFromCash(moveCost, reason: 'переезд');
            g.rentMonthly *= 1.02;
            g.addStress(5, reason: 'переезд');
          }, hint: 'Только наличные · аренда +2% навсегда · стресс +5', result: 'Переезд: аренда почти не выросла.'),
      ],
    ));
  }

  final partyCost = g.monthlyExpenses * 0.1;
  final modestCost = g.monthlyExpenses * 0.04;
  deck.add(GameEvent(
    id: 'g_festival',
    title: 'Праздники и подарки',
    text: 'Сезон праздников: подарки и застолье обойдутся примерно в ${fmtUsd(partyCost)} наличными. '
        'Можно отметить скромнее (${fmtUsd(modestCost)}) — или провести праздники тихо.',
    tone: EventTone.choice,
    choices: [
      if (g.cash + 1e-6 >= partyCost)
        EventChoice('Отметить (${fmtUsd(partyCost)} наличными)', (g) {
          g.payFromCash(partyCost, reason: 'праздники');
          g.addStress(-5, reason: 'праздники');
        }, hint: 'Только наличные · стресс −5', result: 'Праздники оплачены.'),
      if (g.cash + 1e-6 >= modestCost)
        EventChoice('Скромный бюджет (${fmtUsd(modestCost)} наличными)', (g) {
          g.payFromCash(modestCost, reason: 'праздники');
          g.skills[Skill.discipline] = math.min(10, g.skills[Skill.discipline]! + 0.1);
          g.addStress(-2, reason: 'праздники');
        }, hint: 'Только наличные · Дисциплина +0.1 · стресс −2', result: 'Скромные праздники.'),
      if (g.cash + 1e-6 < partyCost && g.cash + 1e-6 < modestCost)
        EventChoice('Тихие праздники', (g) {}, hint: 'Денег на праздник нет · без трат', result: 'Праздники прошли тихо.'),
    ],
  ));

  // --- Новые общие события: работа, резерв, вклад, акции, аренда, бизнес, навыки ---
  deck.add(GameEvent(
    id: 'g_job_bonus',
    title: 'Премия за результат',
    text: 'Руководство отметило результат. Премия — ${fmtUsd(g.monthlyIncome * (0.15 + 0.02 * g.skills[Skill.career]!))} '
        '(15% оклада + 2% за каждую единицу Карьеры; сейчас ${g.skills[Skill.career]!.toStringAsFixed(1)}). Можно взять деньгами или отгулами.',
    tone: EventTone.positive,
    available: (g) => g.skills[Skill.career]! >= 2.0 && g.monthlyIncome > 1,
    choices: [
      EventChoice('Взять деньгами', (g) {
        g.cash += g.monthlyIncome * (0.15 + 0.02 * g.skills[Skill.career]!);
        g.skills[Skill.career] = math.min(10, g.skills[Skill.career]! + 0.1);
      }, hint: 'На счёт ${fmtUsd(g.monthlyIncome * (0.15 + 0.02 * g.skills[Skill.career]!))} · Карьера +0.1', result: 'Премия получена на счёт.'),
      EventChoice('Взять отгулами', (g) {
        g.addStress(-8, reason: 'отгулы');
        g.skills[Skill.resilience] = math.min(10, g.skills[Skill.resilience]! + 0.1);
      }, hint: 'Стресс −8 · Устойчивость +0.1 · без денег', result: 'Взял отгулами: отдохнул (стресс −8).'),
    ],
  ));

  final dividend = g.stocks * Balance.stockDividendPct / 100;
  deck.add(GameEvent(
    id: 'g_dividends',
    title: 'Разовые дивиденды',
    text: 'Компании из вашего портфеля (${fmtUsd(g.stocks)}) выплатили разовые дивиденды: ${fmtUsd(dividend)} '
        '(${Balance.stockDividendPct.round()}% портфеля). Портфель не меняется.',
    tone: EventTone.positive,
    available: (g) => g.stocks > 1,
    choices: [
      EventChoice('Получить дивиденды (${fmtUsd(dividend)})', (g) {
        g.cash += dividend;
        g.goodDecisions++;
      }, hint: 'На счёт ${fmtUsd(dividend)} · портфель не меняется', result: 'Дивиденды зачислены на счёт.'),
    ],
  ));

  deck.add(GameEvent(
    id: 'g_deposit_promo',
    title: 'Повышенная ставка по вкладу',
    text: 'Банк предлагает промо-ставку: +${Balance.depositPromoBonusPct} п.п. к вкладу на ${Balance.depositPromoMonths} мес. '
        'Сейчас ставка ${g.depositRateNow.toStringAsFixed(1)}%, будет ${(g.depositRateNow + Balance.depositPromoBonusPct).toStringAsFixed(1)}% — на срок, потом вернётся к обычной.',
    tone: EventTone.choice,
    available: (g) => g.deposit > 1,
    choices: [
      EventChoice('Подключить промо (+${Balance.depositPromoBonusPct} п.п. на ${Balance.depositPromoMonths} мес.)', (g) {
        g.depositPromoBonus = Balance.depositPromoBonusPct;
        g.depositPromoMonths = Balance.depositPromoMonths;
        g.goodDecisions++;
      }, hint: 'Действует ${Balance.depositPromoMonths} ближайшие получки, затем ставка вернётся', result: 'Промо-ставка подключена.'),
      EventChoice('Отказаться', (g) {}, result: 'Без промо-ставки.'),
    ],
  ));

  deck.add(GameEvent(
    id: 'g_grant',
    title: 'Бесплатное обучение',
    text: 'Образовательный фонд даёт грант на курс финансовой грамотности: бесплатно, Финграмотность +0.4.',
    tone: EventTone.positive,
    choices: [
      EventChoice('Пройти курс', (g) {
        g.skills[Skill.literacy] = math.min(10, g.skills[Skill.literacy]! + 0.4);
        g.goodDecisions++;
      }, hint: 'Финграмотность +0.4 · бесплатно', result: 'Курс пройден: Финграмотность +0.4.'),
      EventChoice('Отказаться', (g) {}, result: 'Отказался от гранта.'),
    ],
  ));

  final rentBonus = g.rentalMonthlyIncome;
  deck.add(GameEvent(
    id: 'g_landlord_good',
    title: 'Арендатор продлил договор',
    text: 'Арендатор продлил договор и сразу внёс бонус за стабильность: ${fmtUsd(rentBonus)} (месячная рента).',
    tone: EventTone.positive,
    available: (g) => g.rentalValue > 1,
    choices: [
      EventChoice('Получить бонус (${fmtUsd(rentBonus)})', (g) {
        g.cash += rentBonus;
      }, hint: 'На счёт ${fmtUsd(rentBonus)}', result: 'Бонус от арендатора получен.'),
    ],
  ));

  final contractAdvance = g.businessMonthlyIncome * 1.5;
  deck.add(GameEvent(
    id: 'g_business_contract',
    title: 'Новый контракт',
    text: 'Крупный клиент подписал контракт: аванс ${fmtUsd(contractAdvance)} (1.5 месячной прибыли бизнеса).',
    tone: EventTone.positive,
    available: (g) => g.businessValue > 1,
    choices: [
      EventChoice('Подписать контракт (${fmtUsd(contractAdvance)})', (g) {
        g.cash += contractAdvance;
        g.skills[Skill.initiative] = math.min(10, g.skills[Skill.initiative]! + 0.1);
      }, hint: 'На счёт ${fmtUsd(contractAdvance)} · Инициативность +0.1', result: 'Контракт подписан, аванс получен.'),
    ],
  ));

  final dropPct = (Balance.stockDropMinPct + g.rng.nextDouble() * (Balance.stockDropMaxPct - Balance.stockDropMinPct)) / 100;
  final stocksAfterDrop = g.stocks * (1 - dropPct);
  final sell30Proceeds = g.stocks * 0.30 * (1 - dropPct) * (1 - Balance.saleSpreadStocksPct / 100);
  deck.add(GameEvent(
    id: 'g_stock_drop',
    title: 'Просадка рынка акций',
    text: 'Индекс упал на ${(dropPct * 100).toStringAsFixed(1)}%: портфель ${fmtUsd(g.stocks)} → ${fmtUsd(stocksAfterDrop)}. '
        'Наличные не списываются — меняется только стоимость бумаг.',
    tone: EventTone.negative,
    available: (g) => g.stocks > 1,
    choices: [
      EventChoice('Переждать просадку', (g) {
        g.stocks = math.max(0, g.stocks * (1 - dropPct));
        g.addStress(4, reason: 'просадка рынка');
      }, hint: 'Портфель ${fmtUsd(stocksAfterDrop)} · наличные не трогаем · стресс +4', result: 'Переждали просадку: портфель ${fmtUsd(stocksAfterDrop)}.'),
      EventChoice('Продать 30% портфеля', (g) {
        final proceeds = g.stocks * 0.30 * (1 - dropPct) * (1 - Balance.saleSpreadStocksPct / 100);
        final rest = g.stocks * 0.70 * (1 - dropPct);
        g.cash += proceeds;
        g.stocks = rest;
        g.addStress(2, reason: 'продажа на просадке');
      }, hint: 'На счёт ${fmtUsd(sell30Proceeds)} (спред ${Balance.saleSpreadStocksPct.round()}%) · остаток ${fmtUsd(g.stocks * 0.70 * (1 - dropPct))} · стресс +2', result: 'Продали 30% портфеля на просадке.'),
    ],
  ));

  final depositFee = g.deposit * Balance.depositFeeShare;
  deck.add(GameEvent(
    id: 'g_deposit_fee',
    title: 'Комиссия банка',
    text: 'Банк начислил комиссию за обслуживание вклада: ${(Balance.depositFeeShare * 100).round()}% (${fmtUsd(depositFee)}). '
        'При Финграмотности ≥ ${Balance.scamThreshold.toStringAsFixed(1)} комиссию можно оспорить; при провале или отказе от спора она спишется со вклада.',
    tone: EventTone.negative,
    available: (g) => g.deposit > 1,
    choices: [
      EventChoice('Оспорить комиссию (Финграмотность ≥ ${Balance.scamThreshold.toStringAsFixed(1)})', (g) {
        if (g.skills[Skill.literacy]! >= Balance.scamThreshold) {
          g.skills[Skill.literacy] = math.min(10, g.skills[Skill.literacy]! + 0.1);
          g.goodDecisions++;
        } else {
          g.deposit *= 1 - Balance.depositFeeShare;
          g.addStress(3, reason: 'спор с банком');
          g.badDecisions++;
        }
      }, hint: 'Успех: комиссия отменена, Финграмотность +0.1 · провал: вклад −${(Balance.depositFeeShare * 100).round()}%, стресс +3', result: 'Спор с банком о комиссии (проверка Финграмотности).'),
      EventChoice('Смириться и заплатить', (g) {
        g.deposit *= 1 - Balance.depositFeeShare;
        g.addStress(1, reason: 'комиссия банка');
      }, hint: 'Вклад −${(Balance.depositFeeShare * 100).round()}% (${fmtUsd(depositFee)}) · стресс +1', result: 'Комиссия списана со вклада.'),
    ],
  ));

  deck.add(GameEvent(
    id: 'g_paycut',
    title: 'Временное снижение дохода',
    text: 'Компания сокращает бюджет: оклад могут урезать на ${Balance.payCutPct.round()}% на ${Balance.payCutMonths} мес. '
        'Можно принять — или отстоять оклад: при Карьере ≥ 5.0 получится, иначе сокращение всё равно введут (и стресс сильнее).',
    tone: EventTone.negative,
    available: (g) => g.payCutMonths == 0 && g.monthlyIncome > 1,
    choices: [
      EventChoice('Принять (−${Balance.payCutPct.round()}% на ${Balance.payCutMonths} мес.)', (g) {
        g.applyPayCut(Balance.payCutPct / 100, Balance.payCutMonths, reason: 'сокращение');
        g.addStress(6, reason: 'снижение оклада');
      }, hint: 'Доход ${fmtUsd(g.monthlyIncome)} → ${fmtUsd(g.monthlyIncome * (1 - Balance.payCutPct / 100))}/мес на ${Balance.payCutMonths} получки · стресс +6', result: 'Сокращение принято: оклад снижен временно.'),
      EventChoice('Отстоять оклад (Карьера ≥ 5.0)', (g) {
        if (g.skills[Skill.career]! >= 5.0) {
          g.skills[Skill.career] = math.min(10, g.skills[Skill.career]! + 0.1);
          g.goodDecisions++;
        } else {
          g.applyPayCut(Balance.payCutPct / 100, Balance.payCutMonths, reason: 'сокращение');
          g.skills[Skill.career] = math.max(0, g.skills[Skill.career]! - 0.1);
          g.addStress(10, reason: 'неудачный спор о сокращении');
          g.badDecisions++;
        }
      }, hint: 'Успех: без сокращения, Карьера +0.1 · провал: сокращение, Карьера −0.1, стресс +10', result: 'Спор о сокращении (проверка Карьеры).'),
    ],
  ));

  final repairRentCost = g.rentalMonthlyIncome * 1.5;
  deck.add(GameEvent(
    id: 'g_rent_repair',
    title: 'Ремонт в съёмной квартире',
    text: 'Сломался бойлер и протекла труба: ремонт обойдётся в ${fmtUsd(repairRentCost)} (1.5 месячной ренты). '
        'Оплата — наличными, с продажей активов или в рассрочку (+15%).',
    tone: EventTone.negative,
    available: (g) => g.rentalValue > 1,
    choices: _billChoices(
      g,
      payLabel: 'Оплатить ремонт',
      amount: repairRentCost,
      reason: 'ремонт арендной квартиры',
      onPaid: (g2) => g2.addStress(4, reason: 'ремонт квартиры'),
    ),
  ));

  final repairBizCost = g.businessValue * 0.02;
  deck.add(GameEvent(
    id: 'g_business_breakdown',
    title: 'Сбой оборудования',
    text: 'Оборудование в бизнесе вышло из строя: простой и ремонт — ${fmtUsd(repairBizCost)} (2% стоимости бизнеса). '
        'Оплата — наличными, с продажей активов или в рассрочку (+15%).',
    tone: EventTone.negative,
    available: (g) => g.businessValue > 1,
    choices: _billChoices(
      g,
      payLabel: 'Оплатить ремонт',
      amount: repairBizCost,
      reason: 'ремонт оборудования',
      onPaid: (g2) => g2.addStress(4, reason: 'сбой оборудования'),
    ),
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
      final cost = g.monthlyIncome * 1.2;
      deck.add(GameEvent(
        id: 'us_medical',
        title: 'Медицинская страховка не всё покрыла',
        text: 'Счёт за лечение — ${fmtUsd(cost)}. В США медицина — главный источник долгов. '
            'Оплата — наличными, с продажей активов или в рассрочку (+20%).',
        tone: EventTone.negative,
        heavy: true,
        choices: _billChoices(
          g,
          payLabel: 'Оплатить лечение',
          amount: cost,
          reason: 'медицинский счёт',
          installmentPct: 0.20,
          onPaid: (g2) => g2.addStress(10, reason: 'медицинский счёт'),
        ),
      ));
    }
    final us401 = math.min(g.cash, g.monthlyIncome * 0.5);
    deck.add(GameEvent(
      id: 'us_401k',
      title: 'Взнос в 401(k)',
      text: 'Работодатель добавляет 10% к взносу на пенсионный счёт (вклад). Внести можно до ${fmtUsd(g.monthlyIncome * 0.5)} из наличных; сейчас доступно ${fmtUsd(us401)}.',
      tone: EventTone.choice,
      choices: [
        if (us401 > 1)
          EventChoice('Внести ${fmtUsd(us401)} → вклад ${fmtUsd(us401 * 1.1)}', (g) {
            g.payFromCash(us401, reason: 'взнос 401(k)');
            g.deposit += us401 * 1.1;
            g.goodDecisions++;
          }, hint: 'Только наличные · бонус работодателя +10% сразу на вклад', result: 'Взнос в 401(k) сделан, бонус 10% зачислен.'),
        EventChoice('Отказаться', (g) {}, result: 'Без взноса.'),
      ],
    ));
  }
  if (c.iso == 'JPN') {
    deck.add(GameEvent(
      id: 'jp_bonus',
      title: 'Летний бонус',
      text: 'Компания выплатила сезонный бонус — ${fmtUsd(g.monthlyIncome * 0.6)}.',
      tone: EventTone.positive,
      choices: [EventChoice('Получить', (g) {
        g.cash += g.monthlyIncome * 0.6;
        g.skills[Skill.career] = math.min(10, g.skills[Skill.career]! + 0.1);
        g.addStress(-4, reason: 'бонус');
      }, hint: 'На счёт ${fmtUsd(g.monthlyIncome * 0.6)} · Карьера +0.1 · стресс −4', result: 'Бонус получен.')],
    ));
    deck.add(GameEvent(
      id: 'jp_overwork',
      title: 'Переработки',
      text: 'Просят остаться сверхурочно. Доплата — ${fmtUsd(g.monthlyIncome * 0.15)}.',
      tone: EventTone.choice,
      choices: [
        EventChoice('Работать сверхурочно', (g) {
          g.cash += g.monthlyIncome * 0.15;
          g.skills[Skill.resilience] = math.max(0, g.skills[Skill.resilience]! - 0.4);
          g.addStress(14, reason: 'переработки');
        }, hint: 'На счёт ${fmtUsd(g.monthlyIncome * 0.15)} · Устойчивость −0.4 · стресс +14', result: 'Переработка оплачена, но силы ушли.'),
        EventChoice('Уйти вовремя', (g) {
          g.skills[Skill.career] = math.max(0, g.skills[Skill.career]! - 0.1);
          g.skills[Skill.resilience] = math.min(10, g.skills[Skill.resilience]! + 0.1);
          g.addStress(-5, reason: 'баланс работы и жизни');
        }, hint: 'Карьера −0.1 · Устойчивость +0.1 · стресс −5', result: 'Баланс работы и жизни.'),
      ],
    ));
  }
  if (c.iso == 'CHE') {
    deck.add(GameEvent(
      id: 'ch_insurance',
      title: 'Медстраховка подорожала',
      text: 'Обязательная медстраховка в Швейцарии выросла в цене: постоянные расходы +3% навсегда.',
      tone: EventTone.negative,
      choices: [EventChoice('Ок', (g) {
        g.baseExpenses *= 1.03;
      }, hint: 'Постоянные расходы +3% навсегда', result: 'Страховка +3% к постоянным расходам навсегда.')],
    ));
  }
  if (c.iso == 'CHN') {
    deck.add(GameEvent(
      id: 'cn_property',
      title: 'Рынок недвижимости остыл',
      text: 'Цены на жильё в Китае продолжают снижаться: своё жильё подешевеет на 8%, арендная — на 10%.',
      tone: EventTone.negative,
      available: (g) => g.ownsHome || g.rentalValue > 1,
      choices: [EventChoice('Принять', (g) {
        if (g.ownsHome) g.homeValue *= 0.92;
        if (g.rentalValue > 0) g.rentalValue *= 0.9;
        g.addStress(4, reason: 'рынок недвижимости');
      }, hint: 'Своё жильё −8% · арендная недвижимость −10% · стресс +4', result: 'Стоимость недвижимости снизилась.')],
    ));
    deck.add(GameEvent(
      id: 'cn_hukou',
      title: 'Прописка (хукоу)',
      text: 'Из-за отсутствия городской прописки услуги обходятся дороже. Связи (${g.skills[Skill.network]!.toStringAsFixed(1)}) могут помочь: '
          'при Связях ≥ 4.5 — доход +5% оклада, иначе постоянные расходы +4% навсегда и стресс +6.',
      tone: EventTone.negative,
      choices: [EventChoice('Решить вопрос', (g) {
        if (g.skills[Skill.network]! >= 4.5) {
          g.cash += g.monthlyIncome * 0.05;
        } else {
          g.baseExpenses *= 1.04;
          g.addStress(6, reason: 'прописка');
        }
      }, hint: 'Проверка Связей ≥ 4.5: успех +5% оклада · провал: расходы +4% навсегда, стресс +6', result: 'Вопрос с пропиской улажен.')],
    ));
  }
  if (c.iso == 'RUS') {
    deck.add(GameEvent(
      id: 'ru_fx',
      title: 'Рубль ослаб',
      text: 'Курс рубля резко упал. Вклад в рублях (${fmtUsd(g.deposit)}) теряет стоимость, а валюта и золото дорожают.',
      tone: EventTone.negative,
      available: (g) => g.deposit > 1,
      choices: [
        EventChoice('Перевести 30% вклада в валюту', (g) {
          final part = g.deposit * 0.3;
          g.deposit -= part;
          g.gold += part * 1.05;
          g.addStress(6, reason: 'девальвация');
          g.goodDecisions++;
        }, hint: '30% вклада → золото/валюта с бонусом +5% · стресс +6', result: 'Часть сбережений переведена в валюту.'),
        EventChoice('Оставить в рублях', (g) {
          g.deposit *= 0.9;
          g.addStress(6, reason: 'девальвация');
        }, hint: 'Вклад −10% · стресс +6', result: 'Рублёвые сбережения обесценились.'),
      ],
    ));
    deck.add(GameEvent(
      id: 'ru_rate',
      title: 'Ключевая ставка выросла',
      text: 'Банки подняли ставки по вкладам: твои деньги на вкладе теперь работают лучше (+2 п.п. к ставке навсегда).',
      tone: EventTone.positive,
      choices: [EventChoice('Отлично', (g) {
        g.depositBonus += 2;
        g.addStress(-3, reason: 'ставка выросла');
      }, hint: 'Ставка вклада +2 п.п. навсегда · стресс −3', result: 'Ставка по вкладу +2 п.п.')],
    ));
  }
  if (c.iso == 'TUR') {
    deck.add(GameEvent(
      id: 'tr_inflation',
      title: 'Инфляция 40%',
      text: 'Цены снова ускорились. Вклад в лире (${fmtUsd(g.deposit)}) обесценивается, золото и валюта — защита; импорт дорожает в любом случае.',
      tone: EventTone.negative,
      choices: [
        EventChoice('Перевести 40% вклада в золото/валюту', (g) {
          final part = g.deposit * 0.4;
          g.deposit -= part;
          g.gold += part * 1.06;
          g.baseExpenses *= 1.02;
          g.addStress(8, reason: 'инфляция');
        }, hint: '40% вклада → золото/валюта с бонусом +6% · расходы +2% навсегда · стресс +8', result: 'Сбережения частично защищены от инфляции.'),
        EventChoice('Оставить в лире', (g) {
          g.deposit *= 0.88;
          g.baseExpenses *= 1.03;
          g.addStress(8, reason: 'инфляция');
        }, hint: 'Вклад −12% · расходы +3% навсегда · стресс +8', result: 'Лира продолжила таять.'),
      ],
    ));
  }
  if (c.iso == 'IND') {
    deck.add(GameEvent(
      id: 'in_offer',
      title: 'Оффер из IT-компании',
      text: 'Тебе предлагают новую работу. С финграмотностью ${g.skills[Skill.literacy]!.toStringAsFixed(1)} из 10 можно претендовать на лучшие условия: '
          'при Финграмотности ≥ 4.5 оклад +15%, иначе +8%.',
      tone: EventTone.positive,
      choices: [
        EventChoice('Принять оффер', (g) {
          g.raiseSalary(g.skills[Skill.literacy]! >= 4.5 ? 1.15 : 1.08);
          g.skills[Skill.career] = math.min(10, g.skills[Skill.career]! + 0.2);
          g.addStress(-3, reason: 'новая работа');
          g.goodDecisions++;
        }, hint: 'Оклад +15% (Финграмотность ≥ 4.5) или +8% навсегда · Карьера +0.2 · стресс −3', result: 'Новая работа: доход вырос.'),
        EventChoice('Остаться на месте', (g) {}, result: 'Остался на прежней работе.'),
      ],
    ));
    deck.add(GameEvent(
      id: 'in_scam',
      title: 'Мошенник в UPI',
      text: 'Приходит запрос «подтвердите возврат» — на самом деле это списание. '
          'Можно проверить в банковском приложении (безопасно) или разобраться самому: при Финграмотности ≥ ${Balance.scamHardThreshold.toStringAsFixed(1)} обман раскроется, '
          'иначе спишется ${(Balance.scamLossShare * 100).round()}% накоплений (наличные и вклад).',
      tone: EventTone.choice,
      choices: [
        EventChoice('Проверить в банковском приложении', (g) {
          g.skills[Skill.literacy] = math.min(10, g.skills[Skill.literacy]! + 0.1);
          g.goodDecisions++;
        }, hint: 'Безопасно · Финграмотность +0.1', result: 'Запрос оказался мошенническим — вы не пострадали.'),
        EventChoice('Разобраться самому (Финграмотность ≥ ${Balance.scamHardThreshold.toStringAsFixed(1)})', (g) {
          if (g.skills[Skill.literacy]! >= Balance.scamHardThreshold) {
            g.skills[Skill.literacy] = math.min(10, g.skills[Skill.literacy]! + 0.2);
            g.goodDecisions++;
          } else {
            final loss = (g.cash + g.deposit) * Balance.scamLossShare;
            g.spend(loss, reason: 'мошенник в UPI');
            g.addStress(8, reason: 'мошенник в UPI');
            g.badDecisions++;
          }
        }, hint: 'Успех: Финграмотность +0.2 · провал: −${(Balance.scamLossShare * 100).round()}% накоплений, стресс +8', result: 'Итог разбора запроса UPI (проверка Финграмотности).'),
        EventChoice('Отклонить запрос', (g) {
          g.skills[Skill.discipline] = math.min(10, g.skills[Skill.discipline]! + 0.1);
        }, hint: 'Безопасно · Дисциплина +0.1', result: 'Запрос отклонён.'),
      ],
    ));
  }
  if (c.iso == 'EGY') {
    deck.add(GameEvent(
      id: 'eg_subsidy',
      title: 'Реформа субсидий',
      text: 'Правительство сокращает субсидии на топливо и хлеб — постоянные расходы растут.',
      tone: EventTone.negative,
      choices: [
        EventChoice('Ужаться', (g) {
          g.baseExpenses *= 1.02;
          g.skills[Skill.discipline] = math.min(10, g.skills[Skill.discipline]! + 0.1);
          g.addStress(4, reason: 'реформа субсидий');
        }, hint: 'Постоянные расходы +2% навсегда · Дисциплина +0.1 · стресс +4', result: 'Расходы выросли умеренно (+2% навсегда).'),
        EventChoice('Жить как раньше', (g) {
          g.baseExpenses *= 1.06;
          g.addStress(6, reason: 'реформа субсидий');
        }, hint: 'Постоянные расходы +6% навсегда · стресс +6', result: 'Расходы заметно выросли (+6% навсегда).'),
      ],
    ));
    deck.add(GameEvent(
      id: 'eg_devalue',
      title: 'Фунт девальвирован',
      text: 'Египетский фунт снова слабеет. Вклад в фунтах (${fmtUsd(g.deposit)}) тает, золото и валюта защищают сбережения.',
      tone: EventTone.negative,
      available: (g) => g.deposit > 1,
      choices: [
        EventChoice('Перевести 30% вклада в золото', (g) {
          final part = g.deposit * 0.3;
          g.deposit -= part;
          g.gold += part * 1.05;
          g.addStress(6, reason: 'девальвация фунта');
          g.goodDecisions++;
        }, hint: '30% вклада → золото/валюта с бонусом +5% · стресс +6', result: 'Часть вклада переведена в золото.'),
        EventChoice('Оставить в фунтах', (g) {
          g.deposit *= 0.87;
          g.addStress(6, reason: 'девальвация фунта');
        }, hint: 'Вклад −13% · стресс +6', result: 'Фунтовые сбережения подешевели.'),
      ],
    ));
  }
  if (c.iso == 'NGA') {
    final costNew = g.monthlyIncome * 0.35;
    final costRepair = g.monthlyIncome * 0.15;
    deck.add(GameEvent(
      id: 'ng_generator',
      title: 'Генератор сломался',
      text: 'Без электричества бизнес и дом встают. Новый генератор стоит ${fmtUsd(costNew)} наличными, ремонт — ${fmtUsd(costRepair)} наличными. '
          'Если наличных не хватает на новый — можно взять его в рассрочку (+15%).',
      tone: EventTone.negative,
      choices: [
        if (g.cash + 1e-6 >= costNew)
          EventChoice('Купить новый наличными (${fmtUsd(costNew)})', (g) {
            g.payFromCash(costNew, reason: 'новый генератор');
            g.addStress(8, reason: 'поломка генератора');
          }, hint: 'Только наличные · надёжно · стресс +8', result: 'Куплен новый генератор.'),
        if (g.cash + 1e-6 >= costRepair)
          EventChoice('Починить наличными (${fmtUsd(costRepair)})', (g) {
            g.payFromCash(costRepair, reason: 'ремонт генератора');
            g.skills[Skill.resilience] = math.min(10, g.skills[Skill.resilience]! + 0.1);
            g.addStress(8, reason: 'ремонт генератора');
          }, hint: 'Только наличные · дешевле · Устойчивость +0.1 · стресс +8', result: 'Генератор починен.'),
        if (g.cash + 1e-6 < costNew)
          EventChoice('Купить новый в рассрочку (+15%)', (g) {
            g.consumerDebt += costNew * 1.15;
            g.addStress(10, reason: 'генератор в долг');
            g.badDecisions++;
          }, hint: 'Долг ${fmtUsd(costNew * 1.15)} · стресс +10', result: 'Новый генератор куплен в рассрочку — долг вырос.'),
      ],
    ));
    deck.add(GameEvent(
      id: 'ng_naira',
      title: 'Найра упала',
      text: 'Курс найры снова рухнул. Вклад в найре (${fmtUsd(g.deposit)}) обесценивается; доллары и USDT — защита, но с риском.',
      tone: EventTone.negative,
      available: (g) => g.deposit > 1,
      choices: [
        EventChoice('Перевести 40% вклада в USDT', (g) {
          final part = g.deposit * 0.4;
          g.deposit -= part;
          g.gold += part * 1.04;
          g.addStress(6, reason: 'падение найры');
        }, hint: '40% вклада → валюта/USDT с бонусом +4% · стресс +6', result: 'Часть сбережений переведена в USDT.'),
        EventChoice('Оставить в найре', (g) {
          g.deposit *= 0.8;
          g.addStress(6, reason: 'падение найры');
        }, hint: 'Вклад −20% · стресс +6', result: 'Сбережения в найре обесценились.'),
      ],
    ));
  }
  if (c.iso == 'TKM') {
    final hasGold = g.gold > 1;
    deck.add(GameEvent(
      id: 'tm_dual',
      title: 'Двойной курс маната',
      text: hasGold
          ? 'Чёрный курс валюты снова разошёлся с официальным. Ваши золото/валюта (${fmtUsd(g.gold)}) дорожают на 10%.'
          : 'Чёрный курс валюты снова разошёлся с официальным. Золота и валюты у вас нет — импорт дорожает: постоянные расходы +3% навсегда.',
      tone: EventTone.negative,
      choices: [EventChoice('Ок', (g) {
        if (g.gold > 0) {
          g.gold *= 1.1;
        } else {
          g.baseExpenses *= 1.03;
        }
        g.addStress(5, reason: 'двойной курс');
      }, hint: hasGold ? 'Золото/валюта +10% · стресс +5' : 'Постоянные расходы +3% навсегда · стресс +5', result: hasGold ? 'Двойной курс сыграл вам на руку: золото/валюта +10%.' : 'Двойной курс: импорт подорожал (расходы +3% навсегда).')],
    ));
  }
  if (c.iso == 'VEN') {
    deck.add(GameEvent(
      id: 've_hyper',
      title: 'Гиперинфляция',
      text: 'Боливары тают за недели. Вклад в местной валюте (${fmtUsd(g.deposit)}) обесценивается; доллары и крипта спасают часть сбережений.',
      tone: EventTone.negative,
      available: (g) => g.deposit > 1,
      choices: [
        EventChoice('Перевести 50% вклада в доллары', (g) {
          final part = g.deposit * 0.5;
          g.deposit -= part;
          g.gold += part * 1.08;
          g.addStress(10, reason: 'гиперинфляция');
        }, hint: '50% вклада → валюта с бонусом +8% · стресс +10', result: 'Половина вклада спасена в долларах.'),
        EventChoice('Оставить в боливарах', (g) {
          g.deposit *= 0.5;
          g.addStress(10, reason: 'гиперинфляция');
        }, hint: 'Вклад −50% · стресс +10', result: 'Боливары обесценились вдвое.'),
      ],
    ));
  }
  if (c.iso == 'PRK') {
    final payOff = g.monthlyIncome * 0.5;
    deck.add(GameEvent(
      id: 'kp_plan',
      title: 'Плановая кампания',
      text: 'Объявлена обязательная трудовая мобилизация. Можно выйти на работы или «откупиться» за ${fmtUsd(payOff)} наличными.',
      tone: EventTone.negative,
      choices: [
        EventChoice('Выйти на работы', (g) {
          g.skills[Skill.resilience] = math.max(0, g.skills[Skill.resilience]! - 0.2);
          g.addStress(10, reason: 'трудовая мобилизация');
          g.goodDecisions++;
        }, hint: 'Устойчивость −0.2 · стресс +10', result: 'Отработал кампанию.'),
        if (g.cash + 1e-6 >= payOff)
          EventChoice('Откупиться (${fmtUsd(payOff)} наличными)', (g) {
            g.payFromCash(payOff, reason: 'откуп от работ');
            g.addStress(5, reason: 'откуп от работ');
          }, hint: 'Только наличные · стресс +5', result: 'Откупился от работ.'),
      ],
    ));

    // Рынок закрыли: связи сохраняют сбережения; иначе — конкретный доступный актив,
    // а если активов нет — временные ограничения (стресс), а не пустой исход.
    final canDeal = g.skills[Skill.network]! >= 4.5;
    final hasGold = g.gold > 1;
    final liquidSave = g.cash + g.deposit;
    final marketChoices = <EventChoice>[
      if (canDeal)
        EventChoice('Договориться через связи (Связи −0.2)', (g) {
          g.skills[Skill.network] = math.max(0, g.skills[Skill.network]! - 0.2);
          g.addStress(3, reason: 'услуга знакомым');
          g.goodDecisions++;
        }, hint: 'Сбережения целы · Связи −0.2 · стресс +3', result: 'Знакомые предупредили проверяющих: сбережения целы (Связи −0.2).'),
      if (hasGold)
        EventChoice('Отдать 30% золота/валюты (${fmtUsd(g.gold * 0.3)})', (g) {
          g.gold *= 0.7;
          g.addStress(4, reason: 'конфискация');
        }, hint: 'Золото/валюта ${fmtUsd(g.gold)} → ${fmtUsd(g.gold * 0.7)} · стресс +4', result: '30% золота/валюты конфисковано.')
      else if (liquidSave > 1)
        EventChoice('Заплатить 15% наличных и вклада (${fmtUsd(liquidSave * 0.15)})', (g) {
          final cashLoss = g.cash * 0.15;
          final depLoss = g.deposit * 0.15;
          g.payFromCash(cashLoss, reason: 'проверка рынка');
          g.deposit = math.max(0.0, g.deposit - depLoss);
          g.addStress(4, reason: 'проверка рынка');
        }, hint: 'Наличные −15% (${fmtUsd(g.cash * 0.15)}) · вклад −15% (${fmtUsd(g.deposit * 0.15)}) · стресс +4', result: 'Проверка обошлась в 15% наличных и вклада.')
      else
        EventChoice('Пережить проверки', (g) {
          g.addStress(8, reason: 'проверки и очереди');
        }, hint: 'Золота и сбережений нет — проверки отнимут время и силы · стресс +8', result: 'Проверки отняли время и силы (стресс +8).'),
    ];
    deck.add(GameEvent(
      id: 'kp_market',
      title: 'Рынок закрыли',
      text: 'Власти ужесточили контроль над рынком: проверяют золото, валюту, наличные и вклады. '
          'Связи (${g.skills[Skill.network]!.toStringAsFixed(1)}) помогают договориться, но требуют услуг — либо примите проверку и потеряйте часть доступных сбережений.',
      tone: EventTone.negative,
      choices: marketChoices,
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
        diyShare: 0.4,
        diyLabel: 'Решить своими силами',
        diyReason: 'протечка',
        available: (g) => g.ownsHome || g.rentalValue > 1 || g.isInsured(InsuranceKind.home)));
    deck.add(_accidentEvent(g,
        id: 'x_auto',
        kind: InsuranceKind.auto,
        title: 'ДТП на дороге',
        lead: 'Небольшая авария: ремонт и разбирательства. Счёт — около',
        gross: g.monthlyIncome * Balance.carAccidentIncomeShare,
        diyShare: 0.5,
        diyLabel: 'Договориться на месте',
        diyReason: 'ДТП',
        available: (g) => g.hasCar));
    deck.add(_accidentEvent(g,
        id: 'x_life',
        kind: InsuranceKind.life,
        title: 'Серьёзное заболевание',
        lead: 'Врачи нашли серьёзную болезнь — нужно дорогое лечение. Счёт — около',
        gross: g.monthlyIncome * 1.2,
        diyShare: 0,
        available: (g) => true));
  }

  return deck;
}
