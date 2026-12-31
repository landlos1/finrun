import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../data/balance_data.dart';
import '../data/countries_data.dart';
import '../game/ai.dart';
import '../game/engine.dart';
import 'dialogs.dart';
import 'home_screen.dart';
import 'report_tab.dart';
import 'result_view.dart';
import 'theme.dart';

/// Игровой экран «ФинБег» в стиле «настольной игры 90-х»:
/// доска 8×8 (28 клеток по периметру) с «солнцем» в центре, плитки показателей,
/// журнал, активы, тикер, кнопка броска и нижние вкладки Доска / Рынок / Навыки /
/// Дневник (+ Отчёт в режиме «Расширенные финансы»).
class GameScreen extends StatefulWidget {
  final Country country;
  final Gender gender;
  final bool expanded;
  final Map<Skill, double>? startingSkills;
  final bool genderAdjust;
  final bool coach;

  /// Пропускать анимацию броска и движения фишки (настройка на экране персонажа).
  final bool skipAnimation;

  /// Нейрособытия (эксперимент): часть карточек генерирует DeepSeek.
  final bool aiEvents;
  final String aiKey;
  const GameScreen({
    super.key,
    required this.country,
    this.gender = Gender.male,
    this.expanded = false,
    this.startingSkills,
    this.genderAdjust = true,
    this.coach = true,
    this.skipAnimation = false,
    this.aiEvents = false,
    this.aiKey = '',
  });

  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen> {
  late final GameState g;
  final math.Random _animRng = math.Random();
  Timer? _rollTimer;
  Timer? _cycleTimer;
  Timer? _walkTimer;
  Timer? _pauseTimer;
  Timer? _toastTimer;

  bool _rolling = false;
  bool _moving = false; // фишка идёт по клеткам после броска
  int _shownDice = 5;
  int? _shownDice2;
  int _tokenPos = 0; // позиция фишки на доске (анимируется пошагово)
  int _animFrom = 0;
  int _animStep = 0;
  int _pendingSteps = 0; // сколько шагов осталось пройти фишке (для пропуска анимации)
  int _tab = 0; // 0 — доска, 1 — рынок, 2 — навыки, 3 — дневник
  bool _quitArmed = false; // подтверждение «Завершить партию» / системной «Назад» (второе нажатие)
  Timer? _quitTimer; // armed-состояние живёт 5 секунд (U-3)
  String? _toast;
  AiEvents? _ai; // нейрособытия (эксперимент)

  @override
  void initState() {
    super.initState();
    g = newGame(
      widget.country,
      gender: widget.gender,
      expanded: widget.expanded,
      startingSkills: widget.startingSkills,
      genderAdjust: widget.genderAdjust,
      coach: widget.coach,
    );
    _tokenPos = g.boardPos;
    if (widget.aiEvents && widget.aiKey.isNotEmpty) {
      g.useAi = true;
      _ai = AiEvents(apiKey: widget.aiKey)
        ..onNew = (e) {
          if (!mounted) return;
          setState(() {});
          _showToast('Нейросеть: «${e.title}»');
        };
      _ai!.prefetch(g);
    }
  }

  @override
  void dispose() {
    _rollTimer?.cancel();
    _cycleTimer?.cancel();
    _walkTimer?.cancel();
    _pauseTimer?.cancel();
    _toastTimer?.cancel();
    _quitTimer?.cancel();
    super.dispose();
  }

  // ---------- Служебное ----------

  /// Включить режим подтверждения выхода (U-3): действует 5 секунд, дальше
  /// требуется новое подтверждение — случайное двойное нажатие не убивает партию.
  void _armQuit(String hint) {
    _quitTimer?.cancel();
    if (!mounted) return;
    setState(() => _quitArmed = true);
    _showToast(hint);
    _quitTimer = Timer(const Duration(seconds: 5), () {
      if (!mounted) return;
      setState(() => _quitArmed = false);
    });
  }

  /// Снять подтверждение выхода: по таймауту, кнопкой «ОТМЕНА» или сменой вкладки.
  void _disarmQuit() {
    _quitTimer?.cancel();
    _quitTimer = null;
    if (!mounted || !_quitArmed) return;
    setState(() => _quitArmed = false);
  }

  /// Аппаратная кнопка «Назад» на Android (U-11): первый раз — подтверждение,
  /// второй раз в течение 5 секунд — выход из партии (прогресс не сохраняется).
  void _handleSystemBack() {
    if (_quitArmed) {
      _quitTimer?.cancel();
      Navigator.of(context).pop();
      return;
    }
    _armQuit('ВЫЙТИ ИЗ ПАРТИИ? ПРОГРЕСС НЕ СОХРАНИТСЯ — НАЖМИ «НАЗАД» ЕЩЁ РАЗ');
  }

  void _showToast(String message) {
    _toastTimer?.cancel();
    if (!mounted) return;
    setState(() => _toast = message);
    _toastTimer = Timer(const Duration(milliseconds: 2400), () {
      if (mounted) setState(() => _toast = null);
    });
  }

  /// Выполнить действие движка и показать важное сообщение (отказ/событие).
  void _do(void Function() f) {
    if (_rolling || _moving) return;
    final before = g.log.length;
    setState(f);
    _ai?.prefetch(g);
    if (g.finished) return;
    if (g.log.length > before) {
      final last = g.log.last;
      if (last.kind == 'info' || last.kind == 'milestone' || last.kind == 'expense') {
        _showToast(logText(g, last.text));
      }
    }
  }

  /// Тайминги хода (§9): бросок 450 мс (грани 350–500), шаг фишки 150 мс
  /// (грани 140–180), пауза остановки 150 мс; триггер клетки — только после остановки.
  static const Duration _kRollDuration = Duration(milliseconds: 450);
  static const Duration _kCellStep = Duration(milliseconds: 150);
  static const Duration _kStopPause = Duration(milliseconds: 150);

  void _roll() {
    if (_rolling || _moving || g.finished || g.boardCard != null) return;
    // Быстрый режим: без анимации — сразу бросок, движение и результат хода.
    if (widget.skipAnimation) {
      setState(() {
        g.rollBoardDice();
        _tokenPos = g.boardPos;
        _shownDice = g.lastDice ?? _shownDice;
        _shownDice2 = g.lastDicePair?.length == 2 ? g.lastDicePair![1] : null;
      });
      _ai?.prefetch(g);
      return;
    }
    setState(() => _rolling = true);
    final twoDice = g.charityTurns > 0;
    _cycleTimer?.cancel();
    _cycleTimer = Timer.periodic(const Duration(milliseconds: 60), (_) {
      if (!mounted) return;
      setState(() {
        _shownDice = 1 + _animRng.nextInt(6);
        _shownDice2 = twoDice ? 1 + _animRng.nextInt(6) : null;
      });
    });
    _rollTimer?.cancel();
    _rollTimer = Timer(_kRollDuration, () {
      _cycleTimer?.cancel();
      _cycleTimer = null;
      if (!mounted) return;
      // Бросок без мгновенного движения: сначала показываем результат кубика,
      // затем фишка идёт по одной клетке; триггер клетки — после остановки.
      final steps = g.rollDiceOnly();
      if (steps <= 0) {
        setState(() => _rolling = false);
        return;
      }
      _pendingSteps = steps;
      setState(() {
        _rolling = false;
        _moving = true;
        _shownDice = g.lastDice ?? _shownDice;
        _shownDice2 = g.lastDicePair?.length == 2 ? g.lastDicePair![1] : null;
        _animFrom = g.boardPos;
        _animStep = 0;
      });
      _animateToken(steps);
    });
  }

  /// Пошаговое движение фишки по кольцу (150 мс на клетку), затем пауза 150 мс
  /// и результат хода ([_finishMove]).
  void _animateToken(int steps) {
    _walkTimer?.cancel();
    _walkTimer = Timer.periodic(_kCellStep, (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      if (_animStep >= steps) {
        t.cancel();
        _walkTimer = null;
        _pauseTimer?.cancel();
        _pauseTimer = Timer(_kStopPause, _finishMove);
        return;
      }
      _animStep++;
      setState(() => _tokenPos = (_animFrom + _animStep) % GameState.boardSize);
    });
  }

  /// Завершить ход: применить клетку (получка/событие/сделка/рынок/отдых) и вернуть фишку.
  void _finishMove() {
    if (!_moving || !mounted) return;
    _pauseTimer?.cancel();
    _pauseTimer = null;
    setState(() {
      g.advanceBoard(_pendingSteps);
      _tokenPos = g.boardPos;
      _moving = false;
      _animStep = 0;
      _pendingSteps = 0;
    });
    _ai?.prefetch(g);
  }

  /// Пропустить текущую анимацию хода (кнопка «Пропустить» во время броска/движения).
  void _skipAnimNow() {
    if (!mounted) return;
    if (_rolling) {
      // Кубик ещё крутится: сразу бросаем и доводим ход без анимации.
      _cycleTimer?.cancel();
      _rollTimer?.cancel();
      _cycleTimer = null;
      _rollTimer = null;
      final steps = g.rollDiceOnly();
      setState(() {
        _rolling = false;
        _moving = false;
        if (steps > 0) g.advanceBoard(steps);
        _tokenPos = g.boardPos;
        _shownDice = g.lastDice ?? _shownDice;
        _shownDice2 = g.lastDicePair?.length == 2 ? g.lastDicePair![1] : null;
      });
      return;
    }
    if (_moving) {
      _walkTimer?.cancel();
      _walkTimer = null;
      _pauseTimer?.cancel();
      _pauseTimer = null;
      _finishMove();
    }
  }

  /// Открыть диалог сделки (кредит, акции, золото, бизнес): после закрытия —
  /// перерисовать экран и показать последнюю запись журнала (итог сделки).
  Future<void> _openTradeDialog(Future<void> Function() open) async {
    if (_rolling || _moving || g.finished) return;
    final before = g.log.length;
    await open();
    if (!mounted) return;
    setState(() {});
    if (g.log.length > before) _showToast(logText(g, g.log.last.text));
  }

  Future<void> _openLoan() => _openTradeDialog(() => showLoanDialog(context, g));
  Future<void> _openStockTrade(bool buy) => _openTradeDialog(() => showStockDialog(context, g, buy: buy));
  Future<void> _openGoldTrade(bool buy) => _openTradeDialog(() => showGoldDialog(context, g, buy: buy));
  Future<void> _openBusinessCatalog() => _openTradeDialog(() => showBusinessCatalogDialog(context, g));
  Future<void> _openCarDialog() => _openTradeDialog(() => showCarDialog(context, g));

  String _ptiText(double pti, double limit) => '${(pti * 100).toStringAsFixed(pti > limit + 1e-9 ? 1 : 0)}%';

  // ---------- Каркас ----------

  @override
  Widget build(BuildContext context) {
    if (g.finished) {
      return FrameScaffold(
        child: ResultView(
          g: g,
          onAgain: () => Navigator.of(context).pushAndRemoveUntil(
            MaterialPageRoute(builder: (_) => const HomePage()),
            (r) => false,
          ),
          onHome: () => Navigator.of(context).popUntil((r) => r.isFirst),
        ),
      );
    }
    return PopScope(
      // Android: системная «Назад» не закрывает партию мгновенно (U-11) —
      // выход только после подтверждения, как у кнопки «ЗАВЕРШИТЬ ПАРТИЮ».
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        _handleSystemBack();
      },
      child: FrameScaffold(
        child: Stack(
          children: [
            Column(
              children: [
                _topBar(),
                Expanded(child: _tabBody()),
                if (_tab == 0) _rollArea(),
                _bottomNav(),
              ],
            ),
            if (g.boardCard != null) _eventOverlay(),
            if (_toast != null) _toastView(),
          ],
        ),
      ),
    );
  }

