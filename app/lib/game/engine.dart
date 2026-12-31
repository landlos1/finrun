import 'dart:math' as math;

import '../data/balance_data.dart';
import '../data/countries_data.dart';
import 'events.dart';

enum Skill { career, discipline, literacy, initiative, network, charisma, resilience }

extension SkillInfo on Skill {
  String get ruName => switch (this) {
        Skill.career => 'Карьера',
        Skill.discipline => 'Дисциплина',
        Skill.literacy => 'Финграмотность',
        Skill.initiative => 'Инициативность',
        Skill.network => 'Связи',
        Skill.charisma => 'Харизма',
        Skill.resilience => 'Устойчивость',
      };
  String get icon => switch (this) {
        Skill.career => '📈',
        Skill.discipline => '🧘',
        Skill.literacy => '📚',
        Skill.initiative => '🚀',
        Skill.network => '🤝',
        Skill.charisma => '✨',
        Skill.resilience => '🫀',
      };
}

enum Gender { male, female }

extension GenderInfo on Gender {
  String get ruName => this == Gender.male ? 'Мужчина' : 'Женщина';
  String get icon => this == Gender.male ? '👨' : '👩';
}

/// Конверты целей (механики v3, режим «Расширенные финансы»).
enum EnvelopeGoal { reserve, vacation, purchase, pension }

extension EnvelopeGoalInfo on EnvelopeGoal {
  String get ruName => switch (this) {
        EnvelopeGoal.reserve => 'Подушка',
        EnvelopeGoal.vacation => 'Отпуск',
        EnvelopeGoal.purchase => 'Покупка',
        EnvelopeGoal.pension => 'Пенсия',
      };
  String get hint => switch (this) {
        EnvelopeGoal.reserve => 'Недоступно для обычных трат · идёт в подушку и рейтинг',
        EnvelopeGoal.vacation => 'Отпуск оплачивается отсюда и из наличных',
        EnvelopeGoal.purchase => 'Крупная покупка — цель ждёт свой модуль',
        EnvelopeGoal.pension => 'Пенсионные накопления — вывод ждёт свой модуль',
      };
}

/// Виды страхования (механики v3): здоровье, жильё, авто, жизнь.
enum InsuranceKind { health, home, auto, life }

extension InsuranceKindInfo on InsuranceKind {
  String get ruName => switch (this) {
        InsuranceKind.health => 'Здоровье',
        InsuranceKind.home => 'Жильё',
        InsuranceKind.auto => 'Авто',
        InsuranceKind.life => 'Жизнь',
      };
  String get hint => switch (this) {
        InsuranceKind.health => 'Медицинские счета и лечение',
        InsuranceKind.home => 'Протечки, ремонт и порча жилья',
        InsuranceKind.auto => 'ДТП и ремонт автомобиля',
        InsuranceKind.life => 'Тяжёлая болезнь и критический случай',
      };
}

class GameLogEntry {
  final int month;
  final String text;
  final String kind; // 'income' | 'expense' | 'action' | 'event' | 'milestone' | 'info'
  GameLogEntry(this.month, this.text, this.kind);
}

class EventChoice {
  final String label;
  final String? hint;
  final void Function(GameState g) apply;
  final String? result;
  const EventChoice(this.label, this.apply, {this.hint, this.result});
}

/// Тон события для взвешенного выбора из колоды:
/// positive — возможности и хорошие новости; negative — счета, потери, риски;
/// choice — решения-развилки (потратить / схитрить / отказаться).
enum EventTone { positive, negative, choice }

class GameEvent {
  final String id;
  final String title;
  final String text;
  final List<EventChoice> choices;

  /// Категория для выбора из колоды (веса категорий — balance.json → events).
  final EventTone tone;

  /// Индивидуальный вес внутри категории (по умолчанию 1.0).
  final double weight;

  /// Тяжёлое негативное событие: не выпадает два раза подряд (events.heavyCooldown).
  final bool heavy;

  /// Сколько последних вытянутых карточек блокируют повтор этого ID
  /// (−1 — общий events.cooldown из balance.json).
  final int cooldown;

  /// Условие доступности по состоянию игры (имущество, активы, страховка и т.п.):
  /// недоступные события не участвуют в розыгрыше и не занимают место в колоде.
  final bool Function(GameState g)? available;

  /// Условие доступности словами — для карточки события и каталога docs/events.md.
  final String? requires;

  /// Понятие финансовой грамотности, которое объясняет событие (для карточки и каталога).
  final String? concept;

  const GameEvent({
    required this.id,
    required this.title,
    required this.text,
    required this.choices,
    this.tone = EventTone.choice,
    this.weight = 1.0,
    this.heavy = false,
    this.cooldown = -1,
    this.available,
    this.requires,
    this.concept,
  });
}

/// Виды бизнеса (v0.6): у каждого своя цена (в месячных окладах), базовая
/// чистая прибыль (после операционных расходов, до личных налогов), риск (σ),
/// границы прибыли, этап запуска и навык, который усиливает бизнес.
enum BusinessKind { vending, ecommerce, repair, foodtruck, storage, coffee, digital }

extension BusinessKindInfo on BusinessKind {
  String get ruName => switch (this) {
        BusinessKind.vending => 'Вендинговые автоматы',
        BusinessKind.ecommerce => 'Интернет-магазин',
        BusinessKind.repair => 'Сервис ремонта',
        BusinessKind.foodtruck => 'Фудтрак / киоск',
        BusinessKind.storage => 'Арендные кладовые',
        BusinessKind.coffee => 'Кофейня по франшизе',
        BusinessKind.digital => 'Цифровой продукт',
      };
  String get shortName => switch (this) {
        BusinessKind.vending => 'ВЕНДИНГ',
        BusinessKind.ecommerce => 'ИНТЕРНЕТ-МАГАЗИН',
        BusinessKind.repair => 'СЕРВИС РЕМОНТА',
        BusinessKind.foodtruck => 'ФУДТРАК',
        BusinessKind.storage => 'КЛАДОВЫЕ',
        BusinessKind.coffee => 'КОФЕЙНЯ',
        BusinessKind.digital => 'ЦИФРОВОЙ ПРОДУКТ',
      };
  String get hint => switch (this) {
        BusinessKind.vending => 'Низкий риск: стабильная прибыль, поломки редки',
        BusinessKind.ecommerce => 'Средний риск: продажи качает, склад требует контроля',
        BusinessKind.repair => 'Средний риск: заказы зависят от мастера и репутации',
        BusinessKind.foodtruck => 'Высокий риск: спрос, сезон, локация и проверки',
        BusinessKind.storage => 'Низкий риск: ровный доход, но возможен простой',
        BusinessKind.coffee => 'Высокий риск: высокие постоянные расходы, бренд держит спрос',
        BusinessKind.digital => 'Очень высокий риск: 2 месяца запуска, потом рост',
      };
  String get riskLabel => switch (this) {
        BusinessKind.vending => 'НИЗКИЙ',
        BusinessKind.ecommerce => 'СРЕДНИЙ',
        BusinessKind.repair => 'СРЕДНИЙ',
        BusinessKind.foodtruck => 'ВЫСОКИЙ',
        BusinessKind.storage => 'НИЗКИЙ',
        BusinessKind.coffee => 'ВЫСОКИЙ',
        BusinessKind.digital => 'ОЧЕНЬ ВЫСОКИЙ',
      };
  /// Навык, влияющий на прибыль (из balance.json → business.skillIndex).
  Skill get skill => Skill.values[Balance.businessSkillIndex[index]];
}

/// Купленное предприятие: вид, вложенная стоимость (цена покупки), месяцев
/// владения (этап запуска), временный буст прибыли (реклама/локация/спад).
class BusinessAsset {
  final BusinessKind kind;
  double value;
  int monthsOwned;
  int boostMonths;
  double boostPct;
  /// Доля инвестора (венчурный раунд v1.0): 0…1; уменьшает прибыль владельца.
  double investorStake;
  BusinessAsset(this.kind, this.value,
      {this.monthsOwned = 0, this.boostMonths = 0, this.boostPct = 0, this.investorStake = 0});
}

/// Решение банка по заявке на кредит (DTI — только потреб. долг и кредиты банка).
class LoanOffer {
  final double amount;
  final bool approved;
  final double rate; // % годовых (0, если отказ)
  final double dtiAfter; // долговая нагрузка после кредита (доля годового дохода)
  final double maxDti; // лимит банка с учётом связей и харизмы
  final String reason;

  // Аннуитетная схема (v0.6): срок, платёж, полная выплата и переплата.
  final int termMonths;
  final double monthlyPayment;
  final double totalPaid;
  final double overpayment;
  final double paymentToIncome; // платёж / месячный доход
  final double debtServiceAfter; // все платежи по долгам после кредита / месячный доход
  final double maxDebtService; // лимит платежей по долгам (credit.maxPti = 40% дохода)

  const LoanOffer({
    required this.amount,
    required this.approved,
    required this.rate,
    required this.dtiAfter,
    required this.maxDti,
    required this.reason,
    this.termMonths = 12,
    this.monthlyPayment = 0,
    this.totalPaid = 0,
    this.overpayment = 0,
    this.paymentToIncome = 0,
    this.debtServiceAfter = 0,
    this.maxDebtService = 0,
  });
}

/// Аннуитетный платёж: P × r / (1 − (1 + r)^−n), r = ставка/12, n — число месяцев.
double annuityPayment(double principal, double annualRatePct, int months) {
  if (principal <= 0 || months <= 0) return 0;
  final r = annualRatePct / 100 / 12;
  if (r <= 0) return principal / months;
  final factor = math.pow(1 + r, -months).toDouble();
  return principal * r / (1 - factor);
}

/// Предпросмотр сделки (v0.7): preview → confirm → apply once → журнал.
/// Создаётся методами GameState.previewStockTrade / previewGoldTrade /
/// previewBusinessPurchase и применяется только через [GameState.confirmTrade].
/// Повторное подтверждение того же предложения невозможно ([applied]).
class TradeQuote {
  final String asset; // 'stocks' | 'gold' | 'business' | 'car'
  final bool buy;
  final String title;
  final double amount; // покупка — списание; продажа — стоимость позиции до спреда
  final int steps; // шагов AmountPicker (0 у бизнеса и авто)
  final BusinessKind? businessKind;
  final CarClass? carClass;
  final bool canApply;
  final String? blockReason; // причина, по которой кнопка неактивна
  final double cashBefore;
  final double cashAfter;
  final double assetBefore;
  final double assetAfter;
  final double fee; // спред/комиссия при продаже (0 при покупке)
  final double gain; // прибыль до налога (0, если её нет)
  final int actionCost;

  /// Уже применено через confirmTrade — защита от двойного нажатия.
  bool applied = false;

  TradeQuote({
    required this.asset,
    required this.buy,
    required this.title,
    required this.amount,
    required this.canApply,
    required this.blockReason,
    required this.cashBefore,
    required this.cashAfter,
    required this.assetBefore,
    required this.assetAfter,
    required this.fee,
    required this.gain,
    this.steps = 0,
    this.businessKind,
    this.carClass,
    this.actionCost = 1,
  });
}

/// Класс автомобиля (v0.8): цена, амортизация и содержание зависят от класса.
enum CarClass { economy, universal, luxury }

extension CarClassInfo on CarClass {
  String get ruName => switch (this) {
        CarClass.economy => 'Эконом',
        CarClass.universal => 'Универсал',
        CarClass.luxury => 'Дорогая',
      };
  String get hint => switch (this) {
        CarClass.economy => 'Дешёвый вход, минимальная амортизация',
        CarClass.universal => 'Золотая середина по цене и износу',
        CarClass.luxury => 'Высокая цена и самое быстрое обесценивание',
      };
}

const int kMonthsTarget = 24;

/// [startingSkills] — стартовое распределение навыков (например, {Skill.career: 1.5}).
/// Шаг — [Balance.startSkillStep] (0.5), суммарно не более
/// [Balance.startSkillPoints] × [Balance.startSkillStep] (20 очков = 10.0 уровней).
/// [genderAdjust] — игровое допущение о гендерных поправках рынка труда (оклад,
/// карьерный рост, порог переговоров). false — нейтральный режим: поправки не
/// применяются (оклад и рост ×1.00, порог 6.0, расходы = β × базовый оклад страны).
GameState newGame(Country country,
        {Gender gender = Gender.male,
        int? seed,
        bool expanded = false,
        Map<Skill, double>? startingSkills,
        bool genderAdjust = true,
        bool coach = true}) =>
    GameState._(country, gender, seed ?? 42, expanded, startingSkills ?? const {}, genderAdjust, coach);

class GameState {
  final Country c;
  final Gender gender;
  final int seed;
  final bool genderAdjust;

  /// Режим обучения: подсказки, пояснения и «чему учит» на карточках событий.
  final bool coach;
  final math.Random rng;
  int monthsTarget = Balance.monthsTarget;

  /// Открытый горизонт (v1.0): партия не заканчивается на 24-м месяце; 24 — мягкий рубеж.
  bool get openEnded => Balance.openEnded != 0;

  /// Режим «Расширенные финансы» (механики v3). Классика (false) — по умолчанию,
  /// старые формулы и обработчики не меняются.
  final bool expanded;
  final int rulesetVersion = Balance.rulesetVersion;
  String get mode => expanded ? 'expanded' : 'classic';

  /// Месяцев прожито (каждая получка — месяц).
  int month = 0;

  /// Лимит действий в текущем месяце (обновляется на каждой получке).
  int actionsLeft = Balance.actionsPerMonth;

  double cash = 0;
  double deposit = 0;
  double stocks = 0;
  double gold = 0; // валюта/золото — защитный актив, номинал в местной валюте
  double consumerDebt = 0; // долги из событий/рассрочек
  double bankLoan = 0; // кредит в банке (остаток основного долга)
  double bankRate = 0; // ставка по кредиту банка, % годовых
  double bankPayment = 0; // аннуитетный платёж в месяц по графику
  int bankMonthsLeft = 0; // сколько платежей осталось
  double mortgageDebt = 0;
  double homeValue = 0;
  double rentalValue = 0;
  int rentalCount = 0; // число объектов аренды — для рыночной оценки портфеля (B-5)
  bool ownsHome = false;

  /// Портфель бизнесов (v0.6): разные виды с собственной ценой, прибылью и риском.
  final List<BusinessAsset> businesses = [];
  /// Стоимость бизнесов в капитале с учётом доли инвестора (P1-6):
  /// доля инвестора навсегда уменьшает и оценку актива.
  double get businessValue => businesses.fold(0.0, (a, b) => a + b.value * (1 - b.investorStake));

  /// Автомобиль (v0.8): класс, стоимость, износ и подработки (такси/курьер).
  /// Покупка — вкладка «Рынок»; в expanded также открывает полис «Авто» и событие ДТП.
  double carValue = 0;
  CarClass? carClass; // null — авто получено не через покупку (тесты/события) → считается «Эконом»
  int carBrokenMonths = 0; // авто в ремонте: подработки недоступны, пока > 0
  bool get hasCar => carValue > 1;

  int charityTurns = 0; // сколько ходов ещё действует «благотворительность» (2 кубика)
  List<int>? lastDicePair; // два кубика, если действует благотворительность

  /// Друг должен вернуть долг (0 — долга нет): сумма, шанс возврата и месяц возврата.
  double friendLoan = 0;
  double friendLoanChance = 0.70;
  int friendLoanDueMonth = 0;

  // ---------- Карточки §4 (v0.9): состояние эффектов карточек ----------
  /// Скидка на следующее обучение (грант), 0…1; тратится один раз при обучении.
  double studyDiscountPct = 0;
  /// Месяцев до следующей промо-ставки по вкладу (кулдаун 6 мес. с активации).
  int depositPromoCooldown = 0;
  /// Разовая скидка на ремонт/обслуживание (карточка «Скидка поставщика»), 0…1.
  double repairDiscountPct = 0;
  /// Временный шок расходов (карточка «Рост расходов»): множитель к базовым расходам и месяцы.
  double expenseShockFactor = 1.0;
  int expenseShockMonths = 0;

  /// Временное снижение оклада (событие «Сокращение»): месяцев осталось и множитель.
  int payCutMonths = 0;
  double payCutFactor = 1.0;

  /// Промо-ставка по вкладу на ограниченный срок (событие «Повышенная ставка»).
  int depositPromoMonths = 0;
  double depositPromoBonus = 0;

  /// Оклад до налогов (брутто). [monthlyIncome] — нетто на руки после прогрессии.
  double grossIncome = 0;

  /// Нетто-оклад на руки (после НДФЛ-прогрессии).
  double monthlyIncome = 0;

  /// База налоговых брекетов — стартовый брутто-оклад (не индексируется: холодная прогрессия).
  double bracketBase = 0;

  double baseExpenses = 0; // без аренды (еда, транспорт, коммуналка, медицина)
  double rentMonthly = 0; // аренда жилья (если нет своего)

  late Map<Skill, double> skills;

  // Доп. эффекты событий
  double depositBonus = 0; // + п.п. к ставке вклада

  // ---------- Механики v3: «Расширенные финансы» ----------
  /// Кредитный рейтинг 0…100 (старт 55): оплаты и дисциплина растят, просрочка бьёт на −8;
  /// влияет на лимит карты и ставку банковских офферов.
  double creditRating = Balance.ratingStart;

  /// Долг по кредитной карте: 0% при полном погашении до первой получки,
  /// иначе 32% годовых на остаток и минимальный платёж 5%.
  double cardDebt = 0;

  /// Микрозаём (МФО): до 25% оклада одним займом, 240% годовых (20%/мес),
  /// гасится на ближайшей получке; невыплата остаётся долгом.
  double microLoan = 0;

  /// Неоплаченные счета — долг, а не исчезнувший расход. Копятся до погашения из наличных.
  double unpaidBills = 0;

  /// Конверты целей: деньги отложены из наличных и не видны обычным тратам.
  final Map<EnvelopeGoal, double> envelopes = {for (final goal in EnvelopeGoal.values) goal: 0.0};

  /// Автоправила на получке: 10% оклада в подушку; до 5% во вклад, оставляя расходы.
  bool autoReserve = false;
  bool autoInvest = false;

  /// Подписки: 0 (выкл) или subscriptionPct % оклада в месяц.
  double subscriptionPct = 0;

  /// Активные полисы страхования.
  final Set<InsuranceKind> insurancePolicies = {};

  /// Просрочки: всего месяцев с неплатёжками и подряд (банкротство — 2 подряд).
  int arrearsMonthsTotal = 0;

  /// Месяцев подряд без просрочек (условие свободы в обоих режимах — 3).
  int stableMonths = 0;

  /// Месяцев подряд, когда пассив покрывал цель свободы (P0-4: именно эта серия
  /// даёт победу — «покрыто N из 3», а не просто отсутствие просрочек).
  int coveredMonths = 0;

  /// Месяц, в котором достигнута свобода / цель «выжить» (0 — ещё нет).
  int freedomMonth = 0;

  /// Экономический цикл (v1.0): фаза 0 рост · 1 пик · 2 спад · 3 дно; месяц внутри фазы.
  int cyclePhase = 0;
  int cycleMonth = 0;

  /// Флип недвижимости (v1.0): цена будущей продажи и оставшиеся месяцы (0 — сделки нет).
  double flipValue = 0;
  int flipMonths = 0;
  double flipCost = 0; // вложенная сумма флипа — для налога при выходе (B-6)
  int lastFlipMonth = -9999; // кулдаун флипа (B-6)

  /// Надбавка к ставке ипотеки (п.п.) после пересмотра ставки банком (v1.0, g_mortgage_reset).
  double mortgageRateDelta = 0;

  /// Аннуитет ипотеки (P1-5): месячный платёж по графику и оставшиеся месяцы срока.
  double mortgagePayment = 0;
  int mortgageMonthsLeft = 0;

  /// Отчёт за последний закрытый месяц (P&L, платежи, автопереводы).
  int lastReportMonth = -1;
  double lastIncome = 0, lastSalary = 0, lastPassive = 0;
  double lastChargedCosts = 0, lastInterest = 0, lastDebtPaid = 0, lastUnpaid = 0, lastAutoTransfers = 0;
  final Set<String> _claims = {};
  final Set<String> _missedThisMonth = {};

  // ---------- Механики v2 ----------
  /// Стресс/здоровье 0…100. Выше порога — выгорание: доход −20% на 2 месяца.
  double stress = Balance.stressStart;
  int burnoutMonths = 0;

  /// Индекс «твёрдой валюты» (золото/валюта растут вместе с ним).
  double fxIndex = 1.0;

  /// Дефлятор CPI: реальные величины = номинальные / cpi.
  double cpi = 1.0;

  /// Последний расчёт прибыли бизнесов за закрытый месяц (факт и ожидание).
  double lastBusinessIncome = 0;
  double lastBusinessExpected = 0;

  // ---------- Отчёт месяца v0.8: мост «начальный капитал → конечный капитал» ----------
  /// Капитал (netWorth) на начало и конец закрытого месяца.
  double lastMonthOpenWorth = 0;
  double lastMonthCloseWorth = 0;
  /// Реализованный поток месяца = Δкапитала − переоценка; из чего он состоит:
  /// операционный (доход − расходы − проценты − страховки/подписки), разовые и
  /// страховые поступления, прочие операции (события, комиссии, спреды, возвраты долгов).
  double lastMonthRealizedFlow = 0;
  double lastMonthOperatingFlow = 0;
  double lastMonthWindfallFlow = 0;
  double lastMonthOtherFlow = 0;
  /// Нереализованная переоценка активов за месяц (акции, золото, жильё, аренда, авто).
  double lastMonthRevaluation = 0;
  double lastMonthRevalStocks = 0;
  double lastMonthRevalGold = 0;
  double lastMonthRevalHome = 0;
  double lastMonthRevalRental = 0;
  double lastMonthRevalCar = 0;

  int lastRaiseMonth = -999;
  int lastCharityMonth = -999;

  /// Просрочки обязательных платежей подряд (2 → банкротство).
  int overdueMonths = 0;

  // Статистика для «качества решений» в балле.
  double _flowSum = 0;
  double _incomeSum = 0;
  int _evaluatedMonths = 0;
  int _negativeFlowMonths = 0;
  int _idleCashMonths = 0;
  double peakDti = 0;

  bool finished = false;
  bool freedom = false;
  bool bankrupt = false;
  String finishReason = '';

  final List<GameLogEntry> log = [];
  final List<String> _recentEvents = [];
  int _heavyBlock = 0; // сколько следующих розыгрышей не выдавать тяжёлые события

  // ---------- События: статистика и учёт разовых поступлений (v0.5) ----------
  /// Сколько раз выпадала каждая категория событий (для тестов и debug-строки).
  final Map<EventTone, int> eventToneCounts = {};
  final List<EventTone> _recentTones = [];

  // Текущий месяц (до закрытия получки).
  double _oneOffMonth = 0; // разовые доходы после налогов
  double _loanReturnMonth = 0; // возвраты выданных долгов (не доход)
  double _insuranceCoveredMonth = 0; // покрыто полисом (expanded)
  final Map<String, double> _oneOffByKind = {};

  // Последний закрытый месяц — для отчёта (P&L).
  double lastWindfallIncome = 0;
  double lastLoanReturns = 0;
  double lastInsuranceCovered = 0;
  double lastCashAfterPayday = 0;
  Map<String, double> lastWindfallByKind = {};

  double get windfallMonth => _oneOffMonth;
  double get loanReturnMonth => _loanReturnMonth;
  double get insuranceCoveredMonth => _insuranceCoveredMonth;
  Map<String, double> get windfallByKindMonth => Map.unmodifiable(_oneOffByKind);

  /// Единое правило разовых поступлений из событий: сумма уже после налогов,
  /// сразу на наличные; не входит в оклад, пассивный доход и цель свободы.
  /// [kind]: work (подработка/премия/бонус), dividends, rent, business, other —
  /// разовый доход месяца; loan_return — возврат выданного долга (не доход).
  /// [logEntry] = false — вызывающий сам пишет подробную запись в журнал
  /// (например, подработка такси/курьер: одна операция — одна запись).
  void creditOneOff(double amount, {required String kind, String? reason, bool logEntry = true}) {
    if (amount <= 0.01) return;
    cash += amount;
    if (kind == 'loan_return') {
      _loanReturnMonth += amount;
      if (logEntry) log.add(GameLogEntry(month, 'Возврат долга${reason != null ? ' ($reason)' : ''}: +${fmtUsd(amount)} (не доход).', 'income'));
      return;
    }
    _oneOffMonth += amount;
    _oneOffByKind[kind] = (_oneOffByKind[kind] ?? 0) + amount;
    if (logEntry) {
      log.add(GameLogEntry(month,
          'Разовый доход (${_oneOffKindRu(kind)})${reason != null ? ' — $reason' : ''}: +${fmtUsd(amount)} после налогов (в пассив и цель свободы не входит).',
          'income'));
    }
  }

