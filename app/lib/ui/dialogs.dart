import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../data/balance_data.dart';
import '../game/engine.dart';
import 'amount_picker.dart';
import 'credit_panel.dart';
import 'theme.dart';

ShapeBorder _paperShape() => RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(16),
      side: const BorderSide(color: InkColors.ink, width: 3),
    );

Widget _notice(String text, {bool danger = false}) => HardBox(
      color: danger ? const Color(0xFFF7D9D2) : InkColors.cream,
      radius: 8,
      border: 2.5,
      borderColor: danger ? InkColors.red2 : InkColors.ink,
      padding: const EdgeInsets.all(8),
      child: Text(text, style: kText(10, weight: FontWeight.w800, color: danger ? InkColors.red2 : InkColors.ink, height: 1.35)),
    );

// =====================================================================
// Кредит в банке: ползунок суммы, − / +, срок, платёж, переплата, DTI
// =====================================================================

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
  bool _submitting = false; // защита от двойного нажатия: заявка уходит один раз
  int _steps = 0;
  int _termIdx = 0;
  late double _step;
  late int _maxSteps;

  @override
  void initState() {
    super.initState();
    final g = widget.g;
    _step = math.max(1.0, (g.monthlyIncome * 0.25).roundToDouble());
    final maxAmount = g.bankLoan > 0.01 || !g.bankAvailable ? 0.0 : g.maxLoanAmount;
    _maxSteps = math.max(0, (maxAmount / _step).floor());
    if (_maxSteps > 0) {
      final want = (g.monthlyIncome * 2 / _step).round();
      _steps = want.clamp(1, _maxSteps);
    }
    final opts = Balance.loanTermOptionsMonths;
    final di = opts.indexOf(Balance.loanDefaultTermMonths);
    _termIdx = di >= 0 ? di : 0;
  }

  @override
  Widget build(BuildContext context) {
    final g = widget.g;
    final sym = g.c.symbol;
    final opts = Balance.loanTermOptionsMonths;
    final term = opts[_termIdx];
    final amount = _steps * _step;
    final offer = g.evaluateLoan(amount, termMonths: term);
    final reasons = <String>[];
    if (g.bankLoan > 0.01) {
      reasons.add('У вас уже есть действующий кредит банка: остаток ${fmtMoney(sym, g.bankLoan)}, платёж ${fmtMoney(sym, g.bankPayment)}/мес, осталось ${g.bankMonthsLeft} мес. Новый кредит — после погашения.');
    } else if (!g.bankAvailable) {
      reasons.add('В этой стране банковский кредит недоступен.');
    } else if (_maxSteps < 1) {
      reasons.add('Лимит DTI ${(g.maxDti * 100).round()}% не позволяет взять кредит: нагрузка уже ${(g.dtiNow * 100).round()}%. Помогут связи и харизма или погашение долга.');
    }
    if (reasons.isEmpty && !offer.approved) reasons.add(offer.reason);
    if (reasons.isEmpty && g.actionsLeft <= 0) reasons.add('Действия в этом месяце закончились — бросьте кубик, чтобы получить новые.');
    final canTake = reasons.isEmpty;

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
                  'DTI сейчас: ${(g.dtiNow * 100).round()}% из ${(g.maxDti * 100).round()}% · лимит суммы ${fmtMoney(sym, g.maxLoanAmount)}. '
                  'Правило банка: платёж по всем долгам после кредита ≤ ${(Balance.maxPti * 100).round()}% месячного дохода. '
                  'Кредит — не доход: платёж по графику списывается каждый месяц; при нехватке наличных — просрочка.${g.expanded ? ' Рейтинг ${g.creditRating.round()}/100 → ставка ×${g.ratingRateFactor.toStringAsFixed(2)}.' : ''}',
                  style: kText(10, weight: FontWeight.w700, height: 1.4),
                ),
              ),
              const SizedBox(height: 10),
              if (g.bankLoan > 0.01 || !g.bankAvailable || _maxSteps < 1)
                _notice(reasons.join(' '), danger: false)
              else ...[
                Text('СУММА КРЕДИТА', style: rText(10, ls: 1.4)),
                const SizedBox(height: 4),
                AmountPicker(
                  value: _steps,
                  steps: _maxSteps,
                  minusKey: 'loan_minus',
                  plusKey: 'loan_plus',
                  onChanged: (v) => setState(() {
                    _steps = v;
                    _message = null;
                  }),
                  label: (v) => '+${fmtMoney(sym, v * _step)}',
                  minHint: 'шаг ${fmtMoney(sym, _step)}',
                  maxHint: 'максимум ${fmtMoney(sym, _maxSteps * _step)}',
                  enabled: g.actionsLeft > 0,
                ),
                const SizedBox(height: 8),
                Text('СРОК', style: rText(10, ls: 1.4)),
                const SizedBox(height: 4),
                Row(
                  children: [
                    for (var i = 0; i < opts.length; i++) ...[
                      if (i > 0) const SizedBox(width: 6),
                      Expanded(
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => setState(() {
                            _termIdx = i;
                            _message = null;
                          }),
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: _termIdx == i ? InkColors.ink : InkColors.cream,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: InkColors.ink, width: 2.5),
                              boxShadow: _termIdx == i ? kShadowSm : null,
                            ),
                            child: Text(
                              '${opts[i]} мес.',
                              style: rText(11, color: _termIdx == i ? InkColors.gold : InkColors.ink, ls: 0.4),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 10),
                HardBox(
                  color: InkColors.cream,
                  radius: 10,
                  border: 2.5,
                  shadow: kShadowSm,
                  padding: const EdgeInsets.fromLTRB(10, 8, 10, 5),
                  child: Column(
                    children: [
                      DealRow('Сумма кредита', fmtMoney(sym, amount)),
                      DealRow('Ставка', '${offer.rate.toStringAsFixed(1)}% годовых'),
                      DealRow('Срок', '$term мес. (${(term / 12).toStringAsFixed(1)} г.)'),
                      DealRow('Платёж в месяц', fmtMoney(sym, offer.monthlyPayment), bold: true, color: InkColors.red2),
                      DealRow('Всего выплат', fmtMoney(sym, offer.totalPaid)),
                      DealRow('Переплата', fmtMoney(sym, offer.overpayment)),
                      const DashedLine(),
                      DealRow('Наличные после получения', fmtMoney(sym, g.cash + amount), color: InkColors.green),
                      DealRow('DTI после кредита', '${(offer.dtiAfter * 100).round()}% из ${(offer.maxDti * 100).round()}%'),
                      DealRow('Платёж / доход', '${(offer.paymentToIncome * 100).round()}%'),
                      DealRow('Платежи по всем долгам', '${(offer.debtServiceAfter * 100).round()}% из ${(offer.maxDebtService * 100).round()}%'),
                    ],
                  ),
                ),
                if (offer.approved && offer.paymentToIncome > 0.35) ...[
                  const SizedBox(height: 8),
                  _notice(
                    'Внимание: платёж займёт ${(offer.paymentToIncome * 100).round()}% дохода (выше 35%). '
                    'Любой сбой дохода приведёт к просрочке — уменьшите сумму или увеличьте срок.',
                    danger: true,
                  ),
                ],
                if (!offer.approved) ...[
                  const SizedBox(height: 8),
                  _notice(offer.reason, danger: true),
                ],
                if (g.actionsLeft <= 0) ...[
                  const SizedBox(height: 8),
                  _notice('Действия в этом месяце закончились — бросьте кубик, чтобы получить новые.', danger: true),
                ],
                const SizedBox(height: 6),
                Text(
                  'Проценты начисляются на остаток долга; платёж сначала гасит проценты, затем основной долг. '
                  'Досрочное погашение уменьшает остаток и пересчитывает платёж.',
                  style: kText(9, weight: FontWeight.w700, height: 1.35, color: InkColors.ink.withValues(alpha: 0.65)),
                ),
              ],
              if (_message != null) ...[
                const SizedBox(height: 8),
                _notice(_message!, danger: true),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text('ЗАКРЫТЬ', style: kText(11, color: InkColors.red2, weight: FontWeight.w900, ls: 1.2)),
        ),
        if (g.bankLoan <= 0.01 && g.bankAvailable && _maxSteps >= 1)
          HardButton(
            label: 'ВЗЯТЬ ${fmtMoney(sym, amount)}',
            fontSize: 12,
            letterSpacing: 0.8,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            onPressed: canTake
                ? () {
                    if (_submitting) return;
                    _submitting = true;
                    final ok = g.takeLoan(amount, termMonths: term);
                    if (ok) {
                      Navigator.of(context).pop();
                    } else {
                      _submitting = false;
                      setState(() => _message = g.log.isNotEmpty ? g.log.last.text : 'Банк отказал.');
                    }
                  }
                : null,
          ),
      ],
    );
  }
}

