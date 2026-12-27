import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../game/engine.dart';

/// Палитра «настольной игры 90-х» из дизайн-спеки (finrun_ui_spec.md).
class InkColors {
  InkColors._();
  static const ink = Color(0xFF1A140C);
  static const paper = Color(0xFFF2E2BE);
  static const paper2 = Color(0xFFE7D2A6);
  static const paper3 = Color(0xFFDCC48F);
  static const paperLite = Color(0xFFFDF2D3);
  static const cream = Color(0xFFFFF8E6);
  static const red = Color(0xFFD7263D);
  static const red2 = Color(0xFFA81B30);
  static const navy = Color(0xFF1F4E8C);
  static const navy2 = Color(0xFF143561);
  static const gold = Color(0xFFF0B429);
  static const gold2 = Color(0xFFC98A0B);
  static const teal = Color(0xFF1E8E7E);
  static const teal2 = Color(0xFF12665B);
  static const pink = Color(0xFFD9557E);
  static const pink2 = Color(0xFFA83660);
  static const orange = Color(0xFFE07A1F);
  static const green = Color(0xFF3B8C3B);
  static const green2 = Color(0xFF2A6A2A);
  static const purple = Color(0xFF6C3FA6);
  static const purple2 = Color(0xFF8B5CC4);
  static const bgDark = Color(0xFF15130F);
  static const offBg = Color(0xFFE6D7B6);
  static const disabledBg = Color(0xFF5C5443);
  static const disabledFg = Color(0xFFA89C80);
  static const disabledBottom = Color(0xFF3A3428);
  static const shadow = Color(0xEB1A140C); // 92%
  static const shadow90 = Color(0xE61A140C); // 90%
  static const shadow85 = Color(0xD91A140C); // 85%
  static const shadow75 = Color(0xBF1A140C); // 75%
}

const kShadow = [BoxShadow(color: InkColors.shadow, offset: Offset(5, 5), blurRadius: 0)];
const kShadowMd = [BoxShadow(color: InkColors.shadow85, offset: Offset(3, 3), blurRadius: 0)];
const kShadowSm = [BoxShadow(color: InkColors.shadow85, offset: Offset(2, 2), blurRadius: 0)];
const kShadowXs = [BoxShadow(color: InkColors.shadow75, offset: Offset(2, 2), blurRadius: 0)];

TextStyle rText(double size, {Color color = InkColors.ink, double ls = 0, double height = 1.05, List<Shadow>? shadows}) =>
    TextStyle(fontFamily: 'RussoOne', fontSize: size, color: color, letterSpacing: ls, height: height, shadows: shadows);

TextStyle mText(double size, {Color color = InkColors.ink, double ls = 0}) =>
    TextStyle(fontFamily: 'RubikMonoOne', fontSize: size, color: color, letterSpacing: ls, height: 1.1);

TextStyle uText(double size, {Color color = InkColors.ink, double height = 1.35}) =>
    TextStyle(fontFamily: 'Underdog', fontSize: size, color: color, height: height);

TextStyle kText(double size,
        {Color color = InkColors.ink,
        FontWeight weight = FontWeight.w700,
        double ls = 0,
        double height = 1.25,
        FontStyle? fontStyle}) =>
    TextStyle(fontFamily: 'Rubik', fontSize: size, color: color, fontWeight: weight, letterSpacing: ls, height: height, fontStyle: fontStyle);

// ---------- Форматирование ----------

String fmtThousands(num value) {
  final neg = value < 0;
  final s = value.abs().round().toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(' ');
    b.write(s[i]);
  }
  return '${neg ? '−' : ''}$b';
}

/// Короткие суммы для плиток: 12 400 → «12 400», 1 234 567 → «1.2M».
String fmtShort(double v) {
  final abs = v.abs();
  if (abs >= 1000000) return '${v < 0 ? '−' : ''}${(abs / 1000000).toStringAsFixed(abs >= 10000000 ? 0 : 1)}M';
  return fmtThousands(v);
}

