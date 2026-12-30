import 'package:finrun/main.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('главная → персонаж → доска → вкладка навыков (обучение)', (tester) async {
    await tester.pumpWidget(const FinRunApp());
    await tester.pumpAndSettle();

    expect(find.text('ФИНБЕГ'), findsOneWidget);
    expect(find.text('ВЫБЕРИ СТРАНУ'), findsOneWidget);
    expect(find.text('ЛЁГКИЙ'), findsOneWidget);
    expect(find.text('ДАЛЕЕ →'), findsOneWidget);

    await tester.tap(find.text('ДАЛЕЕ →'));
    await tester.pumpAndSettle();

    expect(find.text('ВЫБОР ПЕРСОНАЖА'), findsOneWidget);
    expect(find.text('МУЖЧИНА'), findsOneWidget);
    expect(find.text('ЖЕНЩИНА'), findsOneWidget);
    expect(find.text('НАЧАТЬ ИГРУ'), findsOneWidget);

    // Экран длинный (тумблеры v1.0): прокручиваем к элементу перед тапом,
    // иначе тап приходится за границей окна и не регистрируется.
    await tester.ensureVisible(find.text('ЖЕНЩИНА'));
    await tester.pump();
    await tester.tap(find.text('ЖЕНЩИНА'));
    await tester.pump();
    await tester.ensureVisible(find.text('НАЧАТЬ ИГРУ'));
    await tester.pump();
    await tester.tap(find.text('НАЧАТЬ ИГРУ'));
    await tester.pumpAndSettle();

    expect(find.text('БРОСИТЬ КУБИК'), findsOneWidget);
    expect(find.text('ДОСКА'), findsOneWidget);
    expect(find.text('РЫНОК'), findsWidgets);
    expect(find.text('НАВЫКИ'), findsOneWidget);
    expect(find.text('ДНЕВНИК'), findsOneWidget);

    // Вкладка «Навыки»: у каждого из 7 навыков кнопки обучения с ценой.
    // Женщина в Швейцарии: оклад ×0.9412, расходы 3 900×0.9412 → +0.5 = 0.045 × расходов ≈ ₣165.
    await tester.tap(find.text('НАВЫКИ'));
    await tester.pumpAndSettle();
    expect(find.text('ОБУЧЕНИЕ'), findsOneWidget);
    expect(find.textContaining('+0.5 · ₣165'), findsNWidgets(7));
    await tester.ensureVisible(find.textContaining('+0.5 · ₣165').first);
    await tester.pump();
    await tester.tap(find.textContaining('+0.5 · ₣165').first);
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.textContaining('ДЕЙСТВИЯ 2/3'), findsOneWidget);
    expect(find.text('0.5'), findsOneWidget);
    // Даём тосту погаснуть, чтобы не оставлять таймер.
    await tester.pump(const Duration(seconds: 3));
  });
}