// =====================================================================
// Акции: количество, цена за акцию, сумма, остаток, портфель
// =====================================================================

Future<void> showStockDialog(BuildContext context, GameState g, {required bool buy}) {
  return showDialog<void>(context: context, builder: (_) => _StockDialog(g: g, buy: buy));
}

class _StockDialog extends StatefulWidget {
  final GameState g;
  final bool buy;
  const _StockDialog({required this.g, required this.buy});

  @override
  State<_StockDialog> createState() => _StockDialogState();
}

class _StockDialogState extends State<_StockDialog> {
  int _steps = 0;
  int _maxSteps = 0;
  late double _price;
  String? _message;
  bool _submitting = false; // подтверждение уходит один раз (preview → confirm → apply once)
  bool _showCredit = false; // встроенный блок «Взять кредит и продолжить» (v0.8)

  bool get _isBuy => widget.buy;

  @override
  void initState() {
    super.initState();
    final g = widget.g;
    _price = g.stockUnitPrice;
    if (_isBuy) {
      final cashCap = (g.cash / _price).floor();
      // С кредитом банка можно выбрать больше акций, чем наличных (v0.8, §7).
      final creditCap = g.bankAvailable && g.bankLoan <= 0.01 && g.actionsLeft > 0
          ? ((g.cash + g.maxLoanAmount) / _price).floor()
          : cashCap;
      _maxSteps = math.min(200, math.max(cashCap, creditCap));
      _steps = math.min(_maxSteps, 5);
    } else {
      _maxSteps = g.stocks <= 0.01 ? 0 : math.max(1, (g.stocks / _price).ceil());
      _steps = _maxSteps;
    }
  }

  double _amountFor(int steps) => _isBuy ? steps * _price : math.min(widget.g.stocks, steps * _price);