/// Символ валюты перед суммой: $236, ₣1 200 (крупные — компактно).
String fmtMoney(String symbol, double v) {
  final abs = v.abs();
  if (abs >= 1000000) return '${v < 0 ? '−' : ''}$symbol${(abs / 1000000).toStringAsFixed(abs >= 10000000 ? 0 : 1)}M';
  return '${v < 0 ? '−' : ''}$symbol${fmtThousands(abs)}';
}

/// Как в шапке дизайна: «₣ 12 400».
String fmtMoneySp(String symbol, double v) {
  final abs = v.abs();
  if (abs >= 1000000) return '${v < 0 ? '−' : ''}$symbol ${(abs / 1000000).toStringAsFixed(2)}M';
  return '${v < 0 ? '−' : ''}$symbol ${fmtThousands(abs)}';
}

String fmtSignedMoney(String symbol, double v) => '${v >= 0 ? '+' : '−'}${fmtMoney(symbol, v.abs())}';

/// Заменяет «$» в текстах движка на символ валюты страны.
String logText(GameState g, String s) => s.replaceAll(r'$', g.c.symbol);

/// Число без лишнего «.0»: 1.9 → «1.9», 10.0 → «10».
String fmtDiff(double d) => d == d.roundToDouble() ? d.toStringAsFixed(0) : d.toStringAsFixed(1);

String pluralRu(int n, String one, String few, String many) {
  final m10 = n.abs() % 10;
  final m100 = n.abs() % 100;
  if (m10 == 1 && m100 != 11) return one;
  if (m10 >= 2 && m10 <= 4 && (m100 < 12 || m100 > 14)) return few;
  return many;
}

// ---------- Фон-бумага и рамка экрана ----------

