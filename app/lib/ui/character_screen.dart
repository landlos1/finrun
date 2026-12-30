import 'package:material_ui/material_ui.dart';

import '../data/balance_data.dart';
import '../data/countries_data.dart';
import '../game/ai.dart';
import '../game/engine.dart';
import 'game_screen.dart';
import 'theme.dart';

/// 01a · Выбор персонажа (пол + равенство полов) в стиле оболочки finrun_app.
class CharacterScreen extends StatefulWidget {
  final Country country;
  const CharacterScreen({super.key, required this.country});

  @override
  State<CharacterScreen> createState() => _CharacterScreenState();
}

class _CharacterScreenState extends State<CharacterScreen> {
  bool _isWoman = false;
  bool _expanded = false;

  /// Игровое допущение: поправки рынка труда по полу (оклад, рост, переговоры).
  bool _genderAdjust = true;

  /// Режим обучения: подсказки, пояснения и «чему учит» на карточках событий.
  bool _coach = true;

  /// Пропускать анимацию броска и движения фишки (v0.9, §9).
  bool _skipAnim = false;

  /// Нейрособытия (эксперимент): часть колоды генерирует DeepSeek.
  bool _aiOn = false;
  final TextEditingController _aiKeyCtrl = TextEditingController(text: kAiKeyFromBuild);

  @override
  void dispose() {
    _aiKeyCtrl.dispose();
    super.dispose();
  }

  /// Стартовые навыки: сколько очков вложено в каждый (1 очко = startSkillStep).
  final Map<Skill, int> _startPts = {for (final s in Skill.values) s: 0};

  int get _pointsSpent => _startPts.values.fold(0, (a, b) => a + b);
  int get _pointsLeft => Balance.startSkillPoints - _pointsSpent;

  void _start() {
    final gender = _isWoman ? Gender.female : Gender.male;
    final startingSkills = <Skill, double>{
      for (final e in _startPts.entries)
        if (e.value > 0) e.key: e.value * Balance.startSkillStep,
    };
    Navigator.of(context).pushReplacement(MaterialPageRoute(
      builder: (_) => GameScreen(
        country: widget.country,
        gender: gender,
        expanded: _expanded,
        startingSkills: startingSkills,
        genderAdjust: _genderAdjust,
        coach: _coach,
        skipAnimation: _skipAnim,
        aiEvents: _aiOn && _aiKeyCtrl.text.trim().isNotEmpty,
        aiKey: _aiKeyCtrl.text.trim(),
      ),
    ));
  }

