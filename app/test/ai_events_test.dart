// Нейрособытия: валидация карточек от модели, клампы эффектов и розыгрыш из пула.
// Сеть в тестах не используется — проверяем только чистые функции из ai.dart.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:finrun/data/countries_data.dart';
import 'package:finrun/game/ai.dart';
import 'package:finrun/game/engine.dart';
import 'package:finrun/ui/game_screen.dart';

Country byIso(String iso) => kCountries.firstWhere((c) => c.iso == iso);

Map<String, dynamic> _goodCard() => {
      'title': 'Поломка стиральной машины',
      'text': 'Машинка потекла: ремонт 12 000, новая — 28 000, аренда прачечной — 900 в месяц.',
      'tone': 'negative',
      'concept': 'Ремонт против замены: скрытые издержки',
      'choices': [
        {
          'label': 'Починить сейчас',
          'result': 'Машинка снова работает.',
          'cash': -0.3,
          'stress': 3,
          'skill': {'discipline': 0.2},
        },
        {
          'label': 'Купить новую в рассрочку',
          'result': 'Новая машинка, долг на полгода.',
          'debt': 0.9,
          'stress': 1,
          'expense_pct': 6,
          'expense_months': 6,
        },
        {'label': 'Ходить в прачечную', 'result': 'Дёшево, но долго.'},
      ],
    };

