// Живая проверка «нейрособытий»: реальные запросы к DeepSeek + применение
// карточек к настоящему состоянию игры. Запуск (из app/):
//   $env:FINRUN_AI_KEY = (Get-Content '..\..\Downloads\для ии.txt' | Select-String '^api ').ToString().Substring(4)
//   dart run tool/ai_live.dart
// В репозиторий ключ не попадает.
import 'dart:io';

import 'package:finrun/data/countries_data.dart';
import 'package:finrun/game/ai.dart';
import 'package:finrun/game/engine.dart';

Country byIso(String iso) => kCountries.firstWhere((c) => c.iso == iso);

Future<void> main(List<String> args) async {
  final key = Platform.environment['FINRUN_AI_KEY'] ?? '';
  if (key.isEmpty) {
    stderr.writeln('Нужен FINRUN_AI_KEY');
    exitCode = 2;
    return;
  }
  final perCountry = args.isEmpty ? 1 : int.parse(args.first);
  var ok = 0;
  var bad = 0;
  for (final iso in ['CHE', 'RUS', 'EGY', 'VEN', 'PRK']) {
    final g = newGame(byIso(iso), seed: 2027);
    final ai = AiEvents(apiKey: key, minInterval: Duration.zero);
    for (var n = 0; n < perCountry; n++) {
      await ai.prefetch(g);
    }
    stdout.writeln('\n===== $iso (${g.c.name}) · карточек в пуле: ${g.aiPool.length} '
        'сгенерировано: ${ai.generated}, брак: ${ai.failed} =====');
    for (final ev in g.aiPool) {
      stdout.writeln('— ${ev.title} [${ev.tone.name}]');
      stdout.writeln('  ${ev.text}');
      if (ev.concept != null) stdout.writeln('  обучает: ${ev.concept}');
      for (final ch in ev.choices) {
        stdout.writeln('    • ${ch.label}');
      }
      // Применяем первый вариант и проверяем инварианты.
      final cash0 = g.cash;
      ev.choices.first.apply(g);
      final sane = g.cash >= 0 &&
          g.stress >= 0 &&
          g.stress <= 100 &&
          g.consumerDebt >= 0 &&
          g.gold >= 0 &&
          g.skills.values.every((v) => v >= 0 && v <= 10) &&
          g.cash.isFinite;
      if (sane) {
        ok++;
      } else {
        bad++;
        stdout.writeln('    !! инварианты нарушены (cash $cash0 → ${g.cash}, stress ${g.stress})');
      }
    }
  }
  stdout.writeln('\nИТОГ: карточек применено $ok, с нарушениями $bad');
  if (bad > 0) exitCode = 1;
}