  /// Компактная карточка-переключатель (как «Расширенные финансы»).
  Widget _toggleCard({required String title, required String subtitle, required bool value, required VoidCallback onTap}) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: HardBox(
        color: value ? const Color(0xFFE9F2D9) : InkColors.cream,
        radius: 12,
        border: 3,
        shadow: kShadowMd,
        padding: const EdgeInsets.fromLTRB(12, 9, 10, 9),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: rText(11, ls: 1.2)),
                  const SizedBox(height: 3),
                  Text(subtitle, style: kText(9.5, weight: FontWeight.w700, color: const Color(0xFF6B5C3E), height: 1.35)),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Container(
              width: 54,
              height: 28,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: value ? InkColors.teal : InkColors.offBg,
                borderRadius: BorderRadius.circular(7),
                border: Border.all(color: InkColors.ink, width: 2.5),
                boxShadow: value ? kShadowXs : null,
              ),
              child: Text(
                value ? 'ВКЛ' : 'ВЫКЛ',
                style: rText(9, color: value ? Colors.white : const Color(0xFF6B5C3E), ls: 0.4, height: 1.0),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Карточка стартового распределения навыков: 20 очков, 1 очко = +0.5 навыка.
  Widget _skillsCard() {
    final left = _pointsLeft;
    final spent = _pointsSpent;
    return HardBox(
      radius: 12,
      border: 3,
      shadow: kShadow,
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text('СТАРТОВЫЕ НАВЫКИ', style: rText(11, ls: 1.4))),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: left > 0 ? InkColors.gold : InkColors.teal,
                  borderRadius: BorderRadius.circular(5),
                  border: Border.all(color: InkColors.ink, width: 2),
                ),
                child: Text(
                  'ОСТАЛОСЬ $left ИЗ ${Balance.startSkillPoints}',
                  style: rText(8.5, color: left > 0 ? InkColors.ink : Colors.white, ls: 0.4),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Text(
                  '1 очко = +${Balance.startSkillStep} к навыку · потолок ${Balance.skillMax.toStringAsFixed(1)} · всего ${Balance.startSkillPoints} очков на старте',
                  style: kText(9.5, weight: FontWeight.w700, color: const Color(0xFF6B5C3E), height: 1.35),
                ),
              ),
              if (spent > 0)
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => setState(() {
                    for (final s in Skill.values) {
                      _startPts[s] = 0;
                    }
                  }),
                  child: Padding(
                    padding: const EdgeInsets.only(left: 8),
                    child: Text('СБРОС', style: kText(9.5, weight: FontWeight.w900, color: InkColors.red2, ls: 0.6)),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          for (final s in Skill.values) _skillAllocRow(s, left),
        ],
      ),
    );
  }

  Widget _skillAllocRow(Skill s, int left) {
    final pts = _startPts[s] ?? 0;
    final level = pts * Balance.startSkillStep;
    final canMinus = pts > 0;
    final canPlus = left > 0 && level + Balance.startSkillStep <= Balance.skillMax + 1e-9;
    return Padding(
      padding: const EdgeInsets.only(bottom: 5),
      child: Row(
        children: [
          Expanded(child: Text(s.ruName.toUpperCase(), style: kText(10, weight: FontWeight.w800, ls: 0.3))),
          SizedBox(
            width: 38,
            child: Text(
              level.toStringAsFixed(1),
              textAlign: TextAlign.right,
              style: mText(11.5, color: pts > 0 ? InkColors.purple : InkColors.ink),
            ),
          ),
          const SizedBox(width: 8),
          _stepBtn(
            key: ValueKey('start_minus_${s.name}'),
            label: '−',
            enabled: canMinus,
            onTap: () => setState(() => _startPts[s] = pts - 1),
          ),
          const SizedBox(width: 5),
          _stepBtn(
            key: ValueKey('start_plus_${s.name}'),
            label: '+',
            enabled: canPlus,
            onTap: () => setState(() => _startPts[s] = pts + 1),
          ),
        ],
      ),
    );
  }

  Widget _stepBtn({required Key key, required String label, required bool enabled, required VoidCallback onTap}) {
    return GestureDetector(
      key: key,
      behavior: HitTestBehavior.opaque,
      onTap: enabled ? onTap : null,
      child: Container(
        width: 32,
        height: 27,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: enabled ? InkColors.purple : InkColors.offBg,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: InkColors.ink, width: 2),
          boxShadow: enabled ? kShadowXs : null,
        ),
        child: Text(label, style: rText(13, color: enabled ? Colors.white : const Color(0xFF9A8C6E), height: 1.0)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.country;
    final probe = newGame(c, gender: _isWoman ? Gender.female : Gender.male, genderAdjust: _genderAdjust);
    final pay = probe.genderIncomeFactor;
    final growth = probe.genderCareerFactor;
    final threshold = probe.negotiateThreshold;
    final payDelta = ((pay - 1) * 100).round();
    final eq = c.genderEquality.round();
    final flow = probe.monthlyIncome - probe.monthlyExpenses;

    return FrameScaffold(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 6),
            child: Row(
              children: [
                HardIconButton(glyph: '←', onTap: () => Navigator.of(context).pop()),
                Expanded(
                  child: Center(child: Text('ВЫБОР ПЕРСОНАЖА', style: rText(15, ls: 1.2))),
                ),
                const SizedBox(width: 34),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(14, 2, 14, 8),
              children: [
                HardBox(
                  color: const Color(0xFFFDF2D3),
                  radius: 12,
                  border: 3,
                  shadow: kShadow,
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    children: [
                      CountryFlag(c.iso, size: 46),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(c.name.toUpperCase(), style: rText(15, ls: 0.5)),
                            const SizedBox(height: 4),
                            Text('Равенство полов: $eq%', style: kText(10.5, weight: FontWeight.w800)),
                            const SizedBox(height: 5),
                            SizedBox(
                              height: 14,
                              width: double.infinity,
                              child: HardBox(
                                radius: 4,
                                border: 2,
                                color: InkColors.cream,
                                padding: EdgeInsets.zero,
                                child: Align(
                                  alignment: Alignment.centerLeft,
                                  child: FractionallySizedBox(
                                    widthFactor: (eq / 100).clamp(0.0, 1.0),
                                    heightFactor: 1,
                                    child: const ColoredBox(color: InkColors.teal),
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
                const SizedBox(height: 10),
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => setState(() => _expanded = !_expanded),
                  child: HardBox(
                    color: _expanded ? const Color(0xFFE9F2D9) : InkColors.cream,
                    radius: 12,
                    border: 3,
                    shadow: kShadowMd,
                    padding: const EdgeInsets.fromLTRB(12, 9, 10, 9),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('РАСШИРЕННЫЕ ФИНАНСЫ', style: rText(11, ls: 1.2)),
                              const SizedBox(height: 3),
                              Text(
                                'Классика включена по умолчанию. С флагом: рейтинг, карта, МФО, конверты, страховки, '
                                'автоправила, подписки и вкладка «Отчёт».',
                                style: kText(9.5, weight: FontWeight.w700, color: const Color(0xFF6B5C3E), height: 1.35),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          width: 54,
                          height: 28,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: _expanded ? InkColors.teal : InkColors.offBg,
                            borderRadius: BorderRadius.circular(7),
                            border: Border.all(color: InkColors.ink, width: 2.5),
                            boxShadow: _expanded ? kShadowXs : null,
                          ),
                          child: Text(
                            _expanded ? 'ВКЛ' : 'ВЫКЛ',
                            style: rText(9, color: _expanded ? Colors.white : const Color(0xFF6B5C3E), ls: 0.4, height: 1.0),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                _toggleCard(
                  title: 'РЕЖИМ ОБУЧЕНИЯ · ПОДСКАЗКИ',
                  subtitle: 'Пояснения, суммы и «чему учит» на карточках событий. Выкл — самостоятельная игра без подсказок.',
                  value: _coach,
                  onTap: () => setState(() => _coach = !_coach),
                ),
                const SizedBox(height: 10),
                _toggleCard(
                  title: 'ПРОПУСКАТЬ АНИМАЦИЮ ХОДА',
                  subtitle: 'Без прокрутки кубика и пошагового движения фишки — результат хода сразу. Во время хода можно пропустить кнопкой «Пропустить».',
                  value: _skipAnim,
                  onTap: () => setState(() => _skipAnim = !_skipAnim),
                ),
                const SizedBox(height: 10),
                _toggleCard(
                  title: 'НЕЙРОСОБЫТИЯ · ЭКСПЕРИМЕНТ',
                  subtitle: 'Часть карточек придумывает нейросеть (DeepSeek) под твою страну и цифры. '
                      'Нет сети или ключа — играет обычная колода.',
                  value: _aiOn,
                  onTap: () => setState(() => _aiOn = !_aiOn),
                ),
                if (_aiOn) ...[
                  const SizedBox(height: 8),
                  HardBox(
                    color: InkColors.cream,
                    radius: 12,
                    border: 3,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                    child: TextField(
                      controller: _aiKeyCtrl,
                      obscureText: true,
                      style: mText(12),
                      decoration: const InputDecoration(
                        labelText: 'API-ключ DeepSeek (sk-…)',
                        border: InputBorder.none,
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _PersonCard(
                        title: 'МУЖЧИНА',
                        icon: '♂',
                        color: InkColors.navy,
                        active: !_isWoman,
                        onTap: () => setState(() => _isWoman = false),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _PersonCard(
                        title: 'ЖЕНЩИНА',
                        icon: '♀',
                        color: InkColors.pink,
                        active: _isWoman,
                        onTap: () => setState(() => _isWoman = true),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                HardBox(
                  radius: 12,
                  border: 3,
                  shadow: kShadow,
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('КАК ПОЛ ВЛИЯЕТ НА КАРЬЕРУ', style: rText(11, ls: 1.4)),
                      const SizedBox(height: 8),
                      _ImpactRow(
                        'Стартовый оклад',
                        _isWoman ? '×${pay.toStringAsFixed(2)} (${payDelta >= 0 ? '+' : '−'}${payDelta.abs()}%)' : '×1.00',
                        _isWoman && _genderAdjust,
                      ),
                      _ImpactRow(
                        'Карьерный рост (раз в 12 получок)',
                        _isWoman ? '×${growth.toStringAsFixed(2)}' : '×1.00',
                        _isWoman && _genderAdjust,
                      ),
                      _ImpactRow(
                        'Порог переговоров (+12%)',
                        threshold.toStringAsFixed(1),
                        _isWoman && _genderAdjust,
                      ),
                      _ImpactRow(
                        'Расходы на старте (β × оклад)',
                        _isWoman && _genderAdjust ? '×${pay.toStringAsFixed(2)}' : '×1.00',
                        false,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        !_genderAdjust
                            ? 'Нейтральный режим: поправки рынка труда по полу отключены — оклад ×1.00, рост ×1.00, порог 6.0 для всех.'
                            : _isWoman
                                ? 'Игровое допущение (оценка WEF): чем ниже равенство в стране, тем меньше стартовый оклад и медленнее рост; порог переговоров выше. Обязательные расходы = β страны × ваш оклад, поэтому стартовый поток остаётся положительным.'
                                : 'Поправок нет: оклад ×1.00, рост ×1.00, порог 6.0. Обязательные расходы = β страны × оклад.',
                        style: uText(12.5),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                _toggleCard(
                  title: 'ПОПРАВКИ РЫНКА ТРУДА ПО ПОЛУ',
                  subtitle: 'Игровое допущение, а не врождённые различия: при выкл. женщина и мужчина стартуют с одинаковым окладом и ростом.',
                  value: _genderAdjust,
                  onTap: () => setState(() => _genderAdjust = !_genderAdjust),
                ),
                const SizedBox(height: 12),
                _skillsCard(),
                const SizedBox(height: 12),
                HardBox(
                  radius: 12,
                  border: 3,
                  shadow: kShadow,
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('СТАРТ', style: rText(11, ls: 1.4)),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          _StartStat('ДОХОД', fmtThousands(probe.monthlyIncome), InkColors.green),
                          _StartStat('РАСХОДЫ', fmtThousands(probe.monthlyExpenses), InkColors.red2),
                          _StartStat(
                            'ПОТОК',
                            '${flow >= 0 ? '+' : '−'}${fmtThousands(flow.abs())}',
                            flow > 0 ? InkColors.teal : InkColors.red2,
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Стартовые навыки: $_pointsSpent из ${Balance.startSkillPoints} очков (+${Balance.startSkillStep} за очко). Дальше — обучение +0.5 / +1.0 за 1 действие '
                        '(цена ${Balance.studyPriceBase}–${Balance.studyPriceMax} × расходов) и десятые доли в событиях. В месяце ${Balance.actionsPerMonth} действия: '
                        'налоги, стресс, инфляция 0.7× для дохода с лагом ${Balance.incomeLagMonths} мес.',
                        style: kText(9.5, weight: FontWeight.w600, color: const Color(0xFF6B5C3E), height: 1.45),
                      ),
                      const SizedBox(height: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
                        decoration: BoxDecoration(
                          color: _expanded ? InkColors.teal : InkColors.paper,
                          borderRadius: BorderRadius.circular(5),
                          border: Border.all(color: InkColors.ink, width: 2),
                        ),
                        child: Text(
                          _expanded
                              ? 'РЕЖИМ: РАСШИРЕННЫЕ ФИНАНСЫ · отчёт, рейтинг, карточка долгов, страховки, конверты'
                              : 'РЕЖИМ: КЛАССИКА · правила v2 без изменений',
                          style: kText(8.5, weight: FontWeight.w900, ls: 0.4, color: _expanded ? Colors.white : InkColors.ink, height: 1.25),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 14),
            child: SizedBox(
              width: double.infinity,
              child: HardButton.red(label: 'НАЧАТЬ ИГРУ', onPressed: _start),
            ),
          ),
        ],
      ),
    );
  }
}

class _PersonCard extends StatelessWidget {
  final String title;
  final String icon;
  final Color color;
  final bool active;
  final VoidCallback onTap;
  const _PersonCard({required this.title, required this.icon, required this.color, required this.active, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          color: active ? color : InkColors.paper2,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: InkColors.ink, width: 3),
          boxShadow: active ? kShadow : kShadowMd,
        ),
        child: Column(
          children: [
            Text(
              icon,
              style: TextStyle(fontSize: 34, color: active ? Colors.white : InkColors.ink, fontWeight: FontWeight.w700, height: 1.15),
            ),
            const SizedBox(height: 4),
            Text(title, style: rText(13, color: active ? Colors.white : InkColors.ink, ls: 0.8)),
          ],
        ),
      ),
    );
  }
}

class _ImpactRow extends StatelessWidget {
  final String k;
  final String v;
  final bool highlight;
  const _ImpactRow(this.k, this.v, this.highlight);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          Expanded(child: Text(k, style: kText(10.5, weight: FontWeight.w700))),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
            decoration: BoxDecoration(
              color: highlight ? InkColors.pink : InkColors.paper,
              borderRadius: BorderRadius.circular(5),
              border: Border.all(color: InkColors.ink, width: 2),
            ),
            child: Text(v, style: mText(10, color: highlight ? Colors.white : InkColors.ink)),
          ),
        ],
      ),
    );
  }
}

class _StartStat extends StatelessWidget {
  final String k;
  final String v;
  final Color color;
  const _StartStat(this.k, this.v, this.color);

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(k, style: kText(8, weight: FontWeight.w900)),
          const SizedBox(height: 1),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(v, style: mText(12, color: color)),
          ),
        ],
      ),
    );
  }
}
