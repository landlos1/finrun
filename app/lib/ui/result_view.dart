import 'package:material_ui/material_ui.dart';

import '../data/balance_data.dart';
import '../game/engine.dart';
import 'theme.dart';

/// Экран 4: итоги партии в стиле «настольной игры 90-х».
class ResultView extends StatelessWidget {
  final GameState g;
  final VoidCallback onAgain;
  final VoidCallback onHome;
  const ResultView({super.key, required this.g, required this.onAgain, required this.onHome});

  @override
  Widget build(BuildContext context) {
    final win = g.freedom;
    final bankrupt = g.bankrupt;
    final survival = g.finishReason == 'survival';
    final quit = g.finishReason == 'quit';
    final sym = g.c.symbol;
    final title = win
        ? (survival ? 'ЦЕЛЬ —\nВЫЖИТЬ' : 'ФИНАНСОВАЯ\nСВОБОДА')
        : (bankrupt
            ? 'БАНКРОТСТВО'
            : quit
                ? 'ВЫХОД ПО\nРЕШЕНИЮ ИГРОКА'
                : '${g.monthsTarget} МЕСЯЦА\nПОЗАДИ');
    final reached = g.freedomMonth > 0 ? g.freedomMonth : g.month;
    final String? subtitle = win
        ? (survival ? 'ПОДУШКА В ВАЛЮТЕ НА $reached-М МЕСЯЦЕ' : 'СВОБОДА НА $reached-М МЕСЯЦЕ')
        : (quit ? 'ПАРТИЯ ЗАВЕРШЕНА ВАМИ НА ${g.month}-М МЕСЯЦЕ' : null);
    final startNet = g.c.netIncome * g.genderIncomeFactor;
    final incomeRatio = startNet > 0 ? g.monthlyIncome / startNet : 1.0;
    final pillow = g.pillowMonths;
    final debtZero = g.totalDebt < 1.0;
    final goalLabel = win
        ? 'ЦЕЛЬ\nДОСТИГНУТА'
        : (bankrupt ? 'БАНКРОТ\nСТВО' : (quit ? 'ВЫХОД\nПО РЕШЕНИЮ' : 'НЕ ДОШЁЛ\nДО ЦЕЛИ'));

    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.only(bottom: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 6, 12, 0),
                  child: Row(
                    children: [
                      HardIconButton(glyph: '←', onTap: onHome),
                      const Spacer(),
                      PillTag('${g.c.name.toUpperCase()} · ${g.gender.ruName.toUpperCase()}', bg: InkColors.paper2),
                    ],
                  ),
                ),
                const SizedBox(height: 6),
                Text('ПАРТИЯ ЗАВЕРШЕНА', textAlign: TextAlign.center, style: rText(11, color: InkColors.red2, ls: 3)),
                const SizedBox(height: 4),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Text(
                    title,
                    textAlign: TextAlign.center,
                    style: rText(30, height: 1.0, ls: 0.5, shadows: [Shadow(color: InkColors.gold.withValues(alpha: 0.9), offset: const Offset(2, 2))]),
                  ),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 5),
                  Text(subtitle, textAlign: TextAlign.center, style: rText(11, color: InkColors.red2, ls: 1.2)),
                ],
                const SizedBox(height: 10),
                Center(child: ScoreRing(score: g.score)),
                const SizedBox(height: 10),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 11),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ResultBadge(
                        glyph: '▣',
                        label: 'ПОДУШКА\n${pillow >= 10 ? pillow.round() : pillow.toStringAsFixed(1)} МЕС',
                        active: pillow >= 3,
                      ),
                      ResultBadge(
                        glyph: debtZero ? '✓' : '!',
                        label: debtZero ? 'ДОЛГ\n0' : 'ДОЛГ\n${fmtShort(g.totalDebt)}',
                        active: debtZero,
                      ),
                      ResultBadge(
                        glyph: '▲',
                        label: 'ДОХОД\n×${incomeRatio.toStringAsFixed(1)}',
                        active: incomeRatio >= 1.2,
                      ),
                      ResultBadge(glyph: win ? '★' : '◌', label: goalLabel, active: win),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  child: Column(
                    children: [
                      for (final s in Skill.values)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 5),
                          child: SkillMeter(
                            label: s.ruName.toUpperCase(),
                            value: g.skills[s] ?? 0,
                            labelWidth: 102,
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 6),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  child: HardBox(
                    color: InkColors.cream,
                    radius: 8,
                    border: 2.5,
                    shadow: kShadowMd,
                    padding: const EdgeInsets.fromLTRB(10, 9, 10, 6),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('ДНЕВНИК РЕШЕНИЙ', style: rText(9, ls: 1.6)),
                        const SizedBox(height: 5),
                        for (final line in _summary(sym, win, bankrupt))
                          Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('▸', style: kText(10, color: InkColors.red2, weight: FontWeight.w900, height: 1.3)),
                                const SizedBox(width: 4),
                                Expanded(child: Text(line, style: kText(10, weight: FontWeight.w600, height: 1.35))),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  child: HardBox(
                    color: InkColors.cream,
                    radius: 6,
                    border: 2.5,
                    shadow: kShadowSm,
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                    child: Text(
                      'КАПИТАЛ ${fmtMoneySp(sym, g.realNetWorth)} (реальный) · CPI ×${g.cpi.toStringAsFixed(2)} · СТРЕСС ${g.stress.round()}/100 · ОБУЧЕНИЕ ${g.studyCount}',
                      textAlign: TextAlign.center,
                      style: kText(8.5, weight: FontWeight.w800, ls: 0.3, height: 1.3),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 6, 14, 14),
          child: HardButton.gold(label: 'СЫГРАТЬ ЕЩЁ', onPressed: onAgain),
        ),
      ],
    );
  }

  List<String> _summary(String sym, bool win, bool bankrupt) {
    final lines = <String>[];
    final diff = g.freedomTarget - g.passiveIncome;
    final pct = (g.freedomProgress * 100).round();
    final survival = g.finishReason == 'survival';
    final quit = g.finishReason == 'quit';
    if (win) {
      if (survival) {
        lines.add('Цель «выжить» выполнена на ${g.freedomMonth}-м месяце: подушка в валюте ${fmtMoneySp(sym, g.gold)} ≥ ${Balance.survivalPillowMonths} мес. расходов (${fmtMoneySp(sym, g.freedomTarget)}) и нет долгов — ты выстоял.');
      } else {
        lines.add(g.expanded
            ? 'Пассивный доход ${fmtMoneySp(sym, g.passiveIncome)}/мес покрывает обязательные расходы и платежи ${fmtMoneySp(sym, g.freedomTarget)}/мес (${g.stableMonths} мес. без просрочек) — финансовая свобода на ${g.freedomMonth}-м месяце.'
            : 'Пассивный доход ${fmtMoneySp(sym, g.passiveIncome)}/мес покрывает расходы ${fmtMoneySp(sym, g.monthlyExpenses)}/мес (${g.stableMonths} мес. без просрочек) — финансовая свобода на ${g.freedomMonth}-м месяце.');
      }
    } else if (bankrupt) {
      lines.add(g.finishReason == 'bankrupt_overdue'
          ? 'Банкротство: две просрочки обязательных платежей подряд. Подушка 3–6 месяцев спасает от такого.'
          : 'Банкротство: долг (потреб. + банк) превысил ${Balance.bankruptcyDebtToIncome.round()} годовых доходов.');
    } else if (quit) {
      lines.add(survival
          ? 'Выход по решению игрока на ${g.month}-м месяце: цель «выжить» выполнена на $pct% (валютная подушка ${fmtMoneySp(sym, g.gold)} против ${fmtMoneySp(sym, g.freedomTarget)}).'
          : 'Выход по решению игрока на ${g.month}-м месяце: свобода $pct% (пассивный доход ${fmtMoneySp(sym, g.passiveIncome)}/мес против ${fmtMoneySp(sym, g.freedomTarget)}/мес, не хватило ${fmtMoneySp(sym, diff)}).');
    } else {
      lines.add(survival
          ? 'Цель «выжить» $pct%: валютная подушка ${fmtMoneySp(sym, g.gold)} против ${fmtMoneySp(sym, g.freedomTarget)} (${Balance.survivalPillowMonths} мес. расходов).'
          : 'Свобода $pct%: пассивный доход ${fmtMoneySp(sym, g.passiveIncome)}/мес против обязательных расходов и платежей ${fmtMoneySp(sym, g.freedomTarget)}/мес (не хватило ${fmtMoneySp(sym, diff)}).');
    }
    if (g.expanded) {
      lines.add('Расширенные финансы: рейтинг ${g.creditRating.round()}/100 · просрочек ${g.arrearsMonthsTotal} мес. · конверты ${fmtMoneySp(sym, g.reservedTotal)} · долги по карте/МФО/счетам ${fmtMoneySp(sym, g.financePlusDebt)}.');
    }
    lines.add('Норма сбережений: ${(g.savingsRateAvg * 100).toStringAsFixed(1)}% (цель ${(Balance.savingsRateTarget * 100).round()}%) · пик DTI ${(g.peakDti * 100).round()}% · простой кэша ${(g.idleCashShare * 100).round()}% месяцев.');
    lines.add('Навыки: средний ${g.skillsAvg.toStringAsFixed(1)} из 10 · обучений ${g.studyCount} · харизма ${g.skills[Skill.charisma]!.toStringAsFixed(1)}.');
    lines.add('Капитал ${fmtMoneySp(sym, g.netWorth)} (реальный ${fmtMoneySp(sym, g.realNetWorth)}) · подушка ${g.pillowMonths.toStringAsFixed(1)} мес.');
    return lines;
  }
}
