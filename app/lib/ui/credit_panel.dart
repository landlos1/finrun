import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../data/balance_data.dart';
import '../game/engine.dart';
import 'amount_picker.dart';
import 'theme.dart';

Widget _panelNotice(String text, {bool danger = false}) => HardBox(
      color: danger ? const Color(0xFFF7D9D2) : InkColors.cream,
      radius: 8,
      border: 2.5,
      borderColor: danger ? InkColors.red2 : InkColors.ink,
      padding: const EdgeInsets.all(8),
      child: Text(text, style: kText(10, weight: FontWeight.w800, color: danger ? InkColors.red2 : InkColors.ink, height: 1.35)),
    );

/// Встроенный блок «Взять кредит и продолжить» (v0.8, §7): показывается прямо в окне
/// покупки, когда наличных не хватает. Сумма по умолчанию — минимальная недостающая
/// (шаг 25% оклада), её можно менять кнопками −/+ и ползунком; срок — 3/6/12 мес.;
/// видны ставка, платёж, переплата, DTI, нагрузка по всем долгам (≤40% дохода) и
/// наличные после покупки. Подтверждение проводит кредит и покупку одной транзакцией.
class EmbeddedCreditPanel extends StatefulWidget {
  final GameState g;
  final String title; // например, «Покупка бизнеса «Вендинг»»
  final double price; // стоимость покупки
  final int actionsNeeded; // 2: кредит + покупка
  final bool Function(double loanAmount, int termMonths) onConfirm;
  final VoidCallback? onSuccess;
  final VoidCallback? onCancel;
  final String keyPrefix;
  const EmbeddedCreditPanel({
    super.key,
    required this.g,
    required this.title,
    required this.price,
    this.actionsNeeded = 2,
    required this.onConfirm,
    this.onSuccess,
    this.onCancel,
    this.keyPrefix = 'credit',
  });

  @override
  State<EmbeddedCreditPanel> createState() => _EmbeddedCreditPanelState();
}

class _EmbeddedCreditPanelState extends State<EmbeddedCreditPanel> {
  late double _step;
  int _steps = 0;
  int _maxSteps = 0;
  int _termIdx = 0;
  bool _submitting = false;
  String? _message;

  @override
  void initState() {
    super.initState();
    final g = widget.g;
    _step = math.max(1.0, (g.monthlyIncome * 0.25).roundToDouble());
    final shortfall = math.max(0.0, widget.price - g.cash);
    final cap = g.bankLoan > 0.01 || !g.bankAvailable ? 0.0 : g.maxLoanAmount;
    _maxSteps = math.max(0, (cap / _step + 1e-9).floor());
    final needSteps = shortfall <= 0.01 ? 1 : (shortfall / _step - 1e-9).ceil();
    _steps = _maxSteps == 0 ? 0 : needSteps.clamp(0, _maxSteps);
    final opts = Balance.loanTermOptionsMonths;
    final di = opts.indexOf(Balance.loanDefaultTermMonths);
    _termIdx = di >= 0 ? di : 0;
  }