  static String _oneOffKindRu(String kind) => switch (kind) {
        'work' => 'работа',
        'dividends' => 'дивиденды',
        'rent' => 'аренда',
        'business' => 'бизнес',
        'loan_return' => 'возврат долга',
        _ => 'прочее',
      };

  /// Перенести накопленные разовые поступления месяца в поля отчёта и обнулить счётчики.
  void _closeMonthFlows() {
    lastWindfallIncome = _oneOffMonth;
    lastLoanReturns = _loanReturnMonth;
    lastInsuranceCovered = _insuranceCoveredMonth;
    lastWindfallByKind = Map<String, double>.from(_oneOffByKind);
    lastCashAfterPayday = cash;
    _oneOffMonth = 0;
    _loanReturnMonth = 0;
    _insuranceCoveredMonth = 0;
    _oneOffByKind.clear();
  }

  /// Проигрыш мошенникам: списывается доля [share] ТОЛЬКО с наличных и вклада
  /// (акции, золото и долг не затрагиваются). Возвращает списанную сумму.
  double loseToScam(double share, {String reason = 'мошенники'}) {
    if (share <= 0) return 0;
    final fromCash = cash * share;
    final fromDeposit = deposit * share;
    cash -= fromCash;
    deposit -= fromDeposit;
    final total = fromCash + fromDeposit;
    if (total > 0.01) {
      log.add(GameLogEntry(month,
          'Мошенники ($reason): списано ${fmtUsd(total)} — ${(share * 100).round()}% наличных (${fmtUsd(fromCash)}) и вклада (${fmtUsd(fromDeposit)}). Акции и золото не тронуты.',
          'expense'));
    }
    return total;
  }

  // Доска
  int boardPos = 0;
  int? lastDice;
  int boardTurns = 0;
  GameEvent? boardCard; // карточка клетки (событие/сделка/рынок/трата)

  // ---------- Нейрособытия (эксперимент, см. ai.dart) ----------
  /// Разрешить брать часть событий из пула сгенерированных карточек.
  bool useAi = false;

  /// Вероятность карточки ИИ при розыгрыше события (если пул не пуст).
  double aiChance = 0.5;

  /// Готовые ИИ-карточки: наполняются из UI (AiEvents.prefetch), расходуются drawEvent.
  final List<GameEvent> aiPool = [];

  double totalInterestEarned = 0;
  double totalBorrowed = 0;
  int goodDecisions = 0;
  int badDecisions = 0;
  int studyCount = 0;