  Widget _tabBody() {
    switch (_tab) {
      case 0:
        return _boardTab();
      case 1:
        return _marketTab();
      case 2:
        return _skillsTab();
      case 3:
        return _diaryTab();
      default:
        return ReportTab(g: g, run: _do);
    }
  }

  Widget _topBar() {
    final sym = g.c.symbol;
    final narrow = MediaQuery.sizeOf(context).width < 360; // U-8: узкий экран 320 px
    final cashMedal = _medal(fmtMoneySp(sym, g.cash), bg: InkColors.ink, fg: InkColors.gold, fs: narrow ? 8.5 : 10);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'ФИНБЕГ',
                  style: rText(narrow ? 15 : 17, color: InkColors.red, ls: 1, height: 1.0, shadows: const [Shadow(color: InkColors.ink, offset: Offset(2, 2))]),
                ),
                const SizedBox(height: 2),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    '${g.c.name.toUpperCase()} · ${g.gender.ruName.toUpperCase()}',
                    style: kText(narrow ? 5.5 : 6.5, weight: FontWeight.w800, ls: 1.8, height: 1.1),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: narrow ? 84 : 104),
            child: FittedBox(fit: BoxFit.scaleDown, child: _medal('МЕСЯЦ ${g.month}', bg: InkColors.gold, fg: InkColors.ink, fs: narrow ? 8.5 : 10)),
          ),
          const SizedBox(width: 6),
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: narrow ? 96 : 118),
            child: FittedBox(fit: BoxFit.scaleDown, child: cashMedal),
          ),
        ],
      ),
    );
  }

  Widget _medal(String text, {required Color bg, required Color fg, double fs = 10}) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: fs >= 10 ? 8 : 6, vertical: fs >= 10 ? 5 : 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: InkColors.ink, width: 2.5),
        boxShadow: kShadowSm,
      ),
      child: Text(text, style: mText(fs, color: fg, ls: 0.6)),
    );
  }

  // ---------- Доска ----------

  Widget _boardTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.only(bottom: 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _tilesRow(),
          _goalBar(),
          _board(),
          _logCard(),
          _assetsRow(),
          if (g.flipValue > 0.01) _flipTile(),
          _ticker(),
        ],
      ),
    );
  }

  /// U-9: индикатор замороженного флипа — деньги списаны, возврат через N месяцев.
  Widget _flipTile() {
    final sym = g.c.symbol;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      child: HardBox(
        color: InkColors.orange,
        radius: 8,
        border: 2.5,
        shadow: kShadowSm,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: Row(
          children: [
            Text('⌂', style: rText(13, color: Colors.white, height: 1.0)),
            const SizedBox(width: 7),
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  'ФЛИП · через ${g.flipMonths} мес вернётся ${fmtMoney(sym, g.flipValue)} — заморожено, в капитал не входит',
                  style: kText(9.5, weight: FontWeight.w900, color: Colors.white, ls: 0.4, height: 1.2),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _tilesRow() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
      child: Row(
        children: [
          Expanded(child: _tile('НАЛИЧНЫЕ', fmtShort(g.cash), bg: InkColors.gold, valueColor: InkColors.ink)),
          const SizedBox(width: 6),
          Expanded(child: _tile('ДОХОД', fmtShort(g.monthlyIncome), valueColor: InkColors.green)),
          const SizedBox(width: 6),
          Expanded(child: _tile('РАСХОДЫ', fmtShort(g.monthlyExpenses), valueColor: InkColors.red2)),
          const SizedBox(width: 6),
          Expanded(child: _tile('ПАССИВ', fmtShort(g.passiveIncome), valueColor: InkColors.teal2)),
        ],
      ),
    );
  }

  Widget _tile(String k, String v, {Color bg = InkColors.paper2, Color valueColor = InkColors.ink}) {
    // U-8: на узком экране (320 px) шаг шрифта меньше, чтобы 4 плитки не резались.
    final narrow = MediaQuery.sizeOf(context).width < 360;
    return Container(
      padding: EdgeInsets.symmetric(horizontal: narrow ? 3 : 4, vertical: 6),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: InkColors.ink, width: 2.5),
        boxShadow: kShadowSm,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(k, style: kText(narrow ? 6.5 : 7.5, weight: FontWeight.w800, ls: 0.5, height: 1.1).copyWith(color: InkColors.ink.withValues(alpha: 0.75))),
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(v, style: mText(narrow ? 11 : 13, color: valueColor)),
          ),
        ],
      ),
    );
  }

  Widget _goalBar() {
    final p = g.freedomProgress.clamp(0.0, 1.0).toDouble();
    final sym = g.c.symbol;
    // U-6: у страны с целью «выжить» (КНДР) шкала подписана по-другому —
    // вместо «СВОБОДА · 0%» игрок видит цель, реальное покрытие и требование «без долгов».
    final String label;
    if (g.survivalGoal) {
      final debtFree = g.totalDebt <= 1;
      label = 'ЦЕЛЬ ВЫЖИТЬ · ${(p * 100).round()}% · ${fmtMoney(sym, g.gold)} / ${fmtMoney(sym, g.freedomTarget)}'
          '${debtFree ? ' · БЕЗ ДОЛГОВ' : ' · ДОЛГИ ЕСТЬ'}';
    } else {
      label = 'СВОБОДА · ${(p * 100).round()}%';
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      child: SizedBox(
        height: 22,
        child: HardBox(
          color: InkColors.cream,
          radius: 6,
          border: 2.5,
          shadow: kShadowSm,
          padding: EdgeInsets.zero,
          child: Stack(
            fit: StackFit.expand,
            children: [
              CustomPaint(painter: StripedPainter(fraction: p, a: InkColors.teal, b: InkColors.teal2, stripe: 8)),
              Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    style: rText(10, ls: 1.4, shadows: const [Shadow(color: Color(0xCCFFFFFF), offset: Offset(0, 1))]),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Координаты клетки i (0..27) на сетке 8×8: ряды и колонки 1..8 по периметру.
  /// Углы 0, 7, 14, 21 — «Получка»; обход по часовой стрелке.
  (int, int) _cellPos(int i) {
    if (i <= 7) return (1, i + 1); // верх: 0..7 слева направо
    if (i <= 13) return (i - 6, 8); // право: 8..13 сверху вниз (ряды 2..7)
    if (i <= 21) return (8, 22 - i); // низ: 14..21 справа налево (колонки 8..1)
    return (29 - i, 1); // лево: 22..27 снизу вверх (ряды 7..2)
  }

  Widget _board() {
    const gap = 4.0;
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 6, 10, 0),
      child: LayoutBuilder(
        builder: (context, c) {
          final s = math.min(c.maxWidth, 430.0);
          final cell = (s - gap * 7) / 8;
          final children = <Widget>[];
          for (var i = 0; i < GameState.boardSize; i++) {
            final pos = _cellPos(i);
            children.add(Positioned(
              left: (pos.$2 - 1) * (cell + gap),
              top: (pos.$1 - 1) * (cell + gap),
              width: cell,
              height: cell,
              child: _boardCell(i, cell),
            ));
          }
          children.add(Positioned(
            left: cell + gap,
            top: cell + gap,
            width: 6 * cell + 5 * gap,
            height: 6 * cell + 5 * gap,
            child: _centerSun(),
          ));
          // Фишка игрока: плавно переезжает из клетки в клетку (AnimatedPositioned).
          final tp = _cellPos(_tokenPos);
          final tok = math.max(16.0, cell * 0.4);
          children.add(AnimatedPositioned(
            duration: const Duration(milliseconds: 140),
            curve: Curves.easeInOut,
            left: (tp.$2 - 1) * (cell + gap) + cell - tok - 1,
            top: (tp.$1 - 1) * (cell + gap) + 1,
            width: tok,
            height: tok,
            child: IgnorePointer(
              child: AnimatedScale(
                scale: _moving ? 1.12 : 1.0,
                duration: const Duration(milliseconds: 100),
                child: Container(
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: InkColors.red,
                    shape: BoxShape.circle,
                    border: Border.all(color: InkColors.ink, width: 2),
                    boxShadow: const [BoxShadow(color: InkColors.shadow75, offset: Offset(0, 2), blurRadius: 0)],
                  ),
                  child: Text('Я', style: rText(tok * 0.45, color: Colors.white, height: 1.0)),
                ),
              ),
            ),
          ));
          return Center(child: SizedBox(width: s, height: s, child: Stack(children: children)));
        },
      ),
    );
  }

  _CellSpec _cellSpec(String type) {
    final sym = g.c.symbol;
    return switch (type) {
      'payday' => _CellSpec(const Color(0xFFFFD75E), InkColors.gold, InkColors.ink, sym, 'ПОЛУЧКА',
          'Получка: доход, расходы, проценты; месяц идёт, даже если просто прошёл мимо'),
      'opportunity' => _CellSpec(const Color(0xFF2BA391), InkColors.teal, Colors.white, '◆', 'СДЕЛКА',
          'Шанс купить актив или выгодный инструмент'),
      'event' => _CellSpec(const Color(0xFFE8524B), InkColors.red, Colors.white, '!', 'СОБЫТИЕ',
          'Событие страны или жизни с выбором'),
      'doodad' => _CellSpec(const Color(0xFFE8759A), InkColors.pink, Colors.white, '✕', 'ТРАТА',
          'Импульсивная трата — проверка дисциплины'),
      'market' => _CellSpec(const Color(0xFF2C5EA0), InkColors.navy, Colors.white, '▲', 'РЫНОК',
          'Движение рынка: покупатели на активы, акции, ставки'),
      'rest' => _CellSpec(const Color(0xFFA98BDF), InkColors.purple, Colors.white, '☾', 'ОТДЫХ',
          'Передышка: стресс −10 и Устойчивость +0.1 — или пройти мимо'),
      _ => _CellSpec(InkColors.paper2, InkColors.paper3, InkColors.ink, '•', type, ''),
    };
  }

  Widget _boardCell(int index, double cell) {
    final type = GameState.tileTypes[index];
    final spec = _cellSpec(type);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _showToast('${spec.label}: ${spec.hint}'),
      child: HardBox(
        radius: 6,
        border: 2.5,
        gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [spec.c1, spec.c2]),
        shadow: kShadowXs,
        padding: const EdgeInsets.all(2),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SizedBox(
              width: cell * 0.8,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(spec.glyph, style: rText(cell * 0.27, color: spec.fg, height: 1.0)),
              ),
            ),
            const SizedBox(height: 1),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(spec.label, style: kText(6, color: spec.fg, weight: FontWeight.w900, ls: 0.2, height: 1.05)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _centerSun() {
    final pair = _rolling ? _shownDice2 != null : (g.lastDicePair != null && g.lastDicePair!.length == 2);
    final v1 = _rolling ? _shownDice : (pair ? g.lastDicePair![0] : (g.lastDice ?? _shownDice));
    final v2 = _rolling ? (_shownDice2 ?? 1) : (pair ? g.lastDicePair![1] : 1);
    final sum = _rolling ? (_shownDice + (_shownDice2 ?? 0)) : (g.lastDice ?? 0);
    final String label;
    if (_rolling) {
      label = pair ? 'БРОСОК: $v1 + $v2' : 'БРОСОК: $v1';
    } else if (g.lastDice == null) {
      label = 'БРОСОК: ?';
    } else if (g.lastDicePair != null) {
      label = 'СУММА: $sum';
    } else {
      label = 'БРОСОК: $sum';
    }
    final dieSize = pair ? 54.0 : 72.0;
    return HardBox(
      radius: 12,
      border: 3,
      color: const Color(0xFFF3CE72),
      padding: EdgeInsets.zero,
      child: Stack(
        fit: StackFit.expand,
        children: [
          CustomPaint(painter: const _SunburstPainter()),
          Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _die(v1, dieSize),
                    if (pair) ...[const SizedBox(width: 4), Text('+', style: rText(14)), const SizedBox(width: 4), _die(v2, dieSize)],
                  ],
                ),
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: InkColors.ink, width: 2.5),
                    boxShadow: kShadowXs,
                  ),
                  child: Text(label, style: rText(12, ls: 1, height: 1.1)),
                ),
                const SizedBox(height: 5),
                Text(
                  _rolling ? 'БРОСАЕМ…' : (_moving ? 'ФИШКА ИДЁТ…' : 'БРОСЬ КУБИК'),
                  style: kText(8, weight: FontWeight.w800, ls: 0.8, height: 1.1).copyWith(color: InkColors.ink.withValues(alpha: 0.7)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _die(int value, double size) {
    const pips = {
      1: [4],
      2: [0, 8],
      3: [0, 4, 8],
      4: [0, 2, 6, 8],
      5: [0, 2, 4, 6, 8],
      6: [0, 2, 3, 5, 6, 8],
    };
    final on = pips[value.clamp(1, 6)] ?? const [4];
    final dot = size * 0.17;
    return AnimatedRotation(
      turns: _rolling ? 0.02 * ((value.isEven) ? 1 : -1) : 0,
      duration: const Duration(milliseconds: 70),
      child: Transform.rotate(
        angle: -6 * math.pi / 180,
        child: Container(
          width: size,
          height: size,
          padding: EdgeInsets.all(size * 0.11),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: InkColors.ink, width: 4),
            boxShadow: const [
              BoxShadow(color: InkColors.ink, offset: Offset(0, 5), blurRadius: 0),
              BoxShadow(color: Color(0x401A140C), offset: Offset(6, 6), blurRadius: 0),
            ],
          ),
          child: Column(
            children: [
              for (var r = 0; r < 3; r++)
                Expanded(
                  child: Row(
                    children: [
                      for (var c = 0; c < 3; c++)
                        Expanded(
                          child: Center(
                            child: Container(
                              width: dot,
                              height: dot,
                              decoration: BoxDecoration(
                                color: on.contains(r * 3 + c) ? InkColors.ink : Colors.transparent,
                                shape: BoxShape.circle,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _logCard() {
    final entries = g.log.reversed.take(2).toList();
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 0),
      child: HardBox(
        color: InkColors.paper2,
        radius: 8,
        border: 2.5,
        shadow: kShadowSm,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final e in entries)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 1),
                child: Text.rich(
                  TextSpan(children: [
                    TextSpan(text: '${e.month == 0 ? 'СТАРТ' : 'МЕС ${e.month}'} · ', style: rText(8, ls: 0.6, height: 1.45)),
                    TextSpan(
                      text: e.month == 0 ? logText(g, e.text).replaceFirst('Старт: ', '') : logText(g, e.text),
                      style: kText(8.5, weight: FontWeight.w700, height: 1.45),
                    ),
                  ]),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _assetsRow() {
    Widget asset(String k, double value) {
      final on = value > 0.5;
      final box = Container(
        padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 5),
        decoration: BoxDecoration(
          color: on ? InkColors.cream : InkColors.paper,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: InkColors.ink, width: 2.5),
          boxShadow: on ? kShadowSm : null,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(k, style: kText(7, weight: FontWeight.w900, ls: 0.5, height: 1.1).copyWith(color: InkColors.ink.withValues(alpha: 0.65))),
            ),
            const SizedBox(height: 2),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(on ? fmtShort(value) : '—', style: mText(11)),
            ),
          ],
        ),
      );
      return Expanded(child: Opacity(opacity: on ? 1 : 0.55, child: box));
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      child: Row(
        children: [
          asset('ВКЛАД', g.deposit),
          const SizedBox(width: 6),
          asset('АКЦИИ', g.stocks),
          const SizedBox(width: 6),
          asset('АРЕНДА', g.rentalValue),
          const SizedBox(width: 6),
          asset('БИЗНЕС', g.businessValue),
        ],
      ),
    );
  }

  Widget _ticker() {
    final sym = g.c.symbol;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      child: HardBox(
        color: InkColors.cream,
        radius: 6,
        border: 2.5,
        shadow: kShadowSm,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        child: Row(
          children: [
            Text('▣', style: kText(12, weight: FontWeight.w900, height: 1.0)),
            const SizedBox(width: 6),
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text.rich(
                  TextSpan(children: [
                    TextSpan(text: 'ИНФЛЯЦИЯ ', style: kText(9, weight: FontWeight.w800, ls: 0.3, height: 1.2)),
                    TextSpan(text: '${g.c.inflation.toStringAsFixed(1)}%', style: mText(9, color: InkColors.red2)),
                    TextSpan(text: ' · ВКЛАД ', style: kText(9, weight: FontWeight.w800, ls: 0.3, height: 1.2)),
                    TextSpan(text: '${g.depositRateNow.toStringAsFixed(1)}%', style: mText(9, color: InkColors.red2)),
                    TextSpan(text: ' · КРЕДИТ ', style: kText(9, weight: FontWeight.w800, ls: 0.3, height: 1.2)),
                    TextSpan(text: '${g.c.lendingRate.toStringAsFixed(1)}%', style: mText(9, color: InkColors.red2)),
                    if (g.flipValue > 0.01) ...[
                      TextSpan(text: ' · ФЛИП ', style: kText(9, weight: FontWeight.w800, ls: 0.3, height: 1.2)),
                      TextSpan(text: '${g.flipMonths} мес · ${fmtMoney(sym, g.flipValue)}', style: mText(9, color: InkColors.orange)),
                    ],
                    if (Balance.cycleEnabled != 0) ...[
                      TextSpan(text: ' · ЦИКЛ ', style: kText(9, weight: FontWeight.w800, ls: 0.3, height: 1.2)),
                      TextSpan(text: '${g.cyclePhaseName.toUpperCase()} ${g.cycleMonth + 1}/${Balance.cyclePhaseMonths}', style: mText(9, color: InkColors.teal2)),
                    ],
                  ]),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ---------- Кнопка броска и нижняя навигация ----------

  Widget _rollArea() {
    // Месячных ограничений нет (B-2): на 24-м месяце и дальше — обычная кнопка броска.
    final busy = _rolling || _moving;
    final canRoll = !busy && g.boardCard == null && !g.finished;
    final acts = g.actionsLeft;
    final String sub;
    if (acts <= 0) {
      sub = 'ДЕЙСТВИЯ ЗАКОНЧИЛИСЬ';
    } else if (acts == 1) {
      sub = '1 ДЕЙСТВИЕ В ЗАПАСЕ';
    } else {
      sub = '$acts ДЕЙСТВИЯ В ЗАПАСЕ';
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      child: Row(
        children: [
          Expanded(
            child: HardButton.gold(
              label: _rolling ? 'БРОСАЕМ…' : (_moving ? 'ФИШКА ИДЁТ…' : 'БРОСИТЬ КУБИК'),
              subtitle: busy ? 'Идёт ход — второй бросок недоступен' : sub,
              onPressed: canRoll ? _roll : null,
            ),
          ),
          if (busy) ...[
            const SizedBox(width: 6),
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _skipAnimNow,
              child: Container(
                width: 64,
                height: 64,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: InkColors.ink,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: InkColors.ink, width: 2.5),
                  boxShadow: kShadowSm,
                ),
                child: Text('⏭\nПРОПУСТИТЬ', textAlign: TextAlign.center, style: kText(7, color: InkColors.gold, weight: FontWeight.w900, height: 1.25)),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _bottomNav() {
    final items = [('▦', 'ДОСКА'), ('▤', 'РЫНОК'), ('◈', 'НАВЫКИ'), ('✎', 'ДНЕВНИК'), if (g.expanded) ('▣', 'ОТЧЁТ')];
    return Container(
      decoration: const BoxDecoration(
        color: InkColors.paper2,
        border: Border(top: BorderSide(color: InkColors.ink, width: 3)),
      ),
      child: Row(
        children: [
          for (var i = 0; i < items.length; i++)
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  _disarmQuit(); // U-3: смена вкладки снимает подтверждение выхода
                  setState(() {
                    _tab = i;
                    _toast = null;
                  });
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  decoration: BoxDecoration(
                    color: _tab == i ? InkColors.ink : Colors.transparent,
                    border: i < items.length - 1
                        ? Border(right: BorderSide(color: InkColors.ink.withValues(alpha: 0.25), width: 2))
                        : null,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(items[i].$1, style: kText(13, color: _tab == i ? InkColors.gold : InkColors.ink, weight: FontWeight.w800, height: 1.15)),
                      Text(items[i].$2, style: rText(8.5, color: _tab == i ? InkColors.gold : InkColors.ink, ls: 0.6, height: 1.25)),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  // ---------- Вкладка «Рынок» ----------

  Widget _actionTile({
    required String title,
    required String sub,
    required String trailing,
    required Color color,
    VoidCallback? onTap,
    bool inkLetter = false,
    bool explainNoActions = true,
  }) {
    final enabled = onTap != null;
    // U-1: строки, которым не хватает действий, не только гаснут, но и объясняют
    // причину (без записи в журнал — она уходит в тост/лог только при успехе).
    final offHint = !enabled && explainNoActions && g.actionsLeft <= 0 ? ' · нет действий — брось кубик' : null;
    final letter = title.isEmpty ? '•' : title.substring(0, 1);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: HardBox(
          color: enabled ? InkColors.cream : InkColors.offBg,
          radius: 10,
          border: 2.5,
          shadow: enabled ? kShadowMd : null,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
          child: Opacity(
            opacity: enabled ? 1 : 0.55,
            child: Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: InkColors.ink, width: 2),
                  ),
                  child: Text(letter, style: rText(14, color: inkLetter ? InkColors.ink : Colors.white, height: 1.0)),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: rText(12.5, ls: 0.6, height: 1.15)),
                      const SizedBox(height: 2),
                      Text('$sub${offHint ?? ''}', style: kText(9.5, weight: FontWeight.w700, color: const Color(0xFF6B5C3E), height: 1.3)),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 96),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Text(trailing, style: mText(10, color: enabled ? InkColors.red2 : InkColors.ink)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _marketTab() {
    final c = g.c;
    final sym = c.symbol;
    final noAp = g.actionsLeft <= 0 || _rolling || _moving;
    VoidCallback? act(bool cond, VoidCallback f) => (cond && !noAp) ? f : null;
    final estRent = g.rentalPrice * c.realEstateYield / 100 / 12 * (1 - Balance.rentalVacancyPct / 100);
    final deposit25 = g.cash * 0.25;
    final down = g.homePrice * Balance.mortgageDownPaymentShare;
    // U-5: при ставке ниже 1% вклад замораживает деньги без дохода (КНДР — 0.0%).
    final depositDead = g.depositRateNow < 1;
    // U-7: параметры флипа (как в карточке события g_flip).
    final flipPrice = g.homePrice * Balance.dealsFlipDiscountShare;
    final flipSale = flipPrice * (1 + Balance.dealsFlipProfitPct / 100);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text('РЫНОК И РЕШЕНИЯ', style: rText(15, ls: 1.2))),
              PillTag('ДЕЙСТВИЯ ${g.actionsLeft}/${Balance.actionsPerMonth}', bg: g.actionsLeft > 0 ? InkColors.gold : InkColors.paper3),
            ],
          ),
          const SizedBox(height: 6),
          Container(height: 3, color: InkColors.ink),
          const SizedBox(height: 8),
          HardBox(
            color: InkColors.cream,
            radius: 6,
            border: 2.5,
            shadow: kShadowSm,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                'ПОТОК ${fmtSignedMoney(sym, g.monthlyNet)}/МЕС · ДОЛГ ${fmtMoney(sym, g.totalDebt)} · DTI ${(g.dtiNow * 100).round()}%${g.mortgageDebt > 0 ? ' · PTI ${(g.ptiNow * 100).round()}%' : ''} · СТРЕСС ${g.stress.round()}/100',
                style: kText(9, weight: FontWeight.w800, ls: 0.3),
              ),
            ),
          ),
          const SizedBox(height: 10),
          if (depositDead)
            _actionTile(
              title: 'ВКЛАД',
              sub: c.iso == 'PRK'
                  ? 'в КНДР вклады не работают: ставка 0.0% — деньги просто заморозятся'
                  : 'ставки ниже 1%: вклад не работает — деньги заморозятся без дохода',
              trailing: '${g.depositRateNow.toStringAsFixed(1)}%',
              color: InkColors.teal,
              onTap: null,
              explainNoActions: false,
            )
          else
            _actionTile(
              title: 'ВКЛАД 25%',
              sub: 'наличные −25% → вклад +25% · ставка ${g.depositRateNow.toStringAsFixed(1)}%',
              trailing: '+${fmtMoney(sym, deposit25)}',
              color: InkColors.teal,
              onTap: act(g.cash > 1, () => _do(() => g.depositAdd(g.cash * 0.25))),
            ),
          if (g.deposit > 1)
            _actionTile(
              title: 'СНЯТЬ ВКЛАД',
              sub: 'досрочное снятие: комиссия ${Balance.depositWithdrawPenaltyPct.round()}% · на вкладе ${fmtMoney(sym, g.deposit)}',
              trailing: fmtMoney(sym, g.deposit),
              color: InkColors.teal,
              onTap: act(true, () => _do(() => g.depositWithdraw(g.deposit))),
            ),
          if (c.stockMarket)
            _actionTile(
              title: 'КУПИТЬ АКЦИИ',
              sub: 'выбор количества: цена ${fmtMoney(sym, g.stockUnitPrice)}/акция · дрейф ≈${c.stockReturn.toStringAsFixed(1)}% · σ ${c.stockVolatility.toStringAsFixed(0)}% · дивиденды ${Balance.stockDividendPct.round()}%/год',
              trailing: fmtMoney(sym, g.cash),
              color: InkColors.navy,
              onTap: act(g.cash >= g.stockUnitPrice, () => _openStockTrade(true)),
            ),
          if (g.stocks > 0.01)
            _actionTile(
              title: 'ПРОДАТЬ АКЦИИ',
              sub: 'выбор количества · спред ${Balance.saleSpreadStocksPct.round()}% один раз · портфель ${fmtMoney(sym, g.stocks)}',
              trailing: fmtMoney(sym, g.stocks * (1 - Balance.saleSpreadStocksPct / 100)),
              color: InkColors.navy,
              onTap: act(true, () => _openStockTrade(false)),
            ),
          _actionTile(
            title: 'КУПИТЬ ЗОЛОТО/ВАЛЮТУ',
            sub: 'выбор суммы · FX-индекс ×${g.fxIndex.toStringAsFixed(2)} · защита от инфляции и девальвации',
            trailing: fmtMoney(sym, g.cash),
            color: InkColors.gold,
            inkLetter: true,
            onTap: act(g.cash > 1, () => _openGoldTrade(true)),
          ),
          if (g.gold > 0.01)
            _actionTile(
              title: 'ПРОДАТЬ ЗОЛОТО/ВАЛЮТУ',
              sub: 'выбор суммы · спред ${Balance.saleSpreadGoldPct.round()}% один раз · сейчас ${fmtMoney(sym, g.gold)}',
              trailing: fmtMoney(sym, g.gold * (1 - Balance.saleSpreadGoldPct / 100)),
              color: InkColors.gold,
              inkLetter: true,
              onTap: act(true, () => _openGoldTrade(false)),
            ),
          if (g.consumerDebt > 1 || g.bankLoan > 1)
            _actionTile(
              title: 'ПОГАСИТЬ ДОЛГ 25%',
              sub: 'сначала более дорогой · потреб. ${fmtMoney(sym, g.consumerDebt)} · банк ${fmtMoney(sym, g.bankLoan)}',
              trailing: fmtMoney(sym, math.min(g.cash, (g.consumerDebt + g.bankLoan) * 0.25)),
              color: InkColors.red,
              onTap: act(g.cash > 1, () => _do(() => g.payDebt((g.consumerDebt + g.bankLoan) * 0.25))),
            ),
          if (g.mortgageDebt > 1)
            _actionTile(
              title: 'ПОГАСИТЬ ИПОТЕКУ 10%',
              sub: 'PTI ${(g.ptiNow * 100).round()}% · долг ${fmtMoney(sym, g.mortgageDebt)}',
              trailing: fmtMoney(sym, math.min(g.cash, g.mortgageDebt * 0.10)),
              color: InkColors.red,
              onTap: act(g.cash > 1, () => _do(() => g.payMortgage(g.mortgageDebt * 0.10))),
            ),
          if (c.realEstate && !g.ownsHome)
            _actionTile(
              title: 'КУПИТЬ ЖИЛЬЁ',
              sub: 'взнос 20% + ипотека ${c.mortgageRate.toStringAsFixed(1)}% · PTI ${_ptiText(g.homePtiAfter, g.maxPti)} (лимит ${(g.maxPti * 100).round()}%)',
              trailing: fmtMoney(sym, down),
              color: InkColors.navy,
              onTap: act(g.cash >= down, () => _do(() => g.buyHome())),
            ),
          if (c.realEstate)
            _actionTile(
              title: 'АРЕНДНАЯ КВАРТИРА',
              sub: 'рента ~${fmtMoney(sym, estRent)}/мес (вакансия ${Balance.rentalVacancyPct.round()}%) · ремонт ${Balance.rentalRepairPct.round()}%/год',
              trailing: fmtMoney(sym, g.rentalPrice),
              color: InkColors.teal,
              onTap: act(g.cash >= g.rentalPrice, () => _do(() => g.buyRental())),
            ),
          // U-7: сделки v1.0 видны игроку не только в карточках-событиях.
          if (c.realEstate && g.flipValue <= 0.01 && g.flipMonths <= 0)
            _actionTile(
              title: 'ФЛИП НЕДВИЖИМОСТИ',
              sub: 'покупка с дисконт ${((1 - Balance.dealsFlipDiscountShare) * 100).round()}% → через ${Balance.dealsFlipHoldMonths} мес продажа '
                  '+${Balance.dealsFlipProfitPct.round()}% · без траты действия',
              trailing: '${fmtMoney(sym, flipPrice)} → ${fmtMoney(sym, flipSale)}',
              color: InkColors.orange,
              inkLetter: true,
              onTap: (_rolling || _moving || g.finished || g.cash + 1e-6 < flipPrice)
                  ? null
                  : () => _openTradeDialog(() => showFlipDialog(context, g)),
            ),
          if (g.businessAvailable && g.businesses.isNotEmpty) _businessPortfolio(sym),
          if (g.businessAvailable)
            _actionTile(
              title: 'КУПИТЬ БИЗНЕС · ${BusinessKind.values.length} ВИДОВ',
              sub: 'прибыль после операционных расходов, до личных налогов · риск и навык зависят от вида · 1 действие, только наличные',
              trailing: 'каталог →',
              color: InkColors.teal,
              onTap: act(!g.finished, _openBusinessCatalog),
            ),
          if (!g.hasCar)
            _actionTile(
              title: 'КУПИТЬ АВТОМОБИЛЬ · 3 КЛАССА',
              sub: 'эконом / универсал / дорогая · амортизация ${Balance.carDepreciationAnnualPct.map((e) => e.round()).join('/')}%/год · '
                  'содержание ${Balance.carOwnershipCostPct.round()}%/год · такси и курьер за 1 действие · можно в кредит',
              trailing: 'от ${fmtMoney(sym, g.carPrice)}',
              color: InkColors.navy,
              // U-10: та же строка, что и у остальных покупок — гаснет при 0 действиях.
              onTap: act(!g.finished, _openCarDialog),
            ),
          if (g.hasCar) ...[
            _actionTile(
              title: 'ТАКСИ · 1 ДЕЙСТВИЕ',
              sub: g.carBrokenMonths > 0
                  ? 'Авто в ремонте: подработки недоступны ещё ${g.carBrokenMonths} мес.'
                  : 'валовый ${fmtMoney(sym, g.taxiGross)} − топливо/износ ${fmtMoney(sym, g.taxiCosts)} = чистыми ${fmtMoney(sym, g.taxiNet)}'
                      '${g.sidejobInitiativeFactor > 1 ? ' (Инициатива ≥ ${Balance.carSidejobInitiativeThreshold.round()}: +${(Balance.carSidejobInitiativeBonusShare * 100).round()}%)' : ''} · разовый доход после налогов',
              trailing: fmtMoney(sym, g.taxiNet),
              color: InkColors.gold,
              inkLetter: true,
              onTap: act(g.carBrokenMonths == 0, () => _do(() => g.runTaxi())),
            ),
            _actionTile(
              title: 'КУРЬЕР · 1 ДЕЙСТВИЕ',
              sub: g.carBrokenMonths > 0
                  ? 'Авто в ремонте: подработки недоступны ещё ${g.carBrokenMonths} мес.'
                  : 'валовый ${fmtMoney(sym, g.courierGross)} − топливо/износ ${fmtMoney(sym, g.courierCosts)} = чистыми ${fmtMoney(sym, g.courierNet)}'
                      '${g.sidejobInitiativeFactor > 1 ? ' (Инициатива ≥ ${Balance.carSidejobInitiativeThreshold.round()}: +${(Balance.carSidejobInitiativeBonusShare * 100).round()}%)' : ''} · разовый доход после налогов',
              trailing: fmtMoney(sym, g.courierNet),
              color: InkColors.gold,
              inkLetter: true,
              onTap: act(g.carBrokenMonths == 0, () => _do(() => g.runCourier())),
            ),
          ],
          if (g.bankAvailable)
            _actionTile(
              title: 'КРЕДИТ В БАНКЕ',
              sub: 'DTI ${(g.dtiNow * 100).round()}% из лимита ${(g.maxDti * 100).round()}% · ставка от нагрузки и связей/харизмы',
              trailing: g.bankLoan > 0.01 ? 'платёж ${fmtMoney(sym, g.bankPayment)}/мес' : 'сумма · срок · график',
              color: InkColors.purple,
              onTap: act(true, _openLoan),
            ),
          _actionTile(
            title: 'БЛАГОТВОРИТЕЛЬНОСТЬ',
            sub: g.charityCooldownLeft > 0
                ? 'кулдаун: ещё ${g.charityCooldownLeft} мес. · 2 кубика на ${Balance.charityTurns} хода · харизма +${Balance.charityCharisma}'
                : '${(Balance.charityShareIncome * 100).round()}% оклада → 2 кубика на ${Balance.charityTurns} хода · харизма +${Balance.charityCharisma} · кулдаун ${Balance.charityCooldownMonths} мес',
            trailing: fmtMoney(sym, g.monthlyIncome * Balance.charityShareIncome),
            color: InkColors.pink,
            onTap: act(g.canDonate, () => _do(() => g.donate())),
          ),
          _actionTile(
            title: 'ОБУЧЕНИЕ',
            sub: 'навык +0.5 / +1.0 · 1 действие · ${Balance.studyPriceBase}–${Balance.studyPriceMax} × расходов; Карьера сразу +${Balance.careerStudySalaryBonusPct}% оклада',
            trailing: '→',
            color: InkColors.purple,
            onTap: act(true, () => setState(() => _tab = 2)),
          ),
        ],
      ),
    );
  }

  /// Портфель бизнесов: вид, стоимость, ожидаемая прибыль, этап запуска и бусты.
  Widget _businessPortfolio(String sym) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: HardBox(
        color: InkColors.cream,
        radius: 10,
        border: 2.5,
        shadow: kShadowSm,
        padding: const EdgeInsets.all(9),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(child: Text('МОИ БИЗНЕСЫ', style: rText(10, ls: 1.4))),
                Text('≈ ${fmtMoney(sym, g.businessMonthlyExpected)}/мес', style: mText(10, color: InkColors.teal2)),
              ],
            ),
            const SizedBox(height: 4),
            for (final b in g.businesses)
              Padding(
                padding: const EdgeInsets.only(bottom: 3),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${b.kind.shortName} · ${fmtMoney(sym, b.value)}', style: kText(9.5, weight: FontWeight.w900, height: 1.3)),
                    Text(
                      '≈ ${fmtMoney(sym, g.businessExpectedMonthly(b))}/мес${_businessStatus(b)}',
                      style: kText(8.5, weight: FontWeight.w700, color: const Color(0xFF6B5C3E), height: 1.3),
                    ),
                  ],
                ),
              ),
            // U-7: сделки v1.0 — продажа и венчурный раунд (без траты действия).
            const SizedBox(height: 5),
            Row(
              children: [
                Expanded(
                  child: MiniButton(
                    label: 'ПРОДАТЬ БИЗНЕС (ДО 95% ЦЕНЫ)',
                    expand: true,
                    fontSize: 9.5,
                    color: InkColors.teal,
                    bottomColor: InkColors.teal2,
                    onPressed: () => _openTradeDialog(() => showSellBusinessDialog(context, g)),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: MiniButton(
                    label: 'ВЕНЧУРНЫЙ РАУНД (${(Balance.dealsVentureStakeShare * 100).round()}%)',
                    expand: true,
                    fontSize: 9.5,
                    color: InkColors.purple,
                    bottomColor: InkColors.purple2,
                    onPressed: () => _openTradeDialog(() => showVentureDialog(context, g)),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  String _businessStatus(BusinessAsset b) {
    final parts = <String>[];
    final ramp = Balance.businessRampMonths[b.kind.index];
    if (ramp > 0 && b.monthsOwned < ramp) parts.add('запуск ${b.monthsOwned}/$ramp мес');
    if (b.boostMonths > 0) {
      final pct = (b.boostPct * 100).round();
      parts.add('${pct >= 0 ? '+' : '−'}${pct.abs()}% на ${b.boostMonths} мес');
    }
    parts.add('риск ${b.kind.riskLabel}');
    return ' · ${parts.join(' · ')}';
  }

  // ---------- Вкладка «Навыки» (обучение прямо в списке) ----------

  void _study(Skill s, double amount) {
    if (_rolling || _moving || g.finished) return;
    final before = g.log.length;
    setState(() => g.study(s, amount));
    if (g.finished) return;
    if (g.log.length > before) _showToast(logText(g, g.log.last.text));
  }

  Widget _miniAction({required String label, required bool enabled, required VoidCallback onTap}) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: enabled ? onTap : null,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 4),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: enabled ? InkColors.purple : const Color(0xFFD8CBB0),
          borderRadius: BorderRadius.circular(7),
          border: Border.all(color: InkColors.ink, width: 2.5),
          boxShadow: enabled ? kShadowSm : null,
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(label, style: rText(10.5, color: enabled ? Colors.white : const Color(0xFF9A8C6E), ls: 0.4, height: 1.1)),
        ),
      ),
    );
  }

  Widget _skillCard(Skill s, bool noAp) {
    final sym = g.c.symbol;
    final value = g.skills[s] ?? 0.0;
    final room = Balance.skillMax - value;
    final perPoint = g.studyPricePerPoint(s);
    final eff05 = math.min(0.5, room);
    final eff10 = math.min(1.0, room);
    final cost05 = eff05 * perPoint;
    final cost10 = eff10 * perPoint;
    final can05 = !noAp && eff05 > 0.001;
    final can10 = !noAp && eff10 > 0.001;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: HardBox(
        radius: 10,
        border: 3,
        shadow: kShadowMd,
        padding: const EdgeInsets.all(8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(child: Text(s.ruName.toUpperCase(), style: rText(11, ls: 0.8))),
                Text(value.toStringAsFixed(1), style: mText(13, color: InkColors.purple)),
              ],
            ),
            const SizedBox(height: 4),
            HardBox(
              radius: 4,
              border: 2.5,
              color: InkColors.cream,
              padding: EdgeInsets.zero,
              child: SizedBox(
                height: 14,
                width: double.infinity,
                child: CustomPaint(painter: StripedPainter(fraction: value / Balance.skillMax, a: InkColors.purple, b: InkColors.purple2, stripe: 6)),
              ),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: _miniAction(
                    label: eff05 <= 0.001 ? '+0.5 · МАКС' : '+0.5 · ${fmtMoney(sym, cost05)}',
                    enabled: can05,
                    onTap: () => _study(s, 0.5),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: _miniAction(
                    label: eff10 <= 0.001 ? '+1.0 · МАКС' : '+1.0 · ${fmtMoney(sym, cost10)}',
                    enabled: can10,
                    onTap: () => _study(s, 1.0),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _skillsTab() {
    final noAp = g.actionsLeft <= 0 || _rolling || _moving;
    final res = g.skills[Skill.resilience] ?? 0.0;
    final drift = math.max(0.0, Balance.stressMonthlyBase - Balance.stressMonthlyPerResilience * res);
    final cut = math.min(Balance.stressResilienceEventReductionCap, Balance.stressResilienceEventReductionPerLevel * res);
    final stressColor = (g.burnoutMonths > 0 || g.stress > Balance.burnoutThreshold) ? InkColors.red2 : InkColors.ink;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text('НАВЫКИ', style: rText(15, ls: 1.2))),
              Text('средний ${g.skillsAvg.toStringAsFixed(1)}', style: mText(10, color: InkColors.purple)),
              const SizedBox(width: 8),
              PillTag('ДЕЙСТВИЯ ${g.actionsLeft}/${Balance.actionsPerMonth}', bg: g.actionsLeft > 0 ? InkColors.gold : InkColors.paper3),
            ],
          ),
          const SizedBox(height: 6),
          Container(height: 3, color: InkColors.ink),
          const SizedBox(height: 8),
          HardBox(
            radius: 10,
            border: 2.5,
            color: InkColors.cream,
            shadow: kShadowSm,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('ОБУЧЕНИЕ', style: rText(10, ls: 1.6)),
                const SizedBox(height: 3),
                Text(
                  noAp
                      ? 'Действия в этом месяце закончились — брось кубик, чтобы получить ${Balance.actionsPerMonth} новых.'
                      : 'Цена +1.0 = (${Balance.studyPriceBase} + ${Balance.studyPricePerLevel} × уровень) × расходы/мес · 1 действие · Карьера сразу +${Balance.careerStudySalaryBonusPct}% оклада.',
                  style: kText(9.5, weight: FontWeight.w700, color: InkColors.ink.withValues(alpha: 0.72), height: 1.35),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          for (final s in Skill.values) _skillCard(s, noAp),
          const SizedBox(height: 2),
          HardBox(
            radius: 10,
            border: 3,
            shadow: kShadowMd,
            padding: const EdgeInsets.all(10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(child: Text('СТРЕСС И ЗДОРОВЬЕ', style: rText(11, ls: 1.2))),
                    Text('${g.stress.round()}/100', style: mText(12, color: stressColor)),
                  ],
                ),
                const SizedBox(height: 8),
                SkillMeter(
                  label: g.burnoutMonths > 0 ? 'ВЫГОРАНИЕ: ЕЩЁ ${g.burnoutMonths} МЕС.' : 'ПОРОГ ВЫГОРАНИЯ > ${Balance.burnoutThreshold.round()}',
                  value: g.stress,
                  max: Balance.stressMax,
                  labelWidth: 102,
                  colorA: InkColors.red,
                  colorB: InkColors.red2,
                  valueText: '${g.stress.round()}',
                ),
                const SizedBox(height: 7),
                Text(
                  'Дрейф +${drift.toStringAsFixed(1)}/мес · Устойчивость режет стресс событий на ${(cut * 100).round()}% · '
                  'при стрессе > ${Balance.burnoutThreshold.round()} — выгорание: доход −${Balance.burnoutIncomeDropPct.round()}% на ${Balance.burnoutMonths} мес.',
                  style: kText(9.5, weight: FontWeight.w700, height: 1.4),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Порог переговоров: (Карьера+Харизма)/2 ≥ ${g.negotiateThreshold.toStringAsFixed(1)} · DTI-лимит ${(g.maxDti * 100).round()}% · бизнесы: ${g.businesses.length} (≈ ${fmtMoney(g.c.symbol, g.businessMonthlyExpected)}/мес)',
            textAlign: TextAlign.center,
            style: kText(9, weight: FontWeight.w700, height: 1.35),
          ),
        ],
      ),
    );
  }

  // ---------- Вкладка «Дневник» ----------

  Widget _diaryTab() {
    final entries = g.log.reversed.toList();
    final flow = g.monthlyNet;
    final flowText = '${flow >= 0 ? '+' : '−'}${fmtShort(flow.abs())}';
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text('ДНЕВНИК РЕШЕНИЙ', style: rText(15, ls: 1.2))),
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => showGlossaryDialog(context),
                child: Text('СЛОВАРЬ', style: rText(9, color: InkColors.red2, ls: 0.8)),
              ),
              const SizedBox(width: 10),
              Text('мес ${g.month}', style: mText(10, color: InkColors.gold2)),
            ],
          ),
          const SizedBox(height: 6),
          Container(height: 3, color: InkColors.ink),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(child: _tile('ДОХОД', fmtShort(g.monthlyIncome), valueColor: InkColors.green)),
              const SizedBox(width: 6),
              Expanded(child: _tile('ПАССИВ', fmtShort(g.passiveIncome), valueColor: InkColors.teal2)),
              const SizedBox(width: 6),
              Expanded(child: _tile('РАСХОДЫ', fmtShort(g.monthlyExpenses), valueColor: InkColors.red2)),
              const SizedBox(width: 6),
              Expanded(child: _tile('ПОТОК', flowText, valueColor: flow >= 0 ? InkColors.green : InkColors.red2)),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: HardButton.red(
                  label: _quitArmed ? 'НАЖМИТЕ ЕЩЁ РАЗ: ЗАВЕРШИТЬ ПАРТИЮ' : 'ЗАВЕРШИТЬ ПАРТИЮ',
                  subtitle: _quitArmed ? 'Партия завершится с итогами «выход по решению игрока»' : 'Подвести итоги досрочно (выход по решению игрока)',
                  fontSize: 12,
                  letterSpacing: 1.0,
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                  onPressed: () {
                    // U-4: досрочный выход — не раньше первой получки.
                    if (g.month < 1) {
                      _showToast('Ещё не было ни одной получки — сыграть месяц?');
                      return;
                    }
                    if (_quitArmed) {
                      _disarmQuit();
                      _do(() => g.finishVoluntary());
                    } else {
                      _armQuit('Подтверждение: ещё раз «ЗАВЕРШИТЬ ПАРТИЮ» — итоги будут подведены');
                    }
                  },
                ),
              ),
              if (_quitArmed) ...[
                const SizedBox(width: 6),
                Expanded(
                  child: HardButton.gold(
                    label: 'ОТМЕНА',
                    subtitle: 'сброс через 5 с',
                    fontSize: 12,
                    letterSpacing: 1.0,
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
                    onPressed: _disarmQuit,
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 12),
          for (final e in entries)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: HardBox(
                color: InkColors.cream,
                radius: 8,
                border: 2.5,
                shadow: kShadowSm,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('▸', style: kText(11, color: InkColors.red2, weight: FontWeight.w900, height: 1.3)),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(e.month == 0 ? 'СТАРТ' : 'МЕС ${e.month}', style: rText(8, color: InkColors.red2, ls: 0.6, height: 1.2)),
                          const SizedBox(height: 2),
                          Text(
                            e.month == 0 ? logText(g, e.text).replaceFirst('Старт: ', '') : logText(g, e.text),
                            style: kText(10, weight: FontWeight.w700, height: 1.35),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 4),
          HardBox(
            color: InkColors.cream,
            radius: 8,
            border: 2.5,
            shadow: kShadowSm,
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('СОБЫТИЯ: ${g.eventToneStatsText().toUpperCase()}', style: kText(8.5, weight: FontWeight.w900, ls: 0.4, height: 1.35)),
                const SizedBox(height: 2),
                Text(
                  'Частота категорий — факт по вашей партии (веса заданы по сложности страны в balance.json). '
                  'Одноразовые доходы идут после налогов и видны в отчёте месяца.',
                  style: kText(8.5, weight: FontWeight.w700, color: const Color(0xFF6B5C3E), height: 1.35),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ---------- Карточка события поверх затемнённой доски ----------

  Widget _eventOverlay() {
    final card = g.boardCard!;
    final type = GameState.tileTypes[g.boardPos];
    final color = switch (type) {
      'opportunity' => InkColors.teal,
      'market' => InkColors.navy,
      'doodad' => InkColors.pink,
      _ => InkColors.red,
    };
    final label = switch (type) {
      'opportunity' => 'СДЕЛКА',
      'market' => 'РЫНОК',
      'doodad' => 'ТРАТА',
      _ => card.id.startsWith('ai_') ? 'СОБЫТИЕ · ИИ' : 'СОБЫТИЕ',
    };
    return Positioned.fill(
      child: Container(
        color: InkColors.ink.withValues(alpha: 0.72),
        child: LayoutBuilder(
          builder: (ctx, c) {
            final maxH = math.max(240.0, c.maxHeight - 96);
            return Align(
              alignment: Alignment.topCenter,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 78, 16, 16),
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: 398, maxHeight: maxH),
                  child: Container(
                    decoration: BoxDecoration(
                      color: InkColors.paper,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: InkColors.ink, width: 4),
                      boxShadow: const [BoxShadow(color: Color(0x8C000000), offset: Offset(8, 8), blurRadius: 0)],
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                          decoration: BoxDecoration(
                            color: color,
                            border: const Border(bottom: BorderSide(color: InkColors.ink, width: 4)),
                          ),
                          child: Row(
                            children: [
                              Text(label, style: rText(11, color: Colors.white, ls: 2)),
                              const Spacer(),
                              Text('МЕС ${g.month}', style: mText(9, color: Colors.white.withValues(alpha: 0.9), ls: 1)),
                            ],
                          ),
                        ),
                        Flexible(
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text(logText(g, card.title).toUpperCase(), style: rText(22, height: 1.05, ls: 0.3)),
                                const SizedBox(height: 8),
                                Text(logText(g, card.text), style: uText(14, color: const Color(0xFF2A2216))),
                                if (g.coach && card.concept != null) ...[
                                  const SizedBox(height: 8),
                                  HardBox(
                                    color: InkColors.cream,
                                    radius: 8,
                                    border: 2,
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                                    child: Text(
                                      'ЧЕМУ УЧИТ: ${logText(g, card.concept!).toUpperCase()}',
                                      style: kText(9, weight: FontWeight.w900, ls: 0.4, height: 1.3),
                                    ),
                                  ),
                                ],
                                const SizedBox(height: 12),
                                const DashedLine(),
                                const SizedBox(height: 12),
                                for (var i = 0; i < card.choices.length; i++)
                                  Padding(
                                    padding: const EdgeInsets.only(bottom: 8),
                                    child: _EventOption(
                                      label: logText(g, card.choices[i].label),
                                      sub: (!g.coach || card.choices[i].hint == null) ? null : logText(g, card.choices[i].hint!),
                                      best: i == 0,
                                      onTap: () {
                                        if (_rolling) return;
                                        setState(() {
                                          g.resolveBoardCard(i);
                                          _tab = 0;
                                        });
                                        _ai?.prefetch(g);
                                        // Короткий разбор итога выбора простым языком.
                                        if (g.log.isNotEmpty) _showToast(logText(g, g.log.last.text));
                                      },
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _toastView() {
    return Positioned(
      left: 16,
      right: 16,
      bottom: _tab == 0 ? 146 : 76,
      child: IgnorePointer(
        child: Center(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: InkColors.ink,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: InkColors.gold, width: 2),
              boxShadow: kShadowMd,
            ),
            child: Text(
              _toast!,
              textAlign: TextAlign.center,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: kText(10.5, color: InkColors.gold, weight: FontWeight.w800, height: 1.25),
            ),
          ),
        ),
      ),
    );
  }
}

class _CellSpec {
  final Color c1;
  final Color c2;
  final Color fg;
  final String glyph;
  final String label;
  final String hint;
  const _CellSpec(this.c1, this.c2, this.fg, this.glyph, this.label, this.hint);
}

class _EventOption extends StatelessWidget {
  final String label;
  final String? sub;
  final bool best;
  final VoidCallback onTap;
  const _EventOption({required this.label, this.sub, required this.best, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final fg = best ? Colors.white : InkColors.ink;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: best ? InkColors.teal : InkColors.cream,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: InkColors.ink, width: 3),
          boxShadow: const [BoxShadow(color: InkColors.shadow85, offset: Offset(3, 3), blurRadius: 0)],
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: kText(12.5, color: fg, weight: FontWeight.w800, height: 1.25)),
                  if (sub != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(sub!, style: kText(9.5, color: fg.withValues(alpha: 0.7), weight: FontWeight.w700, height: 1.25)),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text('→', style: mText(12, color: best ? Colors.white : InkColors.red2)),
          ],
        ),
      ),
    );
  }
}

/// «Солнце» в центре доски: чередующиеся лучи #FBE3A0 / #F3CE72 и пунктирный круг.
class _SunburstPainter extends CustomPainter {
  const _SunburstPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final r = math.sqrt(size.width * size.width + size.height * size.height);
    final rect = Rect.fromCircle(center: c, radius: r);
    const step = math.pi / 10; // 18°: 9° луч + 9° промежуток
    for (var i = 0; i < 20; i++) {
      final p = Path()
        ..moveTo(c.dx, c.dy)
        ..arcTo(rect, i * step, step, false)
        ..close();
      canvas.drawPath(p, Paint()..color = i.isEven ? const Color(0xFFFBE3A0) : const Color(0xFFF3CE72));
    }
    final dash = Paint()
      ..color = const Color(0x401A140C)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5;
    final rr = math.min(size.width, size.height) * 0.42;
    for (var a = 0.0; a < math.pi * 2; a += math.pi / 14) {
      canvas.drawArc(Rect.fromCircle(center: c, radius: rr), a, math.pi / 24, false, dash);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
