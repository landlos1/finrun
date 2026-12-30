// Нейрособытия (эксперимент): генерация карточек событий через DeepSeek API.
//
// Принципы:
//  • движок остаётся синхронным и чистым — сеть трогает только этот файл;
//  • всё, что вернула модель, проходит валидацию и жёсткие клампы: нейросеть
//    не может выдать деньги больше 1.5 окладов, навык больше ±1 и т.п.;
//  • при любой ошибке (сеть, JSON, лимиты) карточка молча отбрасывается —
//    игра продолжается на обычной колоде;
//  • ключ API не хранится в репозитории: передаётся сборкой
//    --dart-define=FINRUN_AI_KEY=... или вводится на экране персонажа.
import 'dart:convert';
import 'dart:math' as math;

import 'package:http/http.dart' as http;

import 'engine.dart';

/// Ключ, вшитый в сборку (--dart-define), пустой — поле ввода на экране персонажа.
const String kAiKeyFromBuild = String.fromEnvironment('FINRUN_AI_KEY');

/// Эффекты одного варианта выбора. Все величины клампятся в [eventFromAiJson].
class AiEffect {
  final double cash; // × оклада, разово (−1.5…1.5)
  final double salaryPct; // permanently %, (−12…12)
  final double stress; // пункты (−12…12)
  final Map<Skill, double> skills; // каждый −1…1
  final double expensePct; // временный рост расходов % (0…60)
  final int expenseMonths; // 1…6
  final double debt; // × оклада, потребительский долг (−1…1)
  final double gold; // × оклада, валюта/золото (−1…1)

  const AiEffect({
    this.cash = 0,
    this.salaryPct = 0,
    this.stress = 0,
    this.skills = const {},
    this.expensePct = 0,
    this.expenseMonths = 0,
    this.debt = 0,
    this.gold = 0,
  });
}

class AiChoiceData {
  final String label;
  final String result;
  final AiEffect effect;
  const AiChoiceData(this.label, this.result, this.effect);
}

class AiCardData {
  final String title;
  final String text;
  final EventTone tone;
  final String? concept;
  final List<AiChoiceData> choices;
  const AiCardData({
    required this.title,
    required this.text,
    required this.tone,
    required this.choices,
    this.concept,
  });
}

double _num(Object? v, double fallback) => v is num ? v.toDouble() : fallback;
String _str(Object? v) => v is String ? v.trim() : '';

/// Парсит и валидирует JSON карточки от модели. Возвращает null при любом
/// несоответствии схеме — игра не должна зависеть от качества ответа сети.
/// [anchor] — не используется здесь: денежная база снимается в [buildAiEvent].
AiCardData? parseAiCard(Map<String, dynamic> j) {
  final title = _str(j['title']);
  final text = _str(j['text']);
  if (title.isEmpty || title.length > 64) return null;
  if (text.isEmpty || text.length > 320) return null;

  final toneRaw = _str(j['tone']).toLowerCase();
  final tone = switch (toneRaw) {
    'positive' => EventTone.positive,
    'negative' => EventTone.negative,
    _ => EventTone.choice,
  };

  final concept = _str(j['concept']);

  final rawChoices = j['choices'];
  if (rawChoices is! List || rawChoices.length < 2 || rawChoices.length > 4) return null;
  final choices = <AiChoiceData>[];
  var skillSum = 0.0;
  for (final raw in rawChoices) {
    if (raw is! Map) return null;
    final label = _str(raw['label']);
    if (label.isEmpty || label.length > 72) return null;
    final result = _str(raw['result']);

    final cash = _num(raw['cash'], 0).clamp(-1.5, 1.5).toDouble();
    final salaryPct = _num(raw['salary_pct'], 0).clamp(-12.0, 12.0).toDouble();
    final stress = _num(raw['stress'], 0).clamp(-12.0, 12.0).toDouble();
    final debt = _num(raw['debt'], 0).clamp(-1.0, 1.0).toDouble();
    final gold = _num(raw['gold'], 0).clamp(-1.0, 1.0).toDouble();
    final expensePct = _num(raw['expense_pct'], 0).clamp(0.0, 60.0).toDouble();
    final expenseMonths = expensePct > 0
        ? _num(raw['expense_months'], 3).round().clamp(1, 6)
        : 0;

    final skills = <Skill, double>{};
    final rawSkills = raw['skill'];
    if (rawSkills is Map) {
      rawSkills.forEach((k, v) {
        final name = '$k'.toLowerCase();
        for (final s in Skill.values) {
          if (s.name == name) {
            final d = _num(v, 0).clamp(-1.0, 1.0).toDouble();
            if (d.abs() >= 0.05 && skillSum + d.abs() <= 1.5) {
              skills[s] = d;
              skillSum += d.abs();
            }
          }
        }
      });
    }

    // Запрет «бесплатных денег»: если эффект нулевой хотя бы в одном варианте — норма.
    choices.add(AiChoiceData(
      label,
      result.isEmpty ? 'Решение принято.' : result,
      AiEffect(
        cash: cash,
        salaryPct: salaryPct,
        stress: stress,
        skills: skills,
        expensePct: expensePct,
        expenseMonths: expenseMonths,
        debt: debt,
        gold: gold,
      ),
    ));
  }
  return AiCardData(
    title: title,
    text: text,
    tone: tone,
    concept: concept.isEmpty || concept.length > 90 ? null : concept,
    choices: choices,
  );
}