/// Лёгкая горизонтальная штриховка бумаги (1px каждые 3px, rgba(120,90,40,.045)).
class PaperStripesPainter extends CustomPainter {
  const PaperStripesPainter();
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = const Color(0x0C785A28)
      ..strokeWidth = 1;
    for (double y = 0; y < size.height; y += 3) {
      canvas.drawLine(Offset(0, y + 0.5), Offset(size.width, y + 0.5), p);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Каркас экрана: тёмный фон вокруг, колонка 430px (эталон 390×844) с бумагой.
class FrameScaffold extends StatelessWidget {
  final Widget child;
  final Color color;
  const FrameScaffold({super.key, required this.child, this.color = InkColors.paper});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: InkColors.bgDark,
      body: Container(
        color: InkColors.bgDark,
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 430),
          child: SizedBox.expand(
            child: Container(
              decoration: BoxDecoration(
                color: color,
                boxShadow: const [BoxShadow(color: Color(0xB3000000), blurRadius: 30, offset: Offset(0, 10))],
              ),
              child: CustomPaint(
                painter: const PaperStripesPainter(),
                child: SafeArea(child: child),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ---------- Базовые компоненты ----------

/// Коробка с обводкой 3px/2.5px и жёсткой тенью без размытия.
class HardBox extends StatelessWidget {
  final Widget? child;
  final Color color;
  final Gradient? gradient;
  final double radius;
  final double border;
  final Color borderColor;
  final List<BoxShadow>? shadow;
  final EdgeInsetsGeometry? padding;
  final bool clip;
  const HardBox({
    super.key,
    this.child,
    this.color = InkColors.paper2,
    this.gradient,
    this.radius = 8,
    this.border = 2.5,
    this.borderColor = InkColors.ink,
    this.shadow,
    this.padding,
    this.clip = true,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      clipBehavior: clip ? Clip.antiAlias : Clip.none,
      decoration: BoxDecoration(
        color: gradient == null ? color : null,
        gradient: gradient,
        borderRadius: BorderRadius.circular(radius),
        boxShadow: shadow,
      ),
      foregroundDecoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: borderColor, width: border),
      ),
      child: child,
    );
  }
}

/// Карточка с выбором: выбранная — кремовая с красной обводкой и красной тенью.
class HardCard extends StatelessWidget {
  final Widget child;
  final bool selected;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final Color color;
  final double radius;
  final double border;
  final List<BoxShadow>? shadow;
  const HardCard({
    super.key,
    required this.child,
    this.selected = false,
    this.padding,
    this.margin,
    this.color = InkColors.paper2,
    this.radius = 12,
    this.border = 3,
    this.shadow,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: margin,
      padding: padding,
      decoration: BoxDecoration(
        color: selected ? InkColors.paperLite : color,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: selected ? InkColors.red : InkColors.ink, width: border),
        boxShadow: shadow ?? (selected ? const [BoxShadow(color: InkColors.red2, offset: Offset(5, 5), blurRadius: 0)] : kShadow),
      ),
      child: child,
    );
  }
}

/// Кнопка с «вдавливанием»: при нажатии сдвиг вниз на 4px и нижняя тень 6→2px.
class HardButton extends StatefulWidget {
  final String label;
  final String? subtitle;
  final VoidCallback? onPressed;
  final Color color;
  final Color bottomColor;
  final Color textColor;
  final double fontSize;
  final double letterSpacing;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? margin;
  final double radius;
  const HardButton({
    super.key,
    required this.label,
    this.subtitle,
    required this.onPressed,
    this.color = InkColors.red,
    this.bottomColor = InkColors.red2,
    this.textColor = Colors.white,
    this.fontSize = 18,
    this.letterSpacing = 1.6,
    this.padding = const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
    this.margin,
    this.radius = 12,
  });

  const HardButton.gold({
    super.key,
    required this.label,
    this.subtitle,
    required this.onPressed,
    this.fontSize = 19,
    this.letterSpacing = 2,
    this.padding = const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
    this.margin,
    this.radius = 12,
  })  : color = InkColors.gold,
        bottomColor = InkColors.gold2,
        textColor = InkColors.ink;

  const HardButton.red({
    super.key,
    required this.label,
    this.subtitle,
    required this.onPressed,
    this.fontSize = 18,
    this.letterSpacing = 1.6,
    this.padding = const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
    this.margin,
    this.radius = 12,
  })  : color = InkColors.red,
        bottomColor = InkColors.red2,
        textColor = Colors.white;

  @override
  State<HardButton> createState() => _HardButtonState();
}

class _HardButtonState extends State<HardButton> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onPressed != null;
    final bg = enabled ? widget.color : InkColors.disabledBg;
    final fg = enabled ? widget.textColor : InkColors.disabledFg;
    final bottom = enabled ? widget.bottomColor : InkColors.disabledBottom;
    return Semantics(
      button: true,
      enabled: enabled,
      label: widget.label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onPressed,
        onTapDown: enabled ? (_) => setState(() => _down = true) : null,
        onTapUp: enabled ? (_) => setState(() => _down = false) : null,
        onTapCancel: enabled ? () => setState(() => _down = false) : null,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 70),
          curve: Curves.easeOut,
          margin: widget.margin,
          padding: widget.padding,
          transform: Matrix4.translationValues(0, _down && enabled ? 4 : 0, 0),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(widget.radius),
            border: Border.all(color: InkColors.ink, width: 3),
            boxShadow: [
              BoxShadow(color: bottom, offset: Offset(0, _down && enabled ? 2 : 6), blurRadius: 0),
              if (enabled) const BoxShadow(color: InkColors.shadow90, offset: Offset(5, 5), blurRadius: 0),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(widget.label, textAlign: TextAlign.center, style: rText(widget.fontSize, color: fg, ls: widget.letterSpacing)),
              if (widget.subtitle != null)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(
                    widget.subtitle!,
                    textAlign: TextAlign.center,
                    style: kText(8.5, color: fg.withValues(alpha: 0.72), weight: FontWeight.w800, ls: 1.2, height: 1.2),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Компактная кнопка для диалогов и списков («ВЗЯТЬ», «+0.5 · $236»).
class MiniButton extends StatefulWidget {
  final String label;
  final VoidCallback? onPressed;
  final Color color;
  final Color bottomColor;
  final Color textColor;
  final EdgeInsetsGeometry padding;
  final double fontSize;
  final bool expand;
  const MiniButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.color = InkColors.teal,
    this.bottomColor = InkColors.teal2,
    this.textColor = Colors.white,
    this.padding = const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
    this.fontSize = 11,
    this.expand = false,
  });

  @override
  State<MiniButton> createState() => _MiniButtonState();
}

class _MiniButtonState extends State<MiniButton> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onPressed != null;
    final bg = enabled ? widget.color : InkColors.disabledBg;
    final fg = enabled ? widget.textColor : InkColors.disabledFg;
    final bottom = enabled ? widget.bottomColor : InkColors.disabledBottom;
    final box = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.onPressed,
      onTapDown: enabled ? (_) => setState(() => _down = true) : null,
      onTapUp: enabled ? (_) => setState(() => _down = false) : null,
      onTapCancel: enabled ? () => setState(() => _down = false) : null,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 60),
        transform: Matrix4.translationValues(0, _down && enabled ? 2 : 0, 0),
        padding: widget.padding,
        alignment: widget.expand ? Alignment.center : null,
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(9),
          border: Border.all(color: InkColors.ink, width: 2.5),
          boxShadow: [
            BoxShadow(color: bottom, offset: Offset(0, _down && enabled ? 1 : 3), blurRadius: 0),
            if (enabled) const BoxShadow(color: InkColors.shadow90, offset: Offset(2, 2), blurRadius: 0),
          ],
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(widget.label, style: rText(widget.fontSize, color: fg, ls: 0.6, height: 1.1)),
        ),
      ),
    );
    return widget.expand ? SizedBox(width: double.infinity, child: box) : box;
  }
}