  @override
  Widget build(BuildContext context) {
    final g = widget.g;
    final sym = g.c.symbol;
    final amount = _amountFor(_steps);
    final spread = Balance.saleSpreadStocksPct / 100;
    final saleNow = amount * (1 - spread);
    final quote = g.previewStockTrade(buy: _isBuy, steps: _steps);
    final canConfirm = quote.canApply;
    final creditOption = _isBuy && amount > 0.01 && g.cash + 1e-6 < amount && g.bankAvailable;
    final reasons = <String>[];
    if (_maxSteps < 1) {
      reasons.add(_isBuy
          ? 'Недостаточно наличных на одну акцию (${fmtMoney(sym, _price)}). Доступно ${fmtMoney(sym, g.cash)}.'
          : 'В портфеле нет акций для продажи.');
    }
    if (g.actionsLeft <= 0) reasons.add('Действия в этом месяце закончились — бросьте кубик, чтобы получить новые.');

    return AlertDialog(
      backgroundColor: InkColors.paper,
      surfaceTintColor: Colors.transparent,
      shape: _paperShape(),
      titlePadding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
      contentPadding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
      actionsPadding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
      title: Row(
        children: [
          Expanded(child: Text(_isBuy ? 'КУПИТЬ АКЦИИ' : 'ПРОДАТЬ АКЦИИ', style: rText(19, ls: 1.0))),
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
              if (_maxSteps < 1)
                _notice(reasons.first)
              else ...[
                Text('КОЛИЧЕСТВО АКЦИЙ', style: rText(10, ls: 1.4)),
                const SizedBox(height: 4),
                AmountPicker(
                  value: _steps,
                  steps: _maxSteps,
                  minusKey: 'stock_minus',
                  plusKey: 'stock_plus',
                  onChanged: (v) => setState(() {
                    _steps = v;
                    _message = null;
                  }),
                  label: (v) => '$v шт · ${fmtMoney(sym, _amountFor(v))}',
                  minHint: 'цена за акцию ${fmtMoney(sym, _price)}',
                  maxHint: _isBuy ? 'максимум $_maxSteps шт' : 'в портфеле ${fmtMoney(sym, g.stocks)}',
                  enabled: g.actionsLeft > 0,
                ),
                const SizedBox(height: 8),
                HardBox(
                  color: InkColors.cream,
                  radius: 10,
                  border: 2.5,
                  shadow: kShadowSm,
                  padding: const EdgeInsets.fromLTRB(10, 8, 10, 5),
                  child: Column(
                    children: [
                      DealRow('Цена одной акции', fmtMoney(sym, _price)),
                      DealRow('Количество', '$_steps шт'),
                      DealRow(_isBuy ? 'Сумма покупки' : 'Сумма продажи', fmtMoney(sym, amount), bold: true),
                      DealRow('Комиссия за покупку', '0 (спред только при продаже)'),
                      const DashedLine(),
                      if (_isBuy) ...[
                        DealRow('Наличные после покупки', fmtMoney(sym, g.cash - amount), color: InkColors.green),
                        DealRow('Портфель после сделки', fmtMoney(sym, g.stocks + amount)),
                        DealRow('Если продать сразу', '${fmtMoney(sym, saleNow)} (спред ${(spread * 100).round()}%)'),
                      ] else ...[
                        DealRow('На счёт после продажи', fmtMoney(sym, g.cash + saleNow), color: InkColors.green),
                        DealRow('Спред ${(spread * 100).round()}%', '−${fmtMoney(sym, amount * spread)}'),
                        DealRow('Остаток портфеля', fmtMoney(sym, g.stocks - amount)),
                      ],
                    ],
                  ),
                ),
                if (_steps < 1) ...[
                  const SizedBox(height: 8),
                  _notice('Выберите количество: нажмите «+» или сдвиньте ползунок вправо.', danger: true),
                ],
                if (creditOption && !_showCredit) ...[
                  const SizedBox(height: 8),
                  _notice('Наличных не хватает: не достаёт ${fmtMoney(sym, amount - g.cash)}. Можно уменьшить количество, взять кредит банка или отказаться.', danger: false),
                  const SizedBox(height: 6),
                  HardButton(
                    label: 'ВЗЯТЬ КРЕДИТ И ПРОДОЛЖИТЬ',
                    fontSize: 11.5,
                    letterSpacing: 0.8,
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
                    onPressed: () => setState(() {
                      _showCredit = true;
                      _message = null;
                    }),
                  ),
                ],
                if (creditOption && _showCredit) ...[
                  const SizedBox(height: 8),
                  EmbeddedCreditPanel(
                    key: ValueKey('stock_credit_$_steps'),
                    g: g,
                    title: 'Покупка акций',
                    price: amount,
                    actionsNeeded: 2,
                    onCancel: () => setState(() => _showCredit = false),
                    onConfirm: (loanAmount, term) => g.purchaseWithLoan(quote: quote, loanAmount: loanAmount, termMonths: term),
                    onSuccess: () => Navigator.of(context).pop(),
                  ),
                ],
                if (g.actionsLeft <= 0) ...[
                  const SizedBox(height: 8),
                  _notice('Действия в этом месяце закончились — бросьте кубик, чтобы получить новые.', danger: true),
                ],
                const SizedBox(height: 6),
                Text(
                  'Спред ${(spread * 100).round()}% применяется один раз при продаже; дивиденды начисляются на стоимость портфеля (${Balance.stockDividendPct.round()}% годовых).',
                  style: kText(9, weight: FontWeight.w700, height: 1.35, color: InkColors.ink.withValues(alpha: 0.65)),
                ),
              ],
              if (_message != null) ...[
                const SizedBox(height: 8),
                _notice(_message!, danger: true),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text('ЗАКРЫТЬ', style: kText(11, color: InkColors.red2, weight: FontWeight.w900, ls: 1.2)),
        ),
        if (_maxSteps >= 1)
          HardButton(
            label: _isBuy ? 'КУПИТЬ ЗА ${fmtMoney(sym, amount)}' : 'ПРОДАТЬ ЗА ${fmtMoney(sym, saleNow)}',
            fontSize: 12,
            letterSpacing: 0.6,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            onPressed: canConfirm
                ? () {
                    if (_submitting) return;
                    _submitting = true;
                    if (g.confirmTrade(quote)) {
                      Navigator.of(context).pop();
                    } else {
                      _submitting = false;
                      setState(() => _message = g.log.isNotEmpty ? g.log.last.text : (quote.blockReason ?? 'Сделка не проведена.'));
                    }
                  }
                : null,
          ),
      ],
    );
  }
}

// =====================================================================
// Золото / валюта: сумма, − / +, оценка продажи со спредом
// =====================================================================

Future<void> showGoldDialog(BuildContext context, GameState g, {required bool buy}) {
  return showDialog<void>(context: context, builder: (_) => _GoldDialog(g: g, buy: buy));
}

class _GoldDialog extends StatefulWidget {
  final GameState g;
  final bool buy;
  const _GoldDialog({required this.g, required this.buy});

  @override
  State<_GoldDialog> createState() => _GoldDialogState();
}

class _GoldDialogState extends State<_GoldDialog> {
  int _steps = 0;
  int _maxSteps = 0;
  late double _step;
  String? _message;
  bool _submitting = false; // подтверждение уходит один раз (preview → confirm → apply once)
  bool _showCredit = false; // встроенный блок «Взять кредит и продолжить» (v0.8)

  bool get _isBuy => widget.buy;

  @override
  void initState() {
    super.initState();
    final g = widget.g;
    _step = g.tradeStep;
    if (_isBuy) {
      final cashCap = (g.cash / _step).floor();
      // С кредитом банка можно выбрать больше, чем наличных (v0.8, §7).
      final creditCap = g.bankAvailable && g.bankLoan <= 0.01 && g.actionsLeft > 0
          ? ((g.cash + g.maxLoanAmount) / _step).floor()
          : cashCap;
      _maxSteps = math.min(400, math.max(cashCap, creditCap));
      _steps = math.min(_maxSteps, 2);
    } else {
      _maxSteps = g.gold <= 0.01 ? 0 : math.max(1, math.min(400, (g.gold / _step).ceil()));
      _steps = _maxSteps;
    }
  }

  double _amountFor(int steps) => _isBuy ? steps * _step : math.min(widget.g.gold, steps * _step);

