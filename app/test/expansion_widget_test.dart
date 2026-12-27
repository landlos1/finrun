import 'dart:ui';

import 'package:finrun/main.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('расширенные финансы: флаг на персонаже → вкладка «Отчёт» → конверт, отпуск, страховка', (tester) async {
    tester.view.physicalSize = const Size(780, 1688);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const FinRunApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text('ДАЛЕЕ →'));
    await tester.pumpAndSettle();

    expect(find.text('РАСШИРЕННЫЕ ФИНАНСЫ'), findsOneWidget);
    await tester.tap(find.text('РАСШИРЕННЫЕ ФИНАНСЫ'));
    await tester.pump();
    // Экран персонажа — ListView: переключатели ниже могут быть вне области видимости;
    // что флаг включился, проверяем по появлению вкладки «ОТЧЁТ» после старта игры.
    expect(find.text('ВКЛ'), findsWidgets);

    await tester.tap(find.text('НАЧАТЬ ИГРУ'));
    await tester.pumpAndSettle();

    // В расширенном режиме появилась пятая вкладка «ОТЧЁТ».
    expect(find.text('ОТЧЁТ'), findsOneWidget);
    await tester.tap(find.text('ОТЧЁТ'));
    await tester.pumpAndSettle();
    expect(find.text('ФИНАНСОВЫЙ ОТЧЁТ'), findsOneWidget);
    expect(find.text('ДЕЙСТВИЯ 2/2'), findsOneWidget);

    // Конверт «Подушка»: 10% оклада (620 ₣) из наличных, бесплатно.
    final stash = find.textContaining('ПОДУШКА · ');
    await tester.ensureVisible(stash);
    await tester.pumpAndSettle();
    await tester.tap(stash.first);
    await tester.pumpAndSettle();
    expect(find.textContaining('ПОДУШКА · ₣620'), findsOneWidget);
    expect(find.textContaining('Конверты'), findsWidgets);

    // Отпуск: 1 действие (880 ₣ из наличных), стресс снижается.
    final rest = find.textContaining('ОТДОХНУТЬ · ');
    await tester.ensureVisible(rest);
    await tester.pumpAndSettle();
    await tester.tap(rest.first);
    await tester.pumpAndSettle();
    expect(find.textContaining('ДЕЙСТВИЯ 1/2'), findsOneWidget);

    // Страховка «Здоровье»: первый взнос 1% оклада (62 ₣) списывается сразу.
    final health = find.text('ЗДОРОВЬЕ');
    await tester.ensureVisible(health);
    await tester.pumpAndSettle();
    await tester.tap(health);
    await tester.pumpAndSettle();
    expect(find.text('ЗДОРОВЬЕ · АКТИВЕН'), findsOneWidget);
    expect(find.textContaining('СТРАХОВАНИЕ · ₣62/МЕС'), findsOneWidget);
  });
}