/// Собирает [GameEvent] из валидированных данных. [anchor] снимается в момент
/// генерации (оклад игрока тогда и сейчас может отличаться — это честно:
/// карточка описывает ситуацию «на момент её создания»).
GameEvent buildAiEvent(AiCardData d, double anchor, int seq) {
  List<EventChoice> mk() => [
        for (final c in d.choices)
          EventChoice(
            c.label,
            (g) {
              final e = c.effect;
              if (e.cash > 0.01) {
                g.creditOneOff(anchor * e.cash, kind: 'event', reason: d.title);
              } else if (e.cash < -0.01) {
                final need = anchor * -e.cash;
                final pay = math.min(need, g.cash);
                if (pay > 0.01) g.spend(pay, reason: d.title);
                final rest = need - pay;
                if (rest > 0.01) g.consumerDebt += rest; // нечем — уходит в долги
              }
              if (e.salaryPct.abs() >= 0.5 && g.grossIncome > 1) {
                g.raiseSalary(1 + e.salaryPct / 100, note: '${d.title}: оклад '
                    '${e.salaryPct > 0 ? '+' : ''}${e.salaryPct.round()}%');
              }
              if (e.stress.abs() >= 0.1) g.addStress(e.stress, reason: d.title);
              e.skills.forEach((s, v) {
                g.skills[s] = math.min(10, math.max(0, (g.skills[s] ?? 0) + v));
              });
              if (e.expensePct > 0 && e.expenseMonths > 0) {
                g.applyExpenseShock(e.expensePct, e.expenseMonths);
              }
              if (e.debt > 0.01) {
                g.consumerDebt += anchor * e.debt;
              } else if (e.debt < -0.01) {
                final pay = math.min(anchor * -e.debt, g.cash);
                if (pay > 0.01) {
                  g.spend(pay, reason: 'частичное погашение долга');
                  g.consumerDebt = math.max(0, g.consumerDebt - pay);
                }
              }
              if (e.gold.abs() >= 0.01) {
                g.gold = math.max(0, g.gold + anchor * e.gold);
              }
              g.log.add(GameLogEntry(g.month, '${d.title}: ${c.result}', 'event'));
            },
            result: c.result,
          ),
      ];
  return GameEvent(
    id: 'ai_${DateTime.now().millisecondsSinceEpoch}_$seq',
    title: d.title,
    text: d.text,
    tone: d.tone,
    concept: d.concept,
    choices: mk(),
  );
}

