import 'package:material_ui/material_ui.dart';

import '../data/balance_data.dart';
import '../game/engine.dart';
import 'theme.dart';

ShapeBorder _paperShape() => RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(16),
      side: const BorderSide(color: InkColors.ink, width: 3),
    );

// ---------- Кредит в банке ----------

Future<void> showLoanDialog(BuildContext context, GameState g) {
  return showDialog<void>(context: context, builder: (_) => _LoanDialog(g: g));
}

class _LoanDialog extends StatefulWidget {
  final GameState g;
  const _LoanDialog({required this.g});

  @override
  State<_LoanDialog> createState() => _LoanDialogState();
}

class _LoanDialogState extends State<_LoanDialog> {
  String? _message;

  @override
  Widget build(BuildContext context) {
    final g = widget.g;
    final sym = g.c.symbol;
    final labels = ['1 ОКЛАД', '3 ОКЛАДА', '6 ОКЛАДОВ'];
    return AlertDialog(
      backgroundColor: InkColors.paper,
      surfaceTintColor: Colors.transparent,
      shape: _paperShape(),
      titlePadding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
      contentPadding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
      actionsPadding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
      title: Row(
        children: [
          Expanded(child: Text('КРЕДИТ БАНКА', style: rText(20, ls: 1.2))),
          PillTag('ДЕЙСТВИЯ ${g.actionsLeft}/${Balance.actionsPerMonth}', bg: g.actionsLeft > 0 ? InkColors.gold : InkColors.paper3),
        ],
      ),
      content: SizedBox(
        width: 340,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              HardBox(
                color: InkColors.cream,
                radius: 10,
                border: 2.5,
                shadow: kShadowSm,
                padding: const EdgeInsets.all(9),
                child: Text(
                  'DTI сейчас: ${(g.dtiNow * 100).round()}% (${g.expanded ? 'потреб. долг + банк + карта/МФО/счета' : 'потреб. долг + банк'} к годовому доходу). '
                  'Лимит банка: ${(g.maxDti * 100).round()}% (связи ${g.skills[Skill.network]!.toStringAsFixed(1)} + харизма ${g.skills[Skill.charisma]!.toStringAsFixed(1)} из 10). '
                  'Ипотека отдельно: PTI ≤ ${(g.maxPti * 100).round()}%.'
                  '${g.expanded ? ' Рейтинг ${g.creditRating.round()}/100 → ставка ×${g.ratingRateFactor.toStringAsFixed(2)}.' : ''}',
                  style: kText(10, weight: FontWeight.w700, height: 1.4),
                ),
              ),
              const SizedBox(height: 8),
              for (var i = 0; i < labels.length; i++) _offerRow(g, sym, g.monthlyIncome * Balance.loanAmountsMonths[i], labels[i]),
              if (g.actionsLeft <= 0) ...[
                const SizedBox(height: 2),
                Text('Действия в этом месяце закончились — брось кубик, чтобы получить новые.',
                    style: kText(10, weight: FontWeight.w800, color: InkColors.red2, height: 1.3)),
              ],
              if (_message != null) ...[
                const SizedBox(height: 8),
                HardBox(
                  color: const Color(0xFFF7D9D2),
                  radius: 8,
                  border: 2.5,
                  borderColor: InkColors.red2,
                  padding: const EdgeInsets.all(8),
                  child: Text(_message!, style: kText(10, weight: FontWeight.w800, color: InkColors.red2, height: 1.3)),
                ),
              ],
              const SizedBox(height: 4),
              Text(
                'Кредит — не доход: проценты списываются каждый месяц, долг учитывается в DTI; взятие кредита тратит 1 действие.',
                style: kText(9, weight: FontWeight.w700, height: 1.35, color: InkColors.ink.withValues(alpha: 0.65)),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text('ЗАКРЫТЬ', style: kText(11, color: InkColors.red2, weight: FontWeight.w900, ls: 1.2)),
        ),
      ],
    );
  }

  Widget _offerRow(GameState g, String sym, double amount, String label) {
    final offer = g.evaluateLoan(amount);
    final canTake = offer.approved && g.actionsLeft > 0;
    final sub = offer.approved
        ? 'DTI ${(offer.dtiAfter * 100).round()}% из ${(offer.maxDti * 100).round()}% · ставка ${offer.rate.toStringAsFixed(1)}%${offer.dtiAfter > Balance.highLoadThreshold ? ' (повышена)' : ''}'
        : 'Отказ: ${offer.reason}';
    return Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: HardBox(
        color: InkColors.cream,
        radius: 10,
        border: 2.5,
        shadow: kShadowSm,
        padding: const EdgeInsets.fromLTRB(9, 7, 8, 7),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('$label · ${fmtMoney(sym, amount)}', style: rText(12, ls: 0.5, height: 1.15)),
                  const SizedBox(height: 2),
                  Text(
                    sub,
                    style: kText(9, weight: FontWeight.w700, height: 1.3, color: offer.approved ? InkColors.teal2 : InkColors.red2),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            MiniButton(
              label: offer.approved ? 'ВЗЯТЬ' : 'ОТКАЗ',
              fontSize: 10,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              onPressed: canTake
                  ? () {
                      final ok = g.takeLoan(amount);
                      if (ok) {
                        Navigator.of(context).pop();
                      } else {
                        setState(() => _message = g.actionsLeft <= 0
                            ? 'Лимит действий исчерпан (${Balance.actionsPerMonth}/${Balance.actionsPerMonth}).'
                            : offer.reason);
                      }
                    }
                  : null,
            ),
          ],
        ),
      ),
    );
  }
}
