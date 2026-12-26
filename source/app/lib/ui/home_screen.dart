import 'package:material_ui/material_ui.dart';

import '../data/balance_data.dart';
import '../data/countries_data.dart';
import 'character_screen.dart';
import 'theme.dart';

/// Экран 1: выбор страны (стиль «настольная игра 90-х»).
class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  int _tier = 1;
  late String _iso;

  List<Country> _tierCountries(int tier) =>
      kCountries.where((c) => c.tier == tier).toList()..sort((a, b) => a.difficulty.compareTo(b.difficulty));

  @override
  void initState() {
    super.initState();
    _iso = _tierCountries(1).first.iso;
  }

  void _selectTier(int tier) {
    setState(() {
      _tier = tier;
      _iso = _tierCountries(tier).first.iso;
    });
  }

  void _next() {
    final c = kCountries.firstWhere((x) => x.iso == _iso);
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => CharacterScreen(country: c)));
  }

  @override
  Widget build(BuildContext context) {
    final list = _tierCountries(_tier);
    return FrameScaffold(
      child: Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.only(top: 10, bottom: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _header(),
                  const SizedBox(height: 6),
                  _sectionTitle('ВЫБЕРИ СТРАНУ'),
                  const SizedBox(height: 4),
                  _tierTabs(),
                  const SizedBox(height: 10),
                  for (final c in list) _countryCard(c),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 14),
            child: HardButton.red(label: 'ДАЛЕЕ →', onPressed: _next),
          ),
        ],
      ),
    );
  }

  Widget _header() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 4, 14, 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'ФИНБЕГ',
                  style: rText(24, color: InkColors.red, ls: 1, height: 1.0, shadows: const [Shadow(color: InkColors.ink, offset: Offset(2.5, 2.5))]),
                ),
                const SizedBox(height: 3),
                Text('ФИНАНСОВЫЙ СИМУЛЯТОР', style: kText(8, weight: FontWeight.w800, ls: 2.6)),
              ],
            ),
          ),
          Container(
            margin: const EdgeInsets.only(top: 4),
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
            decoration: BoxDecoration(color: InkColors.ink, borderRadius: BorderRadius.circular(4)),
            child: Text('v${Balance.rulesetVersion / 10}', style: mText(10, color: InkColors.gold, ls: 1)),
          ),
        ],
      ),
    );
  }

  Widget _sectionTitle(String text) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 2, 16, 8),
      child: Row(
        children: [
          Text(text, style: rText(15, ls: 1.2)),
          const SizedBox(width: 8),
          Expanded(child: Container(height: 3, decoration: BoxDecoration(color: InkColors.ink, borderRadius: BorderRadius.circular(2)))),
        ],
      ),
    );
  }

  Widget _tierTabs() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        children: [
          for (var t = 1; t <= 4; t++) ...[
            if (t > 1) const SizedBox(width: 5),
            Expanded(child: _tab(t)),
          ],
        ],
      ),
    );
  }

  Widget _tab(int t) {
    final list = _tierCountries(t);
    final range = '${fmtDiff(list.first.difficulty)}–${fmtDiff(list.last.difficulty)}';
    final on = _tier == t;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _selectTier(t),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 8),
        decoration: BoxDecoration(
          color: on ? InkColors.red : InkColors.paper2,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: InkColors.ink, width: 3),
          boxShadow: const [BoxShadow(color: InkColors.shadow90, offset: Offset(3, 3), blurRadius: 0)],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(kTierNames[t - 1].toUpperCase(), style: rText(10, color: on ? Colors.white : InkColors.ink, ls: 0.6, height: 1.1)),
            ),
            const SizedBox(height: 2),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(range, style: kText(8, color: on ? Colors.white : InkColors.ink, weight: FontWeight.w800, ls: 0.5, height: 1.1).copyWith(color: (on ? Colors.white : InkColors.ink).withValues(alpha: 0.75))),
            ),
          ],
        ),
      ),
    );
  }

  Widget _countryCard(Country c) {
    final selected = c.iso == _iso;
    final stars = (c.difficulty / 2).ceil().clamp(1, 5);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => setState(() => _iso = c.iso),
        child: HardCard(
          selected: selected,
          padding: const EdgeInsets.all(10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CountryFlag(c.iso, size: 58),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(c.name.toUpperCase(), style: rText(16, ls: 0.4, height: 1.1)),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        PillTag('СЛОЖНОСТЬ ${fmtDiff(c.difficulty)}', bg: InkColors.gold),
                        _starsPill(stars),
                      ],
                    ),
                    const SizedBox(height: 6),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Row(
                        children: [
                          _statMini('ДОХОД', fmtThousands(c.netIncome), InkColors.green),
                          const SizedBox(width: 12),
                          _statMini('РАСХОД', fmtThousands(c.essentialExpenses), InkColors.red2),
                          const SizedBox(width: 12),
                          _statMini('ИНФЛ.', '${c.inflation.toStringAsFixed(1)}%', InkColors.ink),
                        ],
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

  Widget _starsPill(int stars) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      decoration: BoxDecoration(
        color: InkColors.paper,
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: InkColors.ink, width: 2),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < 5; i++)
            Text(
              '★',
              style: TextStyle(
                fontFamily: 'Rubik',
                fontSize: 9,
                height: 1.1,
                fontWeight: FontWeight.w900,
                color: i < stars ? InkColors.gold2 : InkColors.ink.withValues(alpha: 0.22),
              ),
            ),
        ],
      ),
    );
  }

  Widget _statMini(String k, String v, Color color) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(k, style: kText(9, weight: FontWeight.w700, ls: 0.2, height: 1.1)),
        const SizedBox(height: 1),
        Text(v, style: mText(11, color: color)),
      ],
    );
  }
}