  @override
  Widget build(BuildContext context) {
    final g = widget.g;
    final sym = g.c.symbol;
    final amount = _amountFor(_steps);
    final spread = Balance.saleSpreadGoldPct / 100;
    final saleNow = amount * (1 - spread);
    final quote = g.previewGoldTrade(buy: _isBuy, steps: _steps);
    final canConfirm = quote.canApply;
    final creditOption = _isBuy && amount > 0.01 && g.cash + 1e-6 < amount && g.bankAvailable;

    return AlertDialog(
      backgroundColor: InkColors.paper,
      surfaceTintColor: Colors.transparent,
      shape: _paperShape(),
      titlePadding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
      contentPadding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
      actionsPadding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
      title: Row(
        children: [
          Expanded(child: Text(_isBuy ? 'КУПИТЬ ЗОЛОТО/ВАЛЮТУ' : 'ПРОДАТЬ ЗОЛОТО/ВАЛЮТУ', style: rText(17, ls: 0.8))),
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
              if (_maxSteps < 1)
                _notice(_isBuy
                    ? 'Недостаточно наличных: минимум ${fmtMoney(sym, _step)}.'
                    : 'Золота и валюты нет — продавать нечего.')
              else ...[
                Text(_isBuy ? 'СУММА ПОКУПКИ' : 'СУММА ПРОДАЖИ', style: rText(10, ls: 1.4)),
                const SizedBox(height: 4),
                AmountPicker(
                  value: _steps,
                  steps: _maxSteps,
                  minusKey: 'gold_minus',
                  plusKey: 'gold_plus',
                  onChanged: (v) => setState(() {
                    _steps = v;
                    _message = null;
                  }),
                  label: (v) => fmtMoney(sym, _amountFor(v)),
                  minHint: 'шаг ${fmtMoney(sym, _step)}',
                  maxHint: _isBuy ? 'в наличии ${fmtMoney(sym, g.cash)}' : 'в золоте ${fmtMoney(sym, g.gold)}',
                  enabled: g.actionsLeft > 0,
                ),
                const SizedBox(height: 8),
                HardBox(
                  color: InkColors.cream,
                  radius: 10,
                  border: 2.5,
                  shadow: kShadowSm,
                  padding: const EdgeInsets.fromLTRB(10, 8, 10, 5),
                  child: Column(
                    children: [
                      DealRow(_isBuy ? 'Сумма покупки' : 'Сумма продажи', fmtMoney(sym, amount), bold: true),
                      DealRow('Комиссия за покупку', '0 (спред только при продаже)'),
                      const DashedLine(),
                      if (_isBuy) ...[
                        DealRow('Наличные после покупки', fmtMoney(sym, g.cash - amount), color: InkColors.green),
                        DealRow('Золото/валюта после сделки', fmtMoney(sym, g.gold + amount)),
                        DealRow('Если продать сразу', '${fmtMoney(sym, saleNow)} (спред ${(spread * 100).round()}%)'),
                      ] else ...[
                        DealRow('Спред ${(spread * 100).round()}%', '−${fmtMoney(sym, amount * spread)}'),
                        DealRow('На счёт после продажи', fmtMoney(sym, g.cash + saleNow), color: InkColors.green),
                        DealRow('Остаток золота/валюты', fmtMoney(sym, g.gold - amount)),
                      ],
                    ],
                  ),
                ),
                if (_steps < 1) ...[
                  const SizedBox(height: 8),
                  _notice('Выберите сумму: нажмите «+» или сдвиньте ползунок вправо.', danger: true),
                ],
                if (creditOption && !_showCredit) ...[
                  const SizedBox(height: 8),
                  _notice('Наличных не хватает: не достаёт ${fmtMoney(sym, amount - g.cash)}. Можно уменьшить сумму, взять кредит банка или отказаться.', danger: false),
                  const SizedBox(height: 6),
                  HardButton(
                    label: 'ВЗЯТЬ КРЕДИТ И ПРОДОЛЖИТЬ',
                    fontSize: 11.5,
                    letterSpacing: 0.8,
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
                    onPressed: () => setState(() {
                      _showCredit = true;
                      _message = null;
                    }),
                  ),
                ],
                if (creditOption && _showCredit) ...[
                  const SizedBox(height: 8),
                  EmbeddedCreditPanel(
                    key: ValueKey('gold_credit_$_steps'),
                    g: g,
                    title: 'Покупка золота/валюты',
                    price: amount,
                    actionsNeeded: 2,
                    onCancel: () => setState(() => _showCredit = false),
                    onConfirm: (loanAmount, term) => g.purchaseWithLoan(quote: quote, loanAmount: loanAmount, termMonths: term),
                    onSuccess: () => Navigator.of(context).pop(),
                  ),
                ],
                if (g.actionsLeft <= 0) ...[
                  const SizedBox(height: 8),
                  _notice('Действия в этом месяце закончились — бросьте кубик, чтобы получить новые.', danger: true),
                ],
                const SizedBox(height: 6),
                Text(
                  'Золото/валюта защищают от девальвации: курс следует FX-индексу ×${g.fxIndex.toStringAsFixed(2)}. Спред ${(spread * 100).round()}% — один раз при продаже.',
                  style: kText(9, weight: FontWeight.w700, height: 1.35, color: InkColors.ink.withValues(alpha: 0.65)),
                ),
              ],
              if (_message != null) ...[
                const SizedBox(height: 8),
                _notice(_message!, danger: true),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text('ЗАКРЫТЬ', style: kText(11, color: InkColors.red2, weight: FontWeight.w900, ls: 1.2)),
        ),
        if (_maxSteps >= 1)
          HardButton(
            label: _isBuy ? 'КУПИТЬ ЗА ${fmtMoney(sym, amount)}' : 'ПРОДАТЬ ЗА ${fmtMoney(sym, saleNow)}',
            fontSize: 12,
            letterSpacing: 0.6,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            onPressed: canConfirm
                ? () {
                    if (_submitting) return;
                    _submitting = true;
                    if (g.confirmTrade(quote)) {
                      Navigator.of(context).pop();
                    } else {
                      _submitting = false;
                      setState(() => _message = g.log.isNotEmpty ? g.log.last.text : (quote.blockReason ?? 'Сделка не проведена.'));
                    }
                  }
                : null,
          ),
      ],
    );
  }
}

// =====================================================================
// Каталог бизнесов: 7 видов с ценой, прибылью, риском и навыком
// =====================================================================

Future<void> showBusinessCatalogDialog(BuildContext context, GameState g) {
  return showDialog<void>(context: context, builder: (_) => _BusinessCatalogDialog(g: g));
}

class _BusinessCatalogDialog extends StatefulWidget {
  final GameState g;
  const _BusinessCatalogDialog({required this.g});

  @override
  State<_BusinessCatalogDialog> createState() => _BusinessCatalogDialogState();
}

class _BusinessCatalogDialogState extends State<_BusinessCatalogDialog> {
  String? _message;
  BusinessKind? _creditKind; // вид, который покупается в кредит (встроенный блок §7)