/// Маленькая кнопка-иконка (назад и т.п.).
class HardIconButton extends StatelessWidget {
  final String glyph;
  final VoidCallback onTap;
  final double size;
  const HardIconButton({super.key, required this.glyph, required this.onTap, this.size = 34});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: HardBox(
        color: InkColors.paper2,
        radius: 8,
        border: 3,
        shadow: kShadowXs,
        padding: EdgeInsets.symmetric(horizontal: size * 0.28, vertical: 3),
        child: Text(glyph, style: rText(size * 0.5, height: 1.0)),
      ),
    );
  }
}

/// Пилюля-метка (сложность, звёзды, версия).
class PillTag extends StatelessWidget {
  final String text;
  final Color bg;
  final Color fg;
  const PillTag(this.text, {super.key, this.bg = InkColors.paper, this.fg = InkColors.ink});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: InkColors.ink, width: 2),
      ),
      child: Text(text, style: kText(9, color: fg, weight: FontWeight.w800, ls: 0.4, height: 1.1)),
    );
  }
}

// ---------- Полосатые шкалы ----------

/// Заливка с диагональными полосами (цель «Свобода», навыки, стресс).
class StripedPainter extends CustomPainter {
  final double fraction;
  final Color a;
  final Color b;
  final double stripe;
  const StripedPainter({required this.fraction, required this.a, required this.b, this.stripe = 8});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width * fraction.clamp(0.0, 1.0);
    if (w <= 0) return;
    final rect = Rect.fromLTWH(0, 0, w, size.height);
    canvas.save();
    canvas.clipRect(rect);
    canvas.drawRect(rect, Paint()..color = a);
    final pb = Paint()..color = b;
    final h = size.height;
    for (double x = -h; x < w + h; x += stripe * 2) {
      final path = Path()
        ..moveTo(x, h)
        ..lineTo(x + h, 0)
        ..lineTo(x + h + stripe, 0)
        ..lineTo(x + stripe, h)
        ..close();
      canvas.drawPath(path, pb);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant StripedPainter old) =>
      old.fraction != fraction || old.a != a || old.b != b || old.stripe != stripe;
}