  GameState._(this.c, this.gender, this.seed, this.expanded, Map<Skill, double> startingSkills, this.genderAdjust, this.coach)
      : rng = math.Random(seed) {
    cash = c.startingCash;
    consumerDebt = c.startingDebt;
    monthlyIncome = c.netIncome * genderIncomeFactor;
    final baseTax = (c.taxRate / 100).clamp(0.0, 1.0).toDouble();
    grossIncome = baseTax >= 0.99 ? monthlyIncome : monthlyIncome / (1 - baseTax);
    bracketBase = grossIncome;
    _recalcNet();
    // Обязательные расходы = доля β страны от фактического стартового оклада:
    // у женщин basket масштабируется тем же коэффициентом, что и оклад, — иначе
    // стартовый поток в странах с высоким β (Египет, Турция, Венесуэла…) отрицателен.
    final basketFactor = gender == Gender.female ? genderIncomeFactor : 1.0;
    baseExpenses = c.essentialExpenses * Balance.baseExpensesShare * basketFactor;
    rentMonthly = c.essentialExpenses * Balance.rentShare * basketFactor;
    skills = {
      for (final s in Skill.values) s: Balance.skillStart,
    };
    _applyStartingSkills(startingSkills);
    actionsLeft = Balance.actionsPerMonth;
    final gapNote = gender == Gender.female && genderIncomeFactor < 0.999
        ? ' Гендерная поправка к стартовому окладу: −${((1 - genderIncomeFactor) * 100).round()}% (равенство в стране ${c.genderEquality.round()}%); расходы привязаны к окладу (β = ${(monthlyExpenses / monthlyIncome).toStringAsFixed(2)}).'
        : (!genderAdjust ? ' Нейтральный режим: гендерные поправки рынка труда отключены.' : '');
    final skillNote = _startingSkillPointsSpent > 0
        ? ' Стартовые навыки ($_startingSkillPointsSpent из ${Balance.startSkillPoints} очков): ${[
            for (final s in Skill.values)
              if (skills[s]! > 0.001) '${s.ruName} ${skills[s]!.toStringAsFixed(1)}',
          ].join(', ')}.'
        : '';
    log.add(GameLogEntry(
        0,
        'Старт: ${c.name} · ${gender.ruName}. Доход ${fmtUsd(monthlyIncome)}/мес нетто (до налогов ${fmtUsd(grossIncome)}, ставка ${(effectiveTaxRate * 100).toStringAsFixed(1)}%), расходы ${fmtUsd(monthlyExpenses)}/мес, поток ${fmtUsd(monthlyIncome - monthlyExpenses)}. '
        'Действий в месяце: ${Balance.actionsPerMonth}.$gapNote$skillNote',
        'info'));
  }

  int _startingSkillPointsSpent = 0;

  /// Применить стартовое распределение навыков с проверкой лимита в 20 очков
  /// (1 очко = startSkillStep = 0.5 уровня), шага 0.5 и потолка 10.0.
  void _applyStartingSkills(Map<Skill, double> startingSkills) {
    if (startingSkills.isEmpty) return;
    final maxTotal = Balance.startSkillPoints * Balance.startSkillStep;
    var spent = 0.0;
    for (final entry in startingSkills.entries) {
      final v = entry.value;
      if (v.isNaN || v < Balance.skillStart - 1e-9 || v > Balance.skillMax + 1e-9) {
        throw ArgumentError('Стартовый навык ${entry.key.name}: ${v.toStringAsFixed(1)} вне диапазона ${Balance.skillStart}…${Balance.skillMax}.');
      }
      final steps = (v - Balance.skillStart) / Balance.startSkillStep;
      if ((steps - steps.round()).abs() > 1e-6) {
        throw ArgumentError('Стартовый навык ${entry.key.name}: шаг ${Balance.startSkillStep} и не более ${Balance.skillMax} (получено ${v.toStringAsFixed(2)}).');
      }
      spent += v - Balance.skillStart;
      skills[entry.key] = v.clamp(0.0, Balance.skillMax).toDouble();
    }
    if (spent > maxTotal + 1e-9) {
      throw ArgumentError('Стартовые навыки: ${(spent / Balance.startSkillStep).round()} очков больше лимита ${Balance.startSkillPoints}.');
    }
    _startingSkillPointsSpent = (spent / Balance.startSkillStep).round();
  }

  // ---------- Пол и гендерное равенство (влияет на карьеру) ----------
  /// Незакрытая доля гендерного разрыва в стране (0…1).
  double get genderGap => ((100 - c.genderEquality) / 100).clamp(0.0, 1.0).toDouble();

  /// Множитель стартового оклада: у мужчин 1.0; у женщин
  /// femaleIncomeBase + femaleIncomeEqualityShare × равенство/100 (0.72 + 0.28 × E/100).
  /// В нейтральном режиме (genderAdjust = false) поправка не применяется — ×1.00.
  double get genderIncomeFactor => gender == Gender.male || !genderAdjust
      ? 1.0
      : Balance.femaleIncomeBase + Balance.femaleIncomeEqualityShare * c.genderEquality / 100;

  /// Множитель карьерного роста (годовой пересмотр зарплаты):
  /// у мужчин 1.0; у женщин femaleCareerBase + femaleCareerEqualityShare × равенство/100.
  double get genderCareerFactor => gender == Gender.male || !genderAdjust
      ? 1.0
      : Balance.femaleCareerBase + Balance.femaleCareerEqualityShare * c.genderEquality / 100;

  /// Порог навыков (среднее «карьера + харизма», 0…10) для переговоров о повышении:
  /// 6.0 у мужчин; у женщин выше на genderNegotiationPenalty × гендерный разрыв страны
  /// (в нейтральном режиме — 6.0 для всех).
  double get negotiateThreshold =>
      Balance.negotiationBaseThreshold + (gender == Gender.female && genderAdjust ? genderGap * Balance.genderNegotiationPenalty : 0.0);

  // ---------- Проверки навыков (v0.7): шанс успеха и смягчение ущерба ----------
  /// Шанс успеха проверки [skill] против порога [threshold]:
  /// 35% + 10 п.п. × (уровень − порог), в границах 15%…85% (balance.json → skills.check*).
  double skillChance(Skill skill, double threshold) =>
      (Balance.skillCheckBaseChance + Balance.skillCheckPerLevelPp * ((skills[skill] ?? 0.0) - threshold))
          .clamp(Balance.skillCheckMinChance, Balance.skillCheckMaxChance)
          .toDouble();

  /// Смягчение ущерба навыком: −5% за каждую 1.0 уровня выше порога, максимум −25%.
  double skillMitigation(Skill skill, double threshold) {
    final above = math.max(0.0, (skills[skill] ?? 0.0) - threshold);
    return (above * Balance.skillMitigationPerLevelPct).clamp(0.0, Balance.skillMitigationMaxPct).toDouble() / 100;
  }

  /// Ущерб с учётом смягчения навыком (не меньше нуля).
  double mitigatedLoss(double baseLoss, Skill skill, double threshold) =>
      math.max(0.0, baseLoss * (1 - skillMitigation(skill, threshold)));

  /// Бросок проверки навыка: true — успех с шансом [skillChance].
  bool rollSkill(Skill skill, double threshold) => rng.nextDouble() < skillChance(skill, threshold);

  /// Запись результата проверки навыка в журнал: навык, порог, шанс, успех/неудача.
  void logSkillCheck(Skill skill, double threshold, bool success, String detail) {
    final chance = (skillChance(skill, threshold) * 100).round();
    log.add(GameLogEntry(
        month,
        'Проверка «${skill.ruName}» ${(skills[skill] ?? 0.0).toStringAsFixed(1)} против порога ${threshold.toStringAsFixed(1)} '
        '(шанс $chance%): ${success ? 'успех' : 'неудача'} — $detail.',
        success ? 'milestone' : 'event'));
  }

  // ---------- Налоги ----------
  double get _baseTaxRate => (c.taxRate / 100).clamp(0.0, 1.0).toDouble();

  /// Прогрессивный НДФЛ по фиксированным брекетам от стартового брутто-оклада
  /// (холодная прогрессия: инфляция тащит доход вверх по ставкам).
  double _incomeTax(double gross) {
    final t0 = _baseTaxRate;
    if (t0 <= 0 || gross <= 0) return 0;
    final step = Balance.taxStepPp / 100;
    final cap = Balance.taxCapPct / 100;
    var remaining = gross;
    var prev = 0.0;
    var tax = 0.0;
    for (var i = 0; i <= Balance.taxBrackets.length; i++) {
      if (remaining <= 0) break;
      final upper = i < Balance.taxBrackets.length ? bracketBase * Balance.taxBrackets[i] : double.infinity;
      final width = upper - prev;
      final slice = width.isFinite ? math.min(remaining, width) : remaining;
      final rate = math.min(cap, t0 + step * i);
      tax += slice * rate;
      remaining -= slice;
      prev = upper;
    }
    return tax;
  }

  void _recalcNet() {
    monthlyIncome = math.max(0.0, grossIncome - _incomeTax(grossIncome));
  }

  /// Текущая эффективная ставка НДФЛ (доля брутто-оклада).
  double get effectiveTaxRate => grossIncome <= 0 ? 0.0 : (grossIncome - monthlyIncome) / grossIncome;

  /// Поднять оклад (события, обучение карьере): множитель к брутто, пересчёт нетто.
  void raiseSalary(double factor, {String? note}) {
    if (factor <= 0) return;
    grossIncome *= factor;
    _recalcNet();
    if (note != null) log.add(GameLogEntry(month, note, 'income'));
  }

  /// Доля пассивного дохода, уходящая на налог (страна, taxRate × passiveTaxRateShare).
  double get passiveTaxRate => (_baseTaxRate * Balance.passiveTaxRateShare).clamp(0.0, 1.0).toDouble();

  /// Ставка налога на прирост капитала при продаже актива (страна × share).
  double get capitalGainsTaxRate => (_baseTaxRate * Balance.capitalGainsTaxRateShare).clamp(0.0, 1.0).toDouble();

  // ---------- Базовые формулы ----------
  double get homeOwnershipCostMonthly =>
      ownsHome ? homeValue * Balance.homeOwnershipCostPct / 100 / 12 : 0.0;
  double get rentalOwnershipCostMonthly => rentalValue * Balance.rentalRepairPct / 100 / 12;

  /// Автомобиль (v0.8): базовая цена = carPriceIncomeMult × месячный оклад; класс
  /// умножает цену (эконом 1.0, универсал 1.35, дорогая 2.0) и задаёт амортизацию
  /// 8% / 10% / 15% в год (в реальном выражении). Содержание — 4% текущей стоимости в год.
  double carPriceOf(CarClass cls) => monthlyIncome * Balance.carPriceIncomeMult * Balance.carClassPriceMult[cls.index];
  double get carPrice => carPriceOf(CarClass.economy);
  CarClass get effectiveCarClass => carClass ?? CarClass.economy;
  double get carDepreciationAnnualPct => Balance.carDepreciationAnnualPct[effectiveCarClass.index];
  double get carDepreciationMonthlyFactor => math.pow(1 - carDepreciationAnnualPct / 100, 1 / 12).toDouble();
  double get carOwnershipCostMonthly => carValue * Balance.carOwnershipCostPct / 100 / 12;

  // Подработки на машине (v0.8, 1 действие): такси и курьер. Валовый доход и
  // топливо/износ — доли месячного оклада; Инициатива ≥ 5 даёт +20% к чистому.
  double get taxiGross => monthlyIncome * Balance.carTaxiGrossIncomeShare;
  double get taxiCosts => monthlyIncome * Balance.carTaxiCostsIncomeShare;
  double get courierGross => monthlyIncome * Balance.carCourierGrossIncomeShare;
  double get courierCosts => monthlyIncome * Balance.carCourierCostsIncomeShare;
  double get sidejobInitiativeFactor =>
      (skills[Skill.initiative] ?? 0.0) >= Balance.carSidejobInitiativeThreshold ? 1 + Balance.carSidejobInitiativeBonusShare : 1.0;
  double get taxiNet => (taxiGross - taxiCosts) * sidejobInitiativeFactor;
  double get courierNet => (courierGross - courierCosts) * sidejobInitiativeFactor;

  /// Стоимость владения активами (ремонт/налог жилья, ремонт аренды, авто).
  /// Бизнес тут не учитывается: его прибыль показывается уже после операционных расходов.
  double get ownershipCostsMonthly => homeOwnershipCostMonthly + rentalOwnershipCostMonthly + carOwnershipCostMonthly;

  /// Месячные обязательные расходы: базовые (с учётом временного шока расходов v0.9),
  /// аренда жилья (если нет своего) и стоимость владения активами.
  double get monthlyExpenses => baseExpenses * expenseShockFactor + (ownsHome ? 0 : rentMonthly) + ownershipCostsMonthly;

  /// Ставка по вкладу: базовая + постоянные бонусы событий + промо-ставка на срок.
  double get depositRateNow => c.depositRate + depositBonus + (depositPromoMonths > 0 ? depositPromoBonus : 0.0);

  /// Проценты по вкладу (гросс, до налога).
  double get depositMonthlyInterest => deposit * depositRateNow / 100 / 12;

  /// Арендная рента (гросс: после поправки на вакансию, до налога и ремонта).
  double get rentalMonthlyIncome =>
      rentalValue * c.realEstateYield / 100 / 12 * (1 - Balance.rentalVacancyPct / 100) * cycleRentMult;

  /// Дивиденды по акциям (гросс).
  double get stockDividendMonthly => stocks * Balance.stockDividendPct / 100 / 12;

  /// Цена «одной акции» для выбора количества в UI (доля месячного оклада).
  double get stockUnitPrice => math.max(1.0, monthlyIncome * Balance.stockUnitPricePct / 100);
  /// Шаг суммы для золота/валюты (доля месячного оклада).
  double get tradeStep => math.max(1.0, monthlyIncome * Balance.tradeStepShare);

  // ---------- Бизнесы (v0.6) ----------
  /// Цена бизнеса = priceMonths × месячный нетто-оклад.
  double businessPriceOf(BusinessKind kind) => monthlyIncome * Balance.businessPriceMonths[kind.index] * cycleBuyFactor;

  /// Базовая месячная ставка прибыли (в % от стоимости) с учётом навыка бизнеса.
  /// Навык повышает ставку до границ диапазона [minMonthlyPct … maxMonthlyPct] вида.
  double businessBaseRatePct(BusinessKind kind) => (Balance.businessBaseMonthlyPct[kind.index] +
          Balance.businessSkillBonusPct[kind.index] * (skills[kind.skill] ?? 0.0))
      .clamp(Balance.businessMinMonthlyPct[kind.index], Balance.businessMaxMonthlyPct[kind.index])
      .toDouble();

  /// Множитель этапа запуска (цифровой продукт первые месяцы отдаёт лишь часть прибыли).
  double _businessRampFactor(BusinessAsset b) {
    final rampMonths = Balance.businessRampMonths[b.kind.index];
    if (rampMonths <= 0 || b.monthsOwned >= rampMonths) return 1.0;
    return Balance.businessRampFactor[b.kind.index];
  }

  /// Ожидаемая чистая прибыль бизнеса в месяц (после операционных расходов, до личных налогов):
  /// стоимость × (базовая ставка + бонус навыка) × этап запуска × временный буст.
  /// [withBoost] = false — прибыль до временных бустов/спадов (для расчётов событий).
  double businessExpectedMonthly(BusinessAsset b, {bool withBoost = true}) =>
      b.value * businessBaseRatePct(b.kind) / 100 * _businessRampFactor(b) * (withBoost ? 1 + b.boostPct : 1.0) * cycleBusinessMult * (1 - b.investorStake);

  /// Ожидаемая месячная прибыль всего портфеля бизнесов (прогноз и пассивный доход).
  double get businessMonthlyExpected => businesses.fold(0.0, (a, b) => a + businessExpectedMonthly(b));

  /// Ожидаемая прибыль бизнеса в месяц (до налога на пассив) — совместимое имя.
  double get businessMonthlyIncome => businessMonthlyExpected;

  /// Диапазон месячной прибыли бизнеса [мин, макс] с учётом этапа запуска и буста.
  List<double> businessMonthlyRange(BusinessKind kind, double value, {int monthsOwned = 0, double boostPct = 0}) {
    final tmp = BusinessAsset(kind, value, monthsOwned: monthsOwned, boostPct: boostPct);
    final ramp = _businessRampFactor(tmp);
    final lo = Balance.businessMinMonthlyPct[kind.index] * value / 100 * ramp * (1 + boostPct);
    final hi = Balance.businessMaxMonthlyPct[kind.index] * value / 100 * ramp * (1 + boostPct);
    return [lo, hi];
  }

  bool get businessAvailable => c.iso != 'PRK';

  /// Случайная реализация прибыли за месяц по каждому бизнесу (этап запуска и буст учтены).
  /// Сдвигает счётчики: monthsOwned++, boostMonths-- (буст снимается по истечении).
  double _rollBusinessMonth() {
    var total = 0.0;
    for (final b in businesses) {
      final i = b.kind.index;
      final rate = (businessBaseRatePct(b.kind) + Balance.businessMonthlySigmaPct[i] * _randn())
          .clamp(Balance.businessMinMonthlyPct[i], Balance.businessMaxMonthlyPct[i])
          .toDouble();
      total += b.value * rate / 100 * _businessRampFactor(b) * (1 + b.boostPct) * cycleBusinessMult * (1 - b.investorStake);
      b.monthsOwned++;
      if (b.boostMonths > 0) {
        b.boostMonths--;
        if (b.boostMonths == 0) b.boostPct = 0;
      }
    }
    return total;
  }

  /// Бизнесы, подходящие под набор видов (для бизнес-событий).
  Iterable<BusinessAsset> businessesOf(Set<BusinessKind> kinds) => businesses.where((b) => kinds.contains(b.kind));

  /// Суммарная ожидаемая месячная прибыль бизнесов выбранных видов.
  double expectedMonthlyOf(Set<BusinessKind> kinds, {bool withBoost = true}) =>
      businessesOf(kinds).fold(0.0, (a, b) => a + businessExpectedMonthly(b, withBoost: withBoost));

  /// Временный буст прибыли для бизнесов выбранных видов (+pct, months получок).
  void boostBusinesses(Set<BusinessKind> kinds, double pct, int months) {
    for (final b in businessesOf(kinds)) {
      b.boostPct = pct;
      b.boostMonths = months;
    }
  }

  double get passiveIncomeGross =>
      depositMonthlyInterest + rentalMonthlyIncome + stockDividendMonthly + businessMonthlyExpected;
  double get passiveTaxMonthly => passiveIncomeGross * passiveTaxRate;

  /// Пассивный доход нетто (после налога на пассив).
  double get passiveIncome => passiveIncomeGross - passiveTaxMonthly;

  // ---------- Расширенные финансы (v3): производные величины ----------
  /// Сумма в конвертах целей (ликвидный резерв, но не наличные).
  double get reservedTotal => envelopes.values.fold(0.0, (a, b) => a + b);

  /// Долг по новым инструментам: карта + МФО + неоплаченные счета.
  double get financePlusDebt => cardDebt + microLoan + unpaidBills;

  double get cardInterestMonthly => cardDebt * Balance.cardAprPct / 100 / 12;
  double get mfiInterestMonthly => microLoan * Balance.mfiAprPct / 100 / 12;

  /// Страховые взносы: 1% оклада в месяц за каждый активный полис.
  int get insuranceCount => insurancePolicies.length;
  double get insurancePremiumMonthly => insuranceCount * monthlyIncome * Balance.insurancePremiumPct / 100;
  double get insurancePremiumPerKind => monthlyIncome * Balance.insurancePremiumPct / 100;
  double get insuranceDeductible => monthlyIncome * Balance.insuranceDeductibleShare;
  double get insuranceLimit => monthlyIncome * Balance.insuranceLimitIncomeMult;
  bool isInsured(InsuranceKind kind) => insurancePolicies.contains(kind);

  /// Подписки: ежемесячный платёж (2% оклада при включённых подписках).
  double get subscriptionMonthly => subscriptionPct <= 0 ? 0.0 : monthlyIncome * subscriptionPct / 100;

  /// Лимит кредитной карты: оклад × (0.25 + рейтинг/100).
  double get cardLimit => math.max(
      0.0, monthlyIncome * (Balance.cardLimitBaseShare + creditRating / 100 * Balance.cardLimitRatingShare));

  /// Множитель ставки банка от рейтинга: 1 + (55 − рейтинг)/200 (55 → 1.0; 100 → 0.775; 0 → 1.275).
  double get ratingRateFactor => 1 + (Balance.rateRatingCenter - creditRating) / Balance.rateRatingDivisor;

  /// Потолок микрозайма: 25% оклада.
  double get mfiMax => monthlyIncome * Balance.mfiMaxIncomeShare;

  /// Шаг перевода в конверт и суммы кнопок отчёта.
  double get stashStep => monthlyIncome * Balance.stashStepShare;
  double get cardDrawAmount => monthlyIncome * Balance.cardDrawShare;
  double get mfiDrawAmount => monthlyIncome * Balance.mfiDrawShare;

  /// Стоимость отпуска: 20% месячных расходов.
  double get restCost => monthlyExpenses * Balance.restCostShare;

  double get totalDebt => consumerDebt + bankLoan + mortgageDebt + cardDebt + microLoan + unpaidBills;
  double get creditDebt => consumerDebt + bankLoan + cardDebt + microLoan + unpaidBills;

  /// Проценты по потреб. долгу и ипотеке (+ карта/МФО в expanded). Кредит банка идёт
  /// отдельным аннуитетным платежом [bankPaymentMonthly], чтобы не задваивать проценты.
  double get debtInterestMonthly =>
      consumerDebt * c.lendingRate / 100 / 12 +
      mortgageDebt * effectiveMortgageRate / 100 / 12 +
      (expanded ? cardInterestMonthly + mfiInterestMonthly : 0.0);

  /// Плановый аннуитетный платёж по кредиту банка (0, если кредита нет).
  double get bankPaymentMonthly => bankLoan > 0.01 && bankMonthsLeft > 0 ? bankPayment : 0.0;

  double get monthlyNet =>
      monthlyIncome +
      passiveIncome -
      monthlyExpenses -
      debtInterestMonthly -
      bankPaymentMonthly -
      (expanded ? insurancePremiumMonthly + subscriptionMonthly : 0.0);

  /// Цель свободы (B-1): пассивный доход (нетто) покрывает обязательные расходы
  /// в доле от tier (tier 1 — 0.6, tier 4 — 1.0) и обслуживание долгов
  /// (проценты + аннуитет банка — P0-3, в классике тоже);
  /// у страны с целью «выжить» (КНДР) — валютная подушка (gold)
  /// ≥ survivalPillowMonths месячных расходов.
  double get freedomTarget {
    if (survivalGoal) return monthlyExpenses * Balance.survivalPillowMonths;
    final share = Balance.freedomTargetShareByTier[
        (c.tier - 1).clamp(0, Balance.freedomTargetShareByTier.length - 1)];
    return monthlyExpenses * share +
        debtInterestMonthly +
        bankPaymentMonthly +
        (expanded ? insurancePremiumMonthly + subscriptionMonthly : 0.0);
  }

  /// Доля пути к цели (0…1): пассив / цель свободы или валютная подушка / цель выживания.
  double get freedomProgress {
    if (freedomTarget <= 0) return 0;
    if (survivalGoal) return (gold / freedomTarget).clamp(0.0, 1.0).toDouble();
    return (passiveIncome / freedomTarget).clamp(0.0, 1.0).toDouble();
  }

  double get netWorth =>
      cash +
      reservedTotal +
      deposit +
      stocks +
      gold +
      homeValue +
      rentalValue +
      businessValue +
      carValue +
      flipValue - // деньги в активном флипе заморожены, но не потеряны (P0-2)
      consumerDebt -
      bankLoan -
      mortgageDebt -
      cardDebt -
      microLoan -
      unpaidBills;

  /// Реальные величины (дефлированные на CPI).
  double get realNetWorth => netWorth / cpi;
  double get realPassiveIncome => passiveIncome / cpi;
  double get realExpenses => monthlyExpenses / cpi;

  /// Подушка безопасности в месяцах расходов (в расширенном режиме — наличные + конверт «Подушка»).
  double get pillowMonths => monthlyExpenses <= 0
      ? 0
      : (cash + (expanded ? (envelopes[EnvelopeGoal.reserve] ?? 0.0) : 0.0)) / monthlyExpenses;

  /// Цена жилья: годовая аренда / доходность недвижимости.
  double get homePrice {
    final y = c.realEstateYield <= 0 ? 4.0 : c.realEstateYield;
    return rentMonthly * 12 / (y / 100);
  }

  /// Цена покупки жилья с учётом скидки на «дне» цикла (v1.0).
  double get homeBuyPrice => homePrice * cycleBuyFactor;

  double get rentalPrice => homePrice * cycleBuyFactor;

  double get maxConsumerDebt => math.max(monthlyIncome * 12, 1000);

  /// Особый сценарий победы «выжить» (КНДР и любые страны со specials id = survival_goal):
  /// цель — валютная подушка (gold) ≥ survivalPillowMonths месячных расходов и отсутствие долгов.
  bool get survivalGoal => c.specials.any((s) => s.id == 'survival_goal');

  static const List<String> cyclePhaseNames = ['Рост', 'Пик', 'Спад', 'Дно'];
  String get cyclePhaseName => cyclePhaseNames[cyclePhase.clamp(0, 3).toInt()];

  /// Множитель доходности акций по фазе цикла (рост ×1.4, спад ×0.6).
  double get cycleStockReturnMult => Balance.cycleEnabled == 0
      ? 1.0
      : cyclePhase == 0
          ? Balance.cycleGrowthStockMult
          : cyclePhase == 2
              ? Balance.cycleBustStockMult
              : 1.0;

  /// Множитель прибыли бизнеса по фазе цикла (рост ×1.2, спад ×0.75).
  double get cycleBusinessMult => Balance.cycleEnabled == 0
      ? 1.0
      : cyclePhase == 0
          ? Balance.cycleGrowthBusinessMult
          : cyclePhase == 2
              ? Balance.cycleBustBusinessMult
              : 1.0;

  /// Множитель ренты по фазе цикла (пик ×1.2).
  double get cycleRentMult => Balance.cycleEnabled != 0 && cyclePhase == 1 ? Balance.cyclePeakRentalMult : 1.0;

  /// Множитель цены покупки активов на «дне» цикла: 1 − bottomBuyDiscountPct/100.
  double get cycleBuyFactor => Balance.cycleEnabled != 0 && cyclePhase == 3 ? 1 - Balance.cycleBottomBuyDiscountPct / 100 : 1.0;

  /// Текущая ставка ипотеки с учётом надбавки после пересмотра (v1.0).
  double get effectiveMortgageRate => c.mortgageRate + mortgageRateDelta;

  /// Сдвиг фазы цикла по номеру месяца (вызывается на каждой получке).
  void _tickCycle() {
    if (Balance.cycleEnabled == 0 || Balance.cyclePhaseMonths <= 0) {
      cyclePhase = 0;
      cycleMonth = 0;
      return;
    }
    final next = (month ~/ Balance.cyclePhaseMonths) % 4;
    cycleMonth = month % Balance.cyclePhaseMonths;
    if (next != cyclePhase) {
      cyclePhase = next;
      final buy = cycleBuyFactor < 0.999 ? ', скидка на покупку ${((1 - cycleBuyFactor) * 100).round()}%' : '';
      log.add(GameLogEntry(
          month,
          'Экономический цикл: фаза «${cyclePhaseNames[cyclePhase]}» (акции ×${cycleStockReturnMult.toStringAsFixed(2)}, '
          'бизнес ×${cycleBusinessMult.toStringAsFixed(2)}, рента ×${cycleRentMult.toStringAsFixed(2)}$buy).',
          'info'));
    }
  }

  // Ограничение по месяцам убрано (B-2): месяцы только считаются и отображаются,
  // партия не завершается автоматически ни на monthsTarget, ни на другом рубеже.

  // ---------- Банк и кредит ----------
  /// Кредит доступен, если в стране есть банковская система и ставка > 0.
  bool get bankAvailable => c.financeAccess >= 30 && c.lendingRate > 0;

  /// Средний навык «Связи + Харизма» (0…10).
  double get creditSkillScore => ((skills[Skill.network]! + skills[Skill.charisma]!) / 2).clamp(0.0, 10.0).toDouble();

  /// Максимальная долговая нагрузка DTI (доля годового дохода):
  /// maxDtiBase + maxDtiSkillShare × навык/10 (0 → 35%; 10 → 70%).
  double get maxDti => Balance.maxDtiBase + Balance.maxDtiSkillShare * (creditSkillScore / 10);

  /// Текущая долговая нагрузка DTI = (потреб. долг + кредит банка) / годовой доход.
  /// Ипотека считается отдельно через PTI (платёж / доход ≤ maxPti).
  double get dtiNow => creditDebt / math.max(monthlyIncome * 12, 1.0);

  /// Ипотечный платёж / месячный доход: по графику аннуитета (P1-5), а при
  /// отсутствии графика — текущие проценты.
  double get ptiNow =>
      (mortgageMonthsLeft > 0 && mortgagePayment > 0
          ? mortgagePayment
          : mortgageDebt * effectiveMortgageRate / 100 / 12) /
      math.max(monthlyIncome, 1.0);

  /// PTI после покупки жилья (взнос 1 − dealsMortgageLtvShare, ипотека 80%):
  /// аннуитет на самом длинном сроке (минимальный платёж).
  double get homePtiAfter {
    if (ownsHome || !c.realEstate || effectiveMortgageRate <= 0) return 0;
    final price = homeBuyPrice;
    final newDebt = mortgageDebt + price * Balance.dealsMortgageLtvShare;
    return annuityPayment(newDebt, effectiveMortgageRate, Balance.dealsMortgageTermMonths.last) /
        math.max(monthlyIncome, 1.0);
  }

  double get maxPti => Balance.maxPti;

  /// Ежемесячные платежи по всем текущим долгам: проценты по потреб. долгу и ипотеке,
  /// минимальный платёж по карте, МФО к возврату и платёж по кредиту банка.
  /// Для правила §7: после нового кредита сумма платежей ≤ credit.maxPti (40%) дохода.
  double get monthlyDebtService {
    final consumer = consumerDebt * c.lendingRate / 100 / 12;
    final mortgage = mortgageMonthsLeft > 0 && mortgagePayment > 0
        ? mortgagePayment
        : mortgageDebt * effectiveMortgageRate / 100 / 12;
    final card = cardDebt > 0.01 ? math.max(1.0, cardDebt * Balance.cardMinPaymentShare) : 0.0;
    final mfi = microLoan > 0.01 ? microLoan * (1 + Balance.mfiAprPct / 100 / 12) : 0.0;
    return consumer + mortgage + card + mfi + bankPaymentMonthly;
  }

  /// Оценка банком заявки на кредит [amount] на срок [termMonths] (по умолчанию
  /// credit.loanDefaultTermMonths). Возвращает ставку, аннуитетный платёж, полную
  /// выплату, переплату, долю платежа в доходе и нагрузку по всем долгам; состояние
  /// игры не меняет. Отказ: DTI > maxDti или платежи по всем долгам после кредита
  /// превышают credit.maxPti (40%) месячного дохода.
  LoanOffer evaluateLoan(double amount, {int termMonths = 0}) {
    final term = termMonths > 0 ? termMonths : Balance.loanDefaultTermMonths;
    final annualIncome = math.max(monthlyIncome * 12, 1.0);
    final dtiAfter = (creditDebt + amount) / annualIncome;
    final limit = maxDti;
    final serviceLimit = Balance.maxPti;
    final serviceNow = monthlyDebtService;
    LoanOffer make({required bool approved, required double rate, required String reason, double? serviceOverride}) {
      final pay = approved ? annuityPayment(amount, rate, term) : 0.0;
      final serviceAfter = serviceOverride ??
          (monthlyIncome > 0 ? (serviceNow + (approved ? pay : 0.0)) / monthlyIncome : 0.0);
      return LoanOffer(
        amount: amount,
        approved: approved,
        rate: rate,
        dtiAfter: dtiAfter,
        maxDti: limit,
        reason: reason,
        termMonths: term,
        monthlyPayment: pay,
        totalPaid: pay * term,
        overpayment: pay * term - amount,
        paymentToIncome: monthlyIncome > 0 ? pay / monthlyIncome : 0,
        debtServiceAfter: serviceAfter,
        maxDebtService: serviceLimit,
      );
    }

    if (!bankAvailable) {
      return make(approved: false, rate: 0, reason: 'В этой стране банковский кредит недоступен.');
    }
    if (amount <= 0) {
      return make(approved: false, rate: 0, reason: 'Сумма кредита должна быть больше нуля.');
    }
    if (bankLoan > 0.01) {
      return make(approved: false, rate: 0,
          reason: 'У вас уже есть действующий кредит банка (${fmtUsd(bankLoan)}, платёж ${fmtUsd(bankPayment)}/мес). Погасите его, прежде чем брать новый.');
    }
    if (dtiAfter > limit) {
      return make(
        approved: false,
        rate: 0,
        reason: 'Банк отказал: нагрузка ${(dtiAfter * 100).round()}% выше лимита ${(limit * 100).round()}%. '
            'Помогут связи и харизма (сейчас ${creditSkillScore.toStringAsFixed(1)} из 10) или погашение долга.',
      );
    }
    // Чем выше нагрузка — тем выше риск-премия; чем выше связи и харизма — тем ниже ставка.
    // В расширенном режиме рейтинг (0…100) дополнительно двигает ставку: ×(1 + (55 − рейтинг)/200).
    final riskMult = 1 + math.max(0.0, dtiAfter - Balance.dtiRiskFree) * Balance.rateRiskMultPerDti;
    final skillDiscount = 1 - (creditSkillScore.clamp(0.0, 10.0) / 10) * Balance.skillRateDiscountMax;
    final raw = c.lendingRate * riskMult * skillDiscount * (expanded ? ratingRateFactor : 1.0);
    final rate = raw.clamp(c.lendingRate * Balance.rateFloorMult, c.lendingRate * Balance.rateCapMult).toDouble();
    // Правило §7: платёж по всем долгам после кредита ≤ maxPti (40%) месячного дохода.
    final pay = annuityPayment(amount, rate, term);
    final serviceAfter = monthlyIncome > 0 ? (serviceNow + pay) / monthlyIncome : 0.0;
    if (monthlyIncome > 0 && serviceNow + pay > Balance.maxPti * monthlyIncome + 1e-6) {
      return make(
        approved: false,
        rate: 0,
        reason: 'Банк отказал: платежи по всем долгам превысят ${(serviceLimit * 100).round()}% дохода '
            '(после кредита ${(serviceAfter * 100).round()}% при платеже ${fmtUsd(pay)}/мес). '
            'Уменьшите сумму или увеличьте срок.',
        serviceOverride: serviceAfter,
      );
    }
    final high = dtiAfter > Balance.highLoadThreshold;
    return make(
      approved: true,
      rate: rate,
      reason: high
          ? 'Одобрено, но ставка повышена из-за высокой нагрузки (${(dtiAfter * 100).round()}%).'
          : 'Одобрено: нагрузка ${(dtiAfter * 100).round()}% из ${(limit * 100).round()}% возможных.',
    );
  }

  /// Потолок суммы нового кредита по лимиту DTI (без учёта банковского долга — он запрещает новый кредит).
  double get maxLoanAmount => math.max(0.0, maxDti * monthlyIncome * 12 - creditDebt);

  /// Взять кредит: 1 действие; аннуитетный график на [termMonths] (по умолчанию 12).
  /// Пока действует кредит банка, новый не выдаётся (сначала погасите).
  bool takeLoan(double amount, {int termMonths = 0}) {
    if (!_actionGuard()) return false;
    final offer = evaluateLoan(amount, termMonths: termMonths);
    if (!offer.approved) {
      badDecisions++;
      log.add(GameLogEntry(month, offer.reason, 'info'));
      return false;
    }
    _useAction();
    _issueBankLoan(amount, offer);
    _checkEnd();
    return true;
  }

  /// Взять кредит банка из карточки события (v0.9, §4C «Взять кредит сейчас или
  /// отказаться»): тот же расчёт [evaluateLoan], что и в [takeLoan], но без траты
  /// действия (событие на клетке поля). Возвращает выданный оффер или null при отказе.
  LoanOffer? takeEventLoan(double amount, {int termMonths = 0}) {
    final offer = evaluateLoan(amount, termMonths: termMonths);
    if (!offer.approved) {
      badDecisions++;
      log.add(GameLogEntry(month, offer.reason, 'info'));
      return null;
    }
    _issueBankLoan(amount, offer);
    _checkEnd();
    return offer;
  }

  /// Оформить кредит по одобренному предложению [offer] (без проверки действий —
  /// вызывается из takeLoan, purchaseWithLoan и payWithBankLoan).
  void _issueBankLoan(double amount, LoanOffer offer) {
    bankLoan = amount;
    bankRate = offer.rate;
    bankPayment = offer.monthlyPayment;
    bankMonthsLeft = offer.termMonths;
    cash += amount;
    totalBorrowed += amount;
    log.add(GameLogEntry(
        month,
        'Кредит в банке: +${fmtUsd(amount)} под ${offer.rate.toStringAsFixed(1)}% на ${offer.termMonths} мес. '
        'Платёж ${fmtUsd(offer.monthlyPayment)}/мес, всего выплат ${fmtUsd(offer.totalPaid)} (переплата ${fmtUsd(offer.overpayment)}). '
        'DTI ${(offer.dtiAfter * 100).round()}% из ${(offer.maxDti * 100).round()}%, платежи по долгам ${(offer.debtServiceAfter * 100).round()}% из ${(offer.maxDebtService * 100).round()}%.',
        'action'));
  }

  /// Закрыть кредит банка (полное погашение или конец графика).
  void _closeBankLoan() {
    if (bankLoan <= 0.01 && bankPayment <= 0.01) return;
    bankLoan = 0;
    bankPayment = 0;
    bankMonthsLeft = 0;
    log.add(GameLogEntry(month, 'Кредит банка погашен полностью.', 'milestone'));
  }

  /// Пересчитать аннуитет после досрочного погашения части кредита (срок сохраняется).
  void _recalcBankPayment() {
    if (bankLoan <= 0.01) {
      _closeBankLoan();
      return;
    }
    bankPayment = annuityPayment(bankLoan, bankRate, math.max(1, bankMonthsLeft));
  }

  /// Провести платёж по кредиту банка за месяц: проценты = остаток × ставка/12;
  /// платёж сначала гасит проценты, затем основной долг. При неполной оплате
  /// непогашенные проценты капитализируются, срок не уменьшается. Возвращает проценты.
  double _applyBankPayment(double paid, double due) {
    if (bankLoan <= 0.01) return 0;
    final interest = bankLoan * bankRate / 100 / 12;
    if (paid + 0.01 >= due) {
      final principal = math.max(0.0, math.min(bankLoan, paid - interest));
      bankLoan = math.max(0.0, bankLoan - principal);
      bankMonthsLeft = math.max(0, bankMonthsLeft - 1);
      if (bankLoan <= 0.01) {
        bankLoan = 0;
        _closeBankLoan();
      } else if (bankMonthsLeft == 0) {
        // Остаток от округления последнего платежа — закрываем одним платежом.
        bankMonthsLeft = 1;
        _recalcBankPayment();
      }
    } else {
      final unpaidInterest = math.max(0.0, interest - paid);
      final principalPaid = math.max(0.0, paid - interest);
      bankLoan = math.max(0.0, bankLoan - principalPaid) + unpaidInterest;
    }
    return interest;
  }
  // ---------- Деньги ----------
  /// Автоматическое каскадное списание для ОБЯЗАТЕЛЬНЫХ платежей (расходы месяца,
  /// проценты): кэш → вклад (комиссия 1%) → акции (спред 5%) → золото (спред 3%)
  /// → потреб. долг (в expanded — неоплаченные счета). Наличные не уходят в минус.
  /// В событиях не используется: там выборы оплаты строятся явно через
  /// [payFromCash] / [payFromAssets] / рассрочку, чтобы игрок видел продажу активов.
  void spend(double amount, {String? reason}) {
    if (amount <= 0) return;
    if (cash >= amount) {
      cash -= amount;
      return;
    }
    var left = amount - cash;
    cash = 0;
    if (left > 0.001 && deposit > 0) {
      final keep = 1 - Balance.depositWithdrawPenaltyPct / 100;
      final units = math.min(deposit, left / keep);
      deposit -= units;
      final got = units * keep;
      if (got >= left) {
        cash += got - left;
        left = 0;
      } else {
        left -= got;
      }
      log.add(GameLogEntry(month, 'Принудительное снятие вклада ${fmtUsd(units)}${reason != null ? ' ($reason)' : ''} (комиссия ${Balance.depositWithdrawPenaltyPct.round()}%).', 'expense'));
    }
    if (left > 0.001 && stocks > 0) {
      final keep = 1 - Balance.saleSpreadStocksPct / 100;
      final units = math.min(stocks, left / keep);
      stocks -= units;
      final got = units * keep;
      if (got >= left) {
        cash += got - left;
        left = 0;
      } else {
        left -= got;
      }
      log.add(GameLogEntry(month, 'Принудительная продажа акций ${fmtUsd(units)}${reason != null ? ' ($reason)' : ''} (спред ${Balance.saleSpreadStocksPct.round()}%).', 'expense'));
    }
    if (left > 0.001 && gold > 0) {
      final keep = 1 - Balance.saleSpreadGoldPct / 100;
      final units = math.min(gold, left / keep);
      gold -= units;
      final got = units * keep;
      if (got >= left) {
        cash += got - left;
        left = 0;
      } else {
        left -= got;
      }
      log.add(GameLogEntry(month, 'Принудительная продажа золота/валюты ${fmtUsd(units)}${reason != null ? ' ($reason)' : ''} (спред ${Balance.saleSpreadGoldPct.round()}%).', 'expense'));
    }
    if (left > 0.01) {
      if (expanded) {
        unpaidBills += left;
        log.add(GameLogEntry(month, 'Не хватило денег${reason != null ? ' ($reason)' : ''}: ${fmtUsd(left)} ушло в неоплаченные счета (долг).', 'expense'));
      } else {
        consumerDebt += left;
        log.add(GameLogEntry(month, 'Не хватило денег${reason != null ? ' ($reason)' : ''}: ${fmtUsd(left)} ушло в долг под ${c.lendingRate.toStringAsFixed(0)}%.', 'expense'));
      }
    }
  }

  /// Ликвидные активы к получению при продаже: наличные + вклад (комиссия 1%) +
  /// акции (спред 5%) + золото/валюта (спред 3%). Без недвижимости, бизнеса и авто.
  double get liquidAssets =>
      cash +
      deposit * (1 - Balance.depositWithdrawPenaltyPct / 100) +
      stocks * (1 - Balance.saleSpreadStocksPct / 100) +
      gold * (1 - Balance.saleSpreadGoldPct / 100);

  /// Явная оплата только из наличных (без каскада и долга). false — наличных не хватает.
  bool payFromCash(double amount, {String? reason}) {
    if (amount <= 0.01) return true;
    if (cash + 1e-9 < amount) return false;
    cash -= amount;
    if (reason != null) log.add(GameLogEntry(month, 'Оплачено наличными ${fmtUsd(amount)} ($reason).', 'expense'));
    return true;
  }

  /// Явно поднять наличные с вклада (комиссия 1%), акций (спред 5%) и золота (3%).
  /// Если всех ликвидных активов не хватает — ничего не продаёт и возвращает 0.
  /// Возвращает сумму, полученную на руки (наличные пополняются на неё).
  double raiseCash(double need) {
    if (need <= 0.01) return 0;
    if (liquidAssets + 1e-6 < need) return 0;
    var left = need;
    var raised = 0.0;
    if (left > 0.001 && deposit > 0) {
      final keep = 1 - Balance.depositWithdrawPenaltyPct / 100;
      final units = math.min(deposit, left / keep);
      deposit -= units;
      final got = units * keep;
      cash += got;
      raised += got;
      left -= got;
      log.add(GameLogEntry(month, 'Снято с вклада ${fmtUsd(units)} под платёж (комиссия ${Balance.depositWithdrawPenaltyPct.round()}%).', 'expense'));
    }
    if (left > 0.001 && stocks > 0) {
      final keep = 1 - Balance.saleSpreadStocksPct / 100;
      final units = math.min(stocks, left / keep);
      stocks -= units;
      final got = units * keep;
      cash += got;
      raised += got;
      left -= got;
      log.add(GameLogEntry(month, 'Продано акций ${fmtUsd(units)} под платёж (спред ${Balance.saleSpreadStocksPct.round()}%).', 'expense'));
    }
    if (left > 0.001 && gold > 0) {
      final keep = 1 - Balance.saleSpreadGoldPct / 100;
      final units = math.min(gold, left / keep);
      gold -= units;
      final got = units * keep;
      cash += got;
      raised += got;
      left -= got;
      log.add(GameLogEntry(month, 'Продано золота/валюты ${fmtUsd(units)} под платёж (спред ${Balance.saleSpreadGoldPct.round()}%).', 'expense'));
    }
    return raised;
  }

  /// Явная оплата счёта: наличные, затем (если не хватает) продажа вклада/акций/золота
  /// со спредами. Без автоматического долга: если ликвидных активов не хватает —
  /// false и состояние не меняется.
  bool payFromAssets(double amount, {String? reason}) {
    if (amount <= 0.01) return true;
    if (liquidAssets + 1e-6 < amount) return false;
    final fromAssets = amount - cash;
    if (fromAssets > 0.001) raiseCash(fromAssets);
    cash = math.max(0.0, cash - amount);
    if (reason != null) log.add(GameLogEntry(month, 'Оплачено ${fmtUsd(amount)} ($reason) — из наличных и с продажей части активов.', 'expense'));
    return true;
  }

  /// Купить автомобиль (v0.8, доступно в обоих режимах): 1 действие, полная оплата
  /// наличными. Класс [cls] задаёт цену (×1.0/1.35/2.0) и амортизацию (8/10/15%/год);
  /// содержание — 4% текущей стоимости в год; в expanded открывает полис «Авто» и ДТП.
  bool buyCar([CarClass cls = CarClass.economy]) {
    if (!_actionGuard()) return false;
    if (hasCar) {
      log.add(GameLogEntry(month, 'Автомобиль уже есть — второй не нужен.', 'info'));
      return false;
    }
    final price = carPriceOf(cls);
    if (cash + 1e-9 < price) {
      log.add(GameLogEntry(month, 'На автомобиль «${cls.ruName}» нужно ${fmtUsd(price)} наличными — не хватает ${fmtUsd(price - cash)}.', 'info'));
      return false;
    }
    _useAction();
    cash -= price;
    carValue = price;
    carClass = cls;
    carBrokenMonths = 0;
    goodDecisions++;
    final expandedNote = expanded ? ' Доступны полис «Авто» и событие ДТП.' : '';
    log.add(GameLogEntry(
        month,
        'Куплен автомобиль «${cls.ruName}» за ${fmtUsd(price)}: содержание ${fmtUsd(carOwnershipCostMonthly)}/мес (${Balance.carOwnershipCostPct.round()}%/год), '
        'амортизация ${Balance.carDepreciationAnnualPct[cls.index].round()}%/год в реальном выражении.$expandedNote',
        'milestone'));
    _checkEnd();
    return true;
  }

  /// Подработка на машине (v0.8/v0.9): 1 действие. Такси: валовый 0.26 оклада −
  /// топливо/износ 0.07 = 0.19; курьер: 0.21 − 0.04 = 0.17; Инициатива ≥ 5 → +20% к чистому.
  /// Доход — разовый (после налогов), в пассив и цель свободы не входит.
  /// [insideEvent] — вызов из карточки события «Подработка на машине» (v0.9): карточка
  /// ещё открыта (boardCard != null), поэтому проверяем только лимит действий.
  double runCarJob({required bool taxi, bool insideEvent = false}) {
    if (insideEvent) {
      if (finished || actionsLeft <= 0) {
        log.add(GameLogEntry(month, 'Подработка недоступна: лимит действий в этом месяце исчерпан.', 'info'));
        return 0;
      }
    } else if (!_actionGuard()) {
      return 0;
    }
    if (!hasCar) {
      log.add(GameLogEntry(month, 'Для подработки на машине нужен автомобиль (вкладка «Рынок»).', 'info'));
      return 0;
    }
    if (carBrokenMonths > 0) {
      log.add(GameLogEntry(month, 'Автомобиль в ремонте: подработки недоступны ещё $carBrokenMonths мес.', 'info'));
      return 0;
    }
    _useAction();
    final gross = taxi ? taxiGross : courierGross;
    final costs = taxi ? taxiCosts : courierCosts;
    final base = (gross - costs).clamp(0.0, double.infinity).toDouble();
    final bonus = sidejobInitiativeFactor;
    final net = base * bonus;
    final name = taxi ? 'Такси' : 'Курьер';
    final bonusNote = bonus > 1.0001
        ? '; Инициатива ${skills[Skill.initiative]!.toStringAsFixed(1)} ≥ ${Balance.carSidejobInitiativeThreshold.round()} → +${((bonus - 1) * 100).round()}% (${fmtUsd(net)})'
        : '';
    log.add(GameLogEntry(
        month,
        '$name (1 действие): валовый доход ${fmtUsd(gross)} − топливо/износ ${fmtUsd(costs)} = ${fmtUsd(base)}$bonusNote.',
        'action'));
    creditOneOff(net, kind: 'work', reason: taxi ? 'такси' : 'курьер', logEntry: false);
    return net;
  }

  double runTaxi({bool insideEvent = false}) => runCarJob(taxi: true, insideEvent: insideEvent);
  double runCourier({bool insideEvent = false}) => runCarJob(taxi: false, insideEvent: insideEvent);

  /// Временное снижение оклада (событие «Сокращение»): grossIncome × (1 − dropShare)
  /// на [months] получок; восстанавливается автоматически (_tickPayCut).
  void applyPayCut(double dropShare, int months, {String? reason}) {
    if (dropShare <= 0 || months <= 0) return;
    final factor = 1 - dropShare;
    grossIncome *= factor;
    _recalcNet();
    payCutFactor = factor;
    payCutMonths = months;
    log.add(GameLogEntry(month,
        'Оклад снижен на ${(dropShare * 100).round()}% на $months мес. (${reason ?? 'сокращение'}): доход ${fmtUsd(monthlyIncome)}/мес.', 'income'));
  }

  void _tickPayCut() {
    if (payCutMonths <= 0) return;
    payCutMonths--;
    if (payCutMonths == 0) {
      grossIncome /= payCutFactor;
      payCutFactor = 1.0;
      _recalcNet();
      log.add(GameLogEntry(month, 'Оклад восстановлен: ${fmtUsd(monthlyIncome)}/мес.', 'income'));
    }
  }

  void _tickDepositPromo() {
    if (depositPromoCooldown > 0) depositPromoCooldown--;
    if (depositPromoMonths <= 0) return;
    depositPromoMonths--;
    if (depositPromoMonths == 0) {
      depositPromoBonus = 0;
      log.add(GameLogEntry(month, 'Промо-ставка по вкладу закончилась: ставка ${depositRateNow.toStringAsFixed(1)}%.', 'info'));
    }
  }

  /// Счёт на ремонт/обслуживание с учётом разовой скидки поставщика (v0.9, §4A):
  /// [gross] × (1 − repairDiscountPct). Скидку не тратит.
  double repairBill(double gross) => gross * (1 - repairDiscountPct.clamp(0.0, 1.0));

  /// Списать разовую скидку поставщика после оплаты счёта (v0.9, §4A).
  /// true — скидка была и теперь израсходована.
  bool consumeRepairDiscount() {
    if (repairDiscountPct <= 0.001) return false;
    repairDiscountPct = 0;
    return true;
  }

  /// Временный рост базовых расходов (v0.9, §4B «Рост расходов»): +[pct]%
  /// к базовым расходам на [months] получок (см. monthlyExpenses / _tickExpenseShock).
  void applyExpenseShock(double pct, int months) {
    if (pct <= 0 || months <= 0) return;
    expenseShockFactor = 1 + pct / 100;
    expenseShockMonths = months;
    log.add(GameLogEntry(month,
        'Рост расходов: базовые расходы +${pct.round()}% на $months мес. (${fmtUsd(baseExpenses * expenseShockFactor)}/мес).', 'expense'));
  }

  /// Тик временного шока расходов (v0.9): по истечении срока множитель сбрасывается.
  void _tickExpenseShock() {
    if (expenseShockMonths <= 0) return;
    expenseShockMonths--;
    if (expenseShockMonths == 0) {
      expenseShockFactor = 1.0;
      log.add(GameLogEntry(month, 'Временный рост расходов закончился: базовые расходы снова ${fmtUsd(baseExpenses)}/мес.', 'info'));
    }
  }

  /// Шанс возврата займа другу (v0.9, §4C): 70% + 5 п.п. за каждый уровень Связей
  /// выше 4, максимум 90%. Не зависит от того, что Связи ниже 4.
  double friendReturnChanceFor(double network) => (Balance.cardFriendReturnBaseChance +
          Balance.cardFriendReturnPerLevel * math.max(0.0, network - Balance.cardFriendReturnNetworkThreshold))
      .clamp(0.0, Balance.cardFriendReturnCap)
      .toDouble();

  /// Шанс потери при фишинге или сомнительном предложении (v0.9, §4B/§4C):
  /// Финграмотность < 4 → 35%, 4…6.99 → 15%, ≥ 7 → 5%.
  double get phishingLossChance {
    final lit = skills[Skill.literacy] ?? 0.0;
    if (lit >= Balance.cardPhishingLiteracyHigh) return Balance.cardPhishingLossChanceHigh;
    if (lit >= Balance.cardPhishingLiteracyMid) return Balance.cardPhishingLossChanceMid;
    return Balance.cardPhishingLossChanceLow;
  }

  /// Друг возвращает долг в срок [friendLoanDueMonth] с шансом [friendLoanChance];
  /// иначе долг не возвращается. Возврат — не доход (свои деньги).
  void _settleFriendLoan() {
    if (friendLoan <= 0.01) return;
    if (month < friendLoanDueMonth) return;
    final amount = friendLoan;
    final chance = friendLoanChance.clamp(0.0, 1.0).toDouble();
    friendLoan = 0;
    friendLoanDueMonth = 0;
    if (rng.nextDouble() < chance) {
      cash += amount;
      _loanReturnMonth += amount;
      log.add(GameLogEntry(month,
          'Друг вернул долг ${fmtUsd(amount)} (шанс возврата ${(chance * 100).round()}% — повезло) — возврат своих денег, не доход.', 'income'));
    } else {
      log.add(GameLogEntry(month, 'Друг не смог вернуть долг ${fmtUsd(amount)} (шанс возврата ${(chance * 100).round()}% не сработал).', 'expense'));
    }
  }

  double _randn() {
    final u1 = math.max(rng.nextDouble(), 1e-9);
    final u2 = rng.nextDouble();
    return math.sqrt(-2 * math.log(u1)) * math.cos(2 * math.pi * u2);
  }

  /// Добавить стресс (положительный — растёт, отрицательный — отдых).
  /// Положительный прирост смягчается устойчивостью: ×(1 − 0.04 × навык, не более 60%).
  void addStress(double base, {String? reason}) {
    if (base == 0) return;
    double delta;
    if (base > 0) {
      final res = skills[Skill.resilience] ?? 0.0;
      final cut = math.min(Balance.stressResilienceEventReductionCap, Balance.stressResilienceEventReductionPerLevel * res);
      delta = base * (1 - cut);
    } else {
      delta = base;
    }
    stress = (stress + delta).clamp(0.0, Balance.stressMax).toDouble();
  }

  // ---------- Доска: ход ----------
  /// Поле 28 клеток (v0.9, §9): периметр сетки 8×8. Углы 0, 7, 14, 21 — «Получка»
  /// (4 получки на круг, шаг 7 клеток); 8 событий (28.6%), 4 сделки, 4 траты,
  /// 4 рынка, 4 отдыха/навыка. Типы чередуются без двух одинаковых подряд,
  /// событийные клетки распределены равномерно (шаг 3–5 клеток).
  static const int boardSize = 28;
  // 0..7 — верх слева направо, 8..13 — право сверху вниз, 14..21 — низ справа налево, 22..27 — лево снизу вверх.
  static const List<String> tileTypes = [
    'payday', 'event', 'opportunity', 'doodad', 'event', 'market', 'rest', 'payday',
    'opportunity', 'event', 'doodad', 'market', 'event', 'rest',
    'payday', 'opportunity', 'event', 'doodad', 'market', 'event', 'rest',
    'payday', 'opportunity', 'event', 'doodad', 'market', 'event', 'rest',
  ];

  static String tileLabel(String type) => switch (type) {
        'payday' => 'Получка',
        'opportunity' => 'Сделка',
        'event' => 'Событие',
        'doodad' => 'Трата',
        'market' => 'Рынок',
        'rest' => 'Отдых',
        _ => type,
      };

  static String tileIcon(String type) => switch (type) {
        'payday' => '💰',
        'opportunity' => '💡',
        'event' => '🎲',
        'doodad' => '🛍️',
        'market' => '📊',
        'rest' => '☾',
        _ => '•',
      };

  /// Бросок кубика без движения фишки (для пошаговой анимации в UI):
  /// обновляет [lastDice]/[lastDicePair], счётчик ходов и ходы благотворительности.
  /// Результат — число шагов ([lastDice]); 0, если бросок сейчас недоступен.
  int rollDiceOnly({int? forced}) {
    if (finished || boardCard != null) return 0;
    boardTurns++;
    if (forced != null) {
      lastDice = forced;
      lastDicePair = null;
    } else if (charityTurns > 0) {
      // Благотворительность (как в Cashflow): 2 кубика и сумма, ещё 3 хода.
      final a = 1 + rng.nextInt(6);
      final b = 1 + rng.nextInt(6);
      lastDicePair = [a, b];
      lastDice = a + b;
      charityTurns--;
    } else {
      lastDice = 1 + rng.nextInt(6);
      lastDicePair = null;
    }
    return lastDice!;
  }

  /// Передвинуть фишку на [steps] клеток по кольцу и разыграть результат:
  /// все пройденные/достигнутые «Получки», затем карточку клетки назначения.
  /// Вызывается после анимации движения фишки (или сразу из [rollBoardDice]).
  void advanceBoard(int steps) {
    if (steps <= 0 || finished) return;
    // Считаем ВСЕ клетки «Получка», которые игрок прошёл или на которые встал.
    var paydaysPassed = 0;
    for (var s = 1; s <= steps; s++) {
      final p = (boardPos + s) % boardSize;
      if (tileTypes[p] == 'payday') paydaysPassed++;
    }
    boardPos = (boardPos + steps) % boardSize;

    for (var k = 0; k < paydaysPassed && !finished; k++) {
      _boardPayday();
    }
    if (finished) return;
    if (tileTypes[boardPos] != 'payday') {
      _resolveBoardTile();
    }
  }

  /// Бросок кубика и ход по кольцу (не тратит лимит действий).
  /// Получка срабатывает, если игрок прошёл или встал на клетку «Получка» (0 и 10).
  /// [forced] — для тестов (детерминированный кубик).
  int rollBoardDice({int? forced}) {
    if (finished || boardCard != null) return 0;
    final steps = rollDiceOnly(forced: forced);
    if (steps > 0) advanceBoard(steps);
    return steps;
  }

  void _resolveBoardTile() {
    final type = tileTypes[boardPos];
    switch (type) {
      case 'opportunity':
        boardCard = buildOpportunityCard();
        break;
      case 'market':
        boardCard = buildMarketCard();
        break;
      case 'doodad':
        boardCard = buildDoodadCard();
        break;
      case 'event':
        boardCard = drawEvent();
        break;
      case 'rest':
        boardCard = buildRestCard();
        break;
      default:
        break;
    }
  }

  /// Клетка «Отдых/навыки» (v0.9, §9): короткая передышка без денег —
  /// стресс −10 и Устойчивость +0.1 (или пройти мимо). Не входит в колоду событий.
  GameEvent buildRestCard() {
    return GameEvent(
      id: 'rest_pause',
      title: 'Передышка',
      text: 'Клетка отдыха: можно перевести дух — стресс −10 и Устойчивость +0.1, — или сразу продолжить путь.',
      tone: EventTone.positive,
      choices: [
        EventChoice('Отдохнуть (стресс −10, Устойчивость +0.1)', (g) {
          g.addStress(-10, reason: 'передышка');
          g.skills[Skill.resilience] = math.min(Balance.skillMax, g.skills[Skill.resilience]! + 0.1);
        }, hint: 'Стресс −10 · Устойчивость +0.1 · бесплатно', result: 'Передышка: стресс −10, Устойчивость +0.1.'),
        EventChoice('Пропустить', (g) {}, hint: 'Без изменений', result: 'Прошёл мимо.'),
      ],
    );
  }

  void resolveBoardCard(int choiceIndex) {
    final card = boardCard;
    if (card == null) return;
    final choice = card.choices[choiceIndex.clamp(0, card.choices.length - 1)];
    choice.apply(this);
    if (choice.result != null) {
      log.add(GameLogEntry(month, '${card.title}: ${choice.result}', 'event'));
    }
    boardCard = null;
    _checkEnd();
  }

  /// Мост капитала за месяц (v0.8): начало → реализованный поток + переоценка → конец.
  /// [operating] — операционный поток получки (доход − расходы − проценты/страховки/подписки);
  /// «прочие» = остаток реализованного потока (события, комиссии, спреды, возвраты долгов).
  void _recordMonthBridge({
    required double openWorth,
    required double operating,
    required double revalStocks,
    required double revalGold,
    required double revalHome,
    required double revalRental,
    required double revalCar,
  }) {
    final closeWorth = netWorth;
    final reval = revalStocks + revalGold + revalHome + revalRental + revalCar;
    final realized = (closeWorth - openWorth) - reval;
    final windfalls = lastWindfallIncome + lastInsuranceCovered;
    lastMonthOpenWorth = openWorth;
    lastMonthCloseWorth = closeWorth;
    lastMonthRevalStocks = revalStocks;
    lastMonthRevalGold = revalGold;
    lastMonthRevalHome = revalHome;
    lastMonthRevalRental = revalRental;
    lastMonthRevalCar = revalCar;
    lastMonthRevaluation = reval;
    lastMonthRealizedFlow = realized;
    lastMonthOperatingFlow = operating;
    lastMonthWindfallFlow = windfalls;
    lastMonthOtherFlow = realized - operating - windfalls;
    String sgn(double v) => '${v >= 0 ? '+' : '−'}${fmtUsd(v.abs())}';
    final parts = <String>[
      if (revalStocks.abs() >= 0.01) 'акции ${sgn(revalStocks)}',
      if (revalGold.abs() >= 0.01) 'золото ${sgn(revalGold)}',
      if (revalHome.abs() >= 0.01) 'жильё ${sgn(revalHome)}',
      if (revalRental.abs() >= 0.01) 'аренда ${sgn(revalRental)}',
      if (revalCar.abs() >= 0.01) 'авто ${sgn(revalCar)}',
    ];
    log.add(GameLogEntry(
        month,
        'Капитал за месяц: ${fmtUsd(openWorth)} → ${fmtUsd(closeWorth)} = поток ${sgn(realized)} '
        '(операционный ${sgn(operating)}, разовые и страховые ${sgn(windfalls)}, прочие ${sgn(realized - operating - windfalls)}) '
        '+ переоценка ${sgn(reval)}${parts.isEmpty ? '' : ' (${parts.join(', ')})'}.',
        'info'));
  }

  /// Месяц жизни: получка, инфляция, налоги, проценты, расходы, рынок, стресс.
  void _boardPayday() {
    if (expanded) {
      _boardPaydayExpanded();
      return;
    }
    month++;
    actionsLeft = Balance.actionsPerMonth;
    _tickCycle();
    final openWorth = netWorth; // капитал на начало месяца (мост отчёта v0.8)
    final ia = c.inflation;
    final inflMonth = math.pow(1 + ia / 100, 1 / 12).toDouble();
    cpi *= inflMonth;

    // Асимметричная инфляция: расходы 1.0·ia, аренда 0.8·ia, доход 0.7·ia с лагом 2 мес.
    // B-7: при гиперинфляции (ia > порога) или спец-механиках dollarization/hyperinflation
    // расходы частично в валюте — индексируются мягче (expensesIndexShareHyper).
    final expShare = (ia > Balance.hyperInflationThresholdPct ||
            c.specials.any((s) => s.id == 'hyperinflation' || s.id == 'dollarization'))
        ? Balance.expensesIndexShareHyper
        : Balance.expensesIndexShare;
    baseExpenses *= math.pow(1 + ia * expShare / 100, 1 / 12).toDouble();
    rentMonthly *= math.pow(1 + ia * Balance.rentIndexShare / 100, 1 / 12).toDouble();
    var revalHome = 0.0, revalRental = 0.0, revalCar = 0.0;
    if (ownsHome && homeValue > 0) {
      final before = homeValue;
      homeValue *= inflMonth;
      revalHome = homeValue - before;
    }
    if (rentalValue > 0) {
      final before = rentalValue;
      rentalValue *= math.pow(1 + ia * Balance.rentIndexShare / 100, 1 / 12).toDouble();
      revalRental = rentalValue - before;
    }
    if (carValue > 0) {
      final before = carValue;
      // Номинал растёт с инфляцией, реальная стоимость падает на амортизацию класса (8/10/15%/год).
      carValue *= inflMonth * carDepreciationMonthlyFactor;
      revalCar = carValue - before;
    }
    if (carBrokenMonths > 0) carBrokenMonths--;

    // FX / золото: курс дрейфует на (ia − мировой якорь 2%); в гиперинфляции
    // золото индексируется сильнее — защита от обвала локальной валюты (B-7).
    final fxMonth = math.pow((1 + ia / 100) / (1 + Balance.worldInflationAnchorPct / 100), 1 / 12).toDouble();
    fxIndex *= fxMonth;
    var revalGold = 0.0;
    if (gold > 0) {
      final before = gold;
      gold *= ia > Balance.hyperInflationThresholdPct ? fxMonth * fxMonth : fxMonth;
      revalGold = gold - before;
    }

    // Индексация дохода: 0.7 × ia, только после лага 2 месяца.
    if (month > Balance.incomeLagMonths && ia != 0) {
      grossIncome *= math.pow(1 + ia * Balance.incomeIndexShare / 100, 1 / 12).toDouble();
      _recalcNet();
    }

    // Годовой пересмотр зарплаты (раз в 12 получок): +8% × Карьера/10 × гендерный коэффициент.
    if (month > 1 && (month - 1) % 12 == 0) {
      final bump = math.max(0.0, skills[Skill.career]! / Balance.skillMax) *
          (Balance.careerAnnualGrowthPct / 100) *
          genderCareerFactor;
      if (bump > 0) {
        grossIncome *= 1 + bump;
        _recalcNet();
        final genderNote = gender == Gender.female && genderCareerFactor < 0.999
            ? ' · поправка на гендерный разрыв страны ×${genderCareerFactor.toStringAsFixed(2)}'
            : '';
        log.add(GameLogEntry(month, 'Годовой пересмотр зарплаты: +${(bump * 100).toStringAsFixed(1)}% (карьера$genderNote).', 'income'));
      }
    }

    // Бизнесы (v0.6): фактическая прибыль месяца по каждому виду (риск, этап запуска, буст).
    final bizExpectedBefore = businessMonthlyExpected;
    final bizActual = _rollBusinessMonth();
    lastBusinessIncome = bizActual;
    lastBusinessExpected = bizExpectedBefore;

    // Вклад: проценты (гросс) зачисляются на вклад.
    final depInterest = depositMonthlyInterest;
    if (depInterest > 0) {
      deposit += depInterest;
      totalInterestEarned += depInterest;
    }
    _tickDepositPromo();
    // Акции: дрейф μ = stockReturn (номинал), волатильность σ/√12.
    var revalStocks = 0.0;
    if (stocks > 0) {
      final before = stocks;
      final mu = c.stockReturn / 100 / 12 * cycleStockReturnMult;
      final sigma = (c.stockVolatility / 100) / math.sqrt(12);
      stocks = math.max(0, stocks * (1 + mu + sigma * _randn()));
      revalStocks = stocks - before;
    }

    final pGross = depositMonthlyInterest + rentalMonthlyIncome + stockDividendMonthly + bizActual;
    final pTax = math.max(0.0, pGross) * passiveTaxRate;
    final pNet = pGross - pTax;
    final incomeReceived = monthlyIncome;
    cash += incomeReceived + pNet;
    if (cash < 0) {
      // Убыток бизнеса не уводит наличные в минус: нехватка уходит в потребительский долг.
      consumerDebt += -cash;
      log.add(GameLogEntry(month, 'Убыток бизнеса ${fmtUsd(-cash)} покрыт потребительским долгом.', 'expense'));
      cash = 0;
    }
    final expenses = monthlyExpenses;
    final interest = debtInterestMonthly;
    final bankDue = bankLoan > 0.01 ? math.min(bankPayment, bankLoan + bankLoan * bankRate / 100 / 12) : 0.0;
    final need = expenses + interest + bankDue;

    // Просрочка: обязательства не покрываются доходом и ликвидными активами.
    final liquid = cash +
        deposit * (1 - Balance.depositWithdrawPenaltyPct / 100) +
        stocks * (1 - Balance.saleSpreadStocksPct / 100) +
        gold * (1 - Balance.saleSpreadGoldPct / 100);
    if (liquid < need) {
      overdueMonths++;
    } else {
      overdueMonths = 0;
    }
    // Стабильные месяцы (v1.0): единое правило свободы для классики и expanded.
    stableMonths = overdueMonths == 0 ? stableMonths + 1 : 0;
    // Покрытые месяцы (P0-4): серия растёт только когда пассив реально покрывает
    // цель (расходы + платежи); без покрытия или при просрочке — сброс.
    final coveredNow = survivalGoal
        ? (gold + 1e-6 >= monthlyExpenses * Balance.survivalPillowMonths && totalDebt < 1.0)
        : (passiveIncome >= freedomTarget && freedomTarget > 0);
    coveredMonths = (coveredNow && overdueMonths == 0) ? coveredMonths + 1 : 0;

    // Статистика качества решений (начисления месяца).
    final netFlow = incomeReceived + pNet - expenses - interest - bankDue;
    _evaluatedMonths++;
    _flowSum += netFlow;
    _incomeSum += incomeReceived;
    if (netFlow < 0) _negativeFlowMonths++;

    spend(need, reason: 'обязательные расходы, проценты и кредит банка');
    if (bankDue > 0.01) _applyBankPayment(bankDue, bankDue);
    _tickMortgage(); // аннуитет ипотеки: тело долга (P1-5)
    if (cash > Balance.idleCashPillows * expenses) _idleCashMonths++;
    peakDti = math.max(peakDti, dtiNow);

    // Стресс и выгорание.
    final res = skills[Skill.resilience]!;
    final drift = math.max(0.0, Balance.stressMonthlyBase - Balance.stressMonthlyPerResilience * res);
    stress = (stress + drift).clamp(0.0, Balance.stressMax).toDouble();
    if (burnoutMonths > 0) {
      burnoutMonths--;
      if (burnoutMonths == 0) {
        grossIncome /= (1 - Balance.burnoutIncomeDropPct / 100);
        _recalcNet();
        log.add(GameLogEntry(month, 'Восстановление после выгорания: доход снова полный (${fmtUsd(monthlyIncome)}/мес).', 'income'));
      }
    } else if (stress > Balance.burnoutThreshold) {
      grossIncome *= 1 - Balance.burnoutIncomeDropPct / 100;
      _recalcNet();
      burnoutMonths = Balance.burnoutMonths;
      stress = Balance.stressBurnoutRecovery;
      log.add(GameLogEntry(month, 'Выгорание: доход −${Balance.burnoutIncomeDropPct.round()}% на ${Balance.burnoutMonths} мес. Устойчивость и отдых снижают стресс.', 'expense'));
    }

    final demandNote = businesses.isNotEmpty ? ', бизнес ${fmtUsd(bizActual)} (ожидалось ${fmtUsd(lastBusinessExpected)})' : '';
    log.add(GameLogEntry(
        month,
        'Получка (ход $boardTurns): доход ${fmtUsd(incomeReceived)} нетто, пассив ${fmtUsd(pNet)} (налог ${fmtUsd(pTax)}), '
        'расходы ${fmtUsd(expenses)} (в т.ч. владение ${fmtUsd(ownershipCostsMonthly)}), проценты ${fmtUsd(interest)}, кредит банка ${fmtUsd(bankDue)}. '
        'Стресс ${stress.round()}/100$demandNote.',
        'income'));
    _settleFriendLoan();
    _tickPayCut();
    _tickExpenseShock();
    _tickFlip();
    _closeMonthFlows();
    _recordMonthBridge(
      openWorth: openWorth,
      operating: incomeReceived + pNet - expenses - interest,
      revalStocks: revalStocks,
      revalGold: revalGold,
      revalHome: revalHome,
      revalRental: revalRental,
      revalCar: revalCar,
    );
    _checkEnd();
  }

  // ---------- Решения игрока (когда нет активной карточки) ----------
  bool _guard() {
    if (finished) return false;
    if (boardCard != null) return false;
    return true;
  }

  /// Проверка перед действием: игра идёт, нет карточки и есть лимит действий.
  bool _actionGuard() {
    if (!_guard()) return false;
    if (actionsLeft <= 0) {
      log.add(GameLogEntry(
          month,
          'Лимит действий в этом месяце исчерпан (${Balance.actionsPerMonth}/${Balance.actionsPerMonth}). Брось кубик — на новой получке будет ${Balance.actionsPerMonth} действия.',
          'info'));
      return false;
    }
    return true;
  }

  void _useAction() {
    actionsLeft = math.max(0, actionsLeft - 1);
  }

  void depositAdd(double amount) {
    if (!_actionGuard()) return;
    final a = math.min(amount, cash);
    if (a <= 0.01) return;
    _useAction();
    cash -= a;
    deposit += a;
    log.add(GameLogEntry(month, 'Положил на вклад ${fmtUsd(a)} (ставка ${depositRateNow.toStringAsFixed(1)}%).', 'action'));
    _checkEnd();
  }

  void depositWithdraw(double amount) {
    if (!_actionGuard() || deposit <= 0.01) return;
    final a = math.min(amount, deposit);
    if (a <= 0.01) return;
    _useAction();
    final fee = a * Balance.depositWithdrawPenaltyPct / 100;
    deposit -= a;
    cash += a - fee;
    log.add(GameLogEntry(month, 'Снял с вклада ${fmtUsd(a)} (досрочное снятие: комиссия ${fmtUsd(fee)}).', 'action'));
  }

  void buyStocks(double amount) {
    if (!_actionGuard() || !c.stockMarket) return;
    final a = math.min(amount, cash);
    if (a <= 0.01) return;
    _useAction();
    cash -= a;
    stocks += a;
    log.add(GameLogEntry(month, 'Купил акции/фонды на ${fmtUsd(a)}.', 'action'));
  }

  void sellStocks(double amount) {
    if (!_actionGuard() || stocks <= 0) return;
    final a = math.min(amount, stocks);
    if (a <= 0.01) return;
    _useAction();
    final got = a * (1 - Balance.saleSpreadStocksPct / 100);
    stocks -= a;
    cash += got;
    log.add(GameLogEntry(month, 'Продал акции на ${fmtUsd(a)} → ${fmtUsd(got)} (спред ${Balance.saleSpreadStocksPct.round()}%).', 'action'));
  }

  void buyGold(double amount) {
    if (!_actionGuard()) return;
    final a = math.min(amount, cash);
    if (a <= 0.01) return;
    _useAction();
    cash -= a;
    gold += a;
    log.add(GameLogEntry(month, 'Купил валюту/золото на ${fmtUsd(a)} — защита от инфляции и девальвации.', 'action'));
  }

  void sellGold(double amount) {
    if (!_actionGuard() || gold <= 0) return;
    final a = math.min(amount, gold);
    if (a <= 0.01) return;
    _useAction();
    final got = a * (1 - Balance.saleSpreadGoldPct / 100);
    gold -= a;
    cash += got;
    log.add(GameLogEntry(month, 'Продал валюту/золото на ${fmtUsd(a)} → ${fmtUsd(got)} (спред ${Balance.saleSpreadGoldPct.round()}%).', 'action'));
  }

  // ---------- Сделки v0.7: preview → confirm → apply once → журнал ----------
  static const String _noActionsReason = 'Действия в этом месяце закончились — бросьте кубик, чтобы получить новые.';
  static const String _pickStepsReason = 'Выберите количество: нажмите «+» или сдвиньте ползунок вправо.';

  String? _tradeBlockBase() {
    if (finished) return 'Партия завершена.';
    if (boardCard != null) return 'Сначала завершите карточку хода.';
    if (actionsLeft <= 0) return _noActionsReason;
    return null;
  }

  /// Предпросмотр сделки с акциями: [steps] — количество шагов AmountPicker
  /// (цена единицы = [stockUnitPrice]). Состояние игры не меняет.
  TradeQuote previewStockTrade({required bool buy, required int steps}) {
    final price = stockUnitPrice;
    final s = math.max(0, steps);
    final amount = buy ? s * price : math.min(stocks, s * price);
    final spread = Balance.saleSpreadStocksPct / 100;
    final saleNow = amount * (1 - spread);
    String? reason = _tradeBlockBase();
    if (reason == null && buy && !c.stockMarket) reason = 'В этой стране нет рынка акций.';
    if (reason == null && s < 1) reason = _pickStepsReason;
    if (reason == null && buy && cash + 1e-6 < amount) {
      reason = 'Недостаточно наличных: нужно ${fmtUsd(amount)}, есть ${fmtUsd(cash)}.';
    }
    if (reason == null && !buy && amount <= 0.01) {
      reason = 'В портфеле нет акций для продажи.';
    }
    if (reason == null && !buy && stocks + 1e-6 < amount) {
      reason = 'В портфеле недостаточно акций.';
    }
    return TradeQuote(
      asset: 'stocks',
      buy: buy,
      title: buy ? 'Купить акции' : 'Продать акции',
      amount: amount,
      steps: s,
      canApply: reason == null,
      blockReason: reason,
      cashBefore: cash,
      cashAfter: buy ? cash - amount : cash + saleNow,
      assetBefore: stocks,
      assetAfter: buy ? stocks + amount : stocks - amount,
      fee: buy ? 0.0 : amount - saleNow,
      gain: 0.0,
    );
  }

  /// Предпросмотр сделки с золотом/валютой: [steps] — шаги AmountPicker
  /// (шаг = [tradeStep]). Состояние игры не меняет.
  TradeQuote previewGoldTrade({required bool buy, required int steps}) {
    final step = tradeStep;
    final s = math.max(0, steps);
    final amount = buy ? s * step : math.min(gold, s * step);
    final spread = Balance.saleSpreadGoldPct / 100;
    final saleNow = amount * (1 - spread);
    String? reason = _tradeBlockBase();
    if (reason == null && s < 1) reason = _pickStepsReason;
    if (reason == null && buy && cash + 1e-6 < amount) {
      reason = 'Недостаточно наличных: нужно ${fmtUsd(amount)}, есть ${fmtUsd(cash)}.';
    }
    if (reason == null && !buy && amount <= 0.01) {
      reason = 'Золота и валюты нет — продавать нечего.';
    }
    if (reason == null && !buy && gold + 1e-6 < amount) {
      reason = 'Золота и валюты нет — продавать нечего.';
    }
    return TradeQuote(
      asset: 'gold',
      buy: buy,
      title: buy ? 'Купить золото/валюту' : 'Продать золото/валюту',
      amount: amount,
      steps: s,
      canApply: reason == null,
      blockReason: reason,
      cashBefore: cash,
      cashAfter: buy ? cash - amount : cash + saleNow,
      assetBefore: gold,
      assetAfter: buy ? gold + amount : gold - amount,
      fee: buy ? 0.0 : amount - saleNow,
      gain: 0.0,
    );
  }

  /// Предпросмотр покупки бизнеса вида [kind] (1 действие, только наличные).
  TradeQuote previewBusinessPurchase(BusinessKind kind) {
    final price = businessPriceOf(kind);
    String? reason = _tradeBlockBase();
    if (reason == null && !businessAvailable) reason = 'В этой стране частный бизнес недоступен.';
    if (reason == null && cash + 1e-9 < price) {
      reason = 'Не хватает наличных: нужно ${fmtUsd(price)}, есть ${fmtUsd(cash)}.';
    }
    return TradeQuote(
      asset: 'business',
      buy: true,
      title: 'Купить бизнес «${kind.ruName}»',
      amount: price,
      steps: 0,
      businessKind: kind,
      canApply: reason == null,
      blockReason: reason,
      cashBefore: cash,
      cashAfter: cash - price,
      assetBefore: businessValue,
      assetAfter: businessValue + price,
      fee: 0.0,
      gain: 0.0,
    );
  }

  /// Предпросмотр покупки автомобиля класса [cls] (1 действие, наличными или в кредит).
  TradeQuote previewCarPurchase([CarClass cls = CarClass.economy]) {
    final price = carPriceOf(cls);
    String? reason = _tradeBlockBase();
    if (reason == null && hasCar) reason = 'Автомобиль уже есть — второй не нужен.';
    if (reason == null && cash + 1e-9 < price) {
      reason = 'Не хватает наличных: нужно ${fmtUsd(price)}, есть ${fmtUsd(cash)}.';
    }
    return TradeQuote(
      asset: 'car',
      buy: true,
      title: 'Купить автомобиль «${cls.ruName}»',
      amount: price,
      steps: 0,
      carClass: cls,
      canApply: reason == null,
      blockReason: reason,
      cashBefore: cash,
      cashAfter: cash - price,
      assetBefore: carValue,
      assetAfter: price,
      fee: 0.0,
      gain: 0.0,
    );
  }

  /// Подтвердить и применить сделку ровно один раз. Повторное подтверждение
  /// того же [TradeQuote] или устаревшее предложение отклоняется без изменения
  /// состояния (возвращает false); при отказе причина пишется в журнал.
  bool confirmTrade(TradeQuote q) {
    if (q.applied) return false;
    if (!q.canApply) {
      log.add(GameLogEntry(month, 'Сделка не проведена: ${q.blockReason ?? 'условия не выполнены'}.', 'info'));
      return false;
    }
    final baseBlock = _tradeBlockBase();
    if (baseBlock != null) {
      log.add(GameLogEntry(month, 'Сделка не проведена: $baseBlock', 'info'));
      return false;
    }
    final TradeQuote fresh;
    switch (q.asset) {
      case 'stocks':
        fresh = previewStockTrade(buy: q.buy, steps: q.steps);
      case 'gold':
        fresh = previewGoldTrade(buy: q.buy, steps: q.steps);
      case 'business':
        if (q.businessKind == null) return false;
        fresh = previewBusinessPurchase(q.businessKind!);
      case 'car':
        fresh = previewCarPurchase(q.carClass ?? CarClass.economy);
      default:
        return false;
    }
    if (!fresh.canApply ||
        (fresh.amount - q.amount).abs() > 0.01 ||
        (fresh.cashBefore - q.cashBefore).abs() > 0.01) {
      log.add(GameLogEntry(
          month,
          'Сделка не проведена: ${fresh.blockReason ?? 'условия предложения изменились — обновите расчёт'}.',
          'info'));
      return false;
    }
    final logBefore = log.length;
    switch (q.asset) {
      case 'stocks':
        if (q.buy) {
          buyStocks(q.amount);
        } else {
          sellStocks(q.amount);
        }
      case 'gold':
        if (q.buy) {
          buyGold(q.amount);
        } else {
          sellGold(q.amount);
        }
      case 'business':
        if (!buyBusiness(q.businessKind!)) return false;
      case 'car':
        if (!buyCar(q.carClass ?? CarClass.economy)) return false;
    }
    if (log.length == logBefore) return false;
    q.applied = true;
    return true;
  }

  /// Покупка в кредит одной транзакцией (v0.8, §7): кредит банка на [loanAmount] +
  /// покупка по предложению [quote] (акции, золото, бизнес, авто). Требует 2 действия
  /// (кредит + покупка), без действующего кредита банка и одобрения банка по DTI и
  /// правилу «платежи по всем долгам ≤ 40% дохода». При любой ошибке откатываются
  /// оба изменения (кредит и покупка не проводятся).
  bool purchaseWithLoan({required TradeQuote quote, required double loanAmount, int termMonths = 0}) {
    if (quote.applied || !quote.buy) return false;
    if (finished || boardCard != null) return false;
    if (bankLoan > 0.01) {
      log.add(GameLogEntry(month, 'Покупка в кредит не проведена: уже есть действующий кредит банка.', 'info'));
      return false;
    }
    if (actionsLeft < 2) {
      log.add(GameLogEntry(month, 'Покупка в кредит не проведена: нужно 2 действия (кредит и покупка), осталось $actionsLeft.', 'info'));
      return false;
    }
    final need = math.max(0.0, quote.amount - cash);
    if (loanAmount + 1e-6 < need) {
      log.add(GameLogEntry(
          month,
          'Покупка не проведена: кредита ${fmtUsd(loanAmount)} не хватает (нужно ещё ${fmtUsd(need - loanAmount)}). '
          'Можно уменьшить сумму, продать активы или отказаться.',
          'info'));
      return false;
    }
    final offer = evaluateLoan(loanAmount, termMonths: termMonths);
    if (!offer.approved) {
      log.add(GameLogEntry(month, 'Покупка не проведена: ${offer.reason}', 'info'));
      return false;
    }
    // Снимок состояния для отката обеих операций при любой ошибке.
    final cash0 = cash;
    final stocks0 = stocks, gold0 = gold, carValue0 = carValue, carClass0 = carClass, carBroken0 = carBrokenMonths;
    final businesses0 = List<BusinessAsset>.of(businesses);
    final bankLoan0 = bankLoan, bankRate0 = bankRate, bankPayment0 = bankPayment;
    final bankMonths0 = bankMonthsLeft, borrowed0 = totalBorrowed, actions0 = actionsLeft;
    final good0 = goodDecisions, logLen0 = log.length;
    final finished0 = finished, freedom0 = freedom, bankrupt0 = bankrupt, finishReason0 = finishReason;
    void rollback() {
      cash = cash0;
      stocks = stocks0;
      gold = gold0;
      carValue = carValue0;
      carClass = carClass0;
      carBrokenMonths = carBroken0;
      businesses
        ..clear()
        ..addAll(businesses0);
      bankLoan = bankLoan0;
      bankRate = bankRate0;
      bankPayment = bankPayment0;
      bankMonthsLeft = bankMonths0;
      totalBorrowed = borrowed0;
      actionsLeft = actions0;
      goodDecisions = good0;
      while (log.length > logLen0) {
        log.removeLast();
      }
      finished = finished0;
      freedom = freedom0;
      bankrupt = bankrupt0;
      finishReason = finishReason0;
    }

    try {
      _useAction(); // кредит
      _issueBankLoan(loanAmount, offer);
      final TradeQuote fresh;
      switch (quote.asset) {
        case 'stocks':
          fresh = previewStockTrade(buy: true, steps: quote.steps);
        case 'gold':
          fresh = previewGoldTrade(buy: true, steps: quote.steps);
        case 'business':
          if (quote.businessKind == null) {
            rollback();
            return false;
          }
          fresh = previewBusinessPurchase(quote.businessKind!);
        case 'car':
          fresh = previewCarPurchase(quote.carClass ?? CarClass.economy);
        default:
          rollback();
          return false;
      }
      if (!fresh.canApply || (fresh.amount - quote.amount).abs() > 0.01 || !confirmTrade(fresh)) {
        final why = fresh.blockReason ?? 'условия изменились';
        rollback();
        log.add(GameLogEntry(month, 'Покупка не проведена: $why. Кредит и покупка отменены.', 'info'));
        return false;
      }
      quote.applied = true;
      _checkEnd();
      return true;
    } catch (_) {
      rollback();
      log.add(GameLogEntry(month, 'Покупка не проведена: ошибка транзакции — кредит и покупка отменены.', 'info'));
      return false;
    }
  }

  /// Оплатить счёт [amount] кредитом банка на недостающую сумму (v0.8, для событий):
  /// при нехватке наличных оформляется кредит на shortfall (если банк одобрил), затем
  /// счёт сразу оплачивается наличными. При ошибке — откат обоих шагов. Действие не
  /// тратится (как и другие варианты оплаты в событиях).
  bool payWithBankLoan(double amount, {int termMonths = 0, String? reason}) {
    if (amount <= 0.01) return true;
    if (cash + 1e-6 >= amount) return payFromCash(amount, reason: reason);
    final shortfall = amount - cash;
    if (bankLoan > 0.01) {
      log.add(GameLogEntry(month, 'Оплата кредитом банка не проведена: уже есть действующий кредит банка.', 'info'));
      return false;
    }
    final offer = evaluateLoan(shortfall, termMonths: termMonths);
    if (!offer.approved) {
      log.add(GameLogEntry(month, 'Оплата кредитом банка не проведена: ${offer.reason}', 'info'));
      return false;
    }
    final cash0 = cash;
    final bankLoan0 = bankLoan, bankRate0 = bankRate, bankPayment0 = bankPayment, bankMonths0 = bankMonthsLeft, borrowed0 = totalBorrowed;
    final logLen0 = log.length;
    void rollback() {
      cash = cash0;
      bankLoan = bankLoan0;
      bankRate = bankRate0;
      bankPayment = bankPayment0;
      bankMonthsLeft = bankMonths0;
      totalBorrowed = borrowed0;
      while (log.length > logLen0) {
        log.removeLast();
      }
    }

    try {
      _issueBankLoan(shortfall, offer);
      if (!payFromCash(amount, reason: reason ?? 'оплата счёта кредитом банка')) {
        rollback();
        log.add(GameLogEntry(month, 'Оплата кредитом банка не проведена: не хватает наличных.', 'info'));
        return false;
      }
      return true;
    } catch (_) {
      rollback();
      log.add(GameLogEntry(month, 'Оплата кредитом банка не проведена: ошибка транзакции.', 'info'));
      return false;
    }
  }

  /// Погасить потребительский долг и/или кредит банка (сначала более дорогой).
  void payDebt(double amount) {
    if (!_actionGuard() || (consumerDebt <= 0 && bankLoan <= 0)) return;
    var left = math.min(amount, cash);
    if (left <= 0.01) return;
    _useAction();
    final start = left;
    final bankFirst = bankLoan > 0 && (consumerDebt <= 0 || bankRate >= c.lendingRate);
    void payBank() {
      if (left <= 0.01 || bankLoan <= 0) return;
      final t = math.min(bankLoan, left);
      bankLoan -= t;
      left -= t;
    }
    void payCons() {
      if (left <= 0.01 || consumerDebt <= 0) return;
      final t = math.min(consumerDebt, left);
      consumerDebt -= t;
      left -= t;
    }
    if (bankFirst) { payBank(); payCons(); } else { payCons(); payBank(); }
    final paid = start - left;
    if (paid <= 0.01) return;
    cash -= paid;
    goodDecisions++;
    // После досрочного погашения части кредита банка пересчитываем аннуитет (срок тот же).
    if (bankLoan <= 0.01) {
      _closeBankLoan();
    } else if (start - left > 0) {
      _recalcBankPayment();
    }
    log.add(GameLogEntry(month, 'Погасил долг на ${fmtUsd(paid)} (банк: ${fmtUsd(bankLoan)}, платёж ${fmtUsd(bankPaymentMonthly)}, потреб.: ${fmtUsd(consumerDebt)}).', 'action'));
    _checkEnd();
  }

  void payMortgage(double amount) {
    if (!_actionGuard() || mortgageDebt <= 0) return;
    final a = math.min(math.min(amount, cash), mortgageDebt);
    if (a <= 0.01) return;
    _useAction();
    cash -= a;
    mortgageDebt -= a;
    if (mortgageDebt <= 0.01) {
      mortgageDebt = 0;
      mortgagePayment = 0;
      mortgageMonthsLeft = 0;
      log.add(GameLogEntry(month, 'Ипотека погашена полностью (${fmtUsd(a)}) — жильё своё.', 'milestone'));
    } else {
      // Пересчёт аннуитета на остаток срока (P1-5).
      if (mortgageMonthsLeft > 0) {
        mortgagePayment = annuityPayment(mortgageDebt, effectiveMortgageRate, mortgageMonthsLeft);
      }
      log.add(GameLogEntry(month, 'Досрочно погасил ипотеку на ${fmtUsd(a)}: остаток ${fmtUsd(mortgageDebt)}, платёж ${fmtUsd(mortgagePayment)}/мес.', 'action'));
    }
    _checkEnd();
  }

  /// Купить собственное жильё: базовый взнос (1 − dealsMortgageLtvShare) = 20% и
  /// аннуитет на кратчайшем сроке, укладывающемся в PTI (P1-5). Если даже на самом
  /// длинном сроке платёж не влезает в лимит — банк требует больший взнос
  /// (рассчитывается минимальный взнос под PTI). Покупка убирает аренду, но
  /// добавляет владение (1.2%/год). На «дне» цикла цена ниже на bottomBuyDiscountPct.
  void buyHome() {
    if (!_actionGuard() || !c.realEstate || ownsHome) return;
    final price = homeBuyPrice;
    final rate = effectiveMortgageRate;
    final income = math.max(monthlyIncome, 1.0);
    var down = price * (1 - Balance.dealsMortgageLtvShare);
    var newDebt = price - down;
    int? term;
    var payment = 0.0;
    for (final t in Balance.dealsMortgageTermMonths) {
      final p = annuityPayment(newDebt, rate, t);
      if (p / income <= Balance.maxPti) {
        term = t;
        payment = p;
        break;
      }
    }
    if (term == null) {
      // Даже на самом длинном сроке не укладываемся в PTI — банк требует взнос
      // больше базового: платёж под лимитом на самом длинном сроке.
      final longest = Balance.dealsMortgageTermMonths.last;
      final k = annuityPayment(1, rate, longest); // платёж с долга в1
      final maxDebt = k > 0 ? Balance.maxPti * income / k : 0.0;
      final minDown = price - maxDebt;
      if (minDown >= price - 1 || cash + 1e-6 < minDown) {
        log.add(GameLogEntry(
            month,
            'Банк не одобряет ипотеку: при взносе ${fmtUsd(down)} аннуитет на $longest мес '
            '${fmtUsd(annuityPayment(price - down, rate, longest))}/мес — выше лимита PTI ${(Balance.maxPti * 100).round()}%. '
            'Нужен взнос от ${fmtUsd(math.max(minDown, 0))} (${(math.max(minDown, 0) / price * 100).round()}% цены) — не хватает наличных.',
            'info'));
        return;
      }
      down = minDown;
      newDebt = price - down;
      term = longest;
      payment = annuityPayment(newDebt, rate, longest);
    }
    if (cash < down) {
      log.add(GameLogEntry(month, 'Для покупки жилья не хватает первого взноса (${fmtUsd(down)}).', 'info'));
      return;
    }
    final pti = payment / income;
    _useAction();
    cash -= down;
    mortgageDebt = newDebt;
    mortgagePayment = payment;
    mortgageMonthsLeft = term;
    homeValue = price;
    ownsHome = true;
    goodDecisions++;
    log.add(GameLogEntry(
        month,
        'Купил жильё за ${fmtUsd(price)}: взнос ${fmtUsd(down)} (${(down / price * 100).round()}%), '
        'ипотека ${fmtUsd(newDebt)} под ${rate.toStringAsFixed(1)}% '
        '(аннуитет ${fmtUsd(payment)}/мес × $term мес, PTI ${(pti * 100).round()}%). '
        'Владение ${fmtUsd(price * Balance.homeOwnershipCostPct / 100 / 12)}/мес, аренда больше не нужна.',
        'milestone'));
    _checkEnd();
  }

  /// Купить арендную недвижимость за полную стоимость (кэш). Вакансия 7% и ремонт 1%/год.
  void buyRental() {
    if (!_actionGuard() || !c.realEstate) return;
    final price = rentalPrice;
    if (cash < price) {
      log.add(GameLogEntry(month, 'На арендную недвижимость нужно ${fmtUsd(price)} — не хватает.', 'info'));
      return;
    }
    _useAction();
    cash -= price;
    rentalValue += price;
    rentalCount++;
    goodDecisions++;
    log.add(GameLogEntry(
        month,
        'Купил арендную недвижимость за ${fmtUsd(price)}: рента ${fmtUsd(price * c.realEstateYield / 100 / 12 * (1 - Balance.rentalVacancyPct / 100))}/мес '
        '(после вакансии ${Balance.rentalVacancyPct.round()}%), ремонт ${fmtUsd(price * Balance.rentalRepairPct / 100 / 12)}/мес.',
        'milestone'));
    _checkEnd();
  }

  /// Купить бизнес вида [kind] (v0.6): 1 действие, полная оплата наличными.
  /// Цена = businessPriceOf(kind); прибыль показывается после операционных расходов
  /// и до личных налогов; риск и этап запуска зависят от вида. true — покупка прошла.
  bool buyBusiness(BusinessKind kind) {
    if (!_actionGuard() || !businessAvailable) return false;
    final price = businessPriceOf(kind);
    if (cash + 1e-9 < price) {
      log.add(GameLogEntry(month, 'На «${kind.ruName}» нужно ${fmtUsd(price)} наличными — не хватает ${fmtUsd(price - cash)}.', 'info'));
      return false;
    }
    _useAction();
    cash -= price;
    addBusiness(kind, price);
    goodDecisions++;
    final r = businessMonthlyRange(kind, price);
    log.add(GameLogEntry(
        month,
        'Куплен бизнес «${kind.ruName}» за ${fmtUsd(price)}: ожидаемая прибыль ≈ ${fmtUsd(businessExpectedMonthly(businesses.last))}/мес '
        '(диапазон ${fmtUsd(r[0])}…${fmtUsd(r[1])}, риск ${kind.riskLabel}, навык «${kind.skill.ruName}»), после операционных расходов, до личных налогов.',
        'milestone'));
    _checkEnd();
    return true;
  }

  /// Добавить бизнес в портфель (покупка, сделка события, тесты).
  void addBusiness(BusinessKind kind, double value, {int monthsOwned = 0}) {
    businesses.add(BusinessAsset(kind, value, monthsOwned: monthsOwned));
  }

  /// Купить бизнес по особой цене (сделка со скидкой из события): платёж наличными,
  /// действие не тратится. Возвращает true, если покупка прошла.
  bool buyBusinessAt(BusinessKind kind, double price) {
    if (!businessAvailable || price <= 0 || cash + 1e-9 < price) return false;
    cash -= price;
    addBusiness(kind, price);
    goodDecisions++;
    return true;
  }

  /// Купить готовый бизнес по особой цене и с временным бустом прибыли (v1.0: франшиза).
  bool buyBusinessDeal(BusinessKind kind, double price, {double boostPct = 0, int boostMonths = 0}) {
    if (!buyBusinessAt(kind, price)) return false;
    final b = businesses.last;
    if (boostPct != 0 && boostMonths > 0) {
      b.boostPct = boostPct;
      b.boostMonths = boostMonths;
    }
    return true;
  }

  /// Индекс бизнеса с максимальной ожидаемой месячной прибылью (-1 — портфель пуст).
  int get bestBusinessIndex {
    var best = -1;
    var bestProfit = -1.0;
    for (var i = 0; i < businesses.length; i++) {
      final p = businessExpectedMonthly(businesses[i], withBoost: false);
      if (p > bestProfit) {
        bestProfit = p;
        best = i;
      }
    }
    return best;
  }

  /// Венчурный раунд (v1.0, g_venture_round): инвестор получает долю dealsVentureStakeShare
  /// по нормализованной оценке dealsVentureProfitMonthly × прибыли без цикла; фаза цикла
  /// учитывается отдельным коэффициентом dealsVentureCycleFactor (±10%, B-3), деньги —
  /// на счёт, доля инвестора навсегда уменьшает прибыль бизнеса. Возвращает привлечённую сумму.
  /// Через событие ([viaEvent]) — бесплатно; из UI — 1 действие (P0-1).
  double raiseVenture({int? index, bool viaEvent = false}) {
    if (finished) return 0;
    if (businesses.isEmpty) return 0;
    final i = index ?? bestBusinessIndex;
    if (i < 0 || i >= businesses.length) return 0;
    if (!viaEvent && !_actionGuard()) return 0;
    final b = businesses[i];
    final stake = Balance.dealsVentureStakeShare;
    if (b.investorStake + stake > 1.0 + 1e-9) return 0;
    // B-3: оценка по нормализованной прибыли (без цикла и буста), фаза цикла — отдельно.
    final cycle = cycleBusinessMult;
    final normalized = businessExpectedMonthly(b, withBoost: false) / (cycle > 0.01 ? cycle : 1.0);
    final cycleAdj = 1 + (cycle - 1) * Balance.dealsVentureCycleFactor;
    final valuation = Balance.dealsVentureProfitMultiple * normalized * cycleAdj;
    final proceeds = valuation * stake;
    if (proceeds <= 0.01) return 0;
    if (!viaEvent) _useAction();
    b.investorStake = (b.investorStake + stake).clamp(0.0, 1.0).toDouble();
    cash += proceeds;
    log.add(GameLogEntry(
        month,
        'Венчурный раунд: «${b.kind.ruName}» оценён в ${fmtUsd(valuation)} (${Balance.dealsVentureProfitMultiple.toStringAsFixed(0)}× месячной прибыли, цикл учтён ×${cycleAdj.toStringAsFixed(2)}); '
        'за долю ${(stake * 100).round()}% инвестор внёс ${fmtUsd(proceeds)} на счёт. Доля инвестора: ${(b.investorStake * 100).round()}%.',
        'income'));
    if (!viaEvent) _checkEnd();
    return proceeds;
  }

  /// Ожидаемая цена продажи бизнеса [b] по формуле B-4: дефолтный мультипликатор
  /// `dealsBusinessSaleShare / (baseMonthlyPct/100)` даёт ≈0.9 от покупной цены
  /// без прокачки; цена ограничена `dealsBusinessSaleMaxShare` от вложения.
  double businessSalePriceOf(BusinessAsset b) {
    final basePct = Balance.businessBaseMonthlyPct[b.kind.index];
    final m = basePct > 0
        ? Balance.dealsBusinessSaleShare / (basePct / 100)
        : Balance.dealsVentureProfitMultiple;
    final cap = b.value * (1 - b.investorStake) * Balance.dealsBusinessSaleMaxShare;
    final price = m * businessExpectedMonthly(b, withBoost: false);
    return price > cap ? cap : price;
  }

  /// Продажа бизнеса [index] по цене [businessSalePriceOf] (B-4).
  /// Налог на прирост капитала — с превышения цены над вложенным.
  /// Стоимость и вложение пропорциональны доле инвестора (P1-6). Через событие —
  /// бесплатно, из UI — 1 действие (P0-1).
  double sellBusiness(int index, {bool viaEvent = false}) {
    if (finished) return 0;
    if (index < 0 || index >= businesses.length) return 0;
    if (!viaEvent && !_actionGuard()) return 0;
    final b = businesses[index];
    final ownShare = 1 - b.investorStake;
    final basis = b.value * ownShare;
    final price = businessSalePriceOf(b);
    final gain = math.max(0.0, price - basis);
    final tax = gain * capitalGainsTaxRate;
    final net = price - tax;
    if (!viaEvent) _useAction();
    cash += net;
    businesses.removeAt(index);
    log.add(GameLogEntry(
        month,
        'Продан бизнес «${b.kind.ruName}»: ${fmtUsd(price)} (не выше ${((Balance.dealsBusinessSaleMaxShare) * 100).round()}% вложения), налог на прирост ${fmtUsd(tax)}, на счёт ${fmtUsd(net)}'
            '${b.investorStake > 0 ? ' (доля инвестора ${(b.investorStake * 100).round()}% уже учтена в цене)' : ''}.',
        'action'));
    if (!viaEvent) _checkEnd();
    return net;
  }

  /// Флип недвижимости (v1.0, g_flip, B-6): купить объект с дисконтом
  /// dealsFlipDiscountShare и продать через dealsFlipHoldMonths месяцев;
  /// прибыль случайная: +dealsFlipProfitPct% × N(1, dealsFlipProfitSigma) — возможен убыток.
  /// Кулдаун dealsFlipCooldownMonths, лимит — не более dealsFlipMaxCashShare наличных.
  /// Только при наличии рынка недвижимости (P2-8); через событие — бесплатно,
  /// из UI — 1 действие (P0-1).
  bool startFlip({bool viaEvent = false}) {
    if (finished) return false;
    if (!viaEvent && !_actionGuard()) return false;
    if (!c.realEstate) return false;
    if (flipValue > 0.01 || flipMonths > 0) return false;
    if (month - lastFlipMonth < Balance.dealsFlipCooldownMonths) {
      final wait = Balance.dealsFlipCooldownMonths - (month - lastFlipMonth);
      log.add(GameLogEntry(month, 'Флип доступен раз в ${Balance.dealsFlipCooldownMonths} мес — ждать ещё $wait мес.', 'info'));
      return false;
    }
    final price = homePrice * Balance.dealsFlipDiscountShare;
    if (price <= 1 || cash + 1e-6 < price) return false;
    if (price > cash * Balance.dealsFlipMaxCashShare + 1e-6) {
      log.add(GameLogEntry(month, 'Флип — не больше ${((Balance.dealsFlipMaxCashShare * 100).round())}% наличных (нужно ${fmtUsd(price)} из ${fmtUsd(cash)}).', 'info'));
      return false;
    }
    if (!viaEvent) _useAction();
    cash -= price;
    lastFlipMonth = month;
    flipCost = price;
    // B-6: прибыль случайна — N(1, sigma), возможен убыток.
    final factor = 1 + Balance.dealsFlipProfitSigma * _randn();
    flipValue = math.max(0.0, price * (1 + Balance.dealsFlipProfitPct / 100 * factor));
    flipMonths = Balance.dealsFlipHoldMonths;
    log.add(GameLogEntry(
        month,
        'Флип: объект куплен за ${fmtUsd(price)} (дисконт ${((1 - Balance.dealsFlipDiscountShare) * 100).round()}% от цены ${fmtUsd(homePrice)}), '
        'риск: ожидаемая продажа через $flipMonths мес. ≈ ${fmtUsd(flipValue)} (прибыль ${Balance.dealsFlipProfitPct.round()}% × ${factor.toStringAsFixed(2)}, возможен убыток); налог на прирост при выходе.',
        'action'));
    if (!viaEvent) _checkEnd();
    return true;
  }

  /// Досрочная продажа флипа из UI (B-6): 1 действие, скидка dealsFlipEarlyExitPct
  /// за срочность, налог на прирост с прибыли. true — сделка прошла.
  bool sellFlipEarly() {
    if (finished || flipValue <= 0.01 || flipMonths <= 0) return false;
    if (!_actionGuard()) return false;
    _useAction();
    final expected = flipValue;
    final amount = expected * (1 - Balance.dealsFlipEarlyExitPct / 100);
    final gain = math.max(0.0, amount - flipCost);
    final tax = gain * capitalGainsTaxRate;
    cash += amount - tax;
    flipValue = 0;
    flipMonths = 0;
    flipCost = 0;
    log.add(GameLogEntry(
        month,
        'Флип продан досрочно: ожидалось ${fmtUsd(expected)}, получено ${fmtUsd(amount)} '
        '(скидка ${Balance.dealsFlipEarlyExitPct.round()}% за срочность), налог на прирост ${fmtUsd(tax)}.',
        'action'));
    _checkEnd();
    return true;
  }

  /// Аннуитет ипотеки (P1-5): проценты за месяц уже списаны в расходы
  /// (debtInterestMonthly), здесь гасится тело долга из остатка платежа.
  void _tickMortgage() {
    if (mortgageDebt <= 0.01 || mortgageMonthsLeft <= 0 || mortgagePayment <= 0) return;
    final interestPart = mortgageDebt * effectiveMortgageRate / 100 / 12;
    final planned = math.max(0.0, mortgagePayment - interestPart);
    final principal = math.min(planned, mortgageDebt);
    if (principal <= 0.01) return;
    final paid = math.min(principal, cash);
    if (paid > 0.01) {
      cash -= paid;
      mortgageDebt -= paid;
    }
    // Месяц графика засчитывается только при полном платеже; нехватка — как просрочка.
    if (paid >= principal - 0.01) mortgageMonthsLeft--;
    if (mortgageDebt <= 0.01) {
      mortgageDebt = 0;
      mortgagePayment = 0;
      mortgageMonthsLeft = 0;
      log.add(GameLogEntry(month, '★ Ипотека погашена по графику — жильё полностью ваше.', 'milestone'));
    } else if (mortgageMonthsLeft <= 0) {
      // Срок истёк, остаток списывается принудительно (в т.ч. с вкладов/акций).
      final rest = mortgageDebt;
      spend(rest, reason: 'ипотека: остаток по окончании срока');
      mortgageDebt = 0;
      mortgagePayment = 0;
      mortgageMonthsLeft = 0;
      log.add(GameLogEntry(month, 'Срок ипотеки истёк: остаток ${fmtUsd(rest)} списан.', 'expense'));
    }
  }

  void _tickFlip() {
    if (flipValue <= 0.01 || flipMonths <= 0) return;
    flipMonths--;
    if (flipMonths == 0) {
      final amount = flipValue;
      // B-6: налог на прирост при выходе (с прибыли над вложенным).
      final gain = math.max(0.0, amount - flipCost);
      final tax = gain * capitalGainsTaxRate;
      flipValue = 0;
      flipCost = 0;
      cash += amount - tax;
      log.add(GameLogEntry(month, 'Флип продан: +${fmtUsd(amount)} на счёт, налог на прирост ${fmtUsd(tax)}.', 'income'));
    }
  }
  /// Доступна ли благотворительность сейчас (кулдаун 6 мес и хватает наличных).
  int get charityCooldownLeft => math.max(0, Balance.charityCooldownMonths - (month - lastCharityMonth));
  bool get canDonate => charityCooldownLeft == 0 && cash >= monthlyIncome * Balance.charityShareIncome;

  /// Благотворительность (Cashflow): 1 действие, 15% дохода, кулдаун 6 мес →
  /// харизма +0.1 и 2 кубика (сумма) на 3 хода.
  void donate() {
    if (!_actionGuard()) return;
    final wait = charityCooldownLeft;
    if (wait > 0) {
      log.add(GameLogEntry(month, 'Благотворительность доступна раз в ${Balance.charityCooldownMonths} мес. Ждать ещё $wait мес.', 'info'));
      return;
    }
    final amount = monthlyIncome * Balance.charityShareIncome;
    if (cash < amount) {
      log.add(GameLogEntry(month, 'На благотворительность нужно ${fmtUsd(amount)} наличными — не хватает.', 'info'));
      return;
    }
    _useAction();
    cash -= amount;
    charityTurns = Balance.charityTurns;
    lastCharityMonth = month;
    skills[Skill.charisma] = math.min(Balance.skillMax, skills[Skill.charisma]! + Balance.charityCharisma);
    goodDecisions++;
    log.add(GameLogEntry(
        month,
        'Благотворительность: пожертвовал ${fmtUsd(amount)} (${(Balance.charityShareIncome * 100).round()}% дохода). Следующие ${Balance.charityTurns} хода — 2 кубика; харизма +${Balance.charityCharisma}. Повторно — через ${Balance.charityCooldownMonths} мес.',
        'action'));
    _checkEnd();
  }

  /// Цена +1.0 навыка: (studyPriceBase + studyPricePerLevel × текущий уровень) × месячные расходы
  /// (0.15 → 0.20 × расходов по мере роста навыка).
  double studyPricePerPoint(Skill s) {
    final level = skills[s] ?? 0.0;
    final share = math.min(Balance.studyPriceMax, Balance.studyPriceBase + Balance.studyPricePerLevel * level);
    return share * monthlyExpenses;
  }

  /// Стоимость обучения [s] на [amount] (с учётом потолка 10.0).
  double studyCostFor(Skill s, double amount) {
    final room = math.max(0.0, Balance.skillMax - (skills[s] ?? 0.0));
    final eff = math.min(amount, room);
    return eff * studyPricePerPoint(s);
  }

  /// Прокачать навык [s] на [amount] (1 действие): цена 0.15–0.20 × расходов за +1.0;
  /// карьера сразу повышает оклад на careerStudySalaryBonusPct % за +1.0 (брутто).
  bool study(Skill s, double amount) {
    if (!_actionGuard()) return false;
    final room = Balance.skillMax - skills[s]!;
    final eff = math.min(amount, room);
    if (eff <= 0.001) return false;
    final baseCost = eff * studyPricePerPoint(s);
    final discount = studyDiscountPct.clamp(0.0, 1.0).toDouble();
    final cost = baseCost * (1 - discount);
    final discountNote = discount > 0.005 ? ' (скидка гранта ${(discount * 100).round()}%)' : '';
    _useAction();
    if (discount > 0) studyDiscountPct = 0;
    if (cash >= cost) {
      cash -= cost;
    } else {
      spend(cost, reason: 'обучение');
    }
    skills[s] = math.min(Balance.skillMax, skills[s]! + eff);
    studyCount++;
    if (s == Skill.career) {
      final bonusPct = Balance.careerStudySalaryBonusPct * eff;
      grossIncome *= 1 + bonusPct / 100;
      _recalcNet();
      log.add(GameLogEntry(
          month,
          'Прошёл обучение: ${s.ruName} +${eff.toStringAsFixed(1)} (теперь ${skills[s]!.toStringAsFixed(1)} из 10) за ${fmtUsd(cost)}$discountNote. Оклад сразу +${bonusPct.toStringAsFixed(1)}% (нетто ${fmtUsd(monthlyIncome)}/мес).',
          'action'));
    } else {
      log.add(GameLogEntry(month, 'Прошёл обучение: ${s.ruName} +${eff.toStringAsFixed(1)} (теперь ${skills[s]!.toStringAsFixed(1)} из 10) за ${fmtUsd(cost)}$discountNote.', 'action'));
    }
    _checkEnd();
    return true;
  }

  // ---------- Механики v3: расширенные финансы (режим expanded) ----------

  static InsuranceKind? _insuranceKindByName(String name) {
    for (final k in InsuranceKind.values) {
      if (k.name == name) return k;
    }
    return null;
  }

  /// Перевод из наличных в конверт цели. Не тратит действие; конверт не виден
  /// обычным тратам и [spend]. Возвращает true, если перевод прошёл.
  bool stash(EnvelopeGoal goal, double amount) {
    if (!expanded || !_guard()) return false;
    if (amount <= 0.01 || amount > cash + 1e-9) return false;
    final a = math.min(amount, cash);
    cash -= a;
    envelopes[goal] = (envelopes[goal] ?? 0.0) + a;
    log.add(GameLogEntry(month,
        'В конверт «${goal.ruName}» отложено ${fmtUsd(a)} (в конверте ${fmtUsd(envelopes[goal]!)}). Обычные траты его не видят.', 'action'));
    return true;
  }

  /// Отпуск: 1 действие, стоимость 20% месячных расходов из конверта «Отпуск»
  /// и наличных; стресс −30. При стрессе ≥ 70 на закрытии месяца — выгорание
  /// (доход −20% на 2 мес., как в классике).
  bool rest() {
    if (!expanded || !_actionGuard()) return false;
    final cost = restCost;
    if (cost <= 0.01) return false;
    final env = envelopes[EnvelopeGoal.vacation] ?? 0.0;
    final fromEnv = math.min(cost, env);
    final fromCash = cost - fromEnv;
    if (cash + 1e-9 < fromCash) {
      log.add(GameLogEntry(month,
          'На отпуск нужно ${fmtUsd(cost)}: в конверте «Отпуск» ${fmtUsd(fromEnv)}, наличных не хватает ${fmtUsd(fromCash - cash)}.', 'info'));
      return false;
    }
    _useAction();
    envelopes[EnvelopeGoal.vacation] = env - fromEnv;
    cash -= fromCash;
    final before = stress;
    stress = math.max(0.0, stress - Balance.restStressRelief);
    goodDecisions++;
    log.add(GameLogEntry(month,
        'Отпуск за ${fmtUsd(cost)} (из конверта ${fmtUsd(fromEnv)}, наличными ${fmtUsd(fromCash)}): стресс ${before.round()} → ${stress.round()}/100.', 'action'));
    return true;
  }

  /// Взять с кредитной карты (1 действие): лимит = оклад × (0.25 + рейтинг/100).
  /// Нельзя при неоплаченных счетах. До первой получки — 0%, иначе 32% годовых.
  bool borrowCard(double amount) {
    if (!expanded || !_actionGuard()) return false;
    if (amount <= 0.01) return false;
    if (unpaidBills > 0.01) {
      log.add(GameLogEntry(month, 'Карта недоступна: сначала погасите неоплаченные счета (${fmtUsd(unpaidBills)}).', 'info'));
      return false;
    }
    if (cardDebt + amount > cardLimit + 1e-6) {
      log.add(GameLogEntry(month,
          'Лимит карты ${fmtUsd(cardLimit)} (рейтинг ${creditRating.round()}/100): доступно ${fmtUsd(math.max(0.0, cardLimit - cardDebt))}, запрошено ${fmtUsd(amount)}.', 'info'));
      return false;
    }
    _useAction();
    cash += amount;
    cardDebt += amount;
    totalBorrowed += amount;
    log.add(GameLogEntry(month,
        'С кредитной карты снято ${fmtUsd(amount)} (долг ${fmtUsd(cardDebt)} из лимита ${fmtUsd(cardLimit)}). Полное погашение до получки — 0%; иначе ${Balance.cardAprPct.round()}% годовых и платёж ${(Balance.cardMinPaymentShare * 100).round()}%/мес.', 'action'));
    return true;
  }

  /// Микрозаём (МФО, 1 действие): до 25% оклада, один заём, 240% годовых (20%/мес),
  /// гасится на ближайшей получке. Нельзя при неоплаченных счетах и поверх другого МФО.
  bool borrowMfi(double amount) {
    if (!expanded || !_actionGuard()) return false;
    if (amount <= 0.01) return false;
    if (unpaidBills > 0.01) {
      log.add(GameLogEntry(month, 'МФО недоступно: сначала погасите неоплаченные счета (${fmtUsd(unpaidBills)}).', 'info'));
      return false;
    }
    if (microLoan > 0.01) {
      log.add(GameLogEntry(month, 'МФО не выдаёт второй заём поверх действующего (долг ${fmtUsd(microLoan)}).', 'info'));
      return false;
    }
    if (amount > mfiMax + 1e-6) {
      log.add(GameLogEntry(month, 'Микрозаём ограничен ${(Balance.mfiMaxIncomeShare * 100).round()}% оклада — это ${fmtUsd(mfiMax)}.', 'info'));
      return false;
    }
    _useAction();
    cash += amount;
    microLoan += amount;
    totalBorrowed += amount;
    log.add(GameLogEntry(month,
        'Микрозаём ${fmtUsd(amount)} под ${Balance.mfiAprPct.round()}% годовых (${(Balance.mfiAprPct / 12).round()}%/мес). Гасится на ближайшей получке.', 'action'));
    return true;
  }

  /// Погасить из наличных: счета → МФО → карта. Тратит 1 действие, если что-то погашено.
  bool repayExpandedDebts() {
    if (!expanded || !_guard()) return false;
    if (cash <= 0.01 || financePlusDebt <= 0.01) return false;
    if (actionsLeft <= 0) {
      _actionGuard();
      return false;
    }
    final billsPaid = math.min(unpaidBills, cash);
    var left = cash - billsPaid;
    final microPaid = math.min(microLoan, left);
    left -= microPaid;
    final cardPaid = math.min(cardDebt, left);
    final total = billsPaid + microPaid + cardPaid;
    if (total <= 0.01) return false;
    final before = financePlusDebt;
    _useAction();
    cash -= total;
    unpaidBills = math.max(0.0, unpaidBills - billsPaid);
    microLoan = math.max(0.0, microLoan - microPaid);
    cardDebt = math.max(0.0, cardDebt - cardPaid);
    if (unpaidBills < 0.01) unpaidBills = 0;
    if (microLoan < 0.01) microLoan = 0;
    if (cardDebt < 0.01) cardDebt = 0;
    goodDecisions++;
    log.add(GameLogEntry(month,
        'Погашено из наличных ${fmtUsd(total)}: счета ${fmtUsd(billsPaid)}, МФО ${fmtUsd(microPaid)}, карта ${fmtUsd(cardPaid)}. Осталось ${fmtUsd(math.max(0.0, before - total))}.', 'action'));
    _checkEnd();
    return true;
  }

  /// Включить/выключить полис страхования. При включении первый взнос (1% оклада)
  /// списывается сразу за текущий месяц; выключение бесплатно и действует на будущие месяцы.
  bool toggleInsurance(InsuranceKind kind) {
    if (!expanded || !_guard()) return false;
    if (insurancePolicies.contains(kind)) {
      insurancePolicies.remove(kind);
      log.add(GameLogEntry(month, 'Полис «${kind.ruName}» отключён: взносы больше не начисляются, выплат не будет.', 'action'));
      return true;
    }
    if (kind == InsuranceKind.auto && !hasCar) {
      log.add(GameLogEntry(month, 'Полис «Авто» недоступен без автомобиля: сначала купите авто во вкладке «Рынок».', 'info'));
      return false;
    }
    final premium = insurancePremiumPerKind;
    if (cash + 1e-9 < premium) {
      log.add(GameLogEntry(month, 'Для полиса «${kind.ruName}» нужен первый взнос ${fmtUsd(premium)} наличными — не хватает.', 'info'));
      return false;
    }
    cash -= premium;
    insurancePolicies.add(kind);
    log.add(GameLogEntry(month,
        'Полис «${kind.ruName}» активен: первый взнос ${fmtUsd(premium)} списан сейчас, далее ${fmtUsd(premium)}/мес. Франшиза ${fmtUsd(insuranceDeductible)}, лимит выплаты ${fmtUsd(insuranceLimit)}.', 'action'));
    return true;
  }

  /// Страховой случай (идемпотентно по eventId): ущерб [gross], покрытие полиса =
  /// min(лимит, max(0, ущерб − франшиза)); остаток — из наличных, нехватка → неоплаченный счёт.
  /// Возвращает сумму, которая легла на игрока (после покрытия); 0 — если случай уже обработан.
  double insuranceLoss(String eventId, String kind, double gross) {
    if (!expanded || gross <= 0) return 0;
    if (!_claims.add(eventId)) return 0;
    final policy = _insuranceKindByName(kind);
    final insured = policy != null && insurancePolicies.contains(policy);
    final covered = insured ? math.min(insuranceLimit, math.max(0.0, gross - insuranceDeductible)) : 0.0;
    final net = gross - covered;
    final paid = math.min(math.max(0.0, cash), net);
    cash -= paid;
    final toBills = net - paid;
    if (toBills > 0.01) unpaidBills += toBills;
    if (covered > 0.01) _insuranceCoveredMonth += covered;
    addStress(Balance.arrearsStress, reason: 'страховой случай');
    log.add(GameLogEntry(
        month,
        'Страховой случай «${policy?.ruName ?? kind}»: ущерб ${fmtUsd(gross)}, ${insured ? 'полис покрыл ${fmtUsd(covered)} (франшиза ${fmtUsd(insuranceDeductible)})' : 'полиса нет — платим сами'}. '
        'Из наличных ${fmtUsd(paid)}${toBills > 0.01 ? ', в неоплаченные счета ${fmtUsd(toBills)}' : ''}.',
        'expense'));
    return net;
  }

  void setAutoReserve(bool on) {
    if (!expanded) return;
    autoReserve = on;
    log.add(GameLogEntry(month,
        on ? 'Автоправило включено: ${(Balance.autoReserveShare * 100).round()}% оклада в конверт «Подушка» на каждой получке (если нет просрочек).' : 'Автоправило «в подушку» выключено.',
        'info'));
  }

  void setAutoInvest(bool on) {
    if (!expanded) return;
    autoInvest = on;
    log.add(GameLogEntry(month,
        on ? 'Автоправило включено: до ${(Balance.autoInvestShare * 100).round()}% оклада во вклад, оставляя наличные на расходы (если нет просрочек).' : 'Автоправило «во вклад» выключено.',
        'info'));
  }

  void setSubscription(bool on) {
    if (!expanded) return;
    subscriptionPct = on ? Balance.subscriptionPct : 0.0;
    log.add(GameLogEntry(month,
        on ? 'Подписки включены: ${Balance.subscriptionPct.round()}% оклада (${fmtUsd(monthlyIncome * Balance.subscriptionPct / 100)}/мес) в обязательных расходах.' : 'Подписки отключены: со следующего месяца не начисляются.',
        'info'));
  }

  /// Списать сумму с наличных в счёт долга (не уходя в минус). Возвращает уплаченное.
  double _cashPay(double due) {
    if (due <= 0.01 || cash <= 0.001) return 0;
    final paid = math.min(cash, due);
    cash -= paid;
    return paid;
  }

  /// Закрытие месяца в режиме «Расширенные финансы»:
  /// начисления (оклад, пассив, проценты) → обязательные счета (расходы, премии, подписки)
  /// → платежи из наличных по приоритету (счета → МФО → карта → проценты старых долгов)
  /// → просрочки/рейтинг/стабильность → автоправила только на свободный остаток
  /// → стресс/выгорание → отчёт и проверка финала.
  void _boardPaydayExpanded() {
    month++;
    actionsLeft = Balance.actionsPerMonth;
    _tickCycle();
    final openWorth = netWorth; // капитал на начало месяца (мост отчёта v0.8)
    final ia = c.inflation;
    final inflMonth = math.pow(1 + ia / 100, 1 / 12).toDouble();
    cpi *= inflMonth;

    // Асимметричная инфляция: расходы 1.0·ia, аренда 0.8·ia, доход 0.7·ia с лагом 2 мес.
    // B-7: при гиперинфляции или спец-механиках dollarization/hyperinflation — мягче.
    final expShare = (ia > Balance.hyperInflationThresholdPct ||
            c.specials.any((s) => s.id == 'hyperinflation' || s.id == 'dollarization'))
        ? Balance.expensesIndexShareHyper
        : Balance.expensesIndexShare;
    baseExpenses *= math.pow(1 + ia * expShare / 100, 1 / 12).toDouble();
    rentMonthly *= math.pow(1 + ia * Balance.rentIndexShare / 100, 1 / 12).toDouble();
    var revalHome = 0.0, revalRental = 0.0, revalCar = 0.0;
    if (ownsHome && homeValue > 0) {
      final before = homeValue;
      homeValue *= inflMonth;
      revalHome = homeValue - before;
    }
    if (rentalValue > 0) {
      final before = rentalValue;
      rentalValue *= math.pow(1 + ia * Balance.rentIndexShare / 100, 1 / 12).toDouble();
      revalRental = rentalValue - before;
    }
    if (carValue > 0) {
      final before = carValue;
      // Номинал растёт с инфляцией, реальная стоимость падает на амортизацию класса (8/10/15%/год).
      carValue *= inflMonth * carDepreciationMonthlyFactor;
      revalCar = carValue - before;
    }
    if (carBrokenMonths > 0) carBrokenMonths--;

    // FX / золото: в гиперинфляции золото индексируется сильнее (B-7).
    final fxMonth = math.pow((1 + ia / 100) / (1 + Balance.worldInflationAnchorPct / 100), 1 / 12).toDouble();
    fxIndex *= fxMonth;
    var revalGold = 0.0;
    if (gold > 0) {
      final before = gold;
      gold *= ia > Balance.hyperInflationThresholdPct ? fxMonth * fxMonth : fxMonth;
      revalGold = gold - before;
    }

    // Индексация дохода 0.7 × ia с лагом 2 месяца.
    if (month > Balance.incomeLagMonths && ia != 0) {
      grossIncome *= math.pow(1 + ia * Balance.incomeIndexShare / 100, 1 / 12).toDouble();
      _recalcNet();
    }

    // Годовой пересмотр зарплаты (раз в 12 получок).
    if (month > 1 && (month - 1) % 12 == 0) {
      final bump = math.max(0.0, skills[Skill.career]! / Balance.skillMax) * (Balance.careerAnnualGrowthPct / 100) * genderCareerFactor;
      if (bump > 0) {
        grossIncome *= 1 + bump;
        _recalcNet();
        final genderNote = gender == Gender.female && genderCareerFactor < 0.999
            ? ' · поправка на гендерный разрыв страны ×${genderCareerFactor.toStringAsFixed(2)}'
            : '';
        log.add(GameLogEntry(month, 'Годовой пересмотр зарплаты: +${(bump * 100).toStringAsFixed(1)}% (карьера$genderNote).', 'income'));
      }
    }

    // Бизнесы (v0.6): фактическая прибыль месяца (риск, этап запуска, буст).
    final bizExpectedBefore = businessMonthlyExpected;
    final bizActual = _rollBusinessMonth();
    lastBusinessIncome = bizActual;
    lastBusinessExpected = bizExpectedBefore;

    // 1. Начисления: проценты по вкладу и рыночная переоценка акций.
    final depInterest = depositMonthlyInterest;
    if (depInterest > 0) {
      deposit += depInterest;
      totalInterestEarned += depInterest;
    }
    _tickDepositPromo();
    var revalStocks = 0.0;
    if (stocks > 0) {
      final before = stocks;
      final mu = c.stockReturn / 100 / 12 * cycleStockReturnMult;
      final sigma = (c.stockVolatility / 100) / math.sqrt(12);
      stocks = math.max(0, stocks * (1 + mu + sigma * _randn()));
      revalStocks = stocks - before;
    }

    // Оклад и чистый пассив поступают на счёт (пассив — с фактической прибылью бизнесов).
    final pGross = depositMonthlyInterest + rentalMonthlyIncome + stockDividendMonthly + bizActual;
    final pTax = math.max(0.0, pGross) * passiveTaxRate;
    final pNet = pGross - pTax;
    final salary = monthlyIncome;
    final incomeReceived = salary + pNet;
    cash += incomeReceived;
    if (cash < 0) {
      // Убыток бизнеса не уводит наличные в минус: нехватка уходит в неоплаченные счета.
      unpaidBills += -cash;
      _missedThisMonth.add('bills');
      log.add(GameLogEntry(month, 'Убыток бизнеса ${fmtUsd(-cash)} ушёл в неоплаченные счета.', 'expense'));
      cash = 0;
    }

    // 2. Обязательные начисления месяца: расходы, страховые премии, подписки.
    final premiums = insurancePremiumMonthly;
    final subs = subscriptionMonthly;
    final expenses = monthlyExpenses;
    final charged = expenses + premiums + subs;
    lastSalary = salary;
    lastPassive = pNet;

    // 3. Платежи из наличных по приоритету. Конверты и вклады не трогаем автоматически.
    _missedThisMonth.clear();
    var debtPaid = 0.0;
    var interestCharged = 0.0;

    // 3.1. Текущие счета (включая прошлые неоплаченные). В «платежи по займам» не входят.
    unpaidBills += charged;
    final billsDue = unpaidBills;
    final billsPaid = _cashPay(billsDue);
    unpaidBills -= billsPaid;
    if (unpaidBills > 0.01) {
      _missedThisMonth.add('bills');
    } else {
      unpaidBills = 0;
    }

    // 3.2. МФО: 20%/мес, гасится на ближайшей получке.
    if (microLoan > 0.01) {
      final interest = microLoan * Balance.mfiAprPct / 100 / 12;
      microLoan += interest;
      interestCharged += interest;
      final paid = _cashPay(microLoan);
      microLoan -= paid;
      debtPaid += paid;
      if (microLoan > 0.01) {
        _missedThisMonth.add('micro');
      } else {
        microLoan = 0;
      }
    }

    // 3.3. Карта: минимальный платёж 5%, затем 32% годовых на остаток
    // (грейс — полное погашение до первой получки).
    if (cardDebt > 0.01) {
      final due = math.min(cardDebt, math.max(1.0, cardDebt * Balance.cardMinPaymentShare));
      final paid = _cashPay(due);
      cardDebt -= paid;
      debtPaid += paid;
      if (paid + 0.01 < due) _missedThisMonth.add('card');
      if (cardDebt > 0.01) {
        final interest = cardDebt * Balance.cardAprPct / 100 / 12;
        cardDebt += interest;
        interestCharged += interest;
      } else {
        cardDebt = 0;
      }
    }

    // 3.4. Проценты по потреб. долгу и ипотеке — каскадом, как в классике.
    var legacyInterest = 0.0;
    if (consumerDebt > 0.01 || mortgageDebt > 0.01) {
      legacyInterest = consumerDebt * c.lendingRate / 100 / 12 + mortgageDebt * effectiveMortgageRate / 100 / 12;
      if (legacyInterest > 0.01) {
        spend(legacyInterest, reason: 'проценты по кредитам');
        if (unpaidBills > 0.01) _missedThisMonth.add('bills');
      }
    }

    // 3.5. Кредит банка: аннуитетный платёж по графику (проценты + основной долг).
    if (bankLoan > 0.01) {
      final bankInterest = bankLoan * bankRate / 100 / 12;
      final due = math.min(bankPayment, bankLoan + bankInterest);
      final paid = _cashPay(due);
      debtPaid += paid;
      interestCharged += _applyBankPayment(paid, due);
      if (paid + 0.01 < due) _missedThisMonth.add('bank');
    }

    // 3.6. Ипотека: аннуитет — гашение тела долга (проценты уже списаны в 3.4, P1-5).
    _tickMortgage();
    final totalInterest = interestCharged + legacyInterest;

    // 4. Просрочки, рейтинг и стабильность.
    final missed = _missedThisMonth.isNotEmpty;
    if (missed) {
      overdueMonths++;
      arrearsMonthsTotal++;
      stableMonths = 0;
    } else {
      overdueMonths = 0;
      stableMonths++;
    }
    // Покрытые месяцы (P0-4): победа только при серии месяцев с реально покрытой целью.
    final coveredNow = survivalGoal
        ? (gold + 1e-6 >= monthlyExpenses * Balance.survivalPillowMonths && totalDebt < 1.0)
        : (passiveIncome >= freedomTarget && freedomTarget > 0);
    coveredMonths = (coveredNow && !missed) ? coveredMonths + 1 : 0;
    if (missed) {
      creditRating = (creditRating - Balance.ratingMissPenalty).clamp(0.0, Balance.ratingMax).toDouble();
    } else {
      final discBonus = (skills[Skill.discipline]! / Balance.ratingDisciplineDivisor).floorToDouble();
      final reserveOk = (envelopes[EnvelopeGoal.reserve] ?? 0.0) >= expenses;
      creditRating = (creditRating + Balance.ratingBaseBonus + discBonus + (reserveOk ? Balance.ratingReserveBonus : 0.0))
          .clamp(0.0, Balance.ratingMax)
          .toDouble();
    }

    // 5. Автоправила — только на свободный остаток и только без просрочек.
    lastAutoTransfers = 0;
    if (!missed) {
      if (autoReserve) {
        final v = math.min(math.max(0.0, cash), salary * Balance.autoReserveShare);
        if (v > 0.01) {
          cash -= v;
          envelopes[EnvelopeGoal.reserve] = (envelopes[EnvelopeGoal.reserve] ?? 0.0) + v;
          lastAutoTransfers += v;
        }
      }
      if (autoInvest) {
        final v = math.min(math.max(0.0, cash - expenses), salary * Balance.autoInvestShare);
        if (v > 0.01) {
          cash -= v;
          deposit += v;
          lastAutoTransfers += v;
        }
      }
    }

    // 5b. Возврат долга другом, восстановление оклада и временного роста расходов.
    _settleFriendLoan();
    _tickPayCut();
    _tickExpenseShock();
    _tickFlip();
    _closeMonthFlows();

    // 6. Статистика качества решений (как в классике).
    final netFlow = incomeReceived - expenses - premiums - subs - totalInterest;
    _evaluatedMonths++;
    _flowSum += netFlow;
    _incomeSum += salary;
    if (netFlow < 0) _negativeFlowMonths++;
    if (cash > Balance.idleCashPillows * expenses) _idleCashMonths++;
    peakDti = math.max(peakDti, dtiNow);

    // 7. Стресс, просрочки и выгорание.
    final res = skills[Skill.resilience]!;
    final drift = math.max(0.0, Balance.stressMonthlyBase - Balance.stressMonthlyPerResilience * res);
    stress = (stress + drift).clamp(0.0, Balance.stressMax).toDouble();
    if (missed) addStress(Balance.arrearsStress, reason: 'просрочка');
    if (burnoutMonths > 0) {
      burnoutMonths--;
      if (burnoutMonths == 0) {
        grossIncome /= (1 - Balance.burnoutIncomeDropPct / 100);
        _recalcNet();
        log.add(GameLogEntry(month, 'Восстановление после выгорания: доход снова полный (${fmtUsd(monthlyIncome)}/мес).', 'income'));
      }
    } else if (stress > Balance.burnoutThreshold) {
      grossIncome *= 1 - Balance.burnoutIncomeDropPct / 100;
      _recalcNet();
      burnoutMonths = Balance.burnoutMonths;
      stress = Balance.stressBurnoutRecovery;
      log.add(GameLogEntry(month, 'Выгорание: доход −${Balance.burnoutIncomeDropPct.round()}% на ${Balance.burnoutMonths} мес. Отпуск и устойчивость снижают стресс.', 'expense'));
    }

    // 8. Отчёт за месяц.
    lastReportMonth = month;
    lastIncome = incomeReceived;
    lastChargedCosts = charged;
    lastInterest = totalInterest;
    lastDebtPaid = debtPaid;
    lastUnpaid = unpaidBills + cardDebt + microLoan;

    final missedNote = missed ? ' ПРОСРОЧКА: ${_missedThisMonth.join(', ')}.' : '';
    log.add(GameLogEntry(
        month,
        'Получка (ход $boardTurns): доход ${fmtUsd(incomeReceived)} (оклад ${fmtUsd(salary)}, пассив ${fmtUsd(pNet)}), '
        'начислено ${fmtUsd(charged)} (расходы ${fmtUsd(expenses)}, страховки ${fmtUsd(premiums)}, подписки ${fmtUsd(subs)}), '
        'проценты ${fmtUsd(totalInterest)}, платежи по займам ${fmtUsd(debtPaid)}, автопереводы ${fmtUsd(lastAutoTransfers)}. '
        'Рейтинг ${creditRating.round()}/100, стресс ${stress.round()}/100.$missedNote',
        'income'));
    _recordMonthBridge(
      openWorth: openWorth,
      operating: incomeReceived - charged - totalInterest,
      revalStocks: revalStocks,
      revalGold: revalGold,
      revalHome: revalHome,
      revalRental: revalRental,
      revalCar: revalCar,
    );
    _checkEnd();
  }

  // ---------- Завершение ----------
  void _checkEnd() {
    if (finished) return;
    // Банкротство: 2 просрочки подряд (оба режима); в классике ещё и долг > 12 годовых доходов.
    if (overdueMonths >= Balance.bankruptcyOverdueMonths) {
      bankrupt = true;
      _finish(freedom: false, bankrupt: true, reason: 'bankrupt_overdue');
      return;
    }
    if (!expanded && consumerDebt + bankLoan > maxConsumerDebt) {
      bankrupt = true;
      _finish(freedom: false, bankrupt: true, reason: 'bankrupt');
      return;
    }
    if (month < 1) return;
    // Особая цель «выжить» (КНДР): подушка в валюте ≥ survivalPillowMonths расходов и нет долгов.
    if (survivalGoal) {
      final target = monthlyExpenses * Balance.survivalPillowMonths;
      if (target > 0 && gold + 1e-6 >= target && totalDebt < 1.0) {
        _finish(freedom: true, bankrupt: false, reason: 'survival');
      }
      return;
    }
    // Свобода (v1.0): единое правило для обоих режимов — пассивный доход покрывает
    // цель (расходы + платежи, P0-3) и coveredMonths подряд (P0-4; серия считается
    // только на закрытии месяца — «выиграть одним нажатием» нельзя).
    final covered = passiveIncome >= freedomTarget && freedomTarget > 0;
    if (covered && coveredMonths >= Balance.baseFreedomStableMonths) {
      _finish(freedom: true, bankrupt: false, reason: 'freedom');
    }
  }

  /// Завершить партию по решению игрока в любой месяц (reason = 'quit').
  /// Месячных ограничений больше нет (B-2): monthsTarget — только счётчик.
  void finishVoluntary() {
    if (finished) return;
    _finish(freedom: false, bankrupt: false, reason: 'quit');
  }

  void _finish({required bool freedom, required bool bankrupt, required String reason}) {
    if (finished) return;
    this.freedom = freedom;
    this.bankrupt = bankrupt;
    finishReason = reason;
    finished = true;
    // Досрочное закрытие активного флипа (P0-2): замороженные деньги возвращаются
    // на счёт со скидкой за срочность — иначе они просто исчезают из капитала.
    if (flipValue > 0.01) {
      final early = flipValue * (1 - Balance.dealsFlipEarlyExitPct / 100);
      cash += early;
      log.add(GameLogEntry(
          month,
          'Флип закрыт досрочно: ожидалось ${fmtUsd(flipValue)}, получено ${fmtUsd(early)} '
          '(скидка ${Balance.dealsFlipEarlyExitPct.round()}% за срочность).',
          'info'));
      flipValue = 0;
      flipMonths = 0;
      flipCost = 0;
    }
    if (freedom) {
      if (freedomMonth == 0) freedomMonth = month;
      log.add(GameLogEntry(
          month,
          reason == 'survival'
              ? '★ Цель «выжить»: подушка в валюте ${fmtUsd(gold)} ≥ ${Balance.survivalPillowMonths} мес. расходов (${fmtUsd(monthlyExpenses * Balance.survivalPillowMonths)}) и нет долгов — победа на $month-м месяце!'
              : expanded
                  ? '★ Пассивный доход ${fmtUsd(passiveIncome)} ≥ обязательных расходов и платежей ${fmtUsd(freedomTarget)} · покрыто $coveredMonths из ${Balance.baseFreedomStableMonths} мес. — финансовая свобода на $month-м месяце!'
                  : '★ Пассивный доход ${fmtUsd(passiveIncome)} ≥ расходов и платежей ${fmtUsd(freedomTarget)} · покрыто $coveredMonths из ${Balance.baseFreedomStableMonths} мес. — финансовая свобода на $month-м месяце!',
          'milestone'));
    } else if (bankrupt) {
      log.add(GameLogEntry(
          month,
          reason == 'bankrupt_overdue'
              ? '✕ Две просрочки подряд — банкротство.'
              : '✕ Долг (потреб. + банк) превысил ${Balance.bankruptcyDebtToIncome.round()} годовых доходов — банкротство.',
          'milestone'));
    } else if (reason == 'quit') {
      log.add(GameLogEntry(month, '■ Партия завершена по решению игрока: $month мес., капитал ${fmtUsd(netWorth)}.', 'milestone'));
    }
  }

  // ---------- Балл партии (0–100; веса в сумме 1.00) ----------
  double get skillsAvg => skills.values.reduce((a, b) => a + b) / Skill.values.length;

  /// Средняя норма сбережений за партию = Σ(доход+пассив−расходы−проценты) / Σ(доход).
  double get savingsRateAvg => _evaluatedMonths == 0 || _incomeSum <= 0 ? 0.0 : _flowSum / _incomeSum;
  double get negativeFlowShare => _evaluatedMonths == 0 ? 0.0 : _negativeFlowMonths / _evaluatedMonths;
  double get positiveFlowShare => 1 - negativeFlowShare;
  double get idleCashShare => _evaluatedMonths == 0 ? 0.0 : _idleCashMonths / _evaluatedMonths;

  /// Качество решений (0…1): 40% норма сбережений + 20% месяцы без минуса
  /// + 20% низкий пик DTI + 20% отсутствие простоя кэша (> 3 подушки).
  double get decisionQuality {
    if (_evaluatedMonths == 0) return 0.6;
    final sav = (savingsRateAvg / Balance.savingsRateTarget).clamp(0.0, 1.0).toDouble();
    final pos = positiveFlowShare.clamp(0.0, 1.0).toDouble();
    final dtiPart = 1 - peakDti.clamp(0.0, 1.0).toDouble();
    final idlePart = 1 - idleCashShare.clamp(0.0, 1.0).toDouble();
    return (sav * 0.4 + pos * 0.2 + dtiPart * 0.2 + idlePart * 0.2).clamp(0.0, 1.0).toDouble();
  }

  /// Компоненты балла (0…1); порядок совпадает с Balance.scoreWeights:
  /// свобода, капитал, подушка, навыки, время, качество решений.
  Map<String, double> get scoreComponents => {
        'freedom': freedomProgress,
        'capital': (netWorth / math.max(1.0, Balance.capitalScaleAnnualIncomes * monthlyIncome * 12)).clamp(0.0, 1.0).toDouble(),
        'cushion': (pillowMonths / Balance.cushionTargetMonths).clamp(0.0, 1.0).toDouble(),
        'skills': (skillsAvg / Balance.skillMax).clamp(0.0, 1.0).toDouble(),
        'time': (month / monthsTarget).clamp(0.0, 1.0).toDouble(),
        'decisions': decisionQuality,
      };

  /// Прогресс-балл для итогов (0–100). Сумма весов = 1.00.
  int get score {
    final comps = scoreComponents;
    final keys = ['freedom', 'capital', 'cushion', 'skills', 'time', 'decisions'];
    final weights = [
      Balance.scoreFreedom,
      Balance.scoreCapital,
      Balance.scoreCushion,
      Balance.scoreSkills,
      Balance.scoreTime,
      Balance.scoreDecisions,
    ];
    var s = 0.0;
    for (var i = 0; i < keys.length; i++) {
      s += (comps[keys[i]] ?? 0.0) * weights[i];
    }
    var pts = s * 100;
    if (bankrupt) pts = math.min(pts, Balance.bankruptCap.toDouble());
    if (freedom) pts = math.max(pts, Balance.freedomFloor.toDouble());
    return pts.round().clamp(0, 100);
  }

  // ---------- Случайные события ----------
  /// Доступные сейчас события колоды: страна + режим + условие available по состоянию.
  List<GameEvent> availableEvents() =>
      buildEventDeck(this).where((e) => e.available == null || e.available!(this)).toList();

  /// Вес категории событий для сложности страны (tier 1–4): balance.json → events.toneWeights.
  double _toneWeight(EventTone tone) {
    final i = (c.tier - 1).clamp(0, Balance.eventToneWeightPositive.length - 1);
    return switch (tone) {
      EventTone.positive => Balance.eventToneWeightPositive[i],
      EventTone.negative => Balance.eventToneWeightNegative[i],
      EventTone.choice => Balance.eventToneWeightChoice[i],
    };
  }

  bool _onEventCooldown(GameEvent e) {
    final c = e.cooldown >= 0 ? e.cooldown : Balance.eventCooldown;
    if (c <= 0 || _recentEvents.isEmpty) return false;
    final from = math.max(0, _recentEvents.length - c);
    return _recentEvents.sublist(from).contains(e.id);
  }

  /// Розыгрыш события: доступные карточки → кулдаун → запрет двух тяжёлых подряд →
  /// лимит серии негативных подряд → категория по весам сложности →
  /// взвешенный выбор внутри категории. Счётчики категорий — в [eventToneCounts].
  /// [deck] — заранее собранная колода для Монте-Карло (тот же алгоритм без
  /// повторной сборки карточек на каждом розыгрыше).
  GameEvent? drawEvent({List<GameEvent>? deck}) {
    final cards = deck ?? availableEvents();
    if (cards.isEmpty) return null;
    // Нейрособытия: иногда берём готовую сгенерированную карточку из пула.
    if (useAi && aiPool.isNotEmpty && rng.nextDouble() < aiChance) {
      final ai = aiPool.removeAt(0);
      _recordDrawnEvent(ai);
      return ai;
    }
    var pool = cards.where((e) => !_onEventCooldown(e)).toList();
    if (pool.isEmpty) {
      // Все карточки на кулдауне: берём те, что выпадали давнее всего (а не любые подряд).
      int lastIndex(GameEvent e) => _recentEvents.lastIndexOf(e.id);
      var oldest = 1 << 30;
      for (final e in cards) {
        final idx = lastIndex(e);
        if (idx < oldest) oldest = idx;
      }
      pool = cards.where((e) => lastIndex(e) == oldest).toList();
    }
    if (_heavyBlock > 0) {
      final light = pool.where((e) => !e.heavy).toList();
      if (light.isNotEmpty) pool = light;
    }
    // Лимит серии негативных событий: после N негативных подряд не выдаём негативное,
    // если в пуле есть альтернативы.
    if (Balance.eventNegativeRunLimit > 0 && pool.any((e) => e.tone != EventTone.negative)) {
      var negativeRun = 0;
      for (var i = _recentTones.length - 1; i >= 0 && _recentTones[i] == EventTone.negative; i--) {
        negativeRun++;
      }
      if (negativeRun >= Balance.eventNegativeRunLimit) {
        pool = pool.where((e) => e.tone != EventTone.negative).toList();
      }
    }

    // 1. Категория по весам сложности (среди непустых категорий).
    final byTone = <EventTone, List<GameEvent>>{};
    for (final e in pool) {
      byTone.putIfAbsent(e.tone, () => []).add(e);
    }
    final tones = byTone.keys.toList()..sort((a, b) => a.index.compareTo(b.index));
    var toneTotal = 0.0;
    for (final t in tones) {
      toneTotal += math.max(0.0, _toneWeight(t));
    }
    final EventTone tone;
    if (toneTotal <= 0) {
      tone = tones.first;
    } else {
      var r = rng.nextDouble() * toneTotal;
      var picked = tones.last;
      for (final t in tones) {
        r -= math.max(0.0, _toneWeight(t));
        if (r <= 0) {
          picked = t;
          break;
        }
      }
      tone = picked;
    }

    // 2. Взвешенный выбор внутри категории.
    final candidates = byTone[tone]!;
    var total = 0.0;
    for (final e in candidates) {
      total += math.max(0.0, e.weight);
    }
    var chosen = candidates.last;
    if (total > 0) {
      var r = rng.nextDouble() * total;
      for (final e in candidates) {
        r -= math.max(0.0, e.weight);
        if (r <= 0) {
          chosen = e;
          break;
        }
      }
    }

    // 3. История, счётчики и блокировка серий.
    _recordDrawnEvent(chosen);
    return chosen;
  }

  /// Общий учёт вытянутой карточки (колода и пул ИИ): история, тона, серии.
  void _recordDrawnEvent(GameEvent chosen) {
    _recentEvents.add(chosen.id);
    final keep = math.max(Balance.eventCooldown, 12);
    if (_recentEvents.length > keep) _recentEvents.removeAt(0);
    _recentTones.add(chosen.tone);
    if (_recentTones.length > 12) _recentTones.removeAt(0);
    eventToneCounts[chosen.tone] = (eventToneCounts[chosen.tone] ?? 0) + 1;
    if (chosen.heavy) {
      _heavyBlock = Balance.eventHeavyCooldown;
    } else if (_heavyBlock > 0) {
      _heavyBlock--;
    }
  }

  /// Debug-строка фактической частоты категорий событий: «+36% · −30% · выбор 34% (n=25)».
  String eventToneStatsText() {
    final total = eventToneCounts.values.fold<int>(0, (a, b) => a + b);
    if (total == 0) return 'событий пока не было';
    String pct(EventTone t) => '${((eventToneCounts[t] ?? 0) * 100 / total).round()}%';
    return 'категории событий: +${pct(EventTone.positive)} · −${pct(EventTone.negative)} · выбор ${pct(EventTone.choice)} (n=$total)';
  }

  GameEvent buildDoodadCard() {
    final cost = monthlyIncome * (0.06 + rng.nextDouble() * 0.06);
    final discipline = skills[Skill.discipline]!;
    final resist = discipline >= Balance.doodadResistThreshold;
    final canCash = cash + 1e-6 >= cost;
    return GameEvent(
      id: 'doodad',
      title: 'Импульсивная покупка',
      text: 'Хочется потратить ${fmtUsd(cost)} на то, без чего можно обойтись. Дисциплина ${discipline.toStringAsFixed(1)} из 10 — это испытание. '
          'Оплата только явная: наличными, если хватает, иначе — в рассрочку (+15%); активы автоматически не продаются.',
      choices: [
        if (canCash)
          EventChoice(
            'Купить сейчас наличными (${fmtUsd(cost)})',
            (g) {
              g.payFromCash(cost, reason: 'импульсивная покупка');
              g.skills[Skill.discipline] = math.max(0, g.skills[Skill.discipline]! - 0.2);
              g.addStress(2, reason: 'импульсивная покупка');
              g.badDecisions++;
            },
            hint: 'Только наличные · Дисциплина −0.2 · стресс +2',
            result: 'Импульсивная трата ${fmtUsd(cost)} наличными.',
          )
        else
          EventChoice(
            'Купить в рассрочку (+15%)',
            (g) {
              g.consumerDebt += cost * 1.15;
              g.skills[Skill.discipline] = math.max(0, g.skills[Skill.discipline]! - 0.2);
              g.addStress(3, reason: 'импульсивная покупка в долг');
              g.badDecisions++;
            },
            hint: 'Наличных не хватает · долг ${fmtUsd(cost * 1.15)} · Дисциплина −0.2 · стресс +3',
            result: 'Импульсивная покупка в рассрочку: долг +${fmtUsd(cost * 1.15)}.',
          ),
        EventChoice(
          resist
              ? 'Устоять (дисциплина ≥ ${Balance.doodadResistThreshold.toStringAsFixed(1)} — легко)'
              : 'Устоять',
          (g) {
            g.skills[Skill.discipline] = math.min(Balance.skillMax, g.skills[Skill.discipline]! + (resist ? 0.1 : 0.2));
            g.addStress(-1, reason: 'самоконтроль');
            g.goodDecisions++;
          },
          hint: 'Без трат · Дисциплина ${resist ? '+0.1' : '+0.2'} · стресс −1',
          result: 'Устоял перед импульсом.',
        ),
      ],
    );
  }

  /// Налог на прирост капитала при продаже по рыночной цене.
  double _gainTax(double gain) => gain <= 0 ? 0.0 : gain * capitalGainsTaxRate;

  GameEvent buildMarketCard() {
    final roll = rng.nextDouble();
    // Покупатель на арендную недвижимость (как «Market» в Cashflow), B-5:
    // оффер считается от РЫНОЧНОЙ цены портфеля, а не от вложенного, налог —
    // с прироста над рыночной ценой (скидка «дна» цикла не даёт безрискового арбитража).
    if (rentalValue > 0 && roll < 0.5) {
      final count = rentalCount > 0 ? rentalCount : 1;
      final market = count * homePrice;
      final mult = 0.95 + rng.nextDouble() * 0.25;
      final offer = market * mult;
      final tax = _gainTax(offer - market);
      return GameEvent(
        id: 'market_rental',
        title: 'Покупатель на вашу недвижимость',
        text: 'Инвестор готов выкупить всю вашу арендную недвижимость ($count объектов, рынок ≈ ${fmtUsd(market)}) за ≈ ${fmtUsd(offer)} '
            '(${(mult * 100).toStringAsFixed(0)}% рынка). Продаётся всё сразу, цена фиксируется в момент сделки. Налог на прирост над рынком ≈ ${fmtUsd(tax)}.',
        choices: [
          EventChoice(
            'Продать всю аренду (≈${fmtUsd(offer)})',
            (g) {
              final basis = g.rentalValue;
              if (basis <= 0) return;
              final c2 = g.rentalCount > 0 ? g.rentalCount : 1;
              final market2 = c2 * g.homePrice; // пересчёт от рынка в момент сделки (B-5)
              final sale = market2 * mult;
              final t = _gainTax(sale - market2);
              g.cash += sale - t;
              g.rentalValue = 0;
              g.rentalCount = 0;
              g.goodDecisions++;
              g.log.add(GameLogEntry(g.month, 'Продал всю арендную недвижимость за ${fmtUsd(sale)} (рынок ${fmtUsd(market2)}, вложено ${fmtUsd(basis)}, налог ${fmtUsd(t)}).', 'event'));
            },
            result: 'Вся арендная недвижимость продана покупателю.',
          ),
          EventChoice('Оставить себе', (g) {}, result: 'Отказался продавать.'),
        ],
      );
    }
    // Покупатель на бизнес (v0.6): предлагают выкупить одно конкретное предприятие.
    if (businesses.isNotEmpty && roll < 0.85) {
      final target = businesses[rng.nextInt(businesses.length)];
      final mult = 1.15 + rng.nextDouble() * 0.25;
      final offer = target.value * mult;
      final gain = offer - target.value;
      final tax = _gainTax(gain);
      return GameEvent(
        id: 'market_business',
        title: 'Покупатель на ваш бизнес',
        text: 'Крупная компания готова выкупить «${target.kind.ruName}» за ${fmtUsd(offer)} '
            '(на ${((mult - 1) * 100).round()}% выше вложенного ${fmtUsd(target.value)}). Налог на прирост ${fmtUsd(tax)}.',
        choices: [
          EventChoice(
            'Продать «${target.kind.ruName}» за ${fmtUsd(offer)}',
            (g) {
              final t = _gainTax(offer - target.value);
              g.cash += offer - t;
              g.businesses.remove(target);
              g.goodDecisions++;
              g.log.add(GameLogEntry(g.month,
                  'Бизнес «${target.kind.ruName}» продан за ${fmtUsd(offer)} (вложено ${fmtUsd(target.value)}, налог ${fmtUsd(t)}).', 'event'));
            },
            hint: 'Вложено ${fmtUsd(target.value)} · налог на прирост ${fmtUsd(tax)} · на счёт ${fmtUsd(offer - tax)}',
            result: 'Бизнес «${target.kind.ruName}» продан за ${fmtUsd(offer)} (налог ${fmtUsd(tax)}).',
          ),
          EventChoice('Оставить себе', (g) {}, result: 'Отказался продавать бизнес.'),
        ],
      );
    }
    // Покупатель на акции.
    if (stocks > 0 && roll < 0.45) {
      final gainPct = 0.06 + rng.nextDouble() * 0.12;
      final gain = stocks * gainPct;
      final offer = stocks + gain;
      final tax = _gainTax(gain);
      return GameEvent(
        id: 'market_stocks_buyer',
        title: 'Покупатель на ваши акции',
        text: 'Крупный фонд готов выкупить весь ваш портфель за ${fmtUsd(offer)} (+${(gainPct * 100).round()}% к текущей стоимости). Налог на прирост ${fmtUsd(tax)}.',
        choices: [
          EventChoice(
            'Продать всё за ${fmtUsd(offer)}',
            (g) {
              final t = _gainTax(g.stocks * gainPct);
              g.cash += offer - t;
              g.stocks = 0;
              g.goodDecisions++;
              g.log.add(GameLogEntry(g.month, 'Акции проданы за ${fmtUsd(offer)} (налог ${fmtUsd(t)}).', 'event'));
            },
            result: 'Акции проданы за ${fmtUsd(offer)} (налог ${fmtUsd(tax)}).',
          ),
          EventChoice('Оставить портфель', (g) {}, result: 'Отказался продавать акции.'),
        ],
      );
    }
    if (stocks > 0 && roll < 0.8) {
      final pct = (rng.nextDouble() * 0.16 + 0.04) * (rng.nextBool() ? -1 : 1);
      final before = stocks;
      return GameEvent(
        id: 'market_move',
        title: pct >= 0 ? 'Рынок акций вырос' : 'Рынок акций упал',
        text: 'Индекс изменился на ${(pct * 100).toStringAsFixed(1)}% за период.',
        choices: [
          EventChoice(
            'Держать позицию',
            (g) {
              g.stocks = math.max(0, g.stocks * (1 + pct));
              g.log.add(GameLogEntry(g.month, 'Акции: ${fmtUsd(before)} → ${fmtUsd(g.stocks)} (${(pct * 100).toStringAsFixed(1)}%).', 'event'));
            },
            result: 'Портфель: ${fmtUsd(before)} → ${fmtUsd(math.max(0, before * (1 + pct)))}.',
          ),
          EventChoice(
            'Зафиксировать 30%',
            (g) {
              final sell = g.stocks * 0.3;
              g.cash += sell * (1 + pct);
              g.stocks = (g.stocks - sell) * (1 + pct);
              g.log.add(GameLogEntry(g.month, 'Зафиксировал 30% акций (${fmtUsd(sell * (1 + pct))}).', 'event'));
            },
            result: '30% продано, остальное в рынке.',
          ),
        ],
      );
    }
    final bonus = 1.0 + (rng.nextDouble() < 0.5 ? 1.0 : -0.5);
    final newRate = (c.depositRate + depositBonus + bonus);
    return GameEvent(
      id: 'market_rate',
      title: 'Ставки на рынке',
      text: 'Банковские ставки немного изменились: вклад теперь даёт ${newRate.toStringAsFixed(1)}% годовых (было ${depositRateNow.toStringAsFixed(1)}%).',
      choices: [
        EventChoice(
          'Учесть в плане',
          (g) {
            g.depositBonus += bonus;
            if (g.depositBonus < -c.depositRate * 0.5) g.depositBonus = -c.depositRate * 0.5;
          },
          result: 'Ставка по вкладу изменилась.',
        ),
      ],
    );
  }

  GameEvent buildOpportunityCard() {
    final kind = rng.nextInt(businessAvailable ? 4 : 3);
    if (kind == 3 && businessAvailable) {
      final bizKind = BusinessKind.values[rng.nextInt(BusinessKind.values.length)];
      final full = businessPriceOf(bizKind);
      final price = full * 0.8;
      final range = businessMonthlyRange(bizKind, price);
      final expected = price * businessBaseRatePct(bizKind) / 100 * Balance.businessRampFactor[bizKind.index];
      return GameEvent(
        id: 'opp_business',
        title: 'Готовый бизнес со скидкой',
        text: 'Продавец уезжает: «${bizKind.ruName}» за ${fmtUsd(price)} вместо ${fmtUsd(full)}. '
            'Ожидаемая чистая прибыль ≈ ${fmtUsd(expected)}/мес (диапазон ${fmtUsd(range[0])}…${fmtUsd(range[1])}), риск ${bizKind.riskLabel}, '
            'навык «${bizKind.skill.ruName}». ${bizKind.hint}.',
        tone: EventTone.positive,
        concept: 'Покупка готового бизнеса со скидкой',
        choices: [
          EventChoice(
            'Купить бизнес (${fmtUsd(price)})',
            (g) {
              if (!g.buyBusinessAt(bizKind, price)) {
                g.log.add(GameLogEntry(g.month, 'Не хватило денег на бизнес.', 'info'));
              }
            },
            hint: 'Только наличные · ожидаемая прибыль ≈ ${fmtUsd(expected)}/мес (диапазон ${fmtUsd(range[0])}…${fmtUsd(range[1])}) · риск ${bizKind.riskLabel}',
            result: 'Куплен бизнес «${bizKind.ruName}» со скидкой.',
          ),
          EventChoice('Пропустить', (g) {}, result: 'Сделка пропущена.'),
        ],
      );
    }
    if (kind == 0) {
      final price = monthlyExpenses * 1.2;
      return GameEvent(
        id: 'opp_deposit',
        title: 'Выгодный вклад',
        text: 'Банк предлагает срочный вклад под ${(c.depositRate + 1.5).toStringAsFixed(1)}% — можно положить ${fmtUsd(price)}.',
        choices: [
          EventChoice(
            'Открыть вклад (${fmtUsd(price)})',
            (g) {
              final a = math.min(price, g.cash);
              g.cash -= a;
              g.deposit += a;
              g.depositBonus += 1.5;
              g.goodDecisions++;
            },
            result: 'Вклад пополнен, ставка +1,5 п.п.',
          ),
          EventChoice('Пропустить', (g) {}, result: 'Сделка пропущена.'),
        ],
      );
    }
    if (kind == 1 && c.realEstate) {
      final price = rentalPrice * 0.85;
      return GameEvent(
        id: 'opp_realty',
        title: 'Недвижимость со скидкой',
        text: 'Продавец торопится: арендная квартира за ${fmtUsd(price)} (на 15% дешевле рынка). Рента после вакансии ${Balance.rentalVacancyPct.round()}% — около ${fmtUsd(price * c.realEstateYield / 100 / 12 * (1 - Balance.rentalVacancyPct / 100))}/мес, ремонт ${Balance.rentalRepairPct.round()}%/год.',
        choices: [
          EventChoice(
            'Купить (${fmtUsd(price)})',
            (g) {
              if (g.cash + 1e-6 < price) {
                g.log.add(GameLogEntry(g.month, 'Не хватило денег на квартиру.', 'info'));
                return;
              }
              g.cash -= price;
              g.rentalValue += price;
              g.rentalCount++;
              g.goodDecisions++;
            },
            result: 'Куплена арендная квартира со скидкой.',
          ),
          EventChoice('Пропустить', (g) {}, result: 'Сделка пропущена.'),
        ],
      );
    }
    final price = monthlyExpenses * 0.6;
    return GameEvent(
      id: 'opp_stocks',
      title: 'Акции на распродаже',
      text: 'Рынок просел: можно купить индексный фонд на ${fmtUsd(price)} с ожидаемой доходностью ~${c.stockReturn.toStringAsFixed(1)}% годовых (номинал, волатильность ${c.stockVolatility.toStringAsFixed(0)}%).',
      choices: [
        EventChoice(
          'Купить (${fmtUsd(price)})',
          (g) {
            final a = math.min(price, g.cash);
            g.cash -= a;
            g.stocks += a;
          },
          result: 'Куплены акции на ${fmtUsd(price)}.',
        ),
        EventChoice('Пропустить', (g) {}, result: 'Сделка пропущена.'),
      ],
    );
  }
}

String fmtUsd(double v) {
  final neg = v < 0;
  final x = v.abs().round();
  final s = x.toString();
  final buf = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) buf.write(' ');
    buf.write(s[i]);
  }
  return '${neg ? '−' : ''}\$$buf';
}

String fmtPct(double v) => '${v.toStringAsFixed(1)}%';
