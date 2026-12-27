import 'package:material_ui/material_ui.dart';

import 'theme.dart';

/// Универсальный выбор количества/суммы (v0.6): кнопки «− / +», ползунок и
/// текущее значение. Значение — целое число шагов 0…[steps]; кнопки и ползунок
/// меняют одно и то же значение, а итоговые суммы (комиссия, платёж, остаток)
/// пересчитываются родителем при каждом изменении.
class AmountPicker extends StatelessWidget {
  final int value;
  final int steps;
  final ValueChanged<int> onChanged;

  /// Подпись текущего значения (например, «12 шт · ₣3 720» или «₣7 800»).
  final String Function(int steps) label;
  final String? minHint;
  final String? maxHint;
  final String? minusKey;
  final String? plusKey;
  final bool enabled;
  const AmountPicker({
    super.key,
    required this.value,
    required this.steps,
    required this.onChanged,
    required this.label,
    this.minHint,
    this.maxHint,
    this.minusKey,
    this.plusKey,
    this.enabled = true,
  });

  void _set(int v) {
    if (!enabled) return;
    final c = v.clamp(0, steps);
    if (c != value) onChanged(c);
  }

  @override
  Widget build(BuildContext context) {
    final v = value.clamp(0, steps);
    final canMinus = enabled && v > 0;
    final canPlus = enabled && v < steps;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            _stepBtn('−', key: minusKey == null ? null : ValueKey<String>(minusKey!), enabled: canMinus, onTap: () => _set(v - 1)),
            const SizedBox(width: 8),
            Expanded(
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 6),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: InkColors.gold,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: InkColors.ink, width: 2.5),
                  boxShadow: kShadowXs,
                ),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(label(v), style: mText(13, color: InkColors.ink)),
                ),
              ),
            ),
            const SizedBox(width: 8),
            _stepBtn('+', key: plusKey == null ? null : ValueKey<String>(plusKey!), enabled: canPlus, onTap: () => _set(v + 1)),
          ],
        ),
        const SizedBox(height: 2),
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            trackHeight: 8,
            activeTrackColor: InkColors.teal,
            inactiveTrackColor: InkColors.offBg,
            thumbColor: InkColors.ink,
            overlayColor: InkColors.ink.withValues(alpha: 0.12),
            thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 11),
          ),
          child: Slider(
            value: v.toDouble(),
            min: 0,
            max: steps > 0 ? steps.toDouble() : 1,
            divisions: steps > 0 ? steps : null,
            onChanged: enabled && steps > 0 ? (x) => _set(x.round()) : null,
          ),
        ),
        if (minHint != null || maxHint != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    minHint ?? '',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: kText(8.5, weight: FontWeight.w700, color: const Color(0xFF6B5C3E), height: 1.25),
                  ),
                ),
                Expanded(
                  child: Text(
                    maxHint ?? '',
                    textAlign: TextAlign.right,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: kText(8.5, weight: FontWeight.w700, color: const Color(0xFF6B5C3E), height: 1.25),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _stepBtn(String t, {Key? key, required bool enabled, required VoidCallback onTap}) {
    return GestureDetector(
      key: key,
      behavior: HitTestBehavior.opaque,
      onTap: enabled ? onTap : null,
      child: Container(
        width: 44,
        height: 44,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: enabled ? InkColors.ink : InkColors.disabledBg,
          borderRadius: BorderRadius.circular(9),
          border: Border.all(color: InkColors.ink, width: 2.5),
          boxShadow: enabled ? kShadowSm : null,
        ),
        child: Text(t, style: rText(20, color: enabled ? InkColors.gold : InkColors.disabledFg, height: 1.0)),
      ),
    );
  }
}

/// Строка «показатель — значение» для сводок в диалогах.
class DealRow extends StatelessWidget {
  final String k;
  final String v;
  final Color? color;
  final bool bold;
  const DealRow(this.k, this.v, {super.key, this.color, this.bold = false});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Оба столбца делят ширину: длинное значение переносится, а не сжимает
          // подпись до одной буквы в строке.
          Expanded(
            flex: 5,
            child: Text(k, style: kText(10, weight: bold ? FontWeight.w900 : FontWeight.w700, height: 1.3)),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 6,
            child: Text(
              v,
              textAlign: TextAlign.right,
              style: mText(bold ? 11.5 : 10.5, color: color ?? InkColors.ink).copyWith(height: 1.25),
            ),
          ),
        ],
      ),
    );
  }
}