/// Строка навыка: подпись + полосатая шкала 0…max + значение.
class SkillMeter extends StatelessWidget {
  final String label;
  final double value;
  final double max;
  final Color colorA;
  final Color colorB;
  final double labelWidth;
  final String? valueText;
  final Color valueColor;
  const SkillMeter({
    super.key,
    required this.label,
    required this.value,
    this.max = 10,
    this.colorA = InkColors.purple,
    this.colorB = InkColors.purple2,
    this.labelWidth = 100,
    this.valueText,
    this.valueColor = InkColors.ink,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        SizedBox(
          width: labelWidth,
          child: Text(label, style: kText(9.5, weight: FontWeight.w800, ls: 0.2, height: 1.15), maxLines: 2),
        ),
        const SizedBox(width: 7),
        Expanded(
          child: HardBox(
            radius: 4,
            border: 2.5,
            color: InkColors.cream,
            clip: true,
            child: SizedBox(
              height: 14,
              width: double.infinity,
              child: CustomPaint(
                painter: StripedPainter(fraction: max <= 0 ? 0 : value / max, a: colorA, b: colorB, stripe: 6),
              ),
            ),
          ),
        ),
        const SizedBox(width: 7),
        SizedBox(
          width: 30,
          child: Text(valueText ?? value.toStringAsFixed(1), textAlign: TextAlign.right, style: mText(10, color: valueColor)),
        ),
      ],
    );
  }
}

/// Пунктирная линия-разделитель (как в карточке события).
class DashedLine extends StatelessWidget {
  final Color color;
  final double height;
  const DashedLine({super.key, this.color = InkColors.ink, this.height = 3});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      width: double.infinity,
      child: CustomPaint(painter: _DashPainter(color)),
    );
  }
}

class _DashPainter extends CustomPainter {
  final Color color;
  const _DashPainter(this.color);
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..color = color;
    for (double x = 0; x < size.width; x += 12) {
      canvas.drawRect(Rect.fromLTWH(x, 0, 6, size.height), p);
    }
  }

  @override
  bool shouldRepaint(covariant _DashPainter old) => old.color != color;
}

// ---------- Флаги (без эмодзи) ----------

class CountryFlag extends StatelessWidget {
  final String iso;
  final double size;
  const CountryFlag(this.iso, {super.key, this.size = 58});