  @override
  Widget build(BuildContext context) {
    final g = widget.g;
    final sym = g.c.symbol;
    return AlertDialog(
      backgroundColor: InkColors.paper,
      surfaceTintColor: Colors.transparent,
      shape: _paperShape(),
      titlePadding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
      contentPadding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
      actionsPadding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
      title: Row(
        children: [
          Expanded(child: Text('БИЗНЕСЫ', style: rText(20, ls: 1.2))),
          PillTag('ДЕЙСТВИЯ ${g.actionsLeft}/${Balance.actionsPerMonth}', bg: g.actionsLeft > 0 ? InkColors.gold : InkColors.paper3),
        ],
      ),
      content: SizedBox(
        width: 350,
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
                  'Прибыль показана чистой — после операционных расходов, до личных налогов. '
                  'Наличные: ${fmtMoney(sym, g.cash)} · пассив бизнесов ≈ ${fmtMoney(sym, g.businessMonthlyExpected)}/мес.\n'
                  'Каждый бизнес требует 1 действие и полной оплаты наличными; кнопка «КУПИТЬ» активна, когда хватает наличных и есть действие. '
                  'Если наличных не хватает, доступна покупка «В КРЕДИТ» — 2 действия (кредит банка + покупка) одной транзакцией.',
                  style: kText(9.5, weight: FontWeight.w700, height: 1.4),
                ),
              ),
              if (!g.businessAvailable) ...[
                const SizedBox(height: 8),
                _notice('В этой стране частный бизнес недоступен.'),
              ],
              if (g.actionsLeft <= 0) ...[
                const SizedBox(height: 8),
                _notice('Действия в этом месяце закончились — бросьте кубик, чтобы получить новые.', danger: true),
              ],
              if (_creditKind != null) ...[
                const SizedBox(height: 8),
                EmbeddedCreditPanel(
                  key: ValueKey('biz_credit_${_creditKind!.name}'),
                  g: g,
                  title: 'Бизнес «${_creditKind!.ruName}»',
                  price: g.businessPriceOf(_creditKind!),
                  actionsNeeded: 2,
                  onCancel: () => setState(() => _creditKind = null),
                  onConfirm: (loanAmount, term) => g.purchaseWithLoan(
                    quote: g.previewBusinessPurchase(_creditKind!),
                    loanAmount: loanAmount,
                    termMonths: term,
                  ),
                  onSuccess: () => Navigator.of(context).pop(),
                ),
              ],
              const SizedBox(height: 8),
              for (final kind in BusinessKind.values) _card(kind, sym),
              if (_message != null) ...[
                const SizedBox(height: 4),
                _notice(_message!, danger: true),
              ],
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

  Widget _card(BusinessKind kind, String sym) {
    final g = widget.g;
    final price = g.businessPriceOf(kind);
    final rate = g.businessBaseRatePct(kind);
    final range = g.businessMonthlyRange(kind, price);
    final expected = price * rate / 100 * Balance.businessRampFactor[kind.index];
    final owned = g.businesses.where((b) => b.kind == kind).length;
    final quote = g.previewBusinessPurchase(kind);
    final canBuy = quote.canApply;
    final creditEligible = g.businessAvailable && g.actionsLeft > 0 && g.cash + 1e-6 < price && g.bankAvailable && g.bankLoan <= 0.01;
    final active = canBuy || creditEligible;
    final skill = kind.skill;
    final ramp = Balance.businessRampMonths[kind.index];
    final sub = [
      'риск ${kind.riskLabel} · навык «${skill.ruName}» +${Balance.businessSkillBonusPct[kind.index]} п.п./мес за 1.0',
      if (ramp > 0) 'запуск: первые $ramp мес. только ${(Balance.businessRampFactor[kind.index] * 100).round()}% прибыли',
    ].join(' · ');
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: HardBox(
        color: active ? InkColors.cream : InkColors.offBg,
        radius: 10,
        border: 2.5,
        shadow: active ? kShadowMd : null,
        padding: const EdgeInsets.all(9),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(child: Text(kind.shortName, style: rText(12, ls: 0.6, height: 1.1))),
                if (owned > 0) PillTag('У ВАС: $owned', bg: InkColors.teal, fg: Colors.white),
              ],
            ),
            const SizedBox(height: 3),
            Text(kind.hint, style: kText(9, weight: FontWeight.w700, color: const Color(0xFF6B5C3E), height: 1.3)),
            const SizedBox(height: 5),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Цена: ${fmtMoney(sym, price)}', style: kText(10, weight: FontWeight.w900, height: 1.3)),
                      Text(
                        'Прибыль ≈ ${fmtMoney(sym, expected)}/мес',
                        style: kText(9.5, weight: FontWeight.w800, color: InkColors.teal2, height: 1.3),
                      ),
                      Text(
                        'Диапазон ${fmtMoney(sym, range[0])}…${fmtMoney(sym, range[1])}',
                        style: kText(9.5, weight: FontWeight.w800, color: InkColors.teal2, height: 1.3),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                MiniButton(
                  label: canBuy ? (owned > 0 ? 'ЕЩЁ' : 'КУПИТЬ') : (creditEligible ? 'В КРЕДИТ' : (owned > 0 ? 'ЕЩЁ' : 'КУПИТЬ')),
                  fontSize: 10,
                  color: InkColors.teal,
                  bottomColor: InkColors.teal2,
                  onPressed: canBuy
                      ? () {
                          final before = g.businesses.length;
                          setState(() {
                            final ok = quote.applied || g.confirmTrade(quote);
                            _message = ok && g.businesses.length > before
                                ? null
                                : (quote.blockReason ?? (g.log.isNotEmpty ? g.log.last.text : 'Сделка не проведена.'));
                          });
                        }
                      : (creditEligible
                          ? () => setState(() {
                                _creditKind = kind;
                                _message = null;
                              })
                          : null),
                ),
              ],
            ),
            const SizedBox(height: 3),
            Text(sub, style: kText(8.5, weight: FontWeight.w700, color: InkColors.ink.withValues(alpha: 0.7), height: 1.3)),
          ],
        ),
      ),
    );
  }
}

// =====================================================================
// Автомобиль (v0.8): 3 класса, амортизация, содержание, подработки такси/курьер
// =====================================================================

Future<void> showCarDialog(BuildContext context, GameState g) {
  return showDialog<void>(context: context, builder: (_) => _CarDialog(g: g));
}

class _CarDialog extends StatefulWidget {
  final GameState g;
  const _CarDialog({required this.g});

  @override
  State<_CarDialog> createState() => _CarDialogState();
}

class _CarDialogState extends State<_CarDialog> {
  CarClass _cls = CarClass.economy;
  bool _showCredit = false;
  bool _submitting = false;
  String? _message;

