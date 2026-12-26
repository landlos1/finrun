import 'package:material_ui/material_ui.dart';

import '../data/balance_data.dart';
import '../game/engine.dart';
import 'theme.dart';

/// Вкладка «Отчёт» режима «Расширенные финансы» (механики v3):
/// баланс и капитал, отчёт за месяц (P&L), конверты, отпуск, автоправила,
/// подписки, страхование, кредитная карта, МФО и неоплаченные счета.
/// Действия идут через [run] — обёртку экрана (setState + тост по журналу).
class ReportTab extends StatelessWidget {
  final GameState g;
  final void Function(void Function() action) run;
  const ReportTab({super.key, required this.g, required this.run});

  @override
  Widget build(BuildContext context) {
    final sym = g.c.symbol;
    final assets = g.deposit + g.stocks + g.gold + g.homeValue + g.rentalValue + g.businessValue + g.carValue;
    final debt = g.totalDebt;
    final annualIncome = g.monthlyIncome * 12;
    final debtRatio = annualIncome > 0 ? debt / annualIncome : 0.0;
    final noAp = g.actionsLeft <= 0;
    final stashStep = g.stashStep;
    final rest = g.restCost;
    final vacation = g.envelopes[EnvelopeGoal.vacation] ?? 0.0;
    final canRest = rest > 0.01 && g.cash + vacation + 1e-6 >= rest;
    final cardDraw = g.cardDrawAmount;
    final mfiDraw = g.mfiDrawAmount;
    final canCard = !noAp && g.unpaidBills <= 0.01 && g.cardDebt + cardDraw <= g.cardLimit + 1e-6;
    final canMfi = !noAp && g.unpaidBills <= 0.01 && g.microLoan <= 0.01 && mfiDraw <= g.mfiMax + 1e-6;
    final canRepay = !noAp && g.cash > 0.01 && g.financePlusDebt > 0.01;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text('ФИНАНСОВЫЙ ОТЧЁТ', style: rText(15, ls: 1.2))),
              PillTag('ДЕЙСТВИЯ ${g.actionsLeft}/${Balance.actionsPerMonth}', bg: noAp ? InkColors.paper3 : InkColors.gold),
            ],
          ),
          const SizedBox(height: 6),
          Container(height: 3, color: InkColors.ink),
          const SizedBox(height: 8),
          _balanceCard(sym, assets, debt, debtRatio),
          const SizedBox(height: 8),
          _monthCard(sym),
          const SizedBox(height: 12),
          _sectionTitle('КОНВЕРТЫ · ПЕРЕВОД ИЗ НАЛИЧНЫХ'),
          for (final goal in EnvelopeGoal.values)
            _actionRow(
              title: '${goal.ruName.toUpperCase()} · ${fmtMoney(sym, g.envelopes[goal] ?? 0)}',
              sub: '${goal.hint} · перевод +${fmtMoney(sym, stashStep)} (бесплатно)',
              trailing: '+${fmtMoney(sym, stashStep)}',
              color: switch (goal) {
                EnvelopeGoal.reserve => InkColors.teal,
                EnvelopeGoal.vacation => InkColors.navy,
                EnvelopeGoal.purchase => InkColors.purple,
                EnvelopeGoal.pension => InkColors.gold,
              },
              inkLetter: goal == EnvelopeGoal.pension,
              onTap: g.cash + 1e-6 >= stashStep ? () => run(() => g.stash(goal, stashStep)) : null,
            ),
          _actionRow(
            title: 'ОТДОХНУТЬ · −${fmtMoney(sym, rest)}',
            sub: 'Из конверта «Отпуск» и наличных · стресс −${Balance.restStressRelief.round()} · '
                '${noAp ? 'действия в этом месяце закончились' : '1 действие'}',
            trailing: '−${fmtMoney(sym, rest)}',
            color: InkColors.pink,
            onTap: (canRest && !noAp) ? () => run(g.rest) : null,
          ),
          const SizedBox(height: 6),
          _sectionTitle('АВТОПРАВИЛА И ПОДПИСКИ'),
          _toggle(
            title: '${(Balance.autoReserveShare * 100).round()}% ОКЛАДА В ПОДУШКУ',
            sub: 'На каждой получке после обязательных платежей · не срабатывает при просрочке',
            value: g.autoReserve,
            onTap: () => run(() => g.setAutoReserve(!g.autoReserve)),
          ),
          _toggle(
            title: 'ДО ${(Balance.autoInvestShare * 100).round()}% ОКЛАДА ВО ВКЛАД',
            sub: 'Только свободные наличные сверх расходов месяца · не срабатывает при просрочке',
            value: g.autoInvest,
            onTap: () => run(() => g.setAutoInvest(!g.autoInvest)),
          ),
          _toggle(
            title: 'ПОДПИСКИ · ${Balance.subscriptionPct.round()}% ОКЛАДА',
            sub: 'Сейчас: ${g.subscriptionPct > 0 ? '${fmtMoney(sym, g.subscriptionMonthly)}/мес' : 'выключены'} · '
                'включатся в обязательные расходы следующей получки',
            value: g.subscriptionPct > 0,
            onTap: () => run(() => g.setSubscription(g.subscriptionPct <= 0)),
          ),
          const SizedBox(height: 6),
          _sectionTitle('СТРАХОВАНИЕ · ${fmtMoney(sym, g.insurancePremiumMonthly)}/МЕС'),
          _hintBox(
            'Взнос ${(Balance.insurancePremiumPct).toStringAsFixed(0)}% оклада в месяц за каждый полис '
            '(${fmtMoney(sym, g.insurancePremiumPerKind)}/мес). Первый взнос списывается сразу при включении. '
            'Выплата = min(лимит ${fmtMoney(sym, g.insuranceLimit)}; ущерб − франшиза ${fmtMoney(sym, g.insuranceDeductible)}). '
            'Без полиса счёт целиком ложится на наличные, а нехватка уходит в неоплаченные счета.',
          ),
          const SizedBox(height: 6),
          for (final kind in InsuranceKind.values)
            _toggle(
              title: '${kind.ruName.toUpperCase()}${g.isInsured(kind) ? ' · АКТИВЕН' : (kind == InsuranceKind.auto && !g.hasCar ? ' · НУЖЕН АВТОМОБИЛЬ' : '')}',
              sub: kind == InsuranceKind.auto && !g.hasCar
                  ? '${kind.hint} · полис заработает после покупки автомобиля (вкладка «Рынок»)'
                  : '${kind.hint} · ${g.isInsured(kind) ? 'взнос ${fmtMoney(sym, g.insurancePremiumPerKind)}/мес' : 'взнос ${fmtMoney(sym, g.insurancePremiumPerKind)}/мес · первый сразу'}',
              value: g.isInsured(kind),
              onTap: () => run(() => g.toggleInsurance(kind)),
            ),
          const SizedBox(height: 6),
          _sectionTitle('КАРТА, МФО И СЧЕТА'),
          HardBox(
            color: InkColors.cream,
            radius: 8,
            border: 2.5,
            shadow: kShadowSm,
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Карта: ${fmtMoney(sym, g.cardDebt)} из ${fmtMoney(sym, g.cardLimit)} · МФО: ${fmtMoney(sym, g.microLoan)} · Неоплаченные счета: ${fmtMoney(sym, g.unpaidBills)}',
                  style: kText(9.5, weight: FontWeight.w800, height: 1.35),
                ),
                const SizedBox(height: 2),
                Text(
                  'Рейтинг ${g.creditRating.round()}/100 → ставка банка ×${g.ratingRateFactor.toStringAsFixed(2)} · '
                  'свобода: ${fmtMoney(sym, g.passiveIncome)} / ${fmtMoney(sym, g.freedomTarget)} в месяц'
                  '${g.stableMonths > 0 ? ' · стабильных месяцев ${g.stableMonths}/${Balance.freedomStableMonths}' : ''}',
                  style: kText(9, weight: FontWeight.w700, color: const Color(0xFF6B5C3E), height: 1.35),
                ),
              ],
            ),
          ),
          const SizedBox(height: 7),
          _actionRow(
            title: 'ИСПОЛЬЗОВАТЬ КАРТУ · +${fmtMoney(sym, cardDraw)}',
            sub: '0% до первой получки · затем ${Balance.cardAprPct.round()}% годовых и минимальный платёж '
                '${(Balance.cardMinPaymentShare * 100).round()}%/мес · лимит от рейтинга · 1 действие',
            trailing: '+${fmtMoney(sym, cardDraw)}',
            color: InkColors.navy,
            onTap: canCard ? () => run(() => g.borrowCard(cardDraw)) : null,
          ),
          _actionRow(
            title: 'МИКРОЗАЁМ · +${fmtMoney(sym, mfiDraw)}',
            sub: '${Balance.mfiAprPct.round()}% годовых (${(Balance.mfiAprPct / 12).round()}%/мес) · до '
                '${(Balance.mfiMaxIncomeShare * 100).round()}% оклада (${fmtMoney(sym, g.mfiMax)}) · '
                'один заём, гасится на ближайшей получке · 1 действие',
            trailing: '+${fmtMoney(sym, mfiDraw)}',
            color: InkColors.red,
            onTap: canMfi ? () => run(() => g.borrowMfi(mfiDraw)) : null,
          ),
          _actionRow(
            title: 'ПОГАСИТЬ ИЗ НАЛИЧНЫХ · ${fmtMoney(sym, g.financePlusDebt)}',
            sub: 'Сначала счета, затем МФО, затем карта · 1 действие',
            trailing: fmtMoney(sym, g.financePlusDebt),
            color: InkColors.teal,
            onTap: canRepay ? () => run(g.repayExpandedDebts) : null,
          ),
          _hintBox(
            'Карта, МФО, погашение и отпуск тратят 1 действие. Переводы в конверты и переключатели — бесплатно. '
            'Конверты не видны обычным тратам. При просрочке рейтинг −${Balance.ratingMissPenalty.round()} и автоправила не срабатывают; '
            '${Balance.bankruptcyOverdueMonths} месяца просрочек подряд — банкротство.',
          ),
        ],
      ),
    );
  }

  Widget _sectionTitle(String text) => Padding(
        padding: const EdgeInsets.only(top: 2, bottom: 6),
        child: Text(text, style: rText(11, ls: 1.6)),
      );

  Widget _hintBox(String text) => HardBox(
        color: InkColors.cream,
        radius: 8,
        border: 2.5,
        shadow: kShadowSm,
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
        child: Text(text, style: kText(9, weight: FontWeight.w700, color: const Color(0xFF6B5C3E), height: 1.4)),
      );

  Widget _kv(String k, String v, {bool bold = false}) => Padding(
        padding: const EdgeInsets.only(bottom: 2),
        child: Row(
          children: [
            Expanded(child: Text(k, style: kText(10, weight: FontWeight.w700))),
            Text(v, style: mText(bold ? 12 : 10.5, color: bold ? InkColors.red2 : InkColors.ink)),
          ],
        ),
      );

  Widget _balanceCard(String sym, double assets, double debt, double debtRatio) {
    return HardBox(
      radius: 10,
      border: 3,
      shadow: kShadowMd,
      padding: const EdgeInsets.all(10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('БАЛАНС · ${g.c.name.toUpperCase()}', style: rText(11, ls: 1.2)),
          const SizedBox(height: 6),
          _kv('Наличные', fmtMoney(sym, g.cash)),
          _kv('Конверты', fmtMoney(sym, g.reservedTotal)),
          _kv('Активы', fmtMoney(sym, assets)),
          _kv('Долги', fmtMoney(sym, debt)),
          const Padding(padding: EdgeInsets.symmetric(vertical: 3), child: DashedLine()),
          _kv('Капитал', fmtMoney(sym, g.netWorth), bold: true),
          const SizedBox(height: 5),
          Text(
            'Долг / годовой доход: ${(debtRatio * 100).toStringAsFixed(1)}% · DTI ${(g.dtiNow * 100).round()}% из ${(g.maxDti * 100).round()}%'
            '${g.mortgageDebt > 0.01 ? ' · PTI ${(g.ptiNow * 100).round()}%' : ''}\n'
            'Рейтинг ${g.creditRating.round()}/100 · стресс ${g.stress.round()}/100 · просрочки: ${g.overdueMonths} подряд (всего месяцев ${g.arrearsMonthsTotal})\n'
            'Цель свободы: пассив ${fmtMoney(sym, g.passiveIncome)} против ${fmtMoney(sym, g.freedomTarget)}/мес '
            '(расходы + проценты + платёж по кредиту + страховки + подписки) и ${Balance.freedomStableMonths} мес. без просрочек подряд',
            style: kText(9.5, weight: FontWeight.w700, height: 1.4),
          ),
        ],
      ),
    );
  }

  String _windfallBreakdown(String sym) {
    const names = {'work': 'работа', 'dividends': 'дивиденды', 'rent': 'аренда', 'business': 'бизнес', 'other': 'прочее'};
    final parts = <String>[];
    g.lastWindfallByKind.forEach((k, v) {
      if (v > 0.01) parts.add('${names[k] ?? k} ${fmtMoney(sym, v)}');
    });
    return parts.isEmpty ? '' : ' (${parts.join(', ')})';
  }

  Widget _monthCard(String sym) {
    final addon = ' − страховки ${fmtMoney(sym, g.insurancePremiumMonthly)} − подписки ${fmtMoney(sym, g.subscriptionMonthly)}';
    return HardBox(
      color: InkColors.cream,
      radius: 10,
      border: 2.5,
      shadow: kShadowSm,
      padding: const EdgeInsets.all(10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('ОТЧЁТ ЗА МЕСЯЦ (P&L)', style: rText(11, ls: 1.4)),
          const SizedBox(height: 5),
          if (g.lastReportMonth < 0)
            Text(
              'Отчёт появится после первой получки.',
              style: kText(10, weight: FontWeight.w800, height: 1.4),
            )
          else ...[
            Text(
              'Месяц ${g.lastReportMonth}: доход ${fmtMoney(sym, g.lastIncome)} (оклад ${fmtMoney(sym, g.lastSalary)} + пассив ${fmtMoney(sym, g.lastPassive)}), '
              'начислено ${fmtMoney(sym, g.lastChargedCosts)} (расходы, страховки, подписки), процентов ${fmtMoney(sym, g.lastInterest)}.\n'
              'Финрезультат: ${fmtSignedMoney(sym, g.lastIncome - g.lastChargedCosts - g.lastInterest)} · '
              'платежи по займам (МФО, карта) ${fmtMoney(sym, g.lastDebtPaid)} · неоплачено ${fmtMoney(sym, g.lastUnpaid)} · '
              'автопереводы ${fmtMoney(sym, g.lastAutoTransfers)}.',
              style: kText(10, weight: FontWeight.w700, height: 1.4),
            ),
            const SizedBox(height: 4),
            Text(
              'Разовые доходы (после налогов): ${fmtMoney(sym, g.lastWindfallIncome)}${_windfallBreakdown(sym)} · '
              'возвраты долгов: ${fmtMoney(sym, g.lastLoanReturns)} · страховые выплаты: ${fmtMoney(sym, g.lastInsuranceCovered)}.\n'
              'Наличные после получки: ${fmtMoney(sym, g.lastCashAfterPayday)} → сейчас ${fmtMoney(sym, g.cash)} '
              '(${fmtSignedMoney(sym, g.cash - g.lastCashAfterPayday)} — события, сделки, покупки и продажи активов).',
              style: kText(9.5, weight: FontWeight.w700, color: const Color(0xFF6B5C3E), height: 1.4),
            ),
            const SizedBox(height: 6),
            Container(height: 1, color: InkColors.ink.withValues(alpha: 0.25)),
            const SizedBox(height: 5),
            Text('МОСТ КАПИТАЛА ЗА МЕСЯЦ', style: rText(9.5, ls: 1.2)),
            const SizedBox(height: 3),
            _kv('Капитал на начало', fmtMoney(sym, g.lastMonthOpenWorth)),
            _kv('+ Поток операционный', fmtSignedMoney(sym, g.lastMonthOperatingFlow)),
            _kv('+ Разовые и страховые', fmtSignedMoney(sym, g.lastMonthWindfallFlow)),
            _kv('+ Прочие операции', fmtSignedMoney(sym, g.lastMonthOtherFlow)),
            _kv('= Реализованный поток', fmtSignedMoney(sym, g.lastMonthRealizedFlow), bold: true),
            _kv('+ Переоценка активов', fmtSignedMoney(sym, g.lastMonthRevaluation)),
            if (g.lastMonthRevalStocks.abs() + g.lastMonthRevalGold.abs() + g.lastMonthRevalHome.abs() + g.lastMonthRevalRental.abs() + g.lastMonthRevalCar.abs() > 0.01)
              Padding(
                padding: const EdgeInsets.only(left: 8, bottom: 2),
                child: Text(
                  'акции ${fmtSignedMoney(sym, g.lastMonthRevalStocks)} · золото ${fmtSignedMoney(sym, g.lastMonthRevalGold)} · '
                  'жильё ${fmtSignedMoney(sym, g.lastMonthRevalHome)} · аренда ${fmtSignedMoney(sym, g.lastMonthRevalRental)} · авто ${fmtSignedMoney(sym, g.lastMonthRevalCar)}',
                  style: kText(8.5, weight: FontWeight.w700, color: const Color(0xFF6B5C3E), height: 1.35),
                ),
              ),
            _kv('Капитал на конец', fmtMoney(sym, g.lastMonthCloseWorth), bold: true),
            const SizedBox(height: 3),
            Text(
              'Начало + поток + переоценка = конец. Покупки и продажи активов — обмен «наличные ↔ актив» без изменения капитала (комиссии и спреды — в прочих операциях).',
              style: kText(8.5, weight: FontWeight.w700, color: const Color(0xFF6B5C3E), height: 1.35),
            ),
          ],
          const SizedBox(height: 6),
          Text(
            'Сейчас: оклад ${fmtMoney(sym, g.monthlyIncome)} + пассив ${fmtMoney(sym, g.passiveIncome)} − расходы ${fmtMoney(sym, g.monthlyExpenses)}$addon '
            '− проценты ${fmtMoney(sym, g.debtInterestMonthly)}${g.bankPaymentMonthly > 0.01 ? ' − кредит ${fmtMoney(sym, g.bankPaymentMonthly)}' : ''} = ${fmtSignedMoney(sym, g.monthlyNet)}/мес.',
            style: kText(9.5, weight: FontWeight.w700, color: const Color(0xFF6B5C3E), height: 1.4),
          ),
        ],
      ),
    );
  }

  Widget _actionRow({
    required String title,
    required String sub,
    required String trailing,
    required Color color,
    VoidCallback? onTap,
    bool inkLetter = false,
  }) {
    final enabled = onTap != null;
    final letter = title.isEmpty ? '•' : title.substring(0, 1);
    return Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: HardBox(
          color: enabled ? InkColors.cream : InkColors.offBg,
          radius: 10,
          border: 2.5,
          shadow: enabled ? kShadowMd : null,
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 8),
          child: Opacity(
            opacity: enabled ? 1 : 0.55,
            child: Row(
              children: [
                Container(
                  width: 30,
                  height: 30,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(7),
                    border: Border.all(color: InkColors.ink, width: 2),
                  ),
                  child: Text(letter, style: rText(13, color: inkLetter ? InkColors.ink : Colors.white, height: 1.0)),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: rText(11.5, ls: 0.4, height: 1.15)),
                      const SizedBox(height: 2),
                      Text(sub, style: kText(9, weight: FontWeight.w700, color: const Color(0xFF6B5C3E), height: 1.3)),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 84),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Text(trailing, style: mText(9.5, color: enabled ? InkColors.red2 : InkColors.ink)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _toggle({
    required String title,
    required String sub,
    required bool value,
    required VoidCallback onTap,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: HardBox(
          color: value ? const Color(0xFFE9F2D9) : InkColors.cream,
          radius: 10,
          border: 2.5,
          shadow: kShadowSm,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: rText(11, ls: 0.5, height: 1.15)),
                    const SizedBox(height: 2),
                    Text(sub, style: kText(9, weight: FontWeight.w700, color: const Color(0xFF6B5C3E), height: 1.3)),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                width: 46,
                height: 26,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: value ? InkColors.teal : InkColors.offBg,
                  borderRadius: BorderRadius.circular(7),
                  border: Border.all(color: InkColors.ink, width: 2.5),
                  boxShadow: value ? kShadowXs : null,
                ),
                child: Text(
                  value ? 'ВКЛ' : 'ВЫКЛ',
                  style: rText(8.5, color: value ? Colors.white : const Color(0xFF6B5C3E), ls: 0.4, height: 1.0),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