  @override
  Widget build(BuildContext context) {
    final flag = ClipRRect(borderRadius: BorderRadius.circular(6), child: SizedBox(width: size, height: size, child: _pattern()));
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        boxShadow: kShadowXs,
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          flag,
          IgnorePointer(
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: InkColors.ink, width: 3),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _star(Color c, double s) => Text('★', style: TextStyle(fontFamily: 'Rubik', fontSize: s, color: c, height: 1.0, fontWeight: FontWeight.w900));

  Widget _pattern() {
    final s = size;
    switch (iso) {
      case 'CHE':
        return Container(
          color: InkColors.red,
          alignment: Alignment.center,
          child: SizedBox(
            width: s * 0.58,
            height: s * 0.58,
            child: Stack(alignment: Alignment.center, children: [
              Container(width: s * 0.58, height: s * 0.18, color: Colors.white),
              Container(width: s * 0.18, height: s * 0.58, color: Colors.white),
            ]),
          ),
        );
      case 'USA':
        return Stack(
          fit: StackFit.expand,
          children: [
            Column(children: List.generate(7, (i) => Expanded(child: Container(color: i.isEven ? const Color(0xFFB22234) : Colors.white)))),
            Positioned(
              left: 0,
              top: 0,
              width: s * 0.46,
              height: s * 0.56,
              child: Container(
                color: InkColors.navy,
                alignment: Alignment.center,
                child: _star(Colors.white, s * 0.2),
              ),
            ),
          ],
        );
      case 'JPN':
        return Container(
          color: Colors.white,
          alignment: Alignment.center,
          child: Container(width: s * 0.48, height: s * 0.48, decoration: const BoxDecoration(color: Color(0xFFBC002D), shape: BoxShape.circle)),
        );
      case 'CHN':
        return Container(
          color: const Color(0xFFDE2910),
          child: Stack(fit: StackFit.expand, children: [
            Positioned(left: s * 0.08, top: s * 0.06, child: _star(InkColors.gold, s * 0.34)),
            Positioned(left: s * 0.46, top: s * 0.1, child: _star(InkColors.gold, s * 0.12)),
            Positioned(left: s * 0.54, top: s * 0.24, child: _star(InkColors.gold, s * 0.12)),
            Positioned(left: s * 0.5, top: s * 0.38, child: _star(InkColors.gold, s * 0.12)),
          ]),
        );
      case 'RUS':
        return Column(children: [
          Expanded(child: Container(color: Colors.white)),
          Expanded(child: Container(color: Color(0xFF0039A6))),
          Expanded(child: Container(color: Color(0xFFDA291C))),
        ]);
      case 'TUR':
        return Container(
          color: const Color(0xFFE30A17),
          child: Stack(
            alignment: Alignment.center,
            children: [
              Transform.translate(offset: Offset(-s * 0.06, 0), child: Container(width: s * 0.44, height: s * 0.44, decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle))),
              Transform.translate(offset: Offset(-s * 0.02, 0), child: Container(width: s * 0.34, height: s * 0.34, decoration: const BoxDecoration(color: Color(0xFFE30A17), shape: BoxShape.circle))),
              Transform.translate(offset: Offset(s * 0.18, 0), child: _star(Colors.white, s * 0.2)),
            ],
          ),
        );
      case 'IND':
        return Stack(
          fit: StackFit.expand,
          children: [
            Column(children: [
              Expanded(child: Container(color: Color(0xFFFF9933))),
              Expanded(child: Container(color: Colors.white)),
              Expanded(child: Container(color: Color(0xFF138808))),
            ]),
            Center(
              child: Container(
                width: s * 0.24,
                height: s * 0.24,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white,
                  border: Border.all(color: InkColors.navy, width: 1.6),
                ),
                child: Center(child: Container(width: s * 0.06, height: s * 0.06, decoration: const BoxDecoration(color: InkColors.navy, shape: BoxShape.circle))),
              ),
            ),
          ],
        );
      case 'EGY':
        return Stack(
          fit: StackFit.expand,
          children: [
            Column(children: [
              Expanded(child: Container(color: Color(0xFFCE1126))),
              Expanded(child: Container(color: Colors.white)),
              Expanded(child: Container(color: Colors.black)),
            ]),
            Center(child: Container(width: s * 0.2, height: s * 0.2, decoration: const BoxDecoration(color: Color(0xFFC09300), shape: BoxShape.circle))),
          ],
        );
      case 'NGA':
        return Row(children: [
          Expanded(child: Container(color: Color(0xFF008751))),
          Expanded(child: Container(color: Colors.white)),
          Expanded(child: Container(color: Color(0xFF008751))),
        ]);
      case 'TKM':
        return Stack(
          fit: StackFit.expand,
          children: [
            Container(color: const Color(0xFF1B8A44)),
            Align(
              alignment: Alignment.centerLeft,
              child: Container(
                width: s * 0.28,
                height: s,
                color: const Color(0xFFD22630),
                alignment: Alignment.center,
                child: Text('❙❙', style: TextStyle(color: Colors.white, fontSize: s * 0.16, height: 1)),
              ),
            ),
            Positioned(left: s * 0.42, top: s * 0.22, child: _star(Colors.white, s * 0.2)),
          ],
        );
      case 'VEN':
        return Stack(
          fit: StackFit.expand,
          children: [
            Column(children: [
              Expanded(child: Container(color: Color(0xFFFFCC00))),
              Expanded(child: Container(color: Color(0xFF00247D))),
              Expanded(child: Container(color: Color(0xFFCF142B))),
            ]),
            Align(
              alignment: const Alignment(0, 0.02),
              child: Text('★ ★ ★', style: TextStyle(fontFamily: 'Rubik', color: Colors.white, fontSize: s * 0.13, height: 1)),
            ),
          ],
        );
      case 'PRK':
        return Stack(
          fit: StackFit.expand,
          children: [
            Column(children: [
              Expanded(flex: 2, child: Container(color: Color(0xFF024FA2))),
              Expanded(flex: 1, child: Container(color: Colors.white)),
              Expanded(flex: 4, child: Container(color: Color(0xFFED1C27))),
              Expanded(flex: 1, child: Container(color: Colors.white)),
              Expanded(flex: 2, child: Container(color: Color(0xFF024FA2))),
            ]),
            Align(
              alignment: const Alignment(-0.36, 0),
              child: Container(
                width: s * 0.3,
                height: s * 0.3,
                decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                alignment: Alignment.center,
                child: _star(const Color(0xFFED1C27), s * 0.2),
              ),
            ),
          ],
        );
      default:
        return Container(color: InkColors.paper2, alignment: Alignment.center, child: Text(iso, style: rText(s * 0.26)));
    }
  }
}