  @override
  Widget build(BuildContext context) {
    final g = widget.g;
    final sym = g.c.symbol;
    final price = g.carPriceOf(_cls);
    final quote = g.previewCarPurchase(_cls);
    final creditOption = !g.hasCar && g.cash + 1e-6 < price && g.bankAvailable && g.actionsLeft > 0;
    final depPct = Balance.carDepreciationAnnualPct[_cls.index].round();

    return AlertDialog(
      backgroundColor: InkColors.paper,
      surfaceTintColor: Colors.transparent,
      shape: _paperShape(),
      titlePadding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
      contentPadding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
      actionsPadding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
      title: Row(
        children: [
          Expanded(child: Text('АВТОМОБИЛЬ', style: rText(20, ls: 1.2))),
          PillTag('ДЕЙСТВИЯ ${g.actionsLeft}/${Balance.actionsPerMonth}', bg: g.actionsLeft > 0 ? InkColors.gold : InkColors.paper3),
        ],
      ),
      content: SizedBox(
        width: 350,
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
                  'Авто — потребительский актив, а не инвестиция: содержание ${Balance.carOwnershipCostPct.round()}% стоимости в год и амортизация '
                  '−${Balance.carDepreciationAnnualPct.map((e) => e.round()).join(' / −')}% в год (эконом / универсал / дорогая). '
                  'Заработать на машине можно только действиями: такси или курьер (1 действие, Инициатива ≥ ${Balance.carSidejobInitiativeThreshold.round()} → +${(Balance.carSidejobInitiativeBonusShare * 100).round()}% к чистому).',
                  style: kText(9.5, weight: FontWeight.w700, height: 1.4),
                ),
              ),
              const SizedBox(height: 8),
              for (final cls in CarClass.values) ...[
                _classCard(cls, sym, selected: cls == _cls),
                const SizedBox(height: 6),
              ],
              HardBox(
                color: InkColors.cream,
                radius: 10,
                border: 2.5,
                shadow: kShadowSm,
                padding: const EdgeInsets.fromLTRB(10, 8, 10, 5),
                child: Column(
                  children: [
                    DealRow('Цена «${_cls.ruName}»', fmtMoney(sym, price), bold: true),
                    DealRow('Содержание', '${fmtMoney(sym, price * Balance.carOwnershipCostPct / 100 / 12)}/мес (${Balance.carOwnershipCostPct.round()}%/год)'),
                    DealRow('Амортизация', '−$depPct% в год'),
                    DealRow('Такси: чистыми за действие', fmtMoney(sym, g.taxiNet), color: InkColors.green),
                    DealRow('Курьер: чистыми за действие', fmtMoney(sym, g.courierNet), color: InkColors.green),
                    const DashedLine(),
                    DealRow('Наличные после покупки', fmtMoney(sym, g.cash - price), color: g.cash >= price ? InkColors.green : InkColors.red2),
                    if (g.expanded) DealRow('Полис «Авто» и ДТП', 'доступны в expanded'),
                  ],
                ),
              ),
              if (g.hasCar) ...[
                const SizedBox(height: 8),
                _notice('Автомобиль уже есть — второй не нужен.', danger: true),
              ] else if (g.actionsLeft <= 0) ...[
                const SizedBox(height: 8),
                _notice('Действия в этом месяце закончились — бросьте кубик, чтобы получить новые.', danger: true),
              ] else if (creditOption && !_showCredit) ...[
                const SizedBox(height: 8),
                _notice('Наличных не хватает: не достаёт ${fmtMoney(sym, price - g.cash)}. Можно выбрать класс дешевле, взять кредит банка или отказаться.', danger: false),
                const SizedBox(height: 6),
                HardButton(
                  label: 'ВЗЯТЬ КРЕДИТ И ПРОДОЛЖИТЬ',
                  fontSize: 11.5,
                  letterSpacing: 0.8,
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
                  onPressed: () => setState(() {
                    _showCredit = true;
                    _message = null;
                  }),
                ),
              ] else if (!g.hasCar && g.cash + 1e-6 < price && !g.bankAvailable) ...[
                const SizedBox(height: 8),
                _notice('Наличных не хватает, а банковский кредит в этой стране недоступен — выберите класс дешевле.', danger: true),
              ],
              if (creditOption && _showCredit && !g.hasCar) ...[
                const SizedBox(height: 8),
                EmbeddedCreditPanel(
                  key: ValueKey('car_credit_${_cls.name}'),
                  g: g,
                  title: 'Автомобиль «${_cls.ruName}»',
                  price: price,
                  actionsNeeded: 2,
                  onCancel: () => setState(() => _showCredit = false),
                  onConfirm: (loanAmount, term) => g.purchaseWithLoan(
                    quote: g.previewCarPurchase(_cls),
                    loanAmount: loanAmount,
                    termMonths: term,
                  ),
                  onSuccess: () => Navigator.of(context).pop(),
                ),
              ],
              if (_message != null) ...[
                const SizedBox(height: 8),
                _notice(_message!, danger: true),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text('ЗАКРЫТЬ', style: kText(11, color: InkColors.red2, weight: FontWeight.w900, ls: 1.2)),
        ),
        if (!g.hasCar)
          HardButton(
            label: 'КУПИТЬ ЗА ${fmtMoney(sym, price)}',
            fontSize: 12,
            letterSpacing: 0.6,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            onPressed: quote.canApply
                ? () {
                    if (_submitting) return;
                    _submitting = true;
                    if (g.confirmTrade(quote)) {
                      Navigator.of(context).pop();
                    } else {
                      _submitting = false;
                      setState(() => _message = g.log.isNotEmpty ? g.log.last.text : (quote.blockReason ?? 'Сделка не проведена.'));
                    }
                  }
                : null,
          ),
      ],
    );
  }

  Widget _classCard(CarClass cls, String sym, {required bool selected}) {
    final g = widget.g;
    final price = g.carPriceOf(cls);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => setState(() {
        _cls = cls;
        _showCredit = false;
        _message = null;
      }),
      child: Container(
        padding: const EdgeInsets.all(9),
        decoration: BoxDecoration(
          color: selected ? InkColors.ink : InkColors.cream,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: InkColors.ink, width: 2.5),
          boxShadow: selected ? kShadowSm : null,
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(cls.ruName.toUpperCase(), style: rText(12, ls: 0.8, color: selected ? InkColors.gold : InkColors.ink, height: 1.15)),
                  const SizedBox(height: 2),
                  Text(cls.hint, style: kText(8.5, weight: FontWeight.w700, color: selected ? InkColors.paper : const Color(0xFF6B5C3E), height: 1.3)),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(fmtMoney(sym, price), style: mText(11, color: selected ? InkColors.gold : InkColors.ink)),
                Text('−${Balance.carDepreciationAnnualPct[cls.index].round()}%/год', style: kText(8.5, weight: FontWeight.w800, color: selected ? InkColors.paper : const Color(0xFF6B5C3E))),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// =====================================================================
// Словарь терминов (режим обучения)
// =====================================================================

Future<void> showGlossaryDialog(BuildContext context) {
  const terms = <(String, String)>[
    (
      'Инфляция',
      'Обесценивание денег: цены растут, на ту же сумму можно купить меньше. В игре доход индексируется на 0.7× инфляции с задержкой 2 мес., расходы — на 1.0×.'
    ),
    (
      'Ликвидность',
      'Насколько быстро актив превращается в наличные без потери стоимости. Наличные ликвидны, квартира и бизнес — нет; акции и золото продаются со спредом.'
    ),
    ('Спред', 'Разница между ценой покупки и продажи. В игре: акции 5%, золото/валюта 3%, досрочное снятие вклада 1%.'),
    (
      'Франшиза',
      'Часть ущерба при страховом случае, которую платит сам застрахованный (5% оклада). Полис платит только сверх неё и не больше лимита (1 оклад).'
    ),
    (
      'Долговая нагрузка (DTI)',
      'Отношение долгов к доходу. Банк ограничивает DTI: 35% + 35% × (Связи+Харизма)/2 / 10. Ипотека проверяется отдельно через PTI ≤ 40%.'
    ),
    (
      'Процентная ставка',
      'Плата за пользование деньгами за год. Вклад приносит %, кредит и карта забирают; 32% годовых по карте — это ≈2.7% в месяц.'
    ),
    (
      'Подушка безопасности',
      'Запас наличных (и конверт «Подушка» в расширенном режиме) на 3–6 месяцев расходов: защищает от просрочек и вынужденных продаж активов.'
    ),
    (
      'Диверсификация',
      'Распределение денег между разными активами (вклад, акции, золото, недвижимость, бизнес), чтобы падение одного не обнулило капитал.'
    ),
    (
      'Аннуитет',
      'Платёж по кредиту равными суммами: сначала больше процентов, потом больше основного долга. Чем длиннее срок, тем меньше платёж, но больше переплата.'
    ),
  ];
  return showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: InkColors.paper,
      surfaceTintColor: Colors.transparent,
      shape: _paperShape(),
      title: Text('СЛОВАРЬ', style: rText(20, ls: 1.2)),
      content: SizedBox(
        width: 340,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final (term, text) in terms)
                Padding(
                  padding: const EdgeInsets.only(bottom: 9),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(term.toUpperCase(), style: rText(11, ls: 0.6)),
                      const SizedBox(height: 2),
                      Text(text, style: kText(10, weight: FontWeight.w700, height: 1.4)),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(),
          child: Text('ЗАКРЫТЬ', style: kText(11, color: InkColors.red2, weight: FontWeight.w900, ls: 1.2)),
        ),
      ],
    ),
  );
}

