import 'package:finrun/data/balance_data.dart';
import 'package:finrun/data/countries_data.dart';
import 'package:finrun/game/engine.dart';
import 'package:finrun/main.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

Country byIso(String iso) => kCountries.firstWhere((c) => c.iso == iso);

void main() {
  test('женский пол: стартовый поток положителен во всех 12 странах, β сохраняется', () {
    for (final c in kCountries) {
      final m = newGame(c, seed: 1);
      final f = newGame(c, gender: Gender.female, seed: 1);
      final mFlow = m.monthlyIncome - m.monthlyExpenses;
      final fFlow = f.monthlyIncome - f.monthlyExpenses;
      expect(mFlow, greaterThan(0), reason: '${c.iso} (муж): поток ≤ 0');
      expect(fFlow, greaterThan(0), reason: '${c.iso} (жен): поток ≤ 0');
      expect(f.monthlyIncome, lessThan(m.monthlyIncome), reason: c.iso);
      expect(f.monthlyExpenses, lessThan(m.monthlyExpenses), reason: c.iso);
      // Обязательные расходы = β страны × фактический стартовый оклад: доля одинакова.
      expect(f.monthlyExpenses / f.monthlyIncome, closeTo(m.monthlyExpenses / m.monthlyIncome, 1e-9), reason: c.iso);
      expect(fFlow / f.monthlyIncome, closeTo(mFlow / m.monthlyIncome, 1e-9), reason: c.iso);
      expect(f.baseExpenses, lessThan(m.baseExpenses), reason: c.iso);
      expect(f.rentMonthly, lessThan(m.rentMonthly), reason: c.iso);
      expect(f.log.first.text, contains('β ='), reason: c.iso);
    }
  });

  test('женщина: первая получка не уводит в минус (Египет, Турция, Туркменистан, КНДР)', () {
    // Венесуэла исключена: гиперинфляция 252%/год даёт минус в первом месяце
    // у обоих полов (доход индексируется с лагом 2 мес — правило v2).
    for (final iso in ['EGY', 'TUR', 'TKM', 'PRK']) {
      for (final expanded in [false, true]) {
        final f = newGame(byIso(iso), gender: Gender.female, seed: 1, expanded: expanded);
        final cash0 = f.cash;
        f.boardPos = 5;
        f.rollBoardDice(forced: 2); // встаём на клетку 7 «Получка»
        expect(f.month, 1, reason: '$iso expanded=$expanded');
        expect(f.cash, greaterThan(cash0), reason: '$iso expanded=$expanded: после получки наличные не выросли');
        expect(f.unpaidBills, closeTo(0, 0.01), reason: '$iso expanded=$expanded');
        expect(f.overdueMonths, 0, reason: '$iso expanded=$expanded');
      }
    }
  });

  test('женщины: все 12 стран доходят до финала в классике и expanded', () {
    for (final c in kCountries) {
      for (final expanded in [false, true]) {
        final g = newGame(c, gender: Gender.female, seed: 11, expanded: expanded);
        var guard = 0;
        while (!g.finished && guard < 8000) {
          guard++;
          if (g.boardCard != null) {
            g.resolveBoardCard(0);
          } else if (g.month >= g.monthsTarget) {
            g.finishVoluntary();
          } else {
            g.rollBoardDice();
          }
          expect(g.cash, greaterThanOrEqualTo(-1e-9), reason: '${c.iso} expanded=$expanded: cash < 0');
        }
        expect(g.finished, isTrue, reason: '${c.iso} expanded=$expanded не завершилась');
        expect(g.month, lessThanOrEqualTo(g.monthsTarget), reason: '${c.iso} expanded=$expanded');
      }
    }
  });

  test('стартовые навыки: лимит 20 очков (10.0 уровней), шаг 0.5, потолок 10.0', () {
    final c = byIso('USA');
    final base = newGame(c, seed: 1);
    expect(base.skills.values.every((v) => v == 0.0), isTrue);

    final g = newGame(c, seed: 1, startingSkills: {Skill.career: 2.0, Skill.resilience: 1.5});
    expect(g.skills[Skill.career], 2.0);
    expect(g.skills[Skill.resilience], 1.5);
    expect(g.skills[Skill.literacy], 0.0);
    // Стартовые навыки не дают разового бонуса к окладу — только уровень навыка.
    expect(g.monthlyIncome, closeTo(base.monthlyIncome, 1e-9));
    expect(g.grossIncome, closeTo(base.grossIncome, 1e-9));
    expect(g.log.first.text, contains('Стартовые навыки'));
    expect(g.log.first.text, contains('Карьера 2.0'));

    // Ровно 20 очков = 10.0 уровней (Связи 5.0 + Харизма 5.0) — можно; растёт DTI-лимит.
    final maxed = newGame(c, seed: 1, startingSkills: {Skill.network: 5.0, Skill.charisma: 5.0});
    expect(maxed.creditSkillScore, closeTo(5.0, 1e-9));
    expect(maxed.maxDti, greaterThan(base.maxDti));
    expect(maxed.maxDti, closeTo(Balance.maxDtiBase + Balance.maxDtiSkillShare * 0.5, 1e-9));

    // 20 очков в один навык = 10.0 — потолок.
    final one = newGame(c, seed: 1, startingSkills: {Skill.career: 10.0});
    expect(one.skills[Skill.career], 10.0);

    // Больше 20 очков — ошибка.
    expect(() => newGame(c, seed: 1, startingSkills: {Skill.career: 10.0, Skill.literacy: 0.5}), throwsArgumentError);
    // Не шаг 0.5 — ошибка.
    expect(() => newGame(c, seed: 1, startingSkills: {Skill.career: 0.3}), throwsArgumentError);
    // Выше потолка 10.0 — ошибка.
    expect(() => newGame(c, seed: 1, startingSkills: {Skill.career: 10.5}), throwsArgumentError);
    // Отрицательное значение — ошибка.
    expect(() => newGame(c, seed: 1, startingSkills: {Skill.career: -0.5}), throwsArgumentError);
    // Пустая карта — как обычно, все 0.0.
    expect(newGame(c, seed: 1, startingSkills: const {}).skills[Skill.career], 0.0);

    // В expanded стартовая дисциплина 4.0 сразу даёт +1 к рейтингу на первой получке.
    final e = newGame(c, seed: 1, expanded: true, startingSkills: {Skill.discipline: 4.0});
    e.boardPos = 5;
    e.rollBoardDice(forced: 2);
    expect(e.creditRating, closeTo(Balance.ratingStart + Balance.ratingBaseBonus + 1, 1e-9));
  });

  testWidgets('персонаж: женский поток положителен, стартовые навыки 20 очков → доска', (tester) async {
    tester.view.physicalSize = const Size(780, 1688);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const FinRunApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text('ДАЛЕЕ →'));
    await tester.pumpAndSettle();

    final scrollable = find.byType(Scrollable).first;

    // Мужчина в Швейцарии (v1.0): доход 6 200 − расходы 3 900 = поток +2 300.
    await tester.scrollUntilVisible(find.text('+2 300'), 240, scrollable: scrollable);
    expect(find.text('+2 300'), findsOneWidget);

    // Женщина: доход и расходы масштабируются (×0.94), поток остаётся положительным.
    await tester.scrollUntilVisible(find.text('ЖЕНЩИНА'), -240, scrollable: scrollable);
    await tester.tap(find.text('ЖЕНЩИНА'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('+2 165'), 240, scrollable: scrollable);
    expect(find.text('5 835'), findsOneWidget);
    expect(find.text('3 671'), findsOneWidget);
    expect(find.text('+2 165'), findsOneWidget);

    // Стартовые навыки: 20 очков, 1 очко = +0.5.
    final plusCareer = find.byKey(const ValueKey('start_plus_career'));
    await tester.scrollUntilVisible(plusCareer, 240, scrollable: scrollable);
    expect(find.text('ОСТАЛОСЬ 20 ИЗ 20'), findsOneWidget);
    await tester.tap(plusCareer);
    await tester.pump();
    await tester.tap(plusCareer);
    await tester.pump();
    expect(find.text('ОСТАЛОСЬ 18 ИЗ 20'), findsOneWidget);
    expect(find.text('1.0'), findsOneWidget);

    // Сброс возвращает все 20 очков.
    await tester.tap(find.text('СБРОС'));
    await tester.pump();
    expect(find.text('ОСТАЛОСЬ 20 ИЗ 20'), findsOneWidget);
    expect(find.text('СБРОС'), findsNothing);

    // Карьера +1.0 (2 очка) и Финграмотность +0.5 (1 очко) → остаётся 17.
    await tester.tap(plusCareer);
    await tester.pump();
    await tester.tap(plusCareer);
    await tester.pump();
    final plusLit = find.byKey(const ValueKey('start_plus_literacy'));
    await tester.ensureVisible(plusLit);
    await tester.pump();
    await tester.tap(plusLit);
    await tester.pump();
    expect(find.text('ОСТАЛОСЬ 17 ИЗ 20'), findsOneWidget);

    // Стартуем: на вкладке «Навыки» видны стартовые значения.
    await tester.tap(find.text('НАЧАТЬ ИГРУ'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('НАВЫКИ'));
    await tester.pumpAndSettle();
    expect(find.text('1.0'), findsOneWidget);
    expect(find.text('0.5'), findsOneWidget);
    expect(find.text('0.0'), findsNWidgets(5));
  });
}