/// Круглая шкала балла (итоги партии).
class ScoreRing extends StatelessWidget {
  final int score;
  final double size;
  const ScoreRing({super.key, required this.score, this.size = 150});

  @override
  Widget build(BuildContext context) {
    final frac = (score / 100).clamp(0.0, 1.0);
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: size,
            height: size,
            decoration: const BoxDecoration(shape: BoxShape.circle, color: InkColors.paper3, boxShadow: kShadow),
          ),
          ClipOval(child: CustomPaint(size: Size.square(size), painter: _RingPainter(frac))),
          Container(
            width: size,
            height: size,
            decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: InkColors.ink, width: 4)),
          ),
          Container(
            width: size - 36,
            height: size - 36,
            decoration: BoxDecoration(shape: BoxShape.circle, color: InkColors.paper, border: Border.all(color: InkColors.ink, width: 3)),
          ),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('$score', style: mText(38)),
              Text('ИЗ 100', style: rText(10, ls: 2)),
            ],
          ),
        ],
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  final double fraction;
  const _RingPainter(this.fraction);
  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: size.width / 2),
      -math.pi / 2,
      2 * math.pi * fraction,
      true,
      Paint()..color = InkColors.teal,
    );
  }

  @override
  bool shouldRepaint(covariant _RingPainter old) => old.fraction != fraction;
}

/// Мини-бейдж итогов (4 плитки).
class ResultBadge extends StatelessWidget {
  final String glyph;
  final String label;
  final bool active;
  const ResultBadge({super.key, required this.glyph, required this.label, this.active = true});

  @override
  Widget build(BuildContext context) {
    final bg = active ? InkColors.gold : const Color(0xFFE2D3B2);
    final fg = active ? InkColors.ink : const Color(0xFF7A6B4D);
    return Expanded(
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 3),
        padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 7),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: InkColors.ink, width: 2.5),
          boxShadow: const [BoxShadow(color: InkColors.shadow90, offset: Offset(2, 2), blurRadius: 0)],
        ),
        child: Opacity(
          opacity: active ? 1 : 0.82,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(glyph, style: TextStyle(fontFamily: 'Rubik', fontSize: 14, fontWeight: FontWeight.w900, color: fg, height: 1.0)),
              const SizedBox(height: 3),
              Text(label, textAlign: TextAlign.center, style: rText(7, color: fg, ls: 0.4, height: 1.15)),
            ],
          ),
        ),
      ),
    );
  }
}