// =====================================================================
// Сделки v1.0 (U-7): продажа бизнеса, венчурный раунд, флип недвижимости
// Схема как у остальных сделок: preview → confirm → apply once.
// =====================================================================

/// Кнопка подтверждения сделки: защита от двойного нажатия ([busy] → null).
Widget _dealConfirm({
  required String label,
  required bool busy,
  required VoidCallback? onPressed,
  Color color = InkColors.teal,
  Color bottomColor = InkColors.teal2,
}) =>
    MiniButton(
      label: label,
      expand: true,
      fontSize: 11,
      color: color,
      bottomColor: bottomColor,
      onPressed: busy ? null : onPressed,
    );

Widget _dealIntro(String text) => HardBox(
      color: InkColors.cream,
      radius: 10,
      border: 2.5,
      shadow: kShadowSm,
      padding: const EdgeInsets.all(9),
      child: Text(text, style: kText(9.5, weight: FontWeight.w700, height: 1.4)),
    );

// ---------- Продать бизнес (14× месячной прибыли) ----------

Future<void> showSellBusinessDialog(BuildContext context, GameState g) {
  return showDialog<void>(context: context, builder: (_) => _SellBusinessDialog(g: g));
}

class _SellBusinessDialog extends StatefulWidget {
  final GameState g;
  const _SellBusinessDialog({required this.g});

  @override
  State<_SellBusinessDialog> createState() => _SellBusinessDialogState();
}

class _SellBusinessDialogState extends State<_SellBusinessDialog> {
  String? _message;
  bool _busy = false; // подтверждение уходит один раз

  @override
  Widget build(BuildContext context) {
    final g = widget.g;
    final sym = g.c.symbol;
    return AlertDialog(
      backgroundColor: InkColors.paper,
      surfaceTintColor: Colors.transparent,
      shape: _paperShape(),
      titlePadding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
      contentPadding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
      actionsPadding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
      title: Row(
        children: [
          Expanded(child: Text('ПРОДАТЬ БИЗНЕС', style: rText(18, ls: 1))),
          PillTag('90–95% ЦЕНЫ', bg: InkColors.teal, fg: Colors.white),
        ],
      ),
      content: SizedBox(
        width: 350,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _dealIntro(
                'Продажа по цене ≈90% от вложения (B-4), потолок — 95% вложения при любой прокачке; налог на прирост платится только с выгоды. '
                'Действие не тратится (0), сделка уходит один раз по кнопке подтверждения.',
              ),
              if (g.businesses.isEmpty) ...[
                const SizedBox(height: 8),
                _notice('Продавать нечего — портфель бизнесов пуст.'),
              ],
              const SizedBox(height: 8),
              for (var i = 0; i < g.businesses.length; i++) _card(i, sym),
              if (_message != null) ...[
                const SizedBox(height: 4),
                _notice(_message!, danger: true),
              ],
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

  Widget _card(int i, String sym) {
    final g = widget.g;
    final b = g.businesses[i];
    final price = g.businessSalePriceOf(b);
    final gain = math.max(0.0, price - b.value * (1 - b.investorStake));
    final tax = gain * g.capitalGainsTaxRate;
    final net = price - tax;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: HardBox(
        color: InkColors.cream,
        radius: 10,
        border: 2.5,
        shadow: kShadowMd,
        padding: const EdgeInsets.all(9),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('${b.kind.shortName} · куплен за ${fmtMoney(sym, b.value)}', style: rText(11, ls: 0.6, height: 1.15)),
            const SizedBox(height: 4),
            DealRow('Цена (до 95% вложения)', fmtMoney(sym, price), bold: true),
            DealRow('Налог на прирост', '−${fmtMoney(sym, tax)}', color: InkColors.red2),
            DealRow('На счёт', fmtMoney(sym, net), bold: true, color: InkColors.green),
            DealRow('Цена в действиях', 'не тратится (0)'),
            DealRow('Инвестор в раунде', '${(b.investorStake * 100).round()}%'),
            const SizedBox(height: 6),
            _dealConfirm(
              label: 'ПРОДАТЬ ЗА ${fmtMoney(sym, net)}',
              busy: _busy,
              onPressed: () {
                if (_busy) return;
                _busy = true;
                final before = g.businesses.length;
                g.sellBusiness(i);
                if (g.businesses.length < before) {
                  Navigator.of(context).pop();
                  return;
                }
                _busy = false;
                setState(() => _message = g.log.isNotEmpty ? g.log.last.text : 'Сделка не проведена.');
              },
            ),
          ],
        ),
      ),
    );
  }
}

// ---------- Венчурный раунд (20% доли) ----------

Future<void> showVentureDialog(BuildContext context, GameState g) {
  return showDialog<void>(context: context, builder: (_) => _VentureDialog(g: g));
}

class _VentureDialog extends StatefulWidget {
  final GameState g;
  const _VentureDialog({required this.g});

  @override
  State<_VentureDialog> createState() => _VentureDialogState();
}

