import 'dart:math' as math;

import '../data/balance_data.dart';
import 'engine.dart';

/// Вес карточки внутри категории из balance.json → events.cardWeights (v0.7).
/// Явный вес у каждой карточки; при отсутствии — 1.0 (покрытие проверяется тестом).
double _w(String id) => Balance.eventCardWeights[id] ?? 1.0;

// =====================================================================
// События v0.5 (26.12.2026)
// - оплата счетов в событиях только явная: наличные / продажа активов /
//   рассрочка / неоплаченные счета (expanded); spend() в событиях не используется,
//   проигрыш мошенникам списывается только с наличных и вклада (loseToScam);
// - у каждого события есть категория (tone), вес, флаг heavy, условие available,
//   словесное условие requires и понятие финграмотности concept;
// - все разовые доходы идут через creditOneOff() (после налогов, отдельная строка отчёта);
// - жильё: арендатор (g_rent, x_home), собственник (x_home, cn_property),
//   арендодатель (g_rent_repair «Поломка в арендной квартире», g_rent_vacancy, g_landlord_good).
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
  void Function(GameState g)? beforePay,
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
        beforePay?.call(g2);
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
        beforePay?.call(g2);
        g2.payFromAssets(amount, reason: reason);
        onPaid(g2);
      },
      hint: 'Наличных не хватает: спишем вклад (комиссия ${Balance.depositWithdrawPenaltyPct.round()}%), '
          'затем акции (спред ${Balance.saleSpreadStocksPct.round()}%) и золото (${Balance.saleSpreadGoldPct.round()}%)',
      result: '$payLabel: оплачено ${fmtUsd(amount)} с продажей части активов.',
    ));
  }
  // Кредит банка на недостающую сумму (v0.8, §7): вариант в том же окне события.
  // Показывается, только если наличных не хватает, банк доступен, действующего
  // кредита нет и банк одобряет сумму по DTI и правилу «платежи ≤ 40% дохода».
  if (g.cash + 1e-6 < amount && g.bankAvailable && g.bankLoan <= 0.01) {
    final shortfall = amount - math.max(0.0, g.cash);
    final offer = g.evaluateLoan(shortfall, termMonths: Balance.loanDefaultTermMonths);
    if (offer.approved) {
      out.add(EventChoice(
        'Взять кредит банка и оплатить (${fmtUsd(shortfall)} на ${offer.termMonths} мес.)',
        (g2) {
          beforePay?.call(g2);
          if (g2.payWithBankLoan(amount, termMonths: offer.termMonths, reason: reason)) {
            onPaid(g2);
          } else {
            g2.badDecisions++;
          }
        },
        hint: 'Кредит банка ${fmtUsd(shortfall)} под ${offer.rate.toStringAsFixed(1)}%: платёж ${fmtUsd(offer.monthlyPayment)}/мес, '
            'всего ${fmtUsd(offer.totalPaid)} (переплата ${fmtUsd(offer.overpayment)}); наличные ${fmtUsd(math.max(0.0, g.cash))} + кредит → счёт оплачен · '
            'DTI ${(offer.dtiAfter * 100).round()}%, платежи по долгам ${(offer.debtServiceAfter * 100).round()}% из ${(offer.maxDebtService * 100).round()}% дохода · без траты действия',
        result: '$payLabel: счёт оплачен кредитом банка на ${fmtUsd(shortfall)} (${offer.termMonths} мес.) и наличными.',
      ));
    }
  }
  out.add(EventChoice(
    'Оформить рассрочку (+${(installmentPct * 100).round()}%)',
    (g2) {
      beforePay?.call(g2);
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
GameEvent _healthEvent(GameState g,
    {required String id,
    required String title,
    required String lead,
    required double gross,
    required String concept,
    String? requires}) {
  final key = _claimKey(g, id);
  final insured = g.isInsured(InsuranceKind.health);
  final covered = _coveredFor(g, InsuranceKind.health, gross);
  final net = gross - covered;
  final text = '$lead ${fmtUsd(gross)}. Полис «Здоровье»: ${insured ? 'активен — покроет ${fmtUsd(covered)} (франшиза ${fmtUsd(g.insuranceDeductible)}), на вас ${fmtUsd(net)}' : 'не активен — платить всё самим'}. '
      'Варианты оплаты показывают, что именно спишется: наличные, продажа активов, рассрочка или неоплаченные счета. '
      'Устойчивость смягчает стресс, но не сумму счёта.';
  return GameEvent(
    id: id,
    title: title,
    text: text,
    tone: EventTone.negative,
    weight: _w(id),
    heavy: true,
    requires: requires,
    concept: concept,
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
    required String concept,
    String? requires,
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
    weight: _w(id),
    heavy: true,
    available: available,
    requires: requires,
    concept: concept,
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
    final medBill = g.baseExpenses * Balance.cardMedicalBillBaseShare;
    if (g.expanded) {
      deck.add(_healthEvent(g,
          id: 'g_medical',
          title: 'Болезнь или травма',
          lead: 'Внезапно понадобилась помощь врача. Счёт — около',
          gross: medBill,
          concept: 'Медицинские расходы и подушка безопасности'));
    } else {
      final cost = medBill;
      deck.add(GameEvent(
        id: 'g_medical',
        weight: _w('g_medical'),
        title: 'Болезнь или травма',
        text: 'Внезапно понадобилась помощь врача. Счёт — около ${fmtUsd(cost)} (${(Balance.cardMedicalBillBaseShare * 100).round()}% базовых расходов). '
            'Оплата — наличными, с продажей активов (вклад/акции/золото со спредами) или в рассрочку (+15%). Устойчивость смягчает стресс, но не сумму счёта.',
        tone: EventTone.negative,
        heavy: true,
        concept: 'Медицинские расходы и подушка безопасности',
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

  // Заказ / рекомендация (v0.9, §4A): позитивная карточка; доступна при Инициативе
  // или Связях ≥ 2 и наличии работы/бизнеса; доход 0.25 оклада (0.4 при навыке ≥ 5).
  final orderBestSkill = math.max(g.skills[Skill.initiative]!, g.skills[Skill.network]!);
  final orderHigh = orderBestSkill >= Balance.cardOrderSkillHigh;
  final orderShare = orderHigh ? Balance.cardOrderIncomeHighShare : Balance.cardOrderIncomeShare;
  final orderPay = g.monthlyIncome * orderShare;
  deck.add(GameEvent(
    id: 'g_sidejob',
    weight: _w('g_sidejob'),
    title: 'Заказ по рекомендации',
    text: 'Знакомые рекомендуют вас клиенту: есть разовый заказ на ${fmtUsd(orderPay)} после налогов '
        '(${(orderShare * 100).round()}% месячного дохода). Лучший навык — Инициативность/Связи ${orderBestSkill.toStringAsFixed(1)} из 10: '
        'при ≥ ${Balance.cardOrderSkillHigh.round()} заказ крупнее (${(Balance.cardOrderIncomeHighShare * 100).round()}% оклада).',
    tone: EventTone.positive,
    available: (g) =>
        math.max(g.skills[Skill.initiative]!, g.skills[Skill.network]!) >= Balance.cardOrderSkillMin &&
        (g.businesses.isNotEmpty || g.monthlyIncome > 1),
    requires: 'Инициативность или Связи ≥ ${Balance.cardOrderSkillMin.round()} · есть работа или бизнес',
    concept: 'Заказы, рекомендации и репутация',
    choices: [
      EventChoice('Взять заказ (+${fmtUsd(orderPay)})', (g) {
        final best = math.max(g.skills[Skill.initiative]!, g.skills[Skill.network]!);
        final pay = g.monthlyIncome * (best >= Balance.cardOrderSkillHigh ? Balance.cardOrderIncomeHighShare : Balance.cardOrderIncomeShare);
        g.creditOneOff(pay, kind: 'work', reason: 'заказ по рекомендации');
        g.addStress(2, reason: 'заказ');
        g.goodDecisions++;
      }, hint: 'Разовый доход ${fmtUsd(orderPay)} после налогов · стресс +2 · при навыке ≥ ${Balance.cardOrderSkillHigh.round()} — ${(Balance.cardOrderIncomeHighShare * 100).round()}% оклада', result: 'Заказ выполнен: разовый доход после налогов.'),
      EventChoice('Отказаться', (g) {}, hint: 'Без изменений', result: 'От заказа отказались.'),
    ],
  ));

  // Подработка на машине (v0.9, §4C): есть исправная машина и 1 свободное действие;
  // такси 0.19× оклада, курьер 0.17× (после топлива/износа); Инициатива ≥ 5 → +20%.
  final carJobBonus = g.sidejobInitiativeFactor;
  final carTaxiNet = (g.taxiGross - g.taxiCosts) * carJobBonus;
  final carCourierNet = (g.courierGross - g.courierCosts) * carJobBonus;
  final carJobBoost = carJobBonus > 1.0001 ? ' (Инициатива ≥ ${Balance.carSidejobInitiativeThreshold.round()}: +${((carJobBonus - 1) * 100).round()}%)' : '';
  deck.add(GameEvent(
    id: 'g_car_job',
    weight: _w('g_car_job'),
    title: 'Подработка на машине',
    text: 'Есть свободное время и исправная машина (1 действие). Такси: доход ${fmtUsd(g.taxiGross)} − топливо/износ ${fmtUsd(g.taxiCosts)} = ${fmtUsd(g.taxiGross - g.taxiCosts)} чистыми$carJobBoost → ${fmtUsd(carTaxiNet)}. '
        'Курьер: ${fmtUsd(g.courierGross)} − ${fmtUsd(g.courierCosts)} = ${fmtUsd(g.courierGross - g.courierCosts)}$carJobBoost → ${fmtUsd(carCourierNet)}. '
        'Оплата разовая, после налогов; в пассив и цель свободы не входит.',
    tone: EventTone.choice,
    available: (g) => g.hasCar && g.carBrokenMonths == 0 && g.actionsLeft > 0 && g.monthlyIncome > 1,
    requires: 'Есть исправная машина и 1 свободное действие',
    concept: 'Активная подработка: время в деньги',
    choices: [
      EventChoice('Поработать в такси (+${fmtUsd(carTaxiNet)})', (g) {
        g.runTaxi(insideEvent: true);
      }, hint: '1 действие · чистыми ${fmtUsd(carTaxiNet)} после налогов$carJobBoost · расход топлива и износ уже учтены', result: 'Смена в такси оплачена.'),
      EventChoice('Поработать курьером (+${fmtUsd(carCourierNet)})', (g) {
        g.runCourier(insideEvent: true);
      }, hint: '1 действие · чистыми ${fmtUsd(carCourierNet)} после налогов$carJobBoost · расход топлива и износ уже учтены', result: 'Смена курьером оплачена.'),
      EventChoice('Отдохнуть', (g) {}, hint: 'Без изменений · действие сохраняется', result: 'Решили не подрабатывать.'),
    ],
  ));

  // Повышение / премия (v0.9, §4A): есть работа; проверка Карьеры против порога 4
  // (шанс 35% + 10 п.п. за уровень выше порога, 15…85%): успех — оклад +5% навсегда,
  // провал — только разовый бонус 0.2× месячного оклада. Не чаще раза в 12 мес.
  final raiseThreshold = Balance.cardRaiseCareerThreshold;
  final raiseChance = (g.skillChance(Skill.career, raiseThreshold) * 100).round();
  final raiseBonus = g.monthlyIncome * Balance.cardRaiseFailBonusIncomeShare;
  if (g.monthlyIncome > 1 && g.month - g.lastRaiseMonth >= Balance.negotiationCooldownMonths) {
    deck.add(GameEvent(
      id: 'g_raise',
      weight: _w('g_raise'),
      title: 'Повышение / премия',
      text: 'Начальник оценил работу: можно попросить повышение оклада на ${Balance.cardRaiseSalaryPct.round()}% навсегда. '
          'Проверка Карьеры против порога ${raiseThreshold.toStringAsFixed(1)} (сейчас ${g.skills[Skill.career]!.toStringAsFixed(1)}, шанс успеха $raiseChance%): '
          'при успехе оклад +${Balance.cardRaiseSalaryPct.round()}% навсегда, при неудаче — только разовый бонус ${fmtUsd(raiseBonus)} '
          '(${(Balance.cardRaiseFailBonusIncomeShare * 100).round()}% месячного оклада) после налогов. Следующая попытка — не раньше чем через ${Balance.negotiationCooldownMonths} мес.',
      tone: EventTone.positive,
      available: (g) => g.monthlyIncome > 1 && g.month - g.lastRaiseMonth >= Balance.negotiationCooldownMonths,
      requires: 'Есть работа; не чаще раза в ${Balance.negotiationCooldownMonths} мес',
      concept: 'Переговоры о повышении и премия',
      choices: [
        EventChoice('Попросить повышение (шанс $raiseChance%)', (g) {
          final t = Balance.cardRaiseCareerThreshold;
          g.lastRaiseMonth = g.month;
          final ok = g.rollSkill(Skill.career, t);
          if (ok) {
            g.logSkillCheck(Skill.career, t, true, 'оклад +${Balance.cardRaiseSalaryPct.round()}% навсегда, Карьера +0.1');
            g.raiseSalary(1 + Balance.cardRaiseSalaryPct / 100);
            g.skills[Skill.career] = math.min(10, g.skills[Skill.career]! + 0.1);
            g.goodDecisions++;
          } else {
            final bonus = g.monthlyIncome * Balance.cardRaiseFailBonusIncomeShare;
            g.logSkillCheck(Skill.career, t, false, 'повышения нет; разовый бонус ${fmtUsd(bonus)} после налогов');
            g.creditOneOff(bonus, kind: 'work', reason: 'бонус вместо повышения');
          }
        }, hint: 'Шанс $raiseChance% (Карьера против порога ${raiseThreshold.toStringAsFixed(1)}) · успех: оклад +${Balance.cardRaiseSalaryPct.round()}% навсегда, Карьера +0.1 · неудача: разовый бонус ${fmtUsd(raiseBonus)} после налогов', result: 'Итог разговора о повышении (проверка Карьеры).'),
        EventChoice('Не просить сейчас', (g) {}, hint: 'Без изменений · кулдаун не тратится', result: 'Решили не просить повышение.'),
      ],
    ));
  }

  // Курс за наличные: если наличных не хватает — вариант оплаты не предлагается.
  final courseCost = g.monthlyExpenses * 0.35;
  deck.add(GameEvent(
    id: 'g_course',
    weight: _w('g_course'),
    title: 'Курс повышения квалификации',
    text: 'Можно пройти курс за ${fmtUsd(courseCost)} наличными: финансовая грамотность +0.5.',
    tone: EventTone.choice,
    concept: 'Инвестиции в человеческий капитал',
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
    weight: _w('g_networking'),
    title: 'Нетворкинг-встреча',
    text: 'Приглашают на деловую встречу: вход ${fmtUsd(networkingCost)} наличными. Новые знакомства и навык общения.',
    tone: EventTone.choice,
    concept: 'Социальный капитал и связи',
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

  // Фишинговый звонок (v0.9, §4B): негатив; шанс потери зависит от Финграмотности:
  // < 4 → 35%, 4…6.99 → 15%, ≥ 7 → 5% (доля потери — scamLossShare от наличных и вклада).
  // Проверка по официальному номеру всегда без потерь; акции и золото не затрагиваются.
  final phishLoss = (g.cash + g.deposit) * Balance.scamLossShare;
  final phishChance = g.phishingLossChance;
  final phishChancePct = (phishChance * 100).round();
  deck.add(GameEvent(
    id: 'g_scam',
    weight: _w('g_scam'),
    title: 'Фишинговый звонок',
    text: 'Незнакомец представляется сотрудником банка и просит перевести деньги «на безопасный счёт» или назвать код. '
        'Проверка по официальному номеру банка всегда без потерь. Если поверить звонящему, риск потерять ${(Balance.scamLossShare * 100).round()}% наличных и вклада '
        '(${fmtUsd(phishLoss)}) составляет $phishChancePct% при вашей Финграмотности ${g.skills[Skill.literacy]!.toStringAsFixed(1)} '
        '(< ${Balance.cardPhishingLiteracyMid.round()} → ${(Balance.cardPhishingLossChanceLow * 100).round()}%, ≥ ${Balance.cardPhishingLiteracyMid.round()} → ${(Balance.cardPhishingLossChanceMid * 100).round()}%, ≥ ${Balance.cardPhishingLiteracyHigh.round()} → ${(Balance.cardPhishingLossChanceHigh * 100).round()}%). '
        'Акции и золото не затрагиваются.',
    tone: EventTone.negative,
    available: (g) => g.cash + g.deposit > 1,
    requires: 'Есть наличные или вклад',
    concept: 'Мошенничество: фишинг и проверка информации',
    choices: [
      EventChoice('Проверить по официальному номеру', (g) {
        g.skills[Skill.literacy] = math.min(10, g.skills[Skill.literacy]! + 0.1);
        g.goodDecisions++;
      }, hint: 'Безопасно · без потерь · Финграмотность +0.1', result: 'В банке подтвердили: звонок мошеннический. Потерь нет, Финграмотность +0.1.'),
      EventChoice('Поверить звонящему (риск $phishChancePct%)', (g) {
        final p = g.phishingLossChance;
        if (g.rng.nextDouble() < p) {
          final lost = g.loseToScam(Balance.scamLossShare, reason: 'фишинговый звонок');
          g.addStress(6, reason: 'мошенники');
          g.badDecisions++;
          g.log.add(GameLogEntry(g.month, 'Фишинг: мошенники списали ${fmtUsd(lost)} (риск ${(p * 100).round()}% сработал).', 'expense'));
        } else {
          g.goodDecisions++;
          g.skills[Skill.literacy] = math.min(10, g.skills[Skill.literacy]! + 0.1);
          g.log.add(GameLogEntry(g.month, 'Фишинг: перевод не прошёл — мошенники ничего не списали (риск ${(p * 100).round()}% не сработал), Финграмотность +0.1.', 'event'));
        }
      }, hint: 'Риск $phishChancePct% потерять ${(Balance.scamLossShare * 100).round()}% наличных и вклада (${fmtUsd(phishLoss)}), стресс +6 · если пронесёт — Финграмотность +0.1', result: 'Итог звонка «из банка» (шанс потери зависит от Финграмотности).'),
    ],
  ));

  // Скидка поставщика / ремонт (v0.9, §4A): есть бизнес или машина; разовая скидка −25%
  // на следующий ремонт/обслуживание. Дисциплина или Связи ≥ 3 — договориться точно,
  // иначе случайный шанс по формуле проверки навыка против порога 3.
  final supBest = math.max(g.skills[Skill.discipline]!, g.skills[Skill.network]!);
  final supSkill = g.skills[Skill.discipline]! >= g.skills[Skill.network]! ? Skill.discipline : Skill.network;
  final supThreshold = Balance.cardSupplierDiscountSkillThreshold;
  final supGuaranteed = supBest >= supThreshold - 1e-9;
  final supChance = g.skillChance(supSkill, supThreshold);
  final supChancePct = (supChance * 100).round();
  final supPct = Balance.cardRepairDiscountPct.round();
  deck.add(GameEvent(
    id: 'g_supplier_discount',
    weight: _w('g_supplier_discount'),
    title: 'Скидка поставщика / ремонт',
    text: 'Поставщик предлагает разовую скидку $supPct% на один ремонт или обслуживание '
        '(счёт за ремонт квартиры, бизнеса, оборудования или авто). Дисциплина/Связи ${supBest.toStringAsFixed(1)} из 10: '
        'при ≥ ${supThreshold.round()} удастся договориться наверняка, иначе — только шанс $supChancePct%.',
    tone: EventTone.positive,
    available: (g) =>
        (g.businesses.isNotEmpty || g.hasCar) && g.repairDiscountPct <= 0.001,
    requires: 'Есть бизнес или машина',
    concept: 'Переговоры с поставщиками и экономия на расходах',
    choices: [
      if (supGuaranteed)
        EventChoice('Договориться о скидке $supPct% (навык ≥ ${supThreshold.round()})', (g) {
          g.repairDiscountPct = Balance.cardRepairDiscountPct / 100;
          g.goodDecisions++;
          g.log.add(GameLogEntry(g.month, 'Договорились о разовой скидке $supPct% на следующий ремонт/обслуживание.', 'event'));
        }, hint: 'Гарантированно (Дисциплина/Связи ≥ ${supThreshold.round()}) · −$supPct% на один счёт за ремонт · применится автоматически', result: 'Скидка $supPct% на ремонт получена.'),
      if (!supGuaranteed)
        EventChoice('Попросить скидку $supPct% (шанс $supChancePct%)', (g) {
          final p = g.skillChance(
              g.skills[Skill.discipline]! >= g.skills[Skill.network]! ? Skill.discipline : Skill.network,
              Balance.cardSupplierDiscountSkillThreshold);
          if (g.rng.nextDouble() < p) {
            g.repairDiscountPct = Balance.cardRepairDiscountPct / 100;
            g.goodDecisions++;
            g.log.add(GameLogEntry(g.month, 'Попросили скидку $supPct%: поставщик согласился (шанс ${(p * 100).round()}%).', 'event'));
          } else {
            g.log.add(GameLogEntry(g.month, 'Попросили скидку $supPct%: поставщик отказал (шанс ${(p * 100).round()}%).', 'event'));
          }
        }, hint: 'Шанс $supChancePct% (Дисциплина/Связи против порога ${supThreshold.round()}) · успех: −$supPct% на один счёт за ремонт', result: 'Итог переговоров о скидке (проверка навыка).'),
      EventChoice('Поблагодарить и отказаться', (g) {}, hint: 'Без изменений', result: 'От дополнительной скидки отказались.'),
    ],
  ));

  // Друг просит в долг (v0.9, §4C): сумма ≤ 10% месячного дохода (или меньше);
  // возврат через 1–3 мес. с шансом 70% + 5 п.п. за уровень Связей выше 4 (макс. 90%);
  // отказ без штрафа.
  final friendSum = g.monthlyIncome * Balance.friendLoanShare;
  final friendHalf = friendSum / 2;
  final friendChance = g.friendReturnChanceFor(g.skills[Skill.network]!);
  final friendChancePct = (friendChance * 100).round();
  final canLendFull = friendSum > 0.01 && g.cash + 1e-6 >= friendSum;
  final canLendHalf = friendHalf > 0.01 && g.cash + 1e-6 >= friendHalf;
  void lendFriend(GameState g, double amount) {
    g.payFromCash(amount, reason: 'долг другу');
    g.friendLoan = amount;
    g.friendLoanChance = g.friendReturnChanceFor(g.skills[Skill.network]!);
    final minM = Balance.cardFriendLoanMinDelayMonths;
    final maxM = Balance.cardFriendLoanMaxDelayMonths;
    g.friendLoanDueMonth = g.month + minM + g.rng.nextInt(math.max(1, maxM - minM + 1));
    g.log.add(GameLogEntry(
        g.month,
        'Дал другу в долг ${fmtUsd(amount)}: вернуть должен через ${g.friendLoanDueMonth - g.month} мес. (шанс ${(g.friendLoanChance * 100).round()}%, Связи ${g.skills[Skill.network]!.toStringAsFixed(1)}).',
        'expense'));
  }
  deck.add(GameEvent(
    id: 'g_friend',
    weight: _w('g_friend'),
    title: 'Друг просит в долг',
    text: 'Друг просит ${fmtUsd(friendSum)} до зарплаты (${(Balance.friendLoanShare * 100).round()}% месячного дохода) и обещает вернуть через '
        '${Balance.cardFriendLoanMinDelayMonths}–${Balance.cardFriendLoanMaxDelayMonths} мес. Вероятность возврата — $friendChancePct% '
        '(70% + 5 п.п. за уровень Связей выше 4, максимум 90%; сейчас Связи ${g.skills[Skill.network]!.toStringAsFixed(1)}). '
        'Можно дать меньше или вежливо отказать — отказ не штрафуется.',
    tone: EventTone.choice,
    available: (g) => g.friendLoan <= 0.01 && g.monthlyIncome > 1,
    requires: 'Есть доход; нет невозвращённого долга другу',
    concept: 'Личные займы: границы помощи и риск невозврата',
    choices: [
      if (canLendFull)
        EventChoice('Дать ${fmtUsd(friendSum)}', (g) => lendFriend(g, friendSum),
            hint: 'Возврат через ${Balance.cardFriendLoanMinDelayMonths}–${Balance.cardFriendLoanMaxDelayMonths} мес. с шансом $friendChancePct% (возврат своих денег — не доход), иначе долг пропадёт; навыки не меняются',
            result: 'Дал другу в долг ${fmtUsd(friendSum)}.'),
      if (canLendHalf)
        EventChoice('Дать меньше — ${fmtUsd(friendHalf)}', (g) => lendFriend(g, friendHalf),
            hint: 'Возврат через ${Balance.cardFriendLoanMinDelayMonths}–${Balance.cardFriendLoanMaxDelayMonths} мес. с шансом $friendChancePct% (возврат своих денег — не доход) · отказ не штрафуется',
            result: 'Дал другу в долг ${fmtUsd(friendHalf)}.'),
      EventChoice('Вежливо отказать', (g) {}, hint: 'Без штрафа для навыков · деньги остаются у вас', result: 'Отказал вежливо — без последствий для Связей.'),
    ],
  ));

  // Рост расходов (v0.9, §4B): базовые расходы +2% на 2 мес.; Дисциплина ≥ 5
  // позволяет вместо шока урезать необязательные траты на 1% навсегда.
  final inflShockPct = Balance.cardInflationShockPct;
  final inflShockMonths = Balance.cardInflationShockMonths;
  final inflCutPct = Balance.cardInflationCutPct;
  final inflDiscThreshold = Balance.cardInflationCutDiscipline;
  final inflDisc = g.skills[Skill.discipline]!;
  final inflCanCut = inflDisc >= inflDiscThreshold;
  final inflShockCost = g.baseExpenses * (1 + inflShockPct / 100);
  deck.add(GameEvent(
    id: 'g_inflation',
    weight: _w('g_inflation'),
    title: 'Рост расходов',
    text: 'Цены выросли: базовые расходы (${fmtUsd(g.baseExpenses)}/мес) поднимутся на ${inflShockPct.round()}% на $inflShockMonths мес. — '
        'до ${fmtUsd(inflShockCost)}/мес. При Дисциплине ≥ ${inflDiscThreshold.round()} (сейчас ${inflDisc.toStringAsFixed(1)}) можно вместо этого '
        'урезать необязательные траты: базовые расходы −${inflCutPct.round()}% навсегда.',
    tone: EventTone.negative,
    available: (g) => g.expenseShockMonths <= 0,
    requires: 'Расходы не под временным шоком',
    concept: 'Инфляция и личный бюджет',
    choices: [
      EventChoice('Принять рост расходов (+${inflShockPct.round()}% на $inflShockMonths мес.)', (g) {
        g.applyExpenseShock(Balance.cardInflationShockPct, Balance.cardInflationShockMonths);
        g.addStress(2, reason: 'рост расходов');
      }, hint: 'Базовые расходы +${inflShockPct.round()}% на $inflShockMonths мес. (${fmtUsd(inflShockCost)}/мес) · стресс +2 · потом вернутся к прежним', result: 'Рост расходов принят: +${inflShockPct.round()}% на $inflShockMonths мес.'),
      if (inflCanCut)
        EventChoice('Урезать необязательные траты (−${inflCutPct.round()}% навсегда)', (g) {
          g.baseExpenses *= 1 - Balance.cardInflationCutPct / 100;
          g.skills[Skill.discipline] = math.min(10, g.skills[Skill.discipline]! + 0.1);
          g.addStress(3, reason: 'жёсткая экономия');
          g.goodDecisions++;
        }, hint: 'Дисциплина ≥ ${inflDiscThreshold.round()} · базовые расходы −${inflCutPct.round()}% навсегда (${fmtUsd(g.baseExpenses * (1 - inflCutPct / 100))}/мес) · Дисциплина +0.1 · стресс +3', result: 'Бюджет пересмотрен: постоянные расходы −${inflCutPct.round()}% навсегда.'),
    ],
  ));

  if (!g.ownsHome) {
    final moveCost = g.rentMonthly * 0.5;
    final canMove = g.cash + 1e-6 >= moveCost;
    deck.add(GameEvent(
      id: 'g_rent',
      weight: _w('g_rent'),
      title: 'Арендодатель поднял аренду',
      text: 'Аренда может вырасти на 7% навсегда. Можно переехать: переезд обойдётся в ${fmtUsd(moveCost)} наличными, '
          'а новая аренда вырастет лишь на 2% (тоже навсегда).',
      tone: EventTone.negative,
      requires: 'Вы арендатор (нет своего жилья)',
      concept: 'Рост арендной платы',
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
    weight: _w('g_festival'),
    title: 'Праздники и подарки',
    text: 'Сезон праздников: подарки и застолье обойдутся примерно в ${fmtUsd(partyCost)} наличными. '
        'Можно отметить скромнее (${fmtUsd(modestCost)}) — или провести праздники тихо.',
    tone: EventTone.choice,
    concept: 'Сезонные траты и планирование бюджета',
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

  // --- Работа, повышение, смена работы ---
  final jobBonus = g.monthlyIncome * (Balance.jobBonusBaseShare + Balance.jobBonusPerCareer * g.skills[Skill.career]!);
  deck.add(GameEvent(
    id: 'g_job_bonus',
    weight: _w('g_job_bonus'),
    title: 'Премия за результат',
    text: 'Руководство отметило результат. Премия — ${fmtUsd(jobBonus)} '
        '(${(Balance.jobBonusBaseShare * 100).round()}% оклада + ${(Balance.jobBonusPerCareer * 100).round()}% за единицу Карьеры; сейчас ${g.skills[Skill.career]!.toStringAsFixed(1)}). '
        'Можно взять деньгами или отгулами.',
    tone: EventTone.positive,
    available: (g) => g.skills[Skill.career]! >= Balance.jobBonusMinCareer && g.monthlyIncome > 1,
    requires: 'Карьера ≥ ${Balance.jobBonusMinCareer.toStringAsFixed(1)}',
    concept: 'Премия: деньги или отдых',
    choices: [
      EventChoice('Взять деньгами', (g) {
        final bonus = g.monthlyIncome * (Balance.jobBonusBaseShare + Balance.jobBonusPerCareer * g.skills[Skill.career]!);
        g.creditOneOff(bonus, kind: 'work', reason: 'премия за результат');
        g.skills[Skill.career] = math.min(10, g.skills[Skill.career]! + 0.1);
      }, hint: 'Разовый доход ${fmtUsd(jobBonus)} после налогов · Карьера +0.1', result: 'Премия получена (разовый доход после налогов).'),
      EventChoice('Взять отгулами', (g) {
        g.addStress(-8, reason: 'отгулы');
        g.skills[Skill.resilience] = math.min(10, g.skills[Skill.resilience]! + 0.1);
      }, hint: 'Стресс −8 · Устойчивость +0.1 · без денег', result: 'Взял отгулами: отдохнул (стресс −8).'),
    ],
  ));

  final offerThreshold = 4.5;
  final offerChance = (g.skillChance(Skill.network, offerThreshold) * 100).round();
  deck.add(GameEvent(
    id: 'g_job_offer',
    weight: _w('g_job_offer'),
    title: 'Предложение о работе',
    text: 'Другая компания предлагает работу: оклад +10% навсегда. '
        'Можно поторговаться о +14%: проверка Связей против порога ${offerThreshold.toStringAsFixed(1)} '
        '(сейчас ${g.skills[Skill.network]!.toStringAsFixed(1)}, шанс успеха $offerChance%). '
        'При неудаче оффер останется +10% и добавится стресс +2. Переход — адаптация и стресс +4.',
    tone: EventTone.choice,
    available: (g) => g.monthlyIncome > 1,
    requires: 'Есть оклад',
    concept: 'Смена работы и рост дохода',
    choices: [
      EventChoice('Принять оффер (+10%)', (g) {
        g.raiseSalary(1.10);
        g.skills[Skill.career] = math.min(10, g.skills[Skill.career]! + 0.1);
        g.addStress(4, reason: 'новая работа');
        g.goodDecisions++;
      }, hint: 'Оклад +10% навсегда · Карьера +0.1 · стресс +4', result: 'Оффер принят: оклад +10%.'),
      EventChoice('Попросить +14% (шанс $offerChance%)', (g) {
        final ok = g.rollSkill(Skill.network, offerThreshold);
        g.logSkillCheck(Skill.network, offerThreshold, ok,
            ok ? 'удалось выторговать оклад +14%' : 'оффер остался +10%, стресс +2 сверху');
        g.raiseSalary(ok ? 1.14 : 1.10);
        g.skills[Skill.career] = math.min(10, g.skills[Skill.career]! + 0.1);
        g.addStress(ok ? 4 : 6, reason: 'новая работа');
        if (ok) g.goodDecisions++;
      }, hint: 'Шанс успеха $offerChance% (Связи против порога ${offerThreshold.toStringAsFixed(1)}) · успех: оклад +14% навсегда · неудача: +10%, стресс +2 сверху · Карьера +0.1', result: 'Оффер принят: итог переговоров о ставке (Связи).'),
      EventChoice('Остаться на месте', (g) {}, hint: 'Без изменений', result: 'Отказался от оффера.'),
    ],
  ));

  // Потеря смен / сокращение (v0.9, §4B): доход −15% на 2 мес.; Карьера ≥ 5
  // сокращает срок до 1 мес.; Связи ≥ 6 открывают альтернативную подработку.
  final cutPct = Balance.payCutPct.round();
  final cutBaseMonths = Balance.payCutMonths;
  final cutShortMonths = Balance.cardPayCutKeepMonths;
  final cutCareerThreshold = Balance.payCutKeepCareer;
  final cutSideThreshold = Balance.cardPayCutSidejobNetwork;
  final cutSideShare = Balance.cardPayCutSidejobIncomeShare;
  final cutCareer = g.skills[Skill.career]!;
  final cutNetwork = g.skills[Skill.network]!;
  final cutMonthsNow = cutCareer >= cutCareerThreshold ? cutShortMonths : cutBaseMonths;
  final cutSidePay = g.monthlyIncome * cutSideShare;
  final cutCanSide = cutNetwork >= cutSideThreshold;
  deck.add(GameEvent(
    id: 'g_paycut',
    weight: _w('g_paycut'),
    title: 'Потеря смен / сокращение',
    text: 'Компания сокращает смены: доход −$cutPct% на $cutBaseMonths мес. Карьера ${cutCareer.toStringAsFixed(1)}: '
        'при ≥ ${cutCareerThreshold.round()} срок сократится до $cutShortMonths мес. (сейчас будет $cutMonthsNow мес.). '
        'Связи ${cutNetwork.toStringAsFixed(1)}: при ≥ ${cutSideThreshold.round()} можно найти альтернативную подработку — '
        'разовый доход ${fmtUsd(cutSidePay)} (${(cutSideShare * 100).round()}% оклада) после налогов.',
    tone: EventTone.negative,
    available: (g) => g.payCutMonths == 0 && g.monthlyIncome > 1,
    requires: 'Есть активный трудовой доход; сокращение не активно',
    concept: 'Временное снижение дохода и подработка',
    choices: [
      EventChoice('Принять сокращение (−$cutPct% на $cutMonthsNow мес.)', (g) {
        final m = g.skills[Skill.career]! >= Balance.payCutKeepCareer ? Balance.cardPayCutKeepMonths : Balance.payCutMonths;
        final before = g.monthlyIncome;
        g.applyPayCut(Balance.payCutPct / 100, m, reason: 'сокращение смен');
        g.addStress(6, reason: 'сокращение смен');
        g.log.add(GameLogEntry(g.month, 'Сокращение смен: доход ${fmtUsd(before)} → ${fmtUsd(g.monthlyIncome)}/мес на $m мес.', 'income'));
      }, hint: 'Доход ${fmtUsd(g.monthlyIncome)} → ${fmtUsd(g.monthlyIncome * (1 - cutPct / 100))}/мес на $cutMonthsNow мес (Карьера ≥ ${cutCareerThreshold.round()} → $cutShortMonths мес) · стресс +6', result: 'Сокращение принято: оклад снижен временно.'),
      if (cutCanSide)
        EventChoice('Согласиться и найти подработку (Связи ≥ ${cutSideThreshold.round()})', (g) {
          final m = g.skills[Skill.career]! >= Balance.payCutKeepCareer ? Balance.cardPayCutKeepMonths : Balance.payCutMonths;
          final sidePay = g.monthlyIncome * Balance.cardPayCutSidejobIncomeShare;
          g.creditOneOff(sidePay, kind: 'work', reason: 'альтернативная подработка');
          g.applyPayCut(Balance.payCutPct / 100, m, reason: 'сокращение смен');
          g.addStress(4, reason: 'сокращение и подработка');
          g.goodDecisions++;
          g.log.add(GameLogEntry(g.month, 'Альтернативная подработка по связям: разовый доход ${fmtUsd(sidePay)} после налогов; сокращение на $m мес.', 'income'));
        }, hint: 'Сокращение на $cutMonthsNow мес + разовый доход ${fmtUsd(cutSidePay)} после налогов (${(cutSideShare * 100).round()}% оклада) · стресс +4', result: 'Сокращение принято, подработка найдена.'),
    ],
  ));

  // --- Вклад, акции ---
  // Дивиденды (v0.9, §4A): выплата 0.5% портфеля; при Финграмотности ≥ 5
  // можно реинвестировать выплату обратно в акции.
  final dividend = g.stocks * Balance.cardDividendEventShare;
  final divCanReinvest = g.skills[Skill.literacy]! >= Balance.cardDividendReinvestLiteracy;
  deck.add(GameEvent(
    id: 'g_dividends',
    weight: _w('g_dividends'),
    title: 'Дивиденды',
    text: 'Компании из вашего портфеля (${fmtUsd(g.stocks)}) выплатили дивиденды: ${fmtUsd(dividend)} '
        '(${(Balance.cardDividendEventShare * 100).toStringAsFixed(1)}% портфеля). Портфель не меняется. '
        'При Финграмотности ≥ ${Balance.cardDividendReinvestLiteracy.round()} (сейчас ${g.skills[Skill.literacy]!.toStringAsFixed(1)}) выплату можно реинвестировать в акции.',
    tone: EventTone.positive,
    available: (g) => g.stocks > 1,
    requires: 'Есть акции',
    concept: 'Дивиденды и реинвестирование',
    choices: [
      EventChoice('Получить дивиденды (${fmtUsd(dividend)})', (g) {
        g.creditOneOff(dividend, kind: 'dividends', reason: 'дивиденды');
        g.goodDecisions++;
      }, hint: 'Разовый доход ${fmtUsd(dividend)} после налогов · портфель не меняется', result: 'Дивиденды зачислены (разовый доход после налогов).'),
      if (divCanReinvest)
        EventChoice('Реинвестировать в акции (ФГ ≥ ${Balance.cardDividendReinvestLiteracy.round()})', (g) {
          g.stocks += dividend;
          g.goodDecisions++;
          g.log.add(GameLogEntry(g.month, 'Дивиденды ${fmtUsd(dividend)} реинвестированы в акции (портфель ${fmtUsd(g.stocks)}).', 'income'));
        }, hint: 'Без налога на разовый доход: +${fmtUsd(dividend)} к портфелю акций (${fmtUsd(g.stocks + dividend)}) · деньги остаются работать', result: 'Дивиденды реинвестированы в акции.'),
    ],
  ));

  // Вклад с промоставкой (v0.9, §4A): +1.5 п.п. на 3 мес.; Финграмотность ≥ 4
  // распознаёт комиссию за подключение (0.2%) и отменяет её; кулдаун 6 мес.
  final promoFeeShare = Balance.cardDepositPromoFeeShare;
  final promoFee = g.deposit * promoFeeShare;
  final promoThreshold = Balance.cardDepositPromoFeeWaiveLiteracy;
  final promoWaived = g.skills[Skill.literacy]! >= promoThreshold;
  deck.add(GameEvent(
    id: 'g_deposit_promo',
    weight: _w('g_deposit_promo'),
    title: 'Вклад с промоставкой',
    text: 'Банк предлагает промо-ставку: +${Balance.depositPromoBonusPct} п.п. к вкладу на ${Balance.depositPromoMonths} мес. '
        'Сейчас ставка ${g.depositRateNow.toStringAsFixed(1)}%, будет ${(g.depositRateNow + Balance.depositPromoBonusPct).toStringAsFixed(1)}%, потом вернётся к обычной. '
        'В договоре комиссия за подключение ${(promoFeeShare * 100).toStringAsFixed(1)}% (${fmtUsd(promoFee)}): '
        'при Финграмотности ≥ ${promoThreshold.round()} (сейчас ${g.skills[Skill.literacy]!.toStringAsFixed(1)}) вы заметите её и отмените, иначе она спишется со вклада. '
        'Повторно — не раньше чем через ${Balance.cardDepositPromoCooldownMonths} мес.',
    tone: EventTone.positive,
    available: (g) => g.deposit > 1 && g.depositPromoMonths <= 0 && g.depositPromoCooldown <= 0,
    requires: 'Есть вклад; промо не активно и не подключалось последние ${Balance.cardDepositPromoCooldownMonths} мес',
    concept: 'Промо-ставка по вкладу и мелкий шрифт',
    choices: [
      EventChoice(promoWaived ? 'Подключить промо (комиссия отменена)' : 'Подключить промо (комиссия ${fmtUsd(promoFee)})', (g) {
        final waived = g.skills[Skill.literacy]! >= Balance.cardDepositPromoFeeWaiveLiteracy;
        final feeNow = g.deposit * Balance.cardDepositPromoFeeShare;
        g.depositPromoBonus = Balance.depositPromoBonusPct;
        g.depositPromoMonths = Balance.depositPromoMonths;
        g.depositPromoCooldown = Balance.cardDepositPromoCooldownMonths;
        if (waived) {
          g.skills[Skill.literacy] = math.min(10, g.skills[Skill.literacy]! + 0.1);
          g.goodDecisions++;
          g.log.add(GameLogEntry(g.month, 'Промо-ставка +${Balance.depositPromoBonusPct} п.п. на ${Balance.depositPromoMonths} мес. подключена; комиссия ${fmtUsd(feeNow)} отменена (Финграмотность ≥ ${Balance.cardDepositPromoFeeWaiveLiteracy.round()}).', 'action'));
        } else {
          g.deposit -= feeNow;
          g.log.add(GameLogEntry(g.month, 'Промо-ставка +${Balance.depositPromoBonusPct} п.п. на ${Balance.depositPromoMonths} мес. подключена; комиссия ${fmtUsd(feeNow)} списана со вклада.', 'expense'));
        }
      }, hint: promoWaived ? '+${Balance.depositPromoBonusPct} п.п. на ${Balance.depositPromoMonths} мес · комиссия ${(promoFeeShare * 100).toStringAsFixed(1)}% (${fmtUsd(promoFee)}) отменена: Финграмотность ≥ ${promoThreshold.round()} · Финграмотность +0.1 · повторно через ${Balance.cardDepositPromoCooldownMonths} мес' : '+${Balance.depositPromoBonusPct} п.п. на ${Balance.depositPromoMonths} мес · комиссия ${(promoFeeShare * 100).toStringAsFixed(1)}% (${fmtUsd(promoFee)}) спишется со вклада · Финграмотность ≥ ${promoThreshold.round()} отменяет её · повторно через ${Balance.cardDepositPromoCooldownMonths} мес', result: 'Промо-ставка подключена.'),
      EventChoice('Отказаться', (g) {}, result: 'Без промо-ставки.'),
    ],
  ));

  final depositFee = g.deposit * Balance.depositFeeShare;
  final feeThreshold = Balance.scamThreshold;
  final feeChance = (g.skillChance(Skill.literacy, feeThreshold) * 100).round();
  deck.add(GameEvent(
    id: 'g_deposit_fee',
    weight: _w('g_deposit_fee'),
    title: 'Комиссия банка',
    text: 'Банк начислил комиссию за обслуживание вклада: ${(Balance.depositFeeShare * 100).round()}% (${fmtUsd(depositFee)}). '
        'Спор — проверка Финграмотности против порога ${feeThreshold.toStringAsFixed(1)} (сейчас ${g.skills[Skill.literacy]!.toStringAsFixed(1)}, шанс успеха $feeChance%): '
        'при успехе комиссия отменяется, при неудаче или отказе от спора она спишется со вклада.',
    tone: EventTone.negative,
    available: (g) => g.deposit > 1,
    requires: 'Есть вклад',
    concept: 'Банковские комиссии и умение их оспорить',
    choices: [
      EventChoice('Оспорить комиссию (шанс $feeChance%)', (g) {
        final ok = g.rollSkill(Skill.literacy, feeThreshold);
        if (ok) {
          g.logSkillCheck(Skill.literacy, feeThreshold, true, 'комиссия ${fmtUsd(depositFee)} отменена, Финграмотность +0.1');
          g.skills[Skill.literacy] = math.min(10, g.skills[Skill.literacy]! + 0.1);
          g.goodDecisions++;
        } else {
          g.deposit *= 1 - Balance.depositFeeShare;
          g.addStress(3, reason: 'спор с банком');
          g.badDecisions++;
          g.logSkillCheck(Skill.literacy, feeThreshold, false, 'комиссия списана со вклада, стресс +3');
        }
      }, hint: 'Шанс успеха $feeChance% (Финграмотность против порога ${feeThreshold.toStringAsFixed(1)}) · успех: комиссия отменена, Финграмотность +0.1 · провал: вклад −${(Balance.depositFeeShare * 100).round()}%, стресс +3', result: 'Спор с банком о комиссии (проверка Финграмотности).'),
      EventChoice('Смириться и заплатить', (g) {
        g.deposit *= 1 - Balance.depositFeeShare;
        g.addStress(1, reason: 'комиссия банка');
      }, hint: 'Вклад −${(Balance.depositFeeShare * 100).round()}% (${fmtUsd(depositFee)}) · стресс +1', result: 'Комиссия списана со вклада.'),
    ],
  ));

  // Предложение вклада / сомнительная ставка (v0.9, §4C): Финграмотность ≥ 4
  // открывает проверку лицензии; рискнуть можно всегда — шанс мошенничества
  // зависит от Финграмотности (35/15/5%), потеря — scamLossShare наличных и вклада.
  final suspBonusPp = Balance.cardSuspiciousBonusShare * 100;
  final suspRate = g.depositRateNow + suspBonusPp;
  final suspChance = g.phishingLossChance;
  final suspChancePct = (suspChance * 100).round();
  final suspCheck = g.skills[Skill.literacy]! >= Balance.cardSuspiciousCheckThreshold;
  final suspLoss = (g.cash + g.deposit) * Balance.scamLossShare;
  deck.add(GameEvent(
    id: 'g_deposit_offer',
    weight: _w('g_deposit_offer'),
    title: 'Предложение вклада / сомнительная ставка',
    text: 'Незнакомый «банк» предлагает переоформить вклад (${fmtUsd(g.deposit)}) под $suspRate% — на ${suspBonusPp.toStringAsFixed(1)} п.п. выше рынка '
        '(обычная ставка ${g.depositRateNow.toStringAsFixed(1)}%). Слишком щедро: шанс, что это мошенники, — $suspChancePct% '
        '(Финграмотность < 4 → ${(Balance.cardPhishingLossChanceLow * 100).round()}%, ≥ 4 → ${(Balance.cardPhishingLossChanceMid * 100).round()}%, ≥ 7 → ${(Balance.cardPhishingLossChanceHigh * 100).round()}%); '
        'при обмане спишется ${(Balance.scamLossShare * 100).round()}% наличных и вклада (${fmtUsd(suspLoss)}). '
        '${suspCheck ? 'Финграмотность ≥ ${Balance.cardSuspiciousCheckThreshold.round()} позволяет проверить лицензию и условия.' : 'Проверить лицензию можно при Финграмотности ≥ ${Balance.cardSuspiciousCheckThreshold.round()}.'}',
    tone: EventTone.choice,
    available: (g) => g.deposit > 1,
    requires: 'Есть вклад',
    concept: 'Сомнительные вклады и проверка лицензии',
    choices: [
      if (suspCheck)
        EventChoice('Проверить лицензию и условия (ФГ ≥ ${Balance.cardSuspiciousCheckThreshold.round()})', (g) {
          g.skills[Skill.literacy] = math.min(10, g.skills[Skill.literacy]! + 0.1);
          g.goodDecisions++;
          g.log.add(GameLogEntry(g.month, 'Проверили «банк» из предложения о вкладе: лицензии нет — мошенники; вклад не тронут, Финграмотность +0.1.', 'event'));
        }, hint: 'Безопасно: лицензии у «банка» нет — отказ, вклад не тронут · Финграмотность +0.1', result: 'Проверка лицензии: «банк» без лицензии, предложение отклонено.'),
      EventChoice('Рискнуть: переоформить вклад (риск $suspChancePct%)', (g) {
        final p = g.phishingLossChance;
        if (g.rng.nextDouble() < p) {
          final lost = g.loseToScam(Balance.scamLossShare, reason: 'сомнительный вклад');
          g.addStress(6, reason: 'сомнительный вклад');
          g.badDecisions++;
          g.log.add(GameLogEntry(g.month, 'Сомнительный вклад: мошенники списали ${fmtUsd(lost)} (риск ${(p * 100).round()}% сработал).', 'expense'));
        } else {
          g.depositPromoBonus = Balance.cardSuspiciousBonusShare * 100;
          g.depositPromoMonths = Balance.depositPromoMonths;
          g.depositPromoCooldown = Balance.cardDepositPromoCooldownMonths;
          g.goodDecisions++;
          g.log.add(GameLogEntry(g.month, 'Сомнительный вклад: обошлось — «банк» оказался настоящим, промо +${suspBonusPp.toStringAsFixed(1)} п.п. на ${Balance.depositPromoMonths} мес. (риск ${(p * 100).round()}% не сработал).', 'event'));
        }
      }, hint: 'Риск $suspChancePct%: потеря ${(Balance.scamLossShare * 100).round()}% наличных и вклада (${fmtUsd(suspLoss)}), стресс +6 · если пронесёт — ставка +${suspBonusPp.toStringAsFixed(1)} п.п. на ${Balance.depositPromoMonths} мес.', result: 'Итог предложения сомнительного вклада.'),
      EventChoice('Отказаться', (g) {}, hint: 'Безопасно · без изменений', result: 'От сомнительного предложения отказались.'),
    ],
  ));

  // Продать актив или переждать (v0.9, §4C): показываем цену сделки со спредом и
  // цену ожидания; Финграмотность ≥ 5 открывает сценарные последствия (±15%).
  if (g.stocks > 1 || g.gold > 1 || g.deposit > 1) {
    final sellShare = Balance.cardAssetChoiceSellShare;
    final scenarioPct = Balance.cardAssetChoiceScenarioPct;
    final showScenario = g.skills[Skill.literacy]! >= Balance.cardAssetChoiceLiteracy;
    String assetRu;
    double assetSum, spreadPct, proceeds;
    void Function(GameState, double) sellPart;
    if (g.stocks >= g.gold && g.stocks >= g.deposit) {
      assetRu = 'акции';
      assetSum = g.stocks;
      spreadPct = Balance.saleSpreadStocksPct;
      proceeds = assetSum * sellShare * (1 - spreadPct / 100);
      sellPart = (g2, part) {
        g2.stocks = math.max(0.0, g2.stocks - part);
        g2.cash += part * (1 - Balance.saleSpreadStocksPct / 100);
      };
    } else if (g.gold >= g.deposit) {
      assetRu = 'золото/валюту';
      assetSum = g.gold;
      spreadPct = Balance.saleSpreadGoldPct;
      proceeds = assetSum * sellShare * (1 - spreadPct / 100);
      sellPart = (g2, part) {
        g2.gold = math.max(0.0, g2.gold - part);
        g2.cash += part * (1 - Balance.saleSpreadGoldPct / 100);
      };
    } else {
      assetRu = 'вклад';
      assetSum = g.deposit;
      spreadPct = Balance.depositWithdrawPenaltyPct;
      proceeds = assetSum * sellShare * (1 - spreadPct / 100);
      sellPart = (g2, part) {
        g2.deposit = math.max(0.0, g2.deposit - part);
        g2.cash += part * (1 - Balance.depositWithdrawPenaltyPct / 100);
      };
    }
    final waitText = showScenario
        ? 'Сценарии через месяц (не прогноз): стоимость может вырасти на ${scenarioPct.round()}% (${fmtUsd(assetSum * (1 + scenarioPct / 100))}) '
            'или упасть на ${scenarioPct.round()}% (${fmtUsd(assetSum * (1 - scenarioPct / 100))}).'
        : 'Финграмотность ≥ ${Balance.cardAssetChoiceLiteracy.round()} покажет сценарные последствия ожидания.';
    deck.add(GameEvent(
      id: 'g_asset_choice',
      weight: _w('g_asset_choice'),
      title: 'Продать актив или переждать',
      text: 'Рынок неспокоен. У вас ${fmtUsd(assetSum)} в активе ($assetRu). Продажа ${(sellShare * 100).round()}% сейчас даст ${fmtUsd(proceeds)} на счёт '
          '(спред/комиссия ${spreadPct.round()}%). Цена ожидания: без продажи актив остаётся в портфеле. $waitText',
      tone: EventTone.choice,
      available: (g) => g.stocks > 1 || g.gold > 1 || g.deposit > 1,
      requires: 'Есть акции, золото или вклад',
      concept: 'Продажа актива, спред и цена ожидания',
      choices: [
        EventChoice('Продать ${(sellShare * 100).round()}% ($assetRu) за ${fmtUsd(proceeds)}', (g) {
          final part = assetSum * sellShare;
          sellPart(g, part);
          g.addStress(1, reason: 'продажа актива');
          g.log.add(GameLogEntry(g.month, 'Продали ${(sellShare * 100).round()}% ($assetRu) на ${fmtUsd(part)} → ${fmtUsd(proceeds)} на счёт (спред/комиссия ${spreadPct.round()}%).', 'action'));
        }, hint: 'На счёт ${fmtUsd(proceeds)} (спред/комиссия ${spreadPct.round()}%) · стресс +1', result: 'Часть актива продана.'),
        EventChoice('Переждать', (g) {}, hint: 'Без сделки · спред не платится · стоимость актива может измениться по рынку${showScenario ? ' (сценарий ±${scenarioPct.round()}%)' : ''}', result: 'Решили переждать.'),
      ],
    ));
  }

  // Просадка рынка (v0.9, §4B): стоимость акций −6–16%, наличные не списываются;
  // Финграмотность ≥ 5 открывает «не продавать панически» — переждать без стресса
  // и получить +0.1 к Финграмотности.
  final dropPct = ((Balance.stockDropMinPct + g.rng.nextDouble() * (Balance.stockDropMaxPct - Balance.stockDropMinPct)) / 100).clamp(0.0, 1.0).toDouble();
  final stocksAfterDrop = g.stocks * (1 - dropPct);
  final sell30Proceeds = g.stocks * 0.30 * (1 - dropPct) * (1 - Balance.saleSpreadStocksPct / 100);
  final dropCalm = g.skills[Skill.literacy]! >= Balance.cardStockDropCalmLiteracy;
  deck.add(GameEvent(
    id: 'g_stock_drop',
    weight: _w('g_stock_drop'),
    title: 'Просадка рынка',
    text: 'Индекс упал на ${(dropPct * 100).toStringAsFixed(1)}%: портфель ${fmtUsd(g.stocks)} → ${fmtUsd(stocksAfterDrop)}. '
        'Наличные не списываются — меняется только стоимость бумаг. '
        '${dropCalm ? 'Финграмотность ≥ ${Balance.cardStockDropCalmLiteracy.round()}: вы понимаете, что это бумажный убыток, и можете не продавать панически.' : 'При Финграмотности ≥ ${Balance.cardStockDropCalmLiteracy.round()} (сейчас ${g.skills[Skill.literacy]!.toStringAsFixed(1)}) можно переждать просадку без паники и стресса.'}',
    tone: EventTone.negative,
    available: (g) => g.stocks > 1,
    requires: 'Есть акции',
    concept: 'Рыночный риск и бумажные убытки',
    choices: [
      EventChoice(dropCalm ? 'Не продавать панически (ФГ ≥ ${Balance.cardStockDropCalmLiteracy.round()})' : 'Переждать просадку', (g) {
        g.stocks = math.max(0, g.stocks * (1 - dropPct));
        if (g.skills[Skill.literacy]! >= Balance.cardStockDropCalmLiteracy) {
          g.skills[Skill.literacy] = math.min(10, g.skills[Skill.literacy]! + 0.1);
          g.goodDecisions++;
          g.log.add(GameLogEntry(g.month, 'Просадка ${(dropPct * 100).toStringAsFixed(1)}%: спокойно переждали без паники (Финграмотность ≥ ${Balance.cardStockDropCalmLiteracy.round()}), Финграмотность +0.1.', 'event'));
        } else {
          g.addStress(4, reason: 'просадка рынка');
          g.log.add(GameLogEntry(g.month, 'Просадка ${(dropPct * 100).toStringAsFixed(1)}%: переждали, но понервничали (стресс +4).', 'event'));
        }
      }, hint: dropCalm ? 'Портфель ${fmtUsd(stocksAfterDrop)} · наличные не трогаем · без стресса, Финграмотность +0.1' : 'Портфель ${fmtUsd(stocksAfterDrop)} · наличные не трогаем · стресс +4 · ФГ ≥ ${Balance.cardStockDropCalmLiteracy.round()} → без стресса и +0.1', result: 'Просадка переждана.'),
      EventChoice('Продать 30% портфеля', (g) {
        final proceeds = g.stocks * 0.30 * (1 - dropPct) * (1 - Balance.saleSpreadStocksPct / 100);
        final rest = g.stocks * 0.70 * (1 - dropPct);
        g.cash += proceeds;
        g.stocks = rest;
        g.addStress(2, reason: 'продажа на просадке');
      }, hint: 'На счёт ${fmtUsd(sell30Proceeds)} (спред ${Balance.saleSpreadStocksPct.round()}% один раз) · остаток ${fmtUsd(g.stocks * 0.70 * (1 - dropPct))} · стресс +2', result: 'Продали 30% портфеля на просадке.'),
    ],
  ));

  // Поломка авто / оборудования (v0.9, §4B): ремонт 0.2× базовых расходов либо
  // простой: машина без подработок или бизнес −50% на 1 мес. Инициатива или
  // Дисциплина ≥ 5 позволяют починить своими силами без простоя.
  final breakdownGross = g.baseExpenses * Balance.cardBreakdownBillBaseShare;
  final breakdownBill = g.repairBill(breakdownGross);
  final breakdownCar = g.hasCar;
  final breakdownSkill = math.max(g.skills[Skill.initiative]!, g.skills[Skill.discipline]!);
  final breakdownQuick = breakdownSkill >= Balance.cardBreakdownSkillThreshold;
  final breakdownMonths = breakdownQuick ? 0 : Balance.cardBreakdownDowntimeMonths;
  final breakdownDropPct = Balance.cardBreakdownBusinessDropPct.round();
  final breakdownDisc = g.repairDiscountPct > 0.001
      ? ' Скидка поставщика −${(g.repairDiscountPct * 100).round()}%: к оплате ${fmtUsd(breakdownBill)} вместо ${fmtUsd(breakdownGross)}.'
      : '';
  deck.add(GameEvent(
    id: 'g_breakdown',
    weight: _w('g_breakdown'),
    title: breakdownCar ? 'Поломка автомобиля' : 'Поломка оборудования',
    text: breakdownCar
        ? 'Машина сломалась: ремонт обойдётся в ${fmtUsd(breakdownBill)} (${(Balance.cardBreakdownBillBaseShare * 100).round()}% базовых расходов) — наличными, с продажей активов или в рассрочку.$breakdownDisc '
            'Либо отложить ремонт: без машины не выйти в такси и курьером${breakdownMonths > 0 ? ' на $breakdownMonths мес.' : ''}. '
            'Инициатива/Дисциплина ${breakdownSkill.toStringAsFixed(1)}: при ≥ ${Balance.cardBreakdownSkillThreshold.round()} получится починить своими силами без простоя.'
        : 'Оборудование бизнеса сломалось: ремонт обойдётся в ${fmtUsd(breakdownBill)} (${(Balance.cardBreakdownBillBaseShare * 100).round()}% базовых расходов) — наличными, с продажей активов или в рассрочку.$breakdownDisc '
            'Либо отложить ремонт: прибыль бизнеса −$breakdownDropPct%${breakdownMonths > 0 ? ' на $breakdownMonths мес.' : ''}. '
            'Инициатива/Дисциплина ${breakdownSkill.toStringAsFixed(1)}: при ≥ ${Balance.cardBreakdownSkillThreshold.round()} получится починить своими силами без простоя.',
    tone: EventTone.negative,
    available: (g) => g.hasCar || g.businesses.isNotEmpty,
    requires: 'Есть машина или бизнес',
    concept: 'Внеплановый ремонт и простой актива',
    choices: [
      ..._billChoices(
        g,
        payLabel: 'Отремонтировать',
        amount: breakdownBill,
        reason: breakdownCar ? 'ремонт автомобиля' : 'ремонт оборудования',
        beforePay: (g2) => g2.consumeRepairDiscount(),
        onPaid: (g2) => g2.addStress(4, reason: 'поломка'),
      ),
      EventChoice(
          breakdownQuick
              ? 'Починить своими силами (навык ≥ ${Balance.cardBreakdownSkillThreshold.round()})'
              : 'Отложить ремонт${breakdownMonths > 0 ? ' (простой $breakdownMonths мес.)' : ''}',
          (g) {
        final quick = math.max(g.skills[Skill.initiative]!, g.skills[Skill.discipline]!) >= Balance.cardBreakdownSkillThreshold;
        if (quick) {
          g.goodDecisions++;
          g.log.add(GameLogEntry(g.month, 'Поломку устранили своими силами (Инициатива/Дисциплина ≥ ${Balance.cardBreakdownSkillThreshold.round()}): без трат и простоя.', 'event'));
        } else if (g.hasCar) {
          g.carBrokenMonths = Balance.cardBreakdownDowntimeMonths;
          g.addStress(3, reason: 'машина в ремонте');
          g.log.add(GameLogEntry(g.month, 'Ремонт машины отложен: ${g.carBrokenMonths} мес. без такси и курьера.', 'expense'));
        } else {
          g.boostBusinesses(BusinessKind.values.toSet(), -Balance.cardBreakdownBusinessDropPct / 100, Balance.cardBreakdownDowntimeMonths);
          g.addStress(3, reason: 'оборудование простаивает');
          g.log.add(GameLogEntry(g.month, 'Ремонт оборудования отложен: прибыль бизнеса −$breakdownDropPct% на ${Balance.cardBreakdownDowntimeMonths} мес.', 'expense'));
        }
      },
          hint: breakdownQuick
              ? 'Навык ≥ ${Balance.cardBreakdownSkillThreshold.round()}: ремонт своими силами · без трат и простоя'
              : (breakdownCar
                  ? 'Без трат сейчас · машина в ремонте $breakdownMonths мес.: такси и курьер недоступны · стресс +3'
                  : 'Без трат сейчас · прибыль бизнеса −$breakdownDropPct% на $breakdownMonths мес · стресс +3'),
          result: breakdownQuick ? 'Починили своими силами — без простоя.' : 'Ремонт отложен — актив простаивает.'),
    ],
  ));

  // --- Обучение, аренда (арендодатель), бизнес ---
  // Грант на обучение (v0.9, §4A): следующее обучение −50% (один раз);
  // Финграмотность или Карьера ≥ 3 увеличивают грант до 50%, иначе 25%.
  final grantBest = math.max(g.skills[Skill.literacy]!, g.skills[Skill.career]!);
  final grantHigh = grantBest >= Balance.cardGrantSkillThreshold;
  final grantPct = (grantHigh ? Balance.cardGrantDiscountHighPct : Balance.cardGrantDiscountLowPct).round();
  deck.add(GameEvent(
    id: 'g_grant',
    weight: _w('g_grant'),
    title: 'Грант на обучение',
    text: 'Образовательный фонд даёт грант: следующее обучение подешевеет на $grantPct% (один раз, скидка применится автоматически). '
        'Финграмотность или Карьера ≥ ${Balance.cardGrantSkillThreshold.round()} увеличивает грант до ${Balance.cardGrantDiscountHighPct.round()}% '
        '(сейчас лучший навык ${grantBest.toStringAsFixed(1)} из 10).',
    tone: EventTone.positive,
    available: (g) => g.studyDiscountPct <= 0.001,
    requires: 'Нет активного гранта на обучение',
    concept: 'Гранты и инвестиции в обучение',
    choices: [
      EventChoice('Принять грант (−$grantPct% на обучение)', (g) {
        final best = math.max(g.skills[Skill.literacy]!, g.skills[Skill.career]!);
        final pct = best >= Balance.cardGrantSkillThreshold ? Balance.cardGrantDiscountHighPct : Balance.cardGrantDiscountLowPct;
        g.studyDiscountPct = pct / 100;
        g.log.add(GameLogEntry(g.month, 'Грант на обучение: следующее обучение −${pct.round()}% (один раз).', 'event'));
      }, hint: 'Скидка $grantPct% на следующее обучение (применится один раз при обучении) · Финграмотность или Карьера ≥ ${Balance.cardGrantSkillThreshold.round()} → ${Balance.cardGrantDiscountHighPct.round()}%', result: 'Грант на обучение принят.'),
      EventChoice('Отказаться', (g) {}, result: 'Отказался от гранта.'),
    ],
  ));

  final rentBonus = g.rentalMonthlyIncome;
  deck.add(GameEvent(
    id: 'g_landlord_good',
    weight: _w('g_landlord_good'),
    title: 'Арендатор продлил договор',
    text: 'Арендатор продлил договор и сразу внёс бонус за стабильность: ${fmtUsd(rentBonus)} (месячная рента).',
    tone: EventTone.positive,
    available: (g) => g.rentalValue > 1,
    requires: 'Есть арендная недвижимость (вы арендодатель)',
    concept: 'Арендный доход',
    choices: [
      EventChoice('Получить бонус (${fmtUsd(rentBonus)})', (g) {
        g.creditOneOff(rentBonus, kind: 'rent', reason: 'бонус арендатора');
      }, hint: 'Разовый доход ${fmtUsd(rentBonus)} после налогов', result: 'Бонус от арендатора получен.'),
    ],
  ));

  final rentRepairGross = g.rentalMonthlyIncome * 1.5;
  final rentRepairCost = g.repairBill(rentRepairGross);
  final rentRepairDisc = g.repairDiscountPct > 0.001
      ? ' Скидка поставщика −${(g.repairDiscountPct * 100).round()}%: к оплате ${fmtUsd(rentRepairCost)} вместо ${fmtUsd(rentRepairGross)}.'
      : '';
  deck.add(GameEvent(
    id: 'g_rent_repair',
    weight: _w('g_rent_repair'),
    title: 'Поломка в арендной квартире',
    text: 'Сломался бойлер в квартире, которую вы сдаёте: ремонт обойдётся в ${fmtUsd(rentRepairCost)} (1.5 месячной ренты).$rentRepairDisc '
        'Оплата — наличными, с продажей активов или в рассрочку (+15%).',
    tone: EventTone.negative,
    available: (g) => g.rentalValue > 1,
    requires: 'Есть арендная недвижимость (вы арендодатель)',
    concept: 'Расходы на содержание актива',
    choices: _billChoices(
      g,
      payLabel: 'Оплатить ремонт',
      amount: rentRepairCost,
      reason: 'ремонт арендной квартиры',
      beforePay: (g2) => g2.consumeRepairDiscount(),
      onPaid: (g2) => g2.addStress(4, reason: 'ремонт квартиры'),
    ),
  ));

  final vacancyCost = g.rentalMonthlyIncome * 0.5;
  deck.add(GameEvent(
    id: 'g_rent_vacancy',
    weight: _w('g_rent_vacancy'),
    title: 'Арендатор съехал',
    text: 'Арендатор съехал, квартира пустует. Нужно подготовить её к сдаче: уборка, объявление и проверка — ${fmtUsd(vacancyCost)} (0.5 месячной ренты). '
        'Оплата — наличными, с продажей активов или в рассрочку (+15%).',
    tone: EventTone.negative,
    available: (g) => g.rentalValue > 1,
    requires: 'Есть арендная недвижимость (вы арендодатель)',
    concept: 'Простой актива и подготовка к сдаче',
    choices: _billChoices(
      g,
      payLabel: 'Подготовить квартиру',
      amount: vacancyCost,
      reason: 'подготовка квартиры к сдаче',
      onPaid: (g2) => g2.addStress(2, reason: 'простой квартиры'),
    ),
  ));

  // --- Бизнесы (v0.6): 7 видов, прибыль после OPEX, у каждого вида свои риски и события ---
  const onlineKinds = {BusinessKind.ecommerce, BusinessKind.digital};
  const equipmentKinds = {BusinessKind.vending, BusinessKind.repair, BusinessKind.coffee, BusinessKind.foodtruck};
  const goodsKinds = {BusinessKind.ecommerce, BusinessKind.foodtruck, BusinessKind.coffee};
  const seasonalKinds = {BusinessKind.foodtruck, BusinessKind.coffee};
  const supplyKinds = {BusinessKind.ecommerce, BusinessKind.repair};
  const adKinds = {BusinessKind.ecommerce, BusinessKind.coffee, BusinessKind.digital};

  final contractAdvance = g.businessMonthlyIncome * 1.5;
  deck.add(GameEvent(
    id: 'g_business_contract',
    weight: _w('g_business_contract'),
    title: 'Новый контракт',
    text: 'Крупный клиент подписал контракт: аванс ${fmtUsd(contractAdvance)} (1.5 ожидаемой месячной прибыли бизнесов). '
        'Разовый доход после налогов, в пассив и цель свободы не входит.',
    tone: EventTone.positive,
    concept: 'Выручка и контракты бизнеса',
    available: (g) => g.businesses.isNotEmpty,
    requires: 'Есть бизнес',
    choices: [
      EventChoice('Подписать контракт (${fmtUsd(contractAdvance)})', (g) {
        g.creditOneOff(contractAdvance, kind: 'business', reason: 'аванс по контракту');
        g.skills[Skill.initiative] = math.min(10, g.skills[Skill.initiative]! + 0.1);
      }, hint: 'Разовый доход ${fmtUsd(contractAdvance)} после налогов · Инициативность +0.1', result: 'Контракт подписан, аванс получен (разовый доход после налогов).'),
    ],
  ));

  final repairBizGross = g.businessValue * 0.02;
  final repairBizCost = g.repairBill(repairBizGross);
  final repairBizDisc = g.repairDiscountPct > 0.001
      ? ' Скидка поставщика −${(g.repairDiscountPct * 100).round()}%: к оплате ${fmtUsd(repairBizCost)} вместо ${fmtUsd(repairBizGross)}.'
      : '';
  deck.add(GameEvent(
    id: 'g_business_breakdown',
    weight: _w('g_business_breakdown'),
    title: 'Сбой в работе бизнеса',
    text: 'В бизнесе случился сбой: простой и срочное устранение — ${fmtUsd(repairBizCost)} (2% стоимости бизнесов).$repairBizDisc '
        'Оплата — наличными, с продажей активов или в рассрочку (+15%).',
    tone: EventTone.negative,
    concept: 'Операционные риски бизнеса',
    available: (g) => g.businesses.isNotEmpty,
    requires: 'Есть бизнес',
    choices: _billChoices(
      g,
      payLabel: 'Оплатить устранение сбоя',
      amount: repairBizCost,
      reason: 'сбой в работе бизнеса',
      beforePay: (g2) => g2.consumeRepairDiscount(),
      onPaid: (g2) => g2.addStress(4, reason: 'сбой в работе бизнеса'),
    ),
  ));

  // Вложить в бизнес или оставить резерв (v0.9, §4C): вложение 0.5× месячных
  // расходов; шанс успеха 60% при Инициативе ≥ 5, иначе 40%; при успехе
  // возврат ×2 к вложению разовым доходом. Безопасный отказ всегда доступен.
  final bizInvest = g.monthlyExpenses * Balance.cardBizInvestExpenseShare;
  final bizInvestInit = g.skills[Skill.initiative]!;
  final bizInvestChance = bizInvestInit >= Balance.cardBizInvestSkillThreshold
      ? Balance.cardBizInvestSuccessSkill
      : Balance.cardBizInvestSuccessBase;
  final bizInvestChancePct = (bizInvestChance * 100).round();
  final bizInvestBack = bizInvest * Balance.cardBizInvestPaybackMult;
  final canBizInvest = g.businesses.isNotEmpty && bizInvest > 0.01 && g.cash + 1e-6 >= bizInvest;
  if (g.businesses.isNotEmpty) {
    deck.add(GameEvent(
      id: 'g_biz_invest',
      weight: _w('g_biz_invest'),
      title: 'Вложить в бизнес или оставить резерв',
      text: 'Есть возможность вложить ${fmtUsd(bizInvest)} (${(Balance.cardBizInvestExpenseShare * 100).round()}% месячных расходов) в развитие бизнеса. '
          'При успехе вложение вернётся с прибылью — разовый доход ${fmtUsd(bizInvestBack)} (×${Balance.cardBizInvestPaybackMult.toStringAsFixed(0)} к вложению) после налогов. '
          'Шанс успеха $bizInvestChancePct%: при Инициативе ≥ ${Balance.cardBizInvestSkillThreshold.round()} — ${(Balance.cardBizInvestSuccessSkill * 100).round()}%, иначе ${(Balance.cardBizInvestSuccessBase * 100).round()}% '
          '(сейчас ${bizInvestInit.toStringAsFixed(1)}). Можно оставить деньги в резерве — без риска.',
      tone: EventTone.choice,
      available: (g) => g.businesses.isNotEmpty && g.monthlyExpenses > 0.01,
      requires: 'Есть бизнес',
      concept: 'Реинвестирование прибыли и оценка риска',
      choices: [
        if (canBizInvest)
          EventChoice('Вложить ${fmtUsd(bizInvest)} (шанс $bizInvestChancePct%)', (g) {
            final inv = g.monthlyExpenses * Balance.cardBizInvestExpenseShare;
            final p = g.skills[Skill.initiative]! >= Balance.cardBizInvestSkillThreshold
                ? Balance.cardBizInvestSuccessSkill
                : Balance.cardBizInvestSuccessBase;
            g.payFromCash(inv, reason: 'вложение в бизнес');
            if (g.rng.nextDouble() < p) {
              final back = inv * Balance.cardBizInvestPaybackMult;
              g.creditOneOff(back, kind: 'business', reason: 'возврат вложения в бизнес с прибылью');
              g.goodDecisions++;
              g.log.add(GameLogEntry(g.month, 'Вложение ${fmtUsd(inv)} в бизнес окупилось: разовый доход ${fmtUsd(back)} после налогов (шанс ${(p * 100).round()}%).', 'income'));
            } else {
              g.addStress(6, reason: 'неудачное вложение в бизнес');
              g.badDecisions++;
              g.log.add(GameLogEntry(g.month, 'Вложение ${fmtUsd(inv)} в бизнес не окупилось (шанс ${(p * 100).round()}% не сработал).', 'expense'));
            }
          }, hint: 'Шанс $bizInvestChancePct% (Инициатива ≥ ${Balance.cardBizInvestSkillThreshold.round()} → ${(Balance.cardBizInvestSuccessSkill * 100).round()}%, иначе ${(Balance.cardBizInvestSuccessBase * 100).round()}%) · успех: разовый доход ${fmtUsd(bizInvestBack)} после налогов · неудача: деньги потеряны, стресс +6', result: 'Итог вложения в бизнес (проверка Инициативы).'),
        EventChoice('Оставить резерв', (g) {}, hint: 'Без риска · наличные остаются у вас', result: 'Деньги оставлены в резерве.'),
      ],
    ));
  }

  // Онлайн-бизнес (интернет-магазин, цифровой продукт): вирусный спрос.
  final onlineBase = g.expectedMonthlyOf(onlineKinds, withBoost: false);
  final viralKeepCost = onlineBase * 0.3;
  deck.add(GameEvent(
    id: 'g_biz_viral',
    weight: _w('g_biz_viral'),
    title: 'Вирусная публикация',
    text: 'Публикация о вашем онлайн-бизнесе разошлась по соцсетям: заказов больше обычного. '
        'Ожидаемая прибыль направления ≈ ${fmtUsd(onlineBase)}/мес. Всплеск можно просто принять или вложить ${fmtUsd(viralKeepCost)} в удержание клиентов.',
    tone: EventTone.positive,
    available: (g) => g.businessesOf(onlineKinds).isNotEmpty,
    requires: 'Есть интернет-магазин или цифровой продукт',
    concept: 'Спрос и охват в онлайне',
    choices: [
      EventChoice('Принять поток заказов', (g) {
        g.boostBusinesses(onlineKinds, 0.6, 1);
        g.addStress(4, reason: 'наплыв заказов');
        g.goodDecisions++;
      }, hint: 'Прибыль интернет-магазина и цифрового продукта +60% на 1 мес (≈ +${fmtUsd(onlineBase * 0.6)}) · стресс +4', result: 'Поток заказов принят: +60% к прибыли онлайн-направлений на месяц.'),
      if (g.cash + 1e-6 >= viralKeepCost)
        EventChoice('Вложить в удержание клиентов (${fmtUsd(viralKeepCost)})', (g) {
          g.payFromCash(viralKeepCost, reason: 'удержание клиентов');
          g.boostBusinesses(onlineKinds, 0.7, 2);
          g.addStress(2, reason: 'рост онлайн-бизнеса');
          g.goodDecisions++;
        }, hint: 'Стоимость ${fmtUsd(viralKeepCost)} наличными · прибыль +70% на 2 мес (≈ +${fmtUsd(onlineBase * 0.7 * 2)} за 2 мес) · стресс +2', result: 'Клиенты удержаны: +70% к прибыли онлайн-направлений на 2 месяца.'),
    ],
  ));

  // Фудтрак: удачная локация.
  final truckBase = g.expectedMonthlyOf({BusinessKind.foodtruck}, withBoost: false);
  final moveCost = truckBase * 0.5;
  deck.add(GameEvent(
    id: 'g_biz_location',
    weight: _w('g_biz_location'),
    title: 'Удачная локация',
    text: 'Освободилось место у бизнес-центра с хорошим потоком людей. Переезд и согласования — ${fmtUsd(moveCost)} наличными '
        '(около 0.5 месячной прибыли фудтрака), зато на новом месте прибыль +30% на 3 мес. Сейчас поток даёт ≈ ${fmtUsd(truckBase)}/мес.',
    tone: EventTone.choice,
    available: (g) => g.businessesOf({BusinessKind.foodtruck}).isNotEmpty,
    requires: 'Есть фудтрак / киоск',
    concept: 'Локация и трафик клиентов',
    choices: [
      if (g.cash + 1e-6 >= moveCost)
        EventChoice('Переехать (${fmtUsd(moveCost)})', (g) {
          g.payFromCash(moveCost, reason: 'переезд фудтрака');
          g.boostBusinesses({BusinessKind.foodtruck}, 0.3, 3);
          g.goodDecisions++;
        }, hint: 'Стоимость ${fmtUsd(moveCost)} наличными · прибыль фудтрака +30% на 3 мес (≈ +${fmtUsd(truckBase * 0.3 * 3)} за 3 мес)', result: 'Фудтрак переехал на бойкое место: +30% к прибыли на 3 месяца.'),
      EventChoice('Остаться на старом месте', (g) {}, hint: 'Без затрат и без изменений', result: 'Остались на прежнем месте.'),
    ],
  ));

  // Реклама для брендозависимых и онлайн-направлений.
  final adBase = g.expectedMonthlyOf(adKinds, withBoost: false);
  final adCost = adBase * 0.4;
  deck.add(GameEvent(
    id: 'g_biz_ads',
    weight: _w('g_biz_ads'),
    title: 'Рекламная кампания',
    text: 'Маркетинговое агентство предлагает кампанию для ваших направлений (интернет-магазин, кофейня, цифровой продукт) за ${fmtUsd(adCost)} наличными. '
        'Успех (шанс 60%) — прибыль +50% на 2 мес (≈ +${fmtUsd(adBase * 0.5 * 2)}); провал — деньги потрачены впустую.',
    tone: EventTone.choice,
    available: (g) => g.businessesOf(adKinds).isNotEmpty,
    requires: 'Есть интернет-магазин, кофейня или цифровой продукт',
    concept: 'Реклама и окупаемость маркетинга',
    choices: [
      if (g.cash + 1e-6 >= adCost)
        EventChoice('Запустить кампанию (${fmtUsd(adCost)})', (g) {
          g.payFromCash(adCost, reason: 'рекламная кампания');
          if (g.rng.nextDouble() < 0.6) {
            g.boostBusinesses(adKinds, 0.5, 2);
            g.goodDecisions++;
            g.log.add(GameLogEntry(g.month, 'Рекламная кампания удалась: прибыль направлений +50% на 2 мес.', 'event'));
          } else {
            g.addStress(3, reason: 'неудачная реклама');
            g.badDecisions++;
            g.log.add(GameLogEntry(g.month, 'Рекламная кампания не окупилась: ${fmtUsd(adCost)} потеряны.', 'expense'));
          }
        }, hint: 'Стоимость ${fmtUsd(adCost)} наличными · шанс 60%: прибыль +50% на 2 мес (≈ +${fmtUsd(adBase * 0.5 * 2)}) · провал: деньги потеряны, стресс +3', result: 'Итог рекламной кампании (успех — +50% на 2 мес, провал — потеря вложений).'),
      EventChoice('Отказаться от рекламы', (g) {}, hint: 'Без затрат и без изменений', result: 'От рекламы отказались.'),
    ],
  ));

  // Оптовый заказ: нужны свободные наличные на закупку.
  final bulkBase = g.expectedMonthlyOf(goodsKinds, withBoost: false);
  final bulkCost = bulkBase * 0.5;
  final bulkPay = bulkBase * 1.25;
  deck.add(GameEvent(
    id: 'g_biz_bulk_order',
    weight: _w('g_biz_bulk_order'),
    title: 'Крупный оптовый заказ',
    text: 'Оптовый клиент готов выкупить большую партию, но материалы и закупку нужно оплатить сразу — ${fmtUsd(bulkCost)} наличными (0.5 месячной прибыли направлений). '
        'Оплата от клиента — ${fmtUsd(bulkPay)} после налогов (разовый доход). Без свободных наличных заказ уйдёт конкуренту.',
    tone: EventTone.choice,
    available: (g) => g.businessesOf(goodsKinds).isNotEmpty,
    requires: 'Есть интернет-магазин, фудтрак или кофейня',
    concept: 'Оборотный капитал и оптовые заказы',
    choices: [
      if (g.cash + 1e-6 >= bulkCost)
        EventChoice('Взять заказ: закупка ${fmtUsd(bulkCost)}', (g) {
          g.payFromCash(bulkCost, reason: 'закупка под оптовый заказ');
          g.creditOneOff(bulkPay, kind: 'business', reason: 'оптовый заказ');
          g.goodDecisions++;
        }, hint: 'Оплата материалов ${fmtUsd(bulkCost)} наличными · разовый доход ${fmtUsd(bulkPay)} после налогов (≈ +${fmtUsd(bulkPay - bulkCost)} к наличным)', result: 'Оптовый заказ выполнен: закупка окупилась разовым доходом после налогов.'),
      EventChoice('Отказаться от заказа', (g) {}, hint: 'Без затрат · клиент уйдёт к конкуренту', result: 'От оптового заказа отказались.'),
    ],
  ));

  // Сезонный спад у фудтрака и кофейни.
  final seasonBase = g.expectedMonthlyOf(seasonalKinds, withBoost: false);
  final seasonPromo = seasonBase * 0.25;
  deck.add(GameEvent(
    id: 'g_biz_season',
    weight: _w('g_biz_season'),
    title: 'Мёртвый сезон',
    text: 'Сезонный спад: поток гостей у фудтрака и кофейни упал. Если переждать, прибыль снизится на 25% на 2 мес (≈ −${fmtUsd(seasonBase * 0.25)}/мес от ${fmtUsd(seasonBase)}/мес). '
        'Можно провести акцию «горячее предложение» за ${fmtUsd(seasonPromo)} наличными — тогда спад мягче: −10% на 1 мес.',
    tone: EventTone.negative,
    available: (g) => g.businessesOf(seasonalKinds).isNotEmpty,
    requires: 'Есть фудтрак / киоск или кофейня',
    concept: 'Сезонность и загрузка бизнеса',
    choices: [
      if (g.cash + 1e-6 >= seasonPromo)
        EventChoice('Провести акцию (${fmtUsd(seasonPromo)})', (g) {
          g.payFromCash(seasonPromo, reason: 'акция в мёртвый сезон');
          g.boostBusinesses(seasonalKinds, -0.1, 1);
          g.goodDecisions++;
        }, hint: 'Стоимость ${fmtUsd(seasonPromo)} наличными · спад мягче: −10% на 1 мес · стресс без изменений', result: 'Акция поддержала спрос: −10% к прибыли на 1 месяц.'),
      EventChoice('Переждать спад', (g) {
        g.boostBusinesses(seasonalKinds, -0.25, 2);
        g.addStress(3, reason: 'сезонный спад');
      }, hint: 'Прибыль фудтрака и кофейни −25% на 2 мес · стресс +3', result: 'Сезонный спад переждали: −25% к прибыли на 2 месяца.'),
    ],
  ));

  // Задержка поставщика у интернет-магазина и сервиса ремонта.
  final supplyBase = g.expectedMonthlyOf(supplyKinds, withBoost: false);
  final supplyExtra = supplyBase * 0.4;
  deck.add(GameEvent(
    id: 'g_biz_supplier_delay',
    weight: _w('g_biz_supplier_delay'),
    title: 'Задержка поставщика',
    text: 'Поставщик задержал партию товара и запчастей: без них продажи и заказы встанут. Можно ждать — прибыль направления (${fmtUsd(supplyBase)}/мес) упадёт на 50% на 1 мес, '
        'или срочно закупить у другого поставщика за ${fmtUsd(supplyExtra)} наличными — простоя не будет.',
    tone: EventTone.negative,
    available: (g) => g.businessesOf(supplyKinds).isNotEmpty,
    requires: 'Есть интернет-магазин или сервис ремонта',
    concept: 'Перебои в поставках и запас прочности',
    choices: [
      if (g.cash + 1e-6 >= supplyExtra)
        EventChoice('Срочно закупить у другого (${fmtUsd(supplyExtra)})', (g) {
          g.payFromCash(supplyExtra, reason: 'срочная закупка у другого поставщика');
          g.goodDecisions++;
        }, hint: 'Стоимость ${fmtUsd(supplyExtra)} наличными · простоя нет · выгода против ожидания ${fmtUsd(supplyBase * 0.5 - supplyExtra)}', result: 'Закупка у другого поставщика: простой предотвращён.'),
      EventChoice('Подождать поставку', (g) {
        g.boostBusinesses(supplyKinds, -0.5, 1);
        g.addStress(3, reason: 'простой бизнеса');
      }, hint: 'Прибыль интернет-магазина и сервиса ремонта −50% на 1 мес · стресс +3', result: 'Ждём поставку: −50% к прибыли направления на месяц.'),
    ],
  ));

  // Проверка бизнеса: Дисциплина ≥ 4.5 спасает от штрафа.
  final inspectionBase = g.expectedMonthlyOf(BusinessKind.values.toSet(), withBoost: false);
  final fine = inspectionBase * 0.3;
  final disc = g.skills[Skill.discipline]!;
  deck.add(GameEvent(
    id: 'g_biz_inspection',
    weight: _w('g_biz_inspection'),
    title: 'Проверка бизнеса',
    text: 'Плановая проверка: инспектор нашёл недочёты в документах. Дисциплина ${disc.toStringAsFixed(1)} из 10: при ≥ 4.5 получится исправить всё на месте и без штрафа, '
        'иначе — штраф ${fmtUsd(fine)} (0.3 месячной прибыли бизнесов) с оплатой наличными, с продажей активов или в рассрочку (+15%).',
    tone: EventTone.negative,
    available: (g) => g.businesses.isNotEmpty,
    requires: 'Есть бизнес',
    concept: 'Дисциплина, порядок в документах и проверки',
    choices: disc >= 4.5
        ? [
            EventChoice('Навести порядок (Дисциплина ≥ 4.5)', (g) {
              g.skills[Skill.discipline] = math.min(10, g.skills[Skill.discipline]! + 0.1);
              g.goodDecisions++;
            }, hint: 'Штрафа нет · Дисциплина +0.1', result: 'Документы в порядке: проверка прошла без штрафа.'),
          ]
        : _billChoices(
            g,
            payLabel: 'Оплатить штраф',
            amount: fine,
            reason: 'штраф по проверке бизнеса',
            onPaid: (g2) => g2.addStress(2, reason: 'штраф инспекции'),
          ),
  ));

  // Поломка оборудования: платный сервис или бесплатный «знакомый» с риском 40%.
  final equipValue = g.businessesOf(equipmentKinds).fold(0.0, (a, b) => a + b.value);
  final equipRepairGross = equipValue * 0.03;
  final equipRepair = g.repairBill(equipRepairGross);
  final equipDisc = g.repairDiscountPct > 0.001
      ? ' Скидка поставщика −${(g.repairDiscountPct * 100).round()}%: к оплате ${fmtUsd(equipRepair)} вместо ${fmtUsd(equipRepairGross)}.'
      : '';
  deck.add(GameEvent(
    id: 'g_biz_equipment',
    weight: _w('g_biz_equipment'),
    title: 'Поломка оборудования',
    text: 'В оборудовании бизнеса (вендинг, сервис ремонта, кофейня, фудтрак) случилась поломка: ремонт в сервисе — ${fmtUsd(equipRepair)} (3% стоимости оборудования).$equipDisc '
        'Можно оплатить ремонт (наличные / продажа активов / рассрочка +15%) или попросить знакомого мастера починить бесплатно — но есть риск 40%, что ремонт не поможет '
        'и прибыль направления просядет на 40% на 1 мес.',
    tone: EventTone.negative,
    available: (g) => g.businessesOf(equipmentKinds).isNotEmpty,
    requires: 'Есть вендинг, сервис ремонта, кофейня или фудтрак',
    concept: 'Износ оборудования и цена дешёвого ремонта',
    choices: [
      ..._billChoices(
        g,
        payLabel: 'Оплатить ремонт',
        amount: equipRepair,
        reason: 'ремонт оборудования бизнеса',
        beforePay: (g2) => g2.consumeRepairDiscount(),
        onPaid: (g2) => g2.addStress(3, reason: 'поломка оборудования'),
      ),
      EventChoice('Починить у знакомого бесплатно', (g) {
        if (g.rng.nextDouble() >= 0.4) {
          g.goodDecisions++;
          g.log.add(GameLogEntry(g.month, 'Знакомый починил оборудование бесплатно — обошлось без простоя.', 'event'));
        } else {
          g.boostBusinesses(equipmentKinds, -0.4, 1);
          g.addStress(4, reason: 'неудачный бесплатный ремонт');
          g.badDecisions++;
          g.log.add(GameLogEntry(g.month, 'Бесплатный ремонт не помог: оборудование простаивает, прибыль −40% на 1 мес.', 'event'));
        }
      }, hint: 'Бесплатно · 60% — повезло, 40% — прибыль оборудования −40% на 1 мес и стресс +4', result: 'Итог бесплатного ремонта (риск 40%: −40% к прибыли оборудования на месяц).'),
    ],
  ));

  // --- Финансовая пирамида: обещание сверхдоходности; навык помогает распознать до вложения ---
  final pyramidSum = g.monthlyIncome * Balance.pyramidInvestIncomeShare;
  final canInvest = pyramidSum > 0.01 && g.cash + 1e-6 >= pyramidSum;
  final pyrThreshold = Balance.pyramidRecognizeLiteracy;
  final pyrChance = (g.skillChance(Skill.literacy, pyrThreshold) * 100).round();
  final pyrLoss = g.mitigatedLoss(pyramidSum, Skill.literacy, pyrThreshold);
  deck.add(GameEvent(
    id: 'g_pyramid',
    weight: _w('g_pyramid'),
    title: '«Гарантированные 30% в месяц»',
    text: 'Знакомый предлагает вложить ${fmtUsd(pyramidSum)} в «проверенную» схему с доходностью 30% в месяц. '
        'Проверка Финграмотности против порога ${pyrThreshold.toStringAsFixed(1)} (сейчас ${g.skills[Skill.literacy]!.toStringAsFixed(1)}, шанс распознать $pyrChance%): '
        'при успехе вы распознаете пирамиду до вложения и сохраните деньги, при неудаче потеряете ${fmtUsd(pyrLoss)} наличными'
        '${pyrLoss < pyramidSum - 0.01 ? ' (навык смягчает ущерб на ${((1 - pyrLoss / pyramidSum) * 100).round()}%)' : ''}.',
    tone: EventTone.choice,
    concept: 'Финансовые пирамиды и обещания сверхдоходности',
    choices: [
      if (canInvest)
        EventChoice('Вложить ${fmtUsd(pyramidSum)}', (g) {
          final ok = g.rollSkill(Skill.literacy, pyrThreshold);
          if (ok) {
            g.logSkillCheck(Skill.literacy, pyrThreshold, true, 'пирамида распознана до вложения, деньги сохранены; Финграмотность +0.2');
            g.skills[Skill.literacy] = math.min(10, g.skills[Skill.literacy]! + 0.2);
            g.goodDecisions++;
          } else {
            final loss = g.mitigatedLoss(pyramidSum, Skill.literacy, pyrThreshold);
            g.logSkillCheck(Skill.literacy, pyrThreshold, false, 'вложено в пирамиду и потеряно ${fmtUsd(loss)} наличными, стресс +8');
            g.payFromCash(loss, reason: 'финансовая пирамида');
            g.addStress(8, reason: 'потеря на пирамиде');
            g.badDecisions++;
          }
        }, hint: 'Шанс распознать $pyrChance% (Финграмотность против порога ${pyrThreshold.toStringAsFixed(1)}) · успех: деньги остаются, Финграмотность +0.2 · неудача: потеря ${fmtUsd(pyrLoss)} наличными, стресс +8', result: 'Проверка «гарантированной» схемы (Финграмотность).'),
      EventChoice('Отказаться от сомнительной схемы', (g) {}, hint: 'Без риска · без изменений', result: 'Прошли мимо сомнительной схемы.'),
    ],
  ));

  // Взять кредит сейчас или отказаться (v0.9, §4C): встроенный расчёт банка
  // (evaluateLoan); Дисциплина ≥ 3 снижает риск просрочки (стресс +3 вместо +6),
  // Финграмотность ≥ 4.5 открывает сравнение полной переплаты.
  final creditOfferAmount = g.monthlyIncome * Balance.cardCreditOfferIncomeShare;
  final creditOffer = g.evaluateLoan(creditOfferAmount, termMonths: Balance.loanDefaultTermMonths);
  final creditDisc = g.skills[Skill.discipline]!;
  final creditLit = g.skills[Skill.literacy]!;
  final creditShowFull = creditLit >= Balance.cardCreditOfferLiteracy;
  final creditStress = Balance.cardCreditOfferStress;
  if (g.bankAvailable && g.bankLoan <= 0.01 && g.monthlyIncome > 1 &&
      g.cash + 1e-6 < creditOfferAmount && creditOffer.approved) {
    deck.add(GameEvent(
      id: 'g_credit_offer',
      weight: _w('g_credit_offer'),
      title: 'Взять кредит сейчас или отказаться',
      text: 'Банк предлагает кредит ${fmtUsd(creditOfferAmount)} (${(Balance.cardCreditOfferIncomeShare * 100).round()}% месячного дохода) на ${creditOffer.termMonths} мес. '
          'Встроенный расчёт: ставка ${creditOffer.rate.toStringAsFixed(1)}%, платёж ${fmtUsd(creditOffer.monthlyPayment)}/мес, '
          'DTI ${(creditOffer.dtiAfter * 100).round()}% из ${(creditOffer.maxDti * 100).round()}%, платежи по долгам ${(creditOffer.debtServiceAfter * 100).round()}% из ${(creditOffer.maxDebtService * 100).round()}% дохода. '
          '${creditShowFull ? 'Полная выплата ${fmtUsd(creditOffer.totalPaid)}, переплата ${fmtUsd(creditOffer.overpayment)} (${(creditOffer.overpayment / math.max(1.0, creditOfferAmount) * 100).round()}% суммы).' : 'Финграмотность ≥ ${Balance.cardCreditOfferLiteracy.toStringAsFixed(1)} (сейчас ${creditLit.toStringAsFixed(1)}) покажет полную переплату.'} '
          'Дисциплина ${creditDisc.toStringAsFixed(1)}: при ≥ ${Balance.cardCreditOfferDisciplineRisk.round()} риск просрочки низкий (план платежей), иначе выше.',
      tone: EventTone.choice,
      available: (g) =>
          g.bankAvailable &&
          g.bankLoan <= 0.01 &&
          g.monthlyIncome > 1 &&
          g.cash + 1e-6 < g.monthlyIncome * Balance.cardCreditOfferIncomeShare &&
          g.evaluateLoan(g.monthlyIncome * Balance.cardCreditOfferIncomeShare, termMonths: Balance.loanDefaultTermMonths).approved,
      requires: 'Доступен банковский кредит · действующего кредита нет · наличных меньше суммы кредита',
      concept: 'Кредит: полная стоимость и дисциплина платежей',
      choices: [
        EventChoice('Взять кредит ${fmtUsd(creditOfferAmount)}', (g) {
          final amount = g.monthlyIncome * Balance.cardCreditOfferIncomeShare;
          final o = g.takeEventLoan(amount, termMonths: Balance.loanDefaultTermMonths);
          if (o != null) {
            final lowRisk = g.skills[Skill.discipline]! >= Balance.cardCreditOfferDisciplineRisk;
            if (lowRisk) {
              g.addStress(Balance.cardCreditOfferStress, reason: 'кредит по плану');
              g.goodDecisions++;
            } else {
              g.addStress(Balance.cardCreditOfferStress * 2, reason: 'кредит без плана платежей');
              g.badDecisions++;
            }
          }
        }, hint: 'Встроенный расчёт: платёж ${fmtUsd(creditOffer.monthlyPayment)}/мес × ${creditOffer.termMonths} мес = ${fmtUsd(creditOffer.totalPaid)}${creditShowFull ? ', переплата ${fmtUsd(creditOffer.overpayment)}' : ' (Финграмотность ≥ ${Balance.cardCreditOfferLiteracy.toStringAsFixed(1)} откроет переплату)'} · Дисциплина ≥ ${Balance.cardCreditOfferDisciplineRisk.round()}: стресс +${creditStress.round()} · иначе стресс +${(creditStress * 2).round()} и риск просрочки выше · без траты действия', result: 'Кредит взят: платёж включён в обязательные расходы.'),
        EventChoice('Отказаться от кредита', (g) {}, hint: 'Без долга · без изменений', result: 'От кредита отказались.'),
      ],
    ));
  }

  // ---------- v1.0: новые общие события ----------

  // Ключевая ставка выросла: вклад доходнее, новые кредиты дороже (v1.0)
  if (g.deposit > 1) {
    deck.add(GameEvent(
      id: 'g_rate_hike',
      weight: _w('g_rate_hike'),
      title: 'Ключевая ставка выросла',
      text: 'ЦБ поднял ставку: доход по вкладу (${fmtUsd(g.deposit)}) вырастет на +1.5 п.п. навсегда (не выше +${Balance.depositBonusCapPct.toStringAsFixed(1)} п.п. к базовой), '
          'а новые кредиты станут дороже. Может, стоит переложить часть наличных (${fmtUsd(g.cash)}) на вклад?',
      tone: EventTone.positive,
      available: (g) => g.deposit > 1 || g.cash > 1,
      requires: 'Есть вклад или свободные наличные',
      concept: 'Ключевая ставка: доход вклада и цена кредита',
      choices: [
        EventChoice('Перевести 20% наличных на вклад', (g) {
          final part = g.cash * 0.2;
          if (part > 0.01) {
            g.payFromCash(part, reason: 'вклад под новую ставку');
            g.deposit += part;
          }
          g.depositBonus = math.min(Balance.depositBonusCapPct, g.depositBonus + 1.5);
          g.goodDecisions++;
        }, hint: '20% наличных → вклад · ставка вклада +1.5 п.п. навсегда', result: 'Часть наличных переложена на вклад, ставка выросла.'),
        EventChoice('Только зафиксировать ставку', (g) {
          g.depositBonus = math.min(Balance.depositBonusCapPct, g.depositBonus + 1.5);
        }, hint: 'Без переводов · ставка вклада +1.5 п.п. навсегда', result: 'Ставка по вкладу выросла.'),
        EventChoice('Ничего не менять', (g) {}, hint: 'Без изменений', result: 'Ставку не использовали.'),
      ],
    ));
  }

  // Обвал рынка: −15% стоимости акций, скидка на покупку (v1.0)
  if (g.stocks > 1) {
    deck.add(GameEvent(
      id: 'g_market_crash',
      weight: _w('g_market_crash'),
      title: 'Обвал рынка',
      text: 'Индекс за квартал потерял 15%: портфель ${fmtUsd(g.stocks)} → ${fmtUsd(g.stocks * 0.85)}. Наличные не списываются. '
          'Такие обвалы — и окно для входа: покупать дешевле, если есть чем.',
      tone: EventTone.negative,
      available: (g) => g.stocks > 1,
      requires: 'Есть акции',
      concept: 'Рыночные циклы и усреднение входа',
      choices: [
        EventChoice('Переждать обвал', (g) {
          g.stocks *= 0.85;
          g.addStress(6, reason: 'обвал рынка');
        }, hint: 'Портфель −15% (${fmtUsd(g.stocks * 0.85)}) · стресс +6', result: 'Обвал переждали: портфель −15%.'),
        EventChoice('Докупить на 20% наличных', (g) {
          final add = g.cash * 0.2;
          g.stocks *= 0.85;
          if (add > 0.01) {
            g.payFromCash(add, reason: 'покупка акций на обвале');
            g.stocks += add;
            g.goodDecisions++;
          }
          g.addStress(4, reason: 'обвал рынка');
        }, hint: 'Портфель −15%, затем +20% наличных в акции по низкой цене · стресс +4', result: 'Докупили акции на обвале.'),
      ],
    ));
  }

  // Пузырь на рынке жилья (v1.0)
  if (g.ownsHome || g.rentalValue > 1) {
    deck.add(GameEvent(
      id: 'g_housing_bubble',
      weight: _w('g_housing_bubble'),
      title: 'Пузырь на рынке жилья',
      text: 'Цены на жильё растут: ваша недвижимость дорожает на 10%. Арендаторам это не помогает — а арендодателям даёт шанс зафиксировать прибыль.',
      tone: EventTone.positive,
      available: (g) => g.ownsHome || g.rentalValue > 1,
      requires: 'Есть своё или арендное жильё',
      concept: 'Стоимость активов и пузыри',
      choices: [
        EventChoice('Дождаться пика', (g) {
          if (g.ownsHome) g.homeValue *= 1.1;
          if (g.rentalValue > 1) g.rentalValue *= 1.12;
          g.goodDecisions++;
        }, hint: 'Своё жильё +10% · арендная недвижимость +12% (стоимость, не рента)', result: 'Жильё подорожало.'),
      ],
    ));
  }

  // Дивидендная отсечка / снижение выплат (v1.0)
  if (g.stocks > 1) {
    final cut = g.stocks * Balance.cardDividendEventShare;
    deck.add(GameEvent(
      id: 'g_dividend_cut',
      weight: _w('g_dividend_cut'),
      title: 'Дивиденды урезали',
      text: 'Совет директоров снизил выплаты: вместо обычных ${fmtUsd(cut)} по портфелю пришли только ${fmtUsd(cut * 0.5)}. '
          'При Финграмотности ≥ ${Balance.cardDividendReinvestLiteracy.round()} вы понимаете: это риск концентрации, а не повод продавать.',
      tone: EventTone.negative,
      available: (g) => g.stocks > 1,
      requires: 'Есть акции',
      concept: 'Дивидендный риск и диверсификация',
      choices: [
        EventChoice('Получить урезанные дивиденды (${fmtUsd(cut * 0.5)})', (g) {
          g.creditOneOff(cut * 0.5, kind: 'dividends', reason: 'дивиденды (урезаны)');
        }, hint: 'Разовый доход ${fmtUsd(cut * 0.5)} после налогов', result: 'Дивиденды получены в половинном размере.'),
        EventChoice('Продать 20% портфеля', (g) {
          final part = g.stocks * 0.2;
          g.stocks -= part;
          g.cash += part * (1 - Balance.saleSpreadStocksPct / 100);
          g.badDecisions++;
        }, hint: 'На счёт ${fmtUsd(g.stocks * 0.2 * (1 - Balance.saleSpreadStocksPct / 100))} со спредом ${Balance.saleSpreadStocksPct.round()}% · портфель −20%', result: 'Часть портфеля продана.'),
      ],
    ));
  }

  // Изымают часть вклада (только страны с контролем капитала) (v1.0)
  if (c.capitalControls && g.deposit > 1) {
    deck.add(GameEvent(
      id: 'g_expropriation',
      weight: _w('g_expropriation'),
      title: 'Проверка вкладов',
      text: 'Власти проверяют крупные вклады. Связи (${g.skills[Skill.network]!.toStringAsFixed(1)}) могут помочь, '
          'а золото и валюта (${fmtUsd(g.gold)}) вне досягаемости. Иначе с вклада спишут 15%.',
      tone: EventTone.negative,
      available: (g) => g.c.capitalControls && g.deposit > 1,
      requires: 'Контроль капитала в стране · есть вклад',
      concept: 'Страновой риск и защита активов',
      choices: [
        EventChoice('Договориться через связи (Связи ≥ 4.5)', (g) {
          if (g.skills[Skill.network]! >= 4.5) {
            g.skills[Skill.network] = math.max(0, g.skills[Skill.network]! - 0.2);
            g.goodDecisions++;
          } else {
            g.deposit *= 0.85;
            g.addStress(6, reason: 'проверка вкладов');
          }
        }, hint: 'Успех: вклад цел, Связи −0.2 · провал: вклад −15%, стресс +6', result: 'Итог проверки вклада (проверка Связей).'),
        EventChoice('Принять списание', (g) {
          g.deposit *= 0.85;
          g.addStress(4, reason: 'проверка вкладов');
        }, hint: 'Вклад −15% · стресс +4', result: 'С вклада списано 15%.'),
      ],
    ));
  }

  // Уход ключевого сотрудника (v1.0)
  if (g.businesses.isNotEmpty) {
    final base = g.businessMonthlyIncome;
    deck.add(GameEvent(
      id: 'g_key_employee',
      weight: _w('g_key_employee'),
      title: 'Ушёл ключевой сотрудник',
      text: 'Сотрудник, который тянул продажи, уволился. Без него прибыль бизнеса просядет на 30% на 2 мес (≈ −${fmtUsd(base * 0.3)}/мес). '
          'Можно удержать премией ${fmtUsd(g.monthlyExpenses * 0.4)} наличными или повысить Карьеру-навык команды.',
      tone: EventTone.negative,
      available: (g) => g.businesses.isNotEmpty,
      requires: 'Есть бизнес',
      concept: 'Ключевые люди и устойчивость бизнеса',
      choices: [
        if (g.cash + 1e-6 >= g.monthlyExpenses * 0.4)
          EventChoice('Удержать премией (${fmtUsd(g.monthlyExpenses * 0.4)})', (g) {
            g.payFromCash(g.monthlyExpenses * 0.4, reason: 'премия ключевому сотруднику');
            g.goodDecisions++;
          }, hint: 'Стоимость ${fmtUsd(g.monthlyExpenses * 0.4)} наличными · простоя нет', result: 'Сотрудник остался за премию.'),
        EventChoice('Отпустить', (g) {
          g.boostBusinesses(BusinessKind.values.toSet(), -0.3, 2);
          g.addStress(4, reason: 'уход сотрудника');
        }, hint: 'Прибыль бизнеса −30% на 2 мес · стресс +4', result: 'Прибыль бизнеса просела на два месяца.'),
      ],
    ));
  }

  // Суд / иск (v1.0)
  if (g.businesses.isNotEmpty) {
    final claim = g.businessMonthlyIncome * 0.8;
    deck.add(GameEvent(
      id: 'g_lawsuit',
      weight: _w('g_lawsuit'),
      title: 'Иск к бизнесу',
      text: 'Клиент подал иск на ${fmtUsd(claim)} (0.8 месячной прибыли). Дисциплина ${g.skills[Skill.discipline]!.toStringAsFixed(1)}: '
          'при ≥ 5.0 удастся урегулировать за 30% суммы, иначе платите полностью.',
      tone: EventTone.negative,
      available: (g) => g.businesses.isNotEmpty,
      requires: 'Есть бизнес',
      concept: 'Юридические риски и дисциплина',
      choices: [
        EventChoice('Урегулировать (Дисциплина ≥ 5.0)', (g) {
          final amount = g.skills[Skill.discipline]! >= 5.0 ? claim * 0.3 : claim;
          if (g.cash + 1e-6 >= amount) {
            g.payFromCash(amount, reason: 'урегулирование иска');
          } else {
            g.consumerDebt += amount * 1.15;
            g.badDecisions++;
          }
        }, hint: 'Успех: платёж 30% суммы · провал: 100% (наличные или рассрочка +15%)', result: 'Иск урегулирован.'),
        EventChoice('Судиться', (g) {
          g.addStress(10, reason: 'суд');
          g.boostBusinesses(BusinessKind.values.toSet(), -0.15, 3);
        }, hint: 'Прибыль −15% на 3 мес · стресс +10 · штраф может отменить', result: 'Судебная тяжба отняла силы.'),
      ],
    ));
  }

  // Наследство (v1.0)
  deck.add(GameEvent(
    id: 'g_inheritance',
    weight: _w('g_inheritance'),
    title: 'Наследство',
    text: 'Дальний родственник оставил вам ${fmtUsd(g.monthlyIncome * 0.8)}. Деньги приходят после налогов.',
    tone: EventTone.positive,
    requires: 'Общее событие',
    concept: 'Неожиданные поступления и их планирование',
    choices: [
      EventChoice('Принять (${fmtUsd(g.monthlyIncome * 0.8)})', (g) {
        g.creditOneOff(g.monthlyIncome * 0.8, kind: 'other', reason: 'наследство');
      }, hint: 'Разовый доход ${fmtUsd(g.monthlyIncome * 0.8)} после налогов', result: 'Наследство получено.'),
      EventChoice('Сразу положить на вклад', (g) {
        g.creditOneOff(g.monthlyIncome * 0.8, kind: 'other', reason: 'наследство');
        g.deposit += g.monthlyIncome * 0.8;
        g.cash = math.max(0, g.cash - g.monthlyIncome * 0.8);
        g.goodDecisions++;
      }, hint: 'Перевод сразу на вклад · деньги работают', result: 'Наследство сразу на вкладе.'),
    ],
  ));

  // Налоговый вычет (v1.0)
  deck.add(GameEvent(
    id: 'g_tax_refund',
    weight: _w('g_tax_refund'),
    title: 'Налоговый вычет',
    text: 'Выяснилось, что вы переплатили налог: возврат ${fmtUsd(g.monthlyExpenses * 0.3)} '
        '(${(0.3 * 100).round()}% месячных расходов). Финграмотность ≥ 4.0 ускоряет возврат: +20%.',
    tone: EventTone.positive,
    concept: 'Налоги и налоговые вычеты',
    choices: [
      EventChoice('Оформить возврат', (g) {
        final extra = g.skills[Skill.literacy]! >= 4.0 ? 1.2 : 1.0;
        g.creditOneOff(g.monthlyExpenses * 0.3 * extra, kind: 'other', reason: 'налоговый вычет');
        if (g.skills[Skill.literacy]! >= 4.0) g.goodDecisions++;
      }, hint: 'Разовый доход после налогов · Финграмотность ≥ 4.0 → +20%', result: 'Налоговый вычет оформлен.'),
    ],
  ));

  // Свадьба (v1.0)
  deck.add(GameEvent(
    id: 'g_wedding',
    weight: _w('g_wedding'),
    title: 'Свадьба',
    text: 'Свадьба! Большая — ${fmtUsd(g.monthlyExpenses * 1.5)} наличными, скромная — ${fmtUsd(g.monthlyExpenses * 0.5)}. '
        'Можно и расписаться без торжества.',
    tone: EventTone.choice,
    concept: 'Крупные разовые траты и бюджет',
    choices: [
      if (g.cash + 1e-6 >= g.monthlyExpenses * 1.5)
        EventChoice('Большая свадьба (${fmtUsd(g.monthlyExpenses * 1.5)})', (g) {
          g.payFromCash(g.monthlyExpenses * 1.5, reason: 'свадьба');
          g.addStress(-12, reason: 'свадьба');
          g.skills[Skill.charisma] = math.min(10, g.skills[Skill.charisma]! + 0.2);
        }, hint: 'Только наличные · стресс −12 · Харизма +0.2', result: 'Большая свадьба сыграна.'),
      if (g.cash + 1e-6 >= g.monthlyExpenses * 0.5)
        EventChoice('Скромная свадьба (${fmtUsd(g.monthlyExpenses * 0.5)})', (g) {
          g.payFromCash(g.monthlyExpenses * 0.5, reason: 'свадьба');
          g.addStress(-6, reason: 'свадьба');
          g.skills[Skill.discipline] = math.min(10, g.skills[Skill.discipline]! + 0.1);
        }, hint: 'Только наличные · стресс −6 · Дисциплина +0.1', result: 'Скромная свадьба.'),
      EventChoice('Расписаться без торжества', (g) { g.addStress(-2, reason: 'свадьба'); }, hint: 'Бесплатно · стресс −2', result: 'Расписались тихо.'),
    ],
  ));

  // Пересмотр ставки по ипотеке (v1.0): рефинансировать за комиссию или принять +1.5 п.п.
  if (g.mortgageDebt > 1) {
    final fee = g.mortgageDebt * Balance.dealsRefinanceFeeShare;
    final extraMonthly = g.mortgageDebt * 1.5 / 100 / 12;
    deck.add(GameEvent(
      id: 'g_mortgage_reset',
      weight: _w('g_mortgage_reset'),
      title: 'Пересмотр ставки по ипотеке',
      text: 'Банк пересматривает ставку: ипотека ${fmtUsd(g.mortgageDebt)} подорожает на +1.5 п.п. (платёж +${fmtUsd(extraMonthly)}/мес). '
          'Можно рефинансировать: комиссия ${(Balance.dealsRefinanceFeeShare * 100).round()}% от долга — ${fmtUsd(fee)}${g.cash + 1e-6 >= fee ? ' наличными' : ' (наличных не хватает — сумма ляжет на ипотеку)'}.',
      tone: EventTone.negative,
      available: (g) => g.mortgageDebt > 1,
      requires: 'Есть ипотека',
      concept: 'Ипотека: пересмотр ставки и рефинансирование',
      choices: [
        EventChoice('Рефинансировать (комиссия ${fmtUsd(fee)})', (g) {
          final f = g.mortgageDebt * Balance.dealsRefinanceFeeShare;
          if (g.cash + 1e-6 >= f) {
            g.payFromCash(f, reason: 'рефинансирование ипотеки');
          } else {
            g.mortgageDebt += f;
          }
          g.goodDecisions++;
        }, hint: 'Комиссия ${(Balance.dealsRefinanceFeeShare * 100).round()}% от долга (${fmtUsd(fee)}) · ставка не меняется', result: 'Ипотека рефинансирована: ставка прежняя.'),
        EventChoice('Смириться: ставка +1.5 п.п.', (g) {
          g.mortgageRateDelta += 1.5;
          g.addStress(3, reason: 'пересмотр ставки по ипотеке');
        }, hint: 'Ставка ипотеки +1.5 п.п. навсегда · платёж +${fmtUsd(extraMonthly)}/мес · стресс +3', result: 'Ставка по ипотеке выросла на 1.5 п.п.'),
      ],
    ));
  }

  // Продаётся готовый бизнес со скидкой 25% (v1.0)
  if (g.businessAvailable) {
    final kind = BusinessKind.values[(g.month + g.boardTurns + 2) % BusinessKind.values.length];
    final fullPrice = g.businessPriceOf(kind);
    final price = fullPrice * 0.75;
    final expProfit = price * g.businessBaseRatePct(kind) / 100;
    deck.add(GameEvent(
      id: 'g_buy_existing_biz',
      weight: _w('g_buy_existing_biz'),
      title: 'Продаётся готовый бизнес',
      text: 'Знакомый продаёт действующий бизнес «${kind.ruName}» со скидкой 25%: ${fmtUsd(price)} вместо ${fmtUsd(fullPrice)}. '
          'Ожидаемая прибыль ≈ ${fmtUsd(expProfit)}/мес (до личных налогов); сделка не тратит действие.',
      tone: EventTone.positive,
      available: (g) => g.businessAvailable && g.cash + 1e-6 >= price,
      requires: 'Бизнес доступен в стране · хватает наличных на цену со скидкой 25%',
      concept: 'Покупка готового бизнеса со скидкой',
      choices: [
        EventChoice('Купить «${kind.ruName}» за ${fmtUsd(price)}', (g) {
          if (g.buyBusinessAt(kind, price)) {
            g.log.add(GameLogEntry(g.month, 'Куплен готовый бизнес «${kind.ruName}» за ${fmtUsd(price)} (скидка 25%).', 'action'));
          }
        }, hint: 'Списание ${fmtUsd(price)} наличными · без траты действия · ожидаемая прибыль ≈ ${fmtUsd(expProfit)}/мес', result: 'Куплен готовый бизнес со скидкой.'),
        EventChoice('Отказаться', (g) {}, hint: 'Без изменений', result: 'От покупки бизнеса отказались.'),
      ],
    ));
  }

  // Франшиза: готовая точка дороже на 15%, но с бустом прибыли +20% на 12 мес (v1.0)
  if (g.businessAvailable && g.businesses.isNotEmpty) {
    final kind = BusinessKind.coffee;
    final price = g.businessPriceOf(kind) * Balance.dealsFranchisePriceMult;
    final expProfit = price * g.businessBaseRatePct(kind) / 100 * 1.2;
    deck.add(GameEvent(
      id: 'g_franchise_offer',
      weight: _w('g_franchise_offer'),
      title: 'Предложение франшизы',
      text: 'Вам предлагают открыть «${kind.ruName}» по франшизе: готовая точка стоит ${fmtUsd(price)} (цена ×${Balance.dealsFranchisePriceMult.toStringAsFixed(2)}), '
          'зато узнаваемость даёт +20% к прибыли на 12 мес (≈ ${fmtUsd(expProfit)}/мес). Сделка не тратит действие.',
      tone: EventTone.positive,
      available: (g) => g.businessAvailable && g.businesses.isNotEmpty && g.cash + 1e-6 >= price,
      requires: 'Уже есть бизнес · хватает наличных на франшизу (${fmtUsd(price)})',
      concept: 'Франшиза: цена входа и узнаваемость',
      choices: [
        EventChoice('Купить франшизу за ${fmtUsd(price)}', (g) {
          if (g.buyBusinessDeal(kind, price, boostPct: 0.2, boostMonths: 12)) {
            g.log.add(GameLogEntry(g.month, 'Куплена франшиза «${kind.ruName}» за ${fmtUsd(price)}: прибыль +20% на 12 мес.', 'action'));
          }
        }, hint: 'Списание ${fmtUsd(price)} наличными · буст прибыли +20% на 12 мес · без траты действия', result: 'Франшиза куплена.'),
        EventChoice('Отказаться', (g) {}, hint: 'Без изменений', result: 'От франшизы отказались.'),
      ],
    ));
  }

  // Венчурный раунд: инвестор даёт деньги за долю в бизнесе (v1.0)
  if (g.businesses.isNotEmpty) {
    final bi = g.bestBusinessIndex;
    if (bi >= 0) {
      final b = g.businesses[bi];
      final stake = Balance.dealsVentureStakeShare;
      if (b.investorStake + stake <= 1.0 + 1e-9) {
        final valuation = Balance.dealsVentureProfitMultiple * g.businessExpectedMonthly(b, withBoost: false);
        final proceeds = valuation * stake;
        deck.add(GameEvent(
          id: 'g_venture_round',
          weight: _w('g_venture_round'),
          title: 'Венчурный раунд',
          text: 'Фонд готов инвестировать в «${b.kind.ruName}»: оценка ${fmtUsd(valuation)} (${Balance.dealsVentureProfitMultiple.toStringAsFixed(0)}× месячной прибыли). '
              'За долю ${(stake * 100).round()}% вы получите ${fmtUsd(proceeds)} на счёт — но прибыль бизнеса навсегда уменьшится на ${(stake * 100).round()}%. '
              'Сейчас доля инвестора: ${(b.investorStake * 100).round()}%.',
          tone: EventTone.choice,
          available: (g) => g.businesses.isNotEmpty,
          requires: 'Есть бизнес',
          concept: 'Венчурные инвестиции: деньги сейчас в обмен на долю',
          choices: [
            EventChoice('Привлечь инвестиции (+${fmtUsd(proceeds)})', (g) {
              g.raiseVenture(index: bi, viaEvent: true);
            }, hint: '+${fmtUsd(proceeds)} на счёт · доля инвестора ${(stake * 100).round()}% (прибыль бизнеса −${(stake * 100).round()}% навсегда)', result: 'Венчурный раунд закрыт: деньги на счёте.'),
            EventChoice('Отказаться', (g) {}, hint: 'Бизнес полностью ваш · без изменений', result: 'От инвестиций отказались.'),
          ],
        ));
      }
    }
  }

  // IPO / продажа бизнеса по цене B-4 (v1.0)
  if (g.businesses.isNotEmpty) {
    final bi = g.bestBusinessIndex;
    if (bi >= 0) {
      final b = g.businesses[bi];
      final price = g.businessSalePriceOf(b);
      final gain = math.max(0.0, price - b.value * (1 - b.investorStake));
      final tax = gain * g.capitalGainsTaxRate;
      deck.add(GameEvent(
        id: 'g_ipo',
        weight: _w('g_ipo'),
        title: 'IPO: продать бизнес',
        text: 'Инвестбанк готов вывести «${b.kind.ruName}» на биржу / продать стратегу: оценка ${fmtUsd(price)} '
            '(не выше ${((Balance.dealsBusinessSaleMaxShare) * 100).round()}% вложения), налог на прирост ${fmtUsd(tax)}, на счёт ${fmtUsd(price - tax)}.',
        tone: EventTone.choice,
        available: (g) => g.businesses.isNotEmpty,
        requires: 'Есть бизнес',
        concept: 'Оценка бизнеса и выход из актива',
        choices: [
          EventChoice('Продать «${b.kind.ruName}» за ${fmtUsd(price - tax)}', (g) {
            g.sellBusiness(bi, viaEvent: true);
          }, hint: 'На счёт ${fmtUsd(price - tax)} (после налога ${fmtUsd(tax)}) · бизнес уходит из портфеля', result: 'Бизнес продан, деньги на счёте.'),
          EventChoice('Отказаться', (g) {}, hint: 'Бизнес остаётся в портфеле', result: 'От продажи отказались.'),
        ],
      ));
    }
  }

  // Флип недвижимости: купить с дисконтом и продать через 6 мес (v1.0)
  if (g.c.realEstate && g.flipValue <= 0.01) {
    final price = g.homePrice * Balance.dealsFlipDiscountShare;
    final sale = price * (1 + Balance.dealsFlipProfitPct / 100);
    deck.add(GameEvent(
      id: 'g_flip',
      weight: _w('g_flip'),
      title: 'Флип недвижимости',
      text: 'На торгах продаётся объект с дисконтом ${((1 - Balance.dealsFlipDiscountShare) * 100).round()}%: ${fmtUsd(price)} при рыночной цене ${fmtUsd(g.homePrice)}. '
          'Через ${Balance.dealsFlipHoldMonths} мес его можно продать за ${fmtUsd(sale)} (+${Balance.dealsFlipProfitPct.round()}%).',
      tone: EventTone.choice,
      available: (g) => g.c.realEstate && g.flipValue <= 0.01 && g.flipMonths <= 0 && g.cash + 1e-6 >= price,
      requires: 'Рынок недвижимости доступен · флип не активен · хватает наличных (${fmtUsd(price)})',
      concept: 'Флип недвижимости: дисконт и срок выхода',
      choices: [
        EventChoice('Взять флип за ${fmtUsd(price)}', (g) {
          if (g.startFlip(viaEvent: true)) {
            g.log.add(GameLogEntry(g.month, 'Флип взят: ${fmtUsd(price)} → продажа через ${Balance.dealsFlipHoldMonths} мес за ${fmtUsd(sale)}.', 'action'));
          }
        }, hint: 'Списание ${fmtUsd(price)} наличными · через ${Balance.dealsFlipHoldMonths} мес вернётся ${fmtUsd(sale)} на счёт · без траты действия', result: 'Флип оформлен: продажа через ${Balance.dealsFlipHoldMonths} мес.'),
        EventChoice('Отказаться', (g) {}, hint: 'Без изменений', result: 'От флипа отказались.'),
      ],
    ));
  }

  // ---------- НАЦИОНАЛЬНЫЕ ----------
  if (c.iso == 'USA') {
    if (g.expanded) {
      deck.add(_healthEvent(g,
          id: 'us_medical',
          title: 'Медицинская страховка не всё покрыла',
          lead: 'Счёт за лечение —',
          gross: g.baseExpenses * Balance.cardMedicalBillBaseShare,
          concept: 'Медицинские расходы и страховка'));
    } else {
      final cost = g.baseExpenses * Balance.cardMedicalBillBaseShare;
      deck.add(GameEvent(
        id: 'us_medical',
        weight: _w('us_medical'),
        title: 'Медицинская страховка не всё покрыла',
        text: 'Счёт за лечение — ${fmtUsd(cost)} (${(Balance.cardMedicalBillBaseShare * 100).round()}% базовых расходов; устойчивость смягчает стресс, но не сумму). В США медицина — главный источник долгов. '
            'Оплата — наличными, с продажей активов или в рассрочку (+20%).',
        tone: EventTone.negative,
        heavy: true,
        concept: 'Медицинские расходы и страховка',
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
      weight: _w('us_401k'),
      title: 'Взнос в 401(k)',
      text: 'Работодатель добавляет 10% к взносу на пенсионный счёт (вклад). Внести можно до ${fmtUsd(g.monthlyIncome * 0.5)} из наличных; сейчас доступно ${fmtUsd(us401)}.',
      tone: EventTone.choice,
      concept: 'Пенсионные накопления и со-взнос работодателя',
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
      weight: _w('jp_bonus'),
      title: 'Летний бонус',
      text: 'Компания выплатила сезонный бонус — ${fmtUsd(g.monthlyIncome * 0.6)} (после налогов).',
      tone: EventTone.positive,
      concept: 'Сезонные выплаты',
      choices: [EventChoice('Получить', (g) {
        g.creditOneOff(g.monthlyIncome * 0.6, kind: 'work', reason: 'летний бонус');
        g.skills[Skill.career] = math.min(10, g.skills[Skill.career]! + 0.1);
        g.addStress(-4, reason: 'бонус');
      }, hint: 'Разовый доход ${fmtUsd(g.monthlyIncome * 0.6)} после налогов · Карьера +0.1 · стресс −4', result: 'Бонус получен.')],
    ));
    deck.add(GameEvent(
      id: 'jp_overwork',
      weight: _w('jp_overwork'),
      title: 'Переработки',
      text: 'Просят остаться сверхурочно. Доплата — ${fmtUsd(g.monthlyIncome * 0.15)} после налогов.',
      tone: EventTone.choice,
      concept: 'Переработки и здоровье',
      choices: [
        EventChoice('Работать сверхурочно', (g) {
          g.creditOneOff(g.monthlyIncome * 0.15, kind: 'work', reason: 'сверхурочные');
          g.skills[Skill.resilience] = math.max(0, g.skills[Skill.resilience]! - 0.4);
          g.addStress(14, reason: 'переработки');
        }, hint: 'Разовый доход ${fmtUsd(g.monthlyIncome * 0.15)} после налогов · Устойчивость −0.4 · стресс +14', result: 'Переработка оплачена, но силы ушли.'),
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
      weight: _w('ch_insurance'),
      title: 'Медстраховка подорожала',
      text: 'Обязательная медстраховка в Швейцарии выросла в цене: постоянные расходы +3% навсегда.',
      tone: EventTone.negative,
      concept: 'Обязательные страховые взносы',
      choices: [EventChoice('Ок', (g) {
        g.baseExpenses *= 1.03;
      }, hint: 'Постоянные расходы +3% навсегда', result: 'Страховка +3% к постоянным расходам навсегда.')],
    ));
  }
  if (c.iso == 'CHN') {
    deck.add(GameEvent(
      id: 'cn_property',
      weight: _w('cn_property'),
      title: 'Рынок недвижимости остыл',
      text: 'Цены на жильё в Китае продолжают снижаться: своё жильё подешевеет на 8%, арендная — на 10%.',
      tone: EventTone.negative,
      available: (g) => g.ownsHome || g.rentalValue > 1,
      requires: 'Есть своё или арендное жильё',
      concept: 'Пузырь и падение цен на жильё',
      choices: [EventChoice('Принять', (g) {
        if (g.ownsHome) g.homeValue *= 0.92;
        if (g.rentalValue > 0) g.rentalValue *= 0.9;
        g.addStress(4, reason: 'рынок недвижимости');
      }, hint: 'Своё жильё −8% · арендная недвижимость −10% · стресс +4', result: 'Стоимость недвижимости снизилась.')],
    ));
    deck.add(GameEvent(
      id: 'cn_hukou',
      weight: _w('cn_hukou'),
      title: 'Прописка (хукоу)',
      text: 'Из-за отсутствия городской прописки услуги обходятся дороже. Связи (${g.skills[Skill.network]!.toStringAsFixed(1)}) могут помочь: '
          'при Связях ≥ 4.5 — доход +5% оклада, иначе постоянные расходы +4% навсегда и стресс +6.',
      tone: EventTone.negative,
      concept: 'Прописка и доступ к услугам',
      choices: [EventChoice('Решить вопрос', (g) {
        if (g.skills[Skill.network]! >= 4.5) {
          g.creditOneOff(g.monthlyIncome * 0.05, kind: 'other', reason: 'прописка: компенсация');
        } else {
          g.baseExpenses *= 1.04;
          g.addStress(6, reason: 'прописка');
        }
      }, hint: 'Проверка Связей ≥ 4.5: успех +5% оклада (разовый доход после налогов) · провал: расходы +4% навсегда, стресс +6', result: 'Вопрос с пропиской улажен.')],
    ));
  }
  if (c.iso == 'RUS') {
    deck.add(GameEvent(
      id: 'ru_fx',
      weight: _w('ru_fx'),
      title: 'Рубль ослаб',
      text: 'Курс рубля резко упал. Вклад в рублях (${fmtUsd(g.deposit)}) теряет стоимость, а валюта и золото дорожают.',
      tone: EventTone.negative,
      available: (g) => g.deposit > 1,
      requires: 'Есть вклад',
      concept: 'Девальвация и защита сбережений',
      choices: [
        EventChoice('Перевести 30% вклада в валюту', (g) {
          final part = g.deposit * 0.3;
          g.deposit -= part;
          g.gold += part;
          g.addStress(6, reason: 'девальвация');
          g.goodDecisions++;
        }, hint: '30% вклада → золото/валюта 1:1 по курсу (без бонуса); дальше золото защищено FX-индексом · стресс +6', result: 'Часть сбережений переведена в валюту.'),
        EventChoice('Оставить в рублях', (g) {
          g.deposit *= 0.9;
          g.addStress(6, reason: 'девальвация');
        }, hint: 'Вклад −10% · стресс +6', result: 'Рублёвые сбережения обесценились.'),
      ],
    ));
    deck.add(GameEvent(
      id: 'ru_rate',
      weight: _w('ru_rate'),
      title: 'Ключевая ставка выросла',
      text: 'Банки подняли ставки по вкладам: твои деньги на вкладе теперь работают лучше (+2 п.п. к ставке навсегда).',
      tone: EventTone.positive,
      concept: 'Ключевая ставка и доходность вклада',
      choices: [EventChoice('Отлично', (g) {
        g.depositBonus = math.min(Balance.depositBonusCapPct, g.depositBonus + 2);
        g.addStress(-3, reason: 'ставка выросла');
      }, hint: 'Ставка вклада +2 п.п. навсегда (не выше +${Balance.depositBonusCapPct.toStringAsFixed(1)} п.п. к базовой) · стресс −3', result: 'Ставка по вкладу выросла.')],
    ));
  }
  if (c.iso == 'TUR') {
    deck.add(GameEvent(
      id: 'tr_inflation',
      weight: _w('tr_inflation'),
      title: 'Инфляция 40%',
      text: 'Цены снова ускорились. Вклад в лире (${fmtUsd(g.deposit)}) обесценивается, золото и валюта — защита; импорт дорожает в любом случае.',
      tone: EventTone.negative,
      concept: 'Высокая инфляция',
      choices: [
        EventChoice('Перевести 40% вклада в золото/валюту', (g) {
          final part = g.deposit * 0.4;
          g.deposit -= part;
          g.gold += part;
          g.baseExpenses *= 1.02;
          g.addStress(8, reason: 'инфляция');
        }, hint: '40% вклада → золото/валюта 1:1 (без бонуса; защита FX-индексом) · расходы +2% навсегда · стресс +8', result: 'Сбережения частично защищены от инфляции.'),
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
      weight: _w('in_offer'),
      title: 'Оффер из IT-компании',
      text: 'Тебе предлагают новую работу. С финграмотностью ${g.skills[Skill.literacy]!.toStringAsFixed(1)} из 10 можно претендовать на лучшие условия: '
          'при Финграмотности ≥ 4.5 оклад +15%, иначе +8%.',
      tone: EventTone.positive,
      concept: 'Оффер и ценность навыков',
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
      weight: _w('in_scam'),
      title: 'Мошенник в UPI',
      text: 'Приходит запрос «подтвердите возврат» — на самом деле это списание. '
          'Можно проверить в банковском приложении (безопасно) или разобраться самому: при Финграмотности ≥ ${Balance.scamHardThreshold.toStringAsFixed(1)} обман раскроется, '
          'иначе спишется ${(Balance.scamLossShare * 100).round()}% наличных и вклада (акции и золото не трогаются).',
      tone: EventTone.choice,
      concept: 'Цифровое мошенничество (UPI)',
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
            g.loseToScam(Balance.scamLossShare, reason: 'мошенник в UPI');
            g.addStress(8, reason: 'мошенник в UPI');
            g.badDecisions++;
          }
        }, hint: 'Успех: Финграмотность +0.2 · провал: −${(Balance.scamLossShare * 100).round()}% наличных и вклада, стресс +8', result: 'Итог разбора запроса UPI (проверка Финграмотности).'),
        EventChoice('Отклонить запрос', (g) {
          g.skills[Skill.discipline] = math.min(10, g.skills[Skill.discipline]! + 0.1);
        }, hint: 'Безопасно · Дисциплина +0.1', result: 'Запрос отклонён.'),
      ],
    ));
  }
  if (c.iso == 'EGY') {
    deck.add(GameEvent(
      id: 'eg_subsidy',
      weight: _w('eg_subsidy'),
      title: 'Реформа субсидий',
      text: 'Правительство сокращает субсидии на топливо и хлеб — постоянные расходы растут.',
      tone: EventTone.negative,
      concept: 'Сокращение субсидий и расходы',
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
      weight: _w('eg_devalue'),
      title: 'Фунт девальвирован',
      text: 'Египетский фунт снова слабеет. Вклад в фунтах (${fmtUsd(g.deposit)}) тает, золото и валюта защищают сбережения.',
      tone: EventTone.negative,
      available: (g) => g.deposit > 1,
      requires: 'Есть вклад',
      concept: 'Девальвация валюты',
      choices: [
        EventChoice('Перевести 30% вклада в золото', (g) {
          final part = g.deposit * 0.3;
          g.deposit -= part;
          g.gold += part;
          g.addStress(6, reason: 'девальвация фунта');
          g.goodDecisions++;
        }, hint: '30% вклада → золото/валюта 1:1 (без бонуса; защита FX-индексом) · стресс +6', result: 'Часть вклада переведена в золото.'),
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
      weight: _w('ng_generator'),
      title: 'Генератор сломался',
      text: 'Без электричества бизнес и дом встают. Новый генератор стоит ${fmtUsd(costNew)} наличными, ремонт — ${fmtUsd(costRepair)} наличными. '
          'Если наличных не хватает на новый — можно взять его в рассрочку (+15%).',
      tone: EventTone.negative,
      concept: 'Инфраструктура и внеплановые расходы',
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
      weight: _w('ng_naira'),
      title: 'Найра упала',
      text: 'Курс найры снова рухнул. Вклад в найре (${fmtUsd(g.deposit)}) обесценивается; доллары и USDT — защита, но с риском.',
      tone: EventTone.negative,
      available: (g) => g.deposit > 1,
      requires: 'Есть вклад',
      concept: 'Обесценивание валюты',
      choices: [
        EventChoice('Перевести 40% вклада в USDT', (g) {
          final part = g.deposit * 0.4;
          g.deposit -= part;
          g.gold += part;
          g.addStress(6, reason: 'падение найры');
        }, hint: '40% вклада → валюта/USDT 1:1 (без бонуса; защита FX-индексом) · стресс +6', result: 'Часть сбережений переведена в USDT.'),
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
      weight: _w('tm_dual'),
      title: 'Двойной курс маната',
      text: hasGold
          ? 'Чёрный курс валюты снова разошёлся с официальным. Ваши золото/валюта (${fmtUsd(g.gold)}) дорожают на 10%.'
          : 'Чёрный курс валюты снова разошёлся с официальным. Золота и валюты у вас нет — импорт дорожает: постоянные расходы +3% навсегда.',
      tone: EventTone.negative,
      concept: 'Двойной курс валюты',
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
      weight: _w('ve_hyper'),
      title: 'Гиперинфляция',
      text: 'Боливары тают за недели. Вклад в местной валюте (${fmtUsd(g.deposit)}) обесценивается; доллары и крипта спасают часть сбережений.',
      tone: EventTone.negative,
      available: (g) => g.deposit > 1,
      requires: 'Есть вклад',
      concept: 'Гиперинфляция',
      choices: [
        EventChoice('Перевести 50% вклада в доллары', (g) {
          final part = g.deposit * 0.5;
          g.deposit -= part;
          g.gold += part;
          g.addStress(10, reason: 'гиперинфляция');
        }, hint: '50% вклада → валюта 1:1 (без бонуса; защита FX-индексом) · стресс +10', result: 'Половина вклада спасена в долларах.'),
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
      weight: _w('kp_plan'),
      title: 'Плановая кампания',
      text: 'Объявлена обязательная трудовая мобилизация. Можно выйти на работы или «откупиться» за ${fmtUsd(payOff)} наличными.',
      tone: EventTone.negative,
      concept: 'Трудовая мобилизация',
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
      weight: _w('kp_market'),
      title: 'Рынок закрыли',
      text: 'Власти ужесточили контроль над рынком: проверяют золото, валюту, наличные и вклады. '
          'Связи (${g.skills[Skill.network]!.toStringAsFixed(1)}) помогают договориться, но требуют услуг — либо примите проверку и потеряйте часть доступных сбережений.',
      tone: EventTone.negative,
      concept: 'Контроль рынка и связи',
      choices: marketChoices,
    ));
  }

  // ---------- РАСШИРЕННЫЕ ФИНАНСЫ (v3): страховые случаи имущества, авто и жизни ----------
  if (g.expanded) {
    deck.add(_accidentEvent(g,
        id: 'x_home',
        kind: InsuranceKind.home,
        title: 'Протечка и ремонт',
        lead: g.ownsHome
            ? 'Прорвало трубу — нужен сантехник и ремонт. Счёт — около'
            : 'Затопили соседей снизу — нужно возместить ущерб и ремонт. Счёт — около',
        gross: g.monthlyExpenses * 0.8,
        diyShare: 0.4,
        diyLabel: 'Решить своими силами',
        diyReason: 'протечка',
        concept: 'Имущественные риски и страховка',
        requires: 'Есть жильё (своё или съёмное) или полис «Жильё»',
        available: (g) => g.ownsHome || g.rentMonthly > 0.01 || g.rentalValue > 1 || g.isInsured(InsuranceKind.home)));
    deck.add(_accidentEvent(g,
        id: 'x_auto',
        kind: InsuranceKind.auto,
        title: 'ДТП на дороге',
        lead: 'Небольшая авария: ремонт и разбирательства. Счёт — около',
        gross: g.monthlyIncome * Balance.carAccidentIncomeShare,
        diyShare: 0.5,
        diyLabel: 'Договориться на месте',
        diyReason: 'ДТП',
        concept: 'Автострахование и ДТП',
        requires: 'Есть автомобиль',
        available: (g) => g.hasCar));
    deck.add(_accidentEvent(g,
        id: 'x_life',
        kind: InsuranceKind.life,
        title: 'Серьёзное заболевание',
        lead: 'Врачи нашли серьёзную болезнь — нужно дорогое лечение. Счёт — около',
        gross: g.monthlyIncome * 1.2,
        diyShare: 0,
        concept: 'Страхование жизни и критических болезней',
        available: (g) => true));

    // Пересмотр условий полиса: страховая может исключить самый давний активный полис.
    if (g.insurancePolicies.isNotEmpty) {
      final kind = g.insurancePolicies.first;
      final revThreshold = Balance.scamThreshold;
      final revChance = (g.skillChance(Skill.literacy, revThreshold) * 100).round();
      deck.add(GameEvent(
        id: 'x_policy_review',
        weight: _w('x_policy_review'),
        title: 'Пересмотр условий полиса',
        text: 'Страховая компания пересматривает условия: полис «${kind.ruName}» могут исключить из покрытия из-за новой оговорки. '
            'Спор — проверка Финграмотности против порога ${revThreshold.toStringAsFixed(1)} (шанс $revChance%): при успехе полис сохраняется, '
            'при неудаче или согласии новые условия исключают полис.',
        tone: EventTone.negative,
        available: (g) => g.insurancePolicies.isNotEmpty,
        requires: 'Есть активный полис',
        concept: 'Договор страхования: оговорки и исключения',
        choices: [
          EventChoice('Оспорить (шанс $revChance%)', (g) {
            final ok = g.rollSkill(Skill.literacy, revThreshold);
            if (ok) {
              g.logSkillCheck(Skill.literacy, revThreshold, true, 'полис «${kind.ruName}» сохранён, Финграмотность +0.1');
              g.skills[Skill.literacy] = math.min(10, g.skills[Skill.literacy]! + 0.1);
              g.goodDecisions++;
            } else {
              g.logSkillCheck(Skill.literacy, revThreshold, false, 'полис «${kind.ruName}» исключён из покрытия, стресс +4');
              g.insurancePolicies.remove(kind);
              g.addStress(4, reason: 'исключение из полиса');
              g.badDecisions++;
            }
          }, hint: 'Шанс успеха $revChance% (Финграмотность против порога ${revThreshold.toStringAsFixed(1)}) · успех: полис сохраняется, Финграмотность +0.1 · провал: полис «${kind.ruName}» исключён (взносы не возвращаются), стресс +4', result: 'Спор со страховой по условиям полиса (проверка Финграмотности).'),
          EventChoice('Принять новые условия', (g) {
            g.insurancePolicies.remove(kind);
            g.addStress(2, reason: 'исключение из полиса');
          }, hint: 'Полис «${kind.ruName}» исключён из покрытия · взносы больше не начисляются (уплаченные не возвращаются) · стресс +2', result: 'Полис исключён из покрытия.'),
        ],
      ));
    }
  }

  return deck;
}