  @override
  Widget build(BuildContext context) {
    final g = widget.g;
    final sym = g.c.symbol;
    final opts = Balance.loanTermOptionsMonths;
    final term = opts[_termIdx.clamp(0, opts.length - 1)];
    final amount = _steps * _step;
    final shortfall = math.max(0.0, widget.price - g.cash);
    final offer = g.evaluateLoan(amount, termMonths: term);
    final pickerEnabled = g.bankLoan <= 0.01 && g.bankAvailable && _maxSteps > 0;
    String? block;
    if (g.bankLoan > 0.01) {
      block = 'Уже есть действующий кредит банка: остаток ${fmtMoney(sym, g.bankLoan)}, платёж ${fmtMoney(sym, g.bankPayment)}/мес. '
          'Погасите его, прежде чем брать новый, — или уменьшите сумму, продайте активы, откажитесь от покупки.';
    } else if (!g.bankAvailable) {
      block = 'В этой стране банковский кредит недоступен — уменьшите сумму, продайте активы или откажитесь от покупки.';
    } else if (g.actionsLeft < widget.actionsNeeded) {
      block = 'Для покупки в кредит нужно ${widget.actionsNeeded} действия (кредит и покупка), осталось ${g.actionsLeft}. '
          'Уменьшите сумму, продайте активы или откажитесь.';
    } else if (_maxSteps < 1) {
      block = 'Лимит DTI ${(g.maxDti * 100).round()}% не позволяет взять кредит: нагрузка уже ${(g.dtiNow * 100).round()}%. '
          'Уменьшите сумму, продайте активы или откажитесь.';
    } else if (amount + 1e-6 < shortfall) {
      block = 'Кредита ${fmtMoney(sym, amount)} не хватает на покупку: нужно ещё ${fmtMoney(sym, shortfall - amount)}. '
          'Увеличьте сумму кредита кнопкой «+» или ползунком.';
    } else if (!offer.approved) {
      block = offer.reason;
    }
    final canConfirm = block == null;

    return HardBox(
      color: InkColors.paper,
      radius: 10,
      border: 2.5,
      shadow: kShadowSm,
      padding: const EdgeInsets.all(9),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text('КРЕДИТ БАНКА · ${widget.title.toUpperCase()}', style: rText(10, ls: 0.8, height: 1.25))),
              if (widget.onCancel != null)
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: widget.onCancel,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                    child: Text('ОТМЕНА', style: kText(9.5, color: InkColors.red2, weight: FontWeight.w900, ls: 1.0)),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Наличных не хватает: ${fmtMoney(sym, shortfall)} · шаг суммы ${fmtMoney(sym, _step)} · лимит DTI ${fmtMoney(sym, g.maxLoanAmount)}. '
            'Кредит и покупка одной транзакцией; при отказе банка покупка не проводится.',
            style: kText(9, weight: FontWeight.w700, height: 1.35, color: InkColors.ink.withValues(alpha: 0.75)),
          ),
          const SizedBox(height: 8),
          Text('СУММА КРЕДИТА', style: rText(9.5, ls: 1.3)),
          const SizedBox(height: 3),
          AmountPicker(
            value: _steps,
            steps: _maxSteps,
            minusKey: '${widget.keyPrefix}_minus',
            plusKey: '${widget.keyPrefix}_plus',
            onChanged: pickerEnabled
                ? (v) => setState(() {
                      _steps = v;
                      _message = null;
                    })
                : (v) {},
            label: (v) => fmtMoney(sym, v * _step),
            minHint: 'нужно ${fmtMoney(sym, shortfall)}',
            maxHint: 'максимум ${fmtMoney(sym, _maxSteps * _step)}',
            enabled: pickerEnabled,
          ),
          const SizedBox(height: 6),
          Text('СРОК КРЕДИТА', style: rText(9.5, ls: 1.3)),
          const SizedBox(height: 3),
          Row(
            children: [
              for (var i = 0; i < opts.length; i++) ...[
                if (i > 0) const SizedBox(width: 6),
                Expanded(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: pickerEnabled
                        ? () => setState(() {
                              _termIdx = i;
                              _message = null;
                            })
                        : null,
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 7),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: _termIdx == i ? InkColors.ink : (pickerEnabled ? InkColors.cream : InkColors.offBg),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: InkColors.ink, width: 2.5),
                      ),
                      child: Text('${opts[i]} мес.',
                          style: rText(10.5, color: _termIdx == i ? InkColors.gold : InkColors.ink, ls: 0.3)),
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 8),
          HardBox(
            color: InkColors.cream,
            radius: 10,
            border: 2.5,
            shadow: kShadowSm,
            padding: const EdgeInsets.fromLTRB(9, 7, 9, 4),
            child: Column(
              children: [
                DealRow('Сумма кредита', fmtMoney(sym, amount)),
                DealRow('Ставка', offer.approved ? '${offer.rate.toStringAsFixed(1)}% годовых' : '—'),
                DealRow('Срок', '$term мес.'),
                DealRow('Платёж в месяц', fmtMoney(sym, offer.monthlyPayment), bold: true, color: InkColors.red2),
                DealRow('Всего выплат', fmtMoney(sym, offer.totalPaid)),
                DealRow('Переплата', fmtMoney(sym, offer.overpayment)),
                const DashedLine(),
                DealRow('Наличные после покупки', fmtMoney(sym, g.cash + amount - widget.price), color: InkColors.green),
                DealRow('DTI после кредита', '${(offer.dtiAfter * 100).round()}% из ${(offer.maxDti * 100).round()}%'),
                DealRow('Платежи по всем долгам', '${(offer.debtServiceAfter * 100).round()}% из ${(offer.maxDebtService * 100).round()}%'),
              ],
            ),
          ),
          if (block != null) ...[
            const SizedBox(height: 7),
            _panelNotice(block, danger: true),
          ],
          if (_message != null) ...[
            const SizedBox(height: 7),
            _panelNotice(_message!, danger: true),
          ],
          const SizedBox(height: 8),
          HardButton(
            label: canConfirm ? 'ВЗЯТЬ КРЕДИТ И КУПИТЬ' : 'КРЕДИТ НЕДОСТУПЕН',
            fontSize: 12,
            letterSpacing: 0.7,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            onPressed: canConfirm
                ? () {
                    if (_submitting) return;
                    _submitting = true;
                    final ok = widget.onConfirm(amount, term);
                    if (ok) {
                      widget.onSuccess?.call();
                    } else {
                      _submitting = false;
                      setState(() {
                        _message = g.log.isNotEmpty ? g.log.last.text : 'Покупка не проведена.';
                      });
                    }
                  }
                : null,
          ),
        ],
      ),
    );
  }
}