class _VentureDialogState extends State<_VentureDialog> {
  String? _message;
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    final g = widget.g;
    final sym = g.c.symbol;
    final stake = Balance.dealsVentureStakeShare;
    return AlertDialog(
      backgroundColor: InkColors.paper,
      surfaceTintColor: Colors.transparent,
      shape: _paperShape(),
      titlePadding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
      contentPadding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
      actionsPadding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
      title: Row(
        children: [
          Expanded(child: Text('ВЕНЧУРНЫЙ РАУНД', style: rText(18, ls: 1))),
          PillTag('${(stake * 100).round()}% ДОЛИ', bg: InkColors.purple, fg: Colors.white),
        ],
      ),
      content: SizedBox(
        width: 350,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _dealIntro(
                'Инвестор оценивает бизнес в ${Balance.dealsVentureProfitMultiple.toStringAsFixed(0)}× месячной прибыли и покупает '
                '${(stake * 100).round()}%: деньги сразу на счёт, прибыль бизнеса навсегда уменьшается на эту долю. Действие не тратится (0).',
              ),
              if (g.businesses.isEmpty) ...[
                const SizedBox(height: 8),
                _notice('Раунд проводить нечего — портфель бизнесов пуст.'),
              ],
              const SizedBox(height: 8),
              for (var i = 0; i < g.businesses.length; i++) _card(i, sym),
              if (_message != null) ...[
                const SizedBox(height: 4),
                _notice(_message!, danger: true),
              ],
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

  Widget _card(int i, String sym) {
    final g = widget.g;
    final b = g.businesses[i];
    final stake = Balance.dealsVentureStakeShare;
    final valuation = Balance.dealsVentureProfitMultiple * g.businessExpectedMonthly(b, withBoost: false);
    final proceeds = valuation * stake;
    final room = b.investorStake + stake <= 1.0 + 1e-9;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: HardBox(
        color: room ? InkColors.cream : InkColors.offBg,
        radius: 10,
        border: 2.5,
        shadow: room ? kShadowMd : null,
        padding: const EdgeInsets.all(9),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('${b.kind.shortName} · доля инвестора ${(b.investorStake * 100).round()}%', style: rText(11, ls: 0.6, height: 1.15)),
            const SizedBox(height: 4),
            DealRow('Оценка (${Balance.dealsVentureProfitMultiple.toStringAsFixed(0)}× прибыли)', fmtMoney(sym, valuation), bold: true),
            DealRow('На счёт', fmtMoney(sym, proceeds), bold: true, color: InkColors.green),
            DealRow('Прибыль бизнеса', '−${(stake * 100).round()}% навсегда', color: InkColors.red2),
            DealRow('Цена в действиях', 'не тратится (0)'),
            const SizedBox(height: 6),
            room
                ? _dealConfirm(
                    label: 'ПРИВЛЕЧЬ ${fmtMoney(sym, proceeds)}',
                    busy: _busy,
                    color: InkColors.purple,
                    bottomColor: InkColors.purple2,
                    onPressed: () {
                      if (_busy) return;
                      _busy = true;
                      final got = g.raiseVenture(index: i);
                      if (got > 0.01) {
                        Navigator.of(context).pop();
                        return;
                      }
                      _busy = false;
                      setState(() => _message = g.log.isNotEmpty ? g.log.last.text : 'Раунд не прошёл.');
                    },
                  )
                : _dealConfirm(label: 'ДОЛЯ ИНВЕСТОРА УЖЕ 100%', busy: true, onPressed: null),
          ],
        ),
      ),
    );
  }
}

// ---------- Флип недвижимости ----------

Future<void> showFlipDialog(BuildContext context, GameState g) {
  return showDialog<void>(context: context, builder: (_) => _FlipDialog(g: g));
}

class _FlipDialog extends StatefulWidget {
  final GameState g;
  const _FlipDialog({required this.g});

  @override
  State<_FlipDialog> createState() => _FlipDialogState();
}

class _FlipDialogState extends State<_FlipDialog> {
  String? _message;
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    final g = widget.g;
    final sym = g.c.symbol;
    final price = g.homePrice * Balance.dealsFlipDiscountShare;
    final sale = price * (1 + Balance.dealsFlipProfitPct / 100);
    final hold = Balance.dealsFlipHoldMonths;
    final discount = ((1 - Balance.dealsFlipDiscountShare) * 100).round();
    final canTake = g.cash + 1e-6 >= price && g.flipValue <= 0.01 && g.flipMonths <= 0 && !_busy;
    return AlertDialog(
      backgroundColor: InkColors.paper,
      surfaceTintColor: Colors.transparent,
      shape: _paperShape(),
      titlePadding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
      contentPadding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
      actionsPadding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
      title: Row(
        children: [
          Expanded(child: Text('ФЛИП НЕДВИЖИМОСТИ', style: rText(18, ls: 1))),
          PillTag('+${Balance.dealsFlipProfitPct.round()}% ЗА $hold МЕС', bg: InkColors.orange, fg: Colors.white),
        ],
      ),
      content: SizedBox(
        width: 350,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _dealIntro(
                'Покупка объекта с дисконт $discount% и продажа через $hold месяцев. Деньги списываются сразу и заморожены до продажи '
                '— в капитал не входят. Действие не тратится (0).',
              ),
              const SizedBox(height: 8),
              HardBox(
                color: InkColors.cream,
                radius: 10,
                border: 2.5,
                shadow: kShadowSm,
                padding: const EdgeInsets.all(9),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    DealRow('Цена покупки (дисконт $discount%)', fmtMoney(sym, price), bold: true),
                    DealRow('Рыночная цена', fmtMoney(sym, g.homePrice)),
                    DealRow('Продажа через $hold мес', fmtMoney(sym, sale), bold: true, color: InkColors.green),
                    DealRow('Доход', '+${Balance.dealsFlipProfitPct.round()}%', color: InkColors.green),
                    DealRow('Заморожено', 'в капитал не входит', color: InkColors.red2),
                    DealRow('Цена в действиях', 'не тратится (0)'),
                    DealRow('Наличные после покупки', fmtMoney(sym, g.cash - price), color: g.cash >= price ? InkColors.green : InkColors.red2),
                    const SizedBox(height: 6),
                    _dealConfirm(
                      label: 'ВЗЯТЬ ФЛИП ЗА ${fmtMoney(sym, price)}',
                      busy: !canTake,
                      color: InkColors.orange,
                      bottomColor: const Color(0xFFB35A12),
                      onPressed: () {
                        if (_busy) return;
                        _busy = true;
                        if (g.startFlip()) {
                          Navigator.of(context).pop();
                          return;
                        }
                        _busy = false;
                        setState(() => _message = g.log.isNotEmpty ? g.log.last.text : 'Флип не оформлен.');
                      },
                    ),
                  ],
                ),
              ),
              if (g.cash + 1e-6 < price) ...[
                const SizedBox(height: 8),
                _notice('Наличных не хватает: не достаёт ${fmtMoney(sym, price - g.cash)}.', danger: true),
              ],
              if (_message != null) ...[
                const SizedBox(height: 8),
                _notice(_message!, danger: true),
              ],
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
}