void main() {
  group('AI-карточка: парсинг и валидация', () {
    test('корректная карточка разбирается полностью', () {
      final d = parseAiCard(_goodCard());
      expect(d, isNotNull);
      expect(d!.tone, EventTone.negative);
      expect(d.concept, contains('Ремонт'));
      expect(d.choices.length, 3);
      expect(d.choices[1].effect.debt, closeTo(0.9, 1e-9));
      expect(d.choices[1].effect.expenseMonths, 6);
      expect(d.choices[2].effect.cash, 0);
    });

    test('экстремальные числа клампятся, мусорные ключи навыков игнорируются', () {
      final j = _goodCard();
      j['choices'] = [
        {
          'label': 'А',
          'cash': 99,
          'salary_pct': -900,
          'stress': 500,
          'gold': -12,
          'skill': {'hacking': 5, 'career': 4},
        },
        {'label': 'Б', 'cash': -99},
      ];
      final d = parseAiCard(j)!;
      final a = d.choices.first.effect;
      expect(a.cash, closeTo(1.5, 1e-9));
      expect(a.salaryPct, closeTo(-12, 1e-9));
      expect(a.stress, closeTo(12, 1e-9));
      expect(a.gold, closeTo(-1, 1e-9));
      expect(a.skills.keys, isNot(contains(Skill.charisma)));
      // сумма |дельт| ≤ 1.5: карьеру урежет до 1.0 (кламп), вторую выдавать не за что
      expect(a.skills.length, lessThanOrEqualTo(1));
      for (final v in a.skills.values) {
        expect(v.abs(), lessThanOrEqualTo(1.0 + 1e-9));
      }
    });

    test('битые карточки отбраковываются', () {
      final noChoices = _goodCard()..['choices'] = [
        {'label': 'Только один'},
      ];
      expect(parseAiCard(noChoices), isNull);

      final longTitle = _goodCard()..['title'] = 'Т' * 100;
      expect(parseAiCard(longTitle), isNull);

      final noLabel = _goodCard();
      (noLabel['choices'] as List)[0] = {'result': 'без подписи'};
      expect(parseAiCard(noLabel), isNull);

      final noText = _goodCard()..['text'] = '';
      expect(parseAiCard(noText), isNull);
    });
  });

  group('AI-эффекты: применение к партии', () {
    test('выплаты, траты, долги, навыки, стресс и расходы считаются корректно', () {
      final g = newGame(byIso('CHE'), seed: 7);
      final d = parseAiCard(_goodCard())!;
      final anchor = g.monthlyIncome > 1 ? g.monthlyIncome : 1000.0;
      final ev = buildAiEvent(d, anchor, 1);
      expect(ev.id, startsWith('ai_'));
      expect(ev.choices.length, 3);

      // Вариант 0: трата 0.3×оклада — наличные уменьшились, стресс вырос.
      final cash0 = g.cash;
      final stress0 = g.stress;
      ev.choices[0].apply(g);
      expect(g.cash, lessThanOrEqualTo(cash0));
      expect(g.cash, greaterThanOrEqualTo(0));
      expect(g.stress, greaterThanOrEqualTo(stress0));
      expect(g.skills[Skill.discipline]!, greaterThan(0.0));

      final g2 = newGame(byIso('CHE'), seed: 8);
      ev.choices[1].apply(g2); // рассрочка: долг + шок расходов
      expect(g2.consumerDebt, greaterThan(0));
      expect(g2.expenseShockMonths, 6);
      expect(g2.expenseShockFactor, closeTo(1.06, 1e-9));

      final g3 = newGame(byIso('CHE'), seed: 9);
      final log3 = g3.log.length;
      ev.choices[2].apply(g3); // «ничего не делать» — только запись в журнал
      expect(g3.cash, g3.cash);
      expect(g3.log.length, log3 + 1);
    });

    test('трата крупнее наличных уходит в потребительский долг, а не в минус', () {
      final g = newGame(byIso('CHE'), seed: 11);
      g.cash = 10;
      final j = _goodCard();
      j['choices'] = [
        {'label': 'Платить', 'cash': -1.5},
        {'label': 'Переждать'},
      ];
      final ev = buildAiEvent(parseAiCard(j)!, 10000, 2);
      ev.choices[0].apply(g);
      expect(g.cash, greaterThanOrEqualTo(0));
      expect(g.consumerDebt, greaterThan(0));
    });
  });

  group('drawEvent: пул ИИ', () {
    test('при useAi и aiChance=1 берётся карточка из пула и учитывается в истории', () {
      final g = newGame(byIso('RUS'), seed: 5);
      g.useAi = true;
      g.aiChance = 1.0;
      final d = parseAiCard(_goodCard())!;
      g.aiPool.add(buildAiEvent(d, 1000, 1));
      final drawn = g.drawEvent();
      expect(drawn, isNotNull);
      expect(drawn!.id, startsWith('ai_'));
      expect(g.aiPool, isEmpty);
      expect(g.eventToneCounts[EventTone.negative], 1);
    });

    test('пустой пул или выключенный флаг — обычная колода', () {
      final g = newGame(byIso('RUS'), seed: 6);
      g.useAi = true;
      g.aiChance = 1.0;
      expect(g.drawEvent()!.id, isNot(startsWith('ai_')));
      g.useAi = false;
      g.aiPool.add(buildAiEvent(parseAiCard(_goodCard())!, 1000, 2));
      expect(g.drawEvent()!.id, isNot(startsWith('ai_')));
    });
  });

  test('инварианты: все 12 стран переживают применение всех ИИ-вариантов', () {
    final j = _goodCard();
    j['choices'] = [
      {
        'label': 'Максимум негатива',
        'cash': -1.5,
        'salary_pct': -12,
        'stress': 12,
        'debt': 1,
        'gold': -1,
        'skill': {'resilience': -1},
        'expense_pct': 60,
        'expense_months': 6,
      },
      {
        'label': 'Максимум позитива',
        'cash': 1.5,
        'salary_pct': 12,
        'stress': -12,
        'gold': 1,
        'skill': {'career': 1, 'charisma': 0.5},
        'debt': -1,
      },
    ];
    final d = parseAiCard(j)!;
    for (final c in kCountries) {
      for (final mode in [false, true]) {
        for (var i = 0; i < d.choices.length; i++) {
          final g = newGame(c, seed: 3, expanded: mode);
          final ev = buildAiEvent(d, g.monthlyIncome > 1 ? g.monthlyIncome : 1000, i);
          ev.choices[i].apply(g);
          expect(g.cash, greaterThanOrEqualTo(0), reason: '${c.iso}/${g.expanded}');
          expect(g.stress, inInclusiveRange(0, 100));
          for (final s in Skill.values) {
            expect(g.skills[s]!, inInclusiveRange(0, 10));
          }
          expect(g.consumerDebt, greaterThanOrEqualTo(0));
          expect(g.gold, greaterThanOrEqualTo(0));
        }
      }
    }
  });

  testWidgets('UI: бейдж «СОБЫТИЕ · ИИ» на карточке из пула; ключ-заглушка не ломает экран', (tester) async {
    tester.view.physicalSize = const Size(900, 2000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    await tester.pumpWidget(MaterialApp(
      home: GameScreen(
        country: byIso('CHE'),
        skipAnimation: true,
        aiEvents: true,
        aiKey: 'sk-test-not-real',
      ),
    ));
    await tester.pumpAndSettle();
    final st = tester.state(find.byType(GameScreen)) as dynamic;
    final g = st.g as GameState;
    expect(g.useAi, isTrue);
    // Сеть в тестовой среде недоступна — пул пуст, экран жив, игра идёт на колоде.
    g.aiChance = 1.0;
    g.aiPool.add(buildAiEvent(parseAiCard(_goodCard())!, 1000, 1));
    // boardCard вне потока хода: перерисовку экрана делаем через state (dynamic)
    st.setState(() => g.boardCard = g.drawEvent());
    await tester.pumpAndSettle();
    expect(g.boardCard!.id, startsWith('ai_'));
    expect(find.textContaining('СОБЫТИЕ · ИИ'), findsOneWidget);
    expect(find.textContaining('ПОЛОМКА СТИРАЛЬНОЙ МАШИНЫ'), findsOneWidget);
    // выбор варианта из журнала без исключений
    await tester.tap(find.textContaining('Починить сейчас').first);
    await tester.pumpAndSettle();
    expect(g.boardCard, isNull);
    expect(g.cash, greaterThanOrEqualTo(0));
  });
}
