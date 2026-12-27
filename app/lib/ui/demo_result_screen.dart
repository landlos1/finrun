import 'package:material_ui/material_ui.dart';

import '../data/countries_data.dart';
import '../game/engine.dart';
import 'result_view.dart';
import 'theme.dart';

/// Демо-состояние экрана итогов для визуальной проверки дизайна:
/// открывается по адресу `?demo=result` (веб-прототип).
class DemoResultScreen extends StatelessWidget {
  const DemoResultScreen({super.key});

  GameState _demo() {
    final g = newGame(kCountries.first, gender: Gender.female);
    g.month = 19;
    g.freedomMonth = 19;
    g.cash = 9000;
    // Реалистичная цель для Швейцарии v1.0: вклад 2,7 млн ₣ под 1,75% + аренда + дивиденды
    // покрывают расходы 3 900 ₣/мес (при старой ставке 0,6% понадобилось бы ~8 млн).
    g.deposit = 2700000;
    g.rentalValue = 120000;
    g.stocks = 250000;
    g.ownsHome = true;
    g.homeValue = 420000;
    g.mortgageDebt = 0;
    g.raiseSalary(1.8);
    g.skills[Skill.career] = 4.5;
    g.skills[Skill.discipline] = 7.0;
    g.skills[Skill.literacy] = 5.5;
    g.skills[Skill.initiative] = 3.0;
    g.skills[Skill.network] = 4.0;
    g.skills[Skill.charisma] = 3.5;
    g.skills[Skill.resilience] = 5.0;
    g.stableMonths = 3;
    g.log.add(GameLogEntry(18, '★ Пассивный доход покрыл расходы — финансовая свобода на 19-м месяце!', 'milestone'));
    g.finished = true;
    g.freedom = true;
    g.finishReason = 'freedom';
    return g;
  }

  @override
  Widget build(BuildContext context) {
    return FrameScaffold(
      child: ResultView(g: _demo(), onAgain: () {}, onHome: () {}),
    );
  }
}