/// Промпт под текущую партию: страна, цифры, режим, стиль.
String aiUserPrompt(GameState g) {
  final c = g.c;
  final salary = g.monthlyIncome > 1 ? g.monthlyIncome : g.baseExpenses;
  final buf = StringBuffer()
    ..writeln('Сгенерируй ровно ОДНУ карточку события для партии.')
    ..writeln('Страна: ${c.name}; валюта счёта — ${c.currency}. '
        'Оклад игрока: ${fmtUsd(salary)} в месяц, расходы: ${fmtUsd(g.monthlyExpenses)}, '
        'месяц партии: ${g.month}. Режим: ${g.expanded ? 'расширенные финансы' : 'классика'}.')
    ..writeln('Ответь СТРОГО одним JSON-объектом без markdown и без текста вокруг:')
    ..writeln('{"title":"до 44 символов","text":"до 240 символов — бытовая финансовая ситуация, '
        'две-три правдивые цены в валюте страны","tone":"positive|negative|choice",')
    ..writeln('"concept":"чему учит карточка, до 70 символов",')
    ..writeln('"choices":[{"label":"до 56 символов","result":"итог одной фразой",')
    ..writeln('"cash":0,"salary_pct":0,"stress":0,"skill":{},"expense_pct":0,'
        '"expense_months":0,"debt":0,"gold":0}]}')
    ..writeln('Правила эффектов: cash — доля ОКЛАДА (−1.5…1.5), salary_pct — навсегда в '
        'процентах (−12…12), stress — пункты (−12…12), skill — объект с ключами career, '
        'discipline, literacy, initiative, network, charisma, resilience (−1…1), '
        'expense_pct/expense_months — временный рост расходов, debt — доля оклада на новый долг, '
        'gold — доля оклада в валюте/золоте.')
    ..writeln('Требования: это настольная игра 90-х про финансовую грамотность; никаких лотерей, '
        'наследств миллионера, катастроф и магии; выборы должны быть честной развилкой '
        '(дорого/дёшево, сейчас/потом, риск/спокойствие); хотя бы один вариант — почти без '
        'эффектов; цифры в text — те же, что в эффектах; язык — русский, тон — газетная '
        'заметка из настолки.');
  return buf.toString();
}

/// Сервис: асинхронно наполняет [GameState.aiPool] валидными карточками.
class AiEvents {
  AiEvents({
    required this.apiKey,
    this.baseUrl = 'https://api.deepseek.com/chat/completions',
    this.model = 'deepseek-chat',
    this.minInterval = const Duration(seconds: 8),
    this.timeout = const Duration(seconds: 15),
    this.maxPool = 4,
  });

  final String apiKey;
  final String baseUrl;
  final String model;
  final Duration minInterval;
  final Duration timeout;
  final int maxPool;

  /// Сообщение в UI, когда карточка появилась.
  void Function(GameEvent e)? onNew;

  bool inFlight = false;
  int generated = 0;
  int failed = 0;
  DateTime _last = DateTime.fromMillisecondsSinceEpoch(0);
  int _seq = 0;

  /// Попытка дозаполнить пул; молча ничего не делает, если рано или занято.
  Future<void> prefetch(GameState g) async {
    if (apiKey.isEmpty || inFlight) return;
    if (g.aiPool.length >= maxPool) return;
    if (DateTime.now().difference(_last) < minInterval) return;
    inFlight = true;
    _last = DateTime.now();
    try {
      final salary = g.monthlyIncome > 1 ? g.monthlyIncome : g.baseExpenses;
      final anchor = math.max(salary, 50.0);
      final body = jsonEncode({
        'model': model,
        'messages': [
          {
            'role': 'system',
            'content': 'Ты — редактор колоды событий настольной экономической игры. '
                'Держишься реалистичных бытовых ситуаций, отвечаешь строго JSON.',
          },
          {'role': 'user', 'content': aiUserPrompt(g)},
        ],
        'temperature': 1.2,
        'response_format': {'type': 'json_object'},
        'max_tokens': 900,
      });
      final r = await http
          .post(Uri.parse(baseUrl),
              headers: {
                'Content-Type': 'application/json; charset=utf-8',
                'Authorization': 'Bearer $apiKey',
              },
              body: body)
          .timeout(timeout);
      if (r.statusCode != 200) {
        failed++;
        return;
      }
      final decoded = jsonDecode(utf8.decode(r.bodyBytes));
      final content = (decoded?['choices']?[0]?['message']?['content'] ?? '') as String;
      final json = _stripFences(content);
      final map = jsonDecode(json) as Map<String, dynamic>;
      final card = parseAiCard(map);
      generated++;
      if (card == null) return;
      final ev = buildAiEvent(card, anchor, ++_seq);
      g.aiPool.add(ev);
      onNew?.call(ev);
    } catch (_) {
      failed++;
    } finally {
      inFlight = false;
    }
  }

  static String _stripFences(String s) {
    var t = s.trim();
    if (t.startsWith('```')) {
      final first = t.indexOf('\n');
      final last = t.lastIndexOf('```');
      if (first > 0 && last > first) t = t.substring(first + 1, last).trim();
    }
    return t;
  }
}
