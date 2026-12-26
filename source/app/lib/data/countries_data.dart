// GENERATED FILE — источник: data/countries_game.json (tools/gen-countries-dart.mjs).
// Не редактировать вручную: правь countries_game.json и перегенерируй.

class CountrySpecial {
  final String id;
  final String name;
  final String text;
  const CountrySpecial(this.id, this.name, this.text);
}

class Country {
  final String iso;
  final String name;
  final int tier;
  final double difficulty;
  final String currency;
  final String symbol;
  final double genderEquality;
  final double priceLevel;
  final double netIncome;
  final double essentialExpenses;
  final double startingCash;
  final double startingDebt;
  final double inflation;
  final double depositRate;
  final double lendingRate;
  final double mortgageRate;
  final double stockReturn;
  final double stockVolatility;
  final double realEstateYield;
  final double fxRisk;
  final double taxRate;
  final int financeAccess;
  final bool stockMarket;
  final bool realEstate;
  final bool blackMarket;
  final bool capitalControls;
  final List<CountrySpecial> specials;

  const Country({
    required this.iso, required this.name, required this.tier, required this.difficulty,
    required this.currency, required this.symbol, required this.priceLevel, required this.genderEquality,
    required this.netIncome, required this.essentialExpenses, required this.startingCash, required this.startingDebt,
    required this.inflation, required this.depositRate, required this.lendingRate, required this.mortgageRate,
    required this.stockReturn, required this.stockVolatility, required this.realEstateYield,
    required this.fxRisk, required this.taxRate, required this.financeAccess,
    required this.stockMarket, required this.realEstate, required this.blackMarket, required this.capitalControls,
    required this.specials,
  });
}

const List<Country> kCountries = [
  Country(
    iso: 'CHE', name: 'Швейцария', tier: 1, difficulty: 1.9,
    currency: 'CHF', symbol: '₣', priceLevel: 1.28, genderEquality: 79.0,
    netIncome: 6200.0, essentialExpenses: 4400.0, startingCash: 4000.0, startingDebt: 0.0,
    inflation: 0.2, depositRate: 0.6, lendingRate: 5.5, mortgageRate: 2.0,
    stockReturn: 8.0, stockVolatility: 15.0, realEstateYield: 3.0,
    fxRisk: 5.0, taxRate: 14.0, financeAccess: 98,
    stockMarket: true, realEstate: true, blackMarket: false, capitalControls: false,
    specials: [CountrySpecial('mandatory_insurance', 'Обязательная медстраховка', 'Фиксированный платёж за страховку каждый месяц — жизнь дорогая, но риски минимальны.'), CountrySpecial('strong_franc', 'Сильный франк', 'Низкая инфляция и крепкая валюта: сбережения не тают, но и высоких процентов нет.')],
  ),
  Country(
    iso: 'USA', name: 'США', tier: 1, difficulty: 2.7,
    currency: 'USD', symbol: '\$', priceLevel: 1, genderEquality: 75.0,
    netIncome: 3900.0, essentialExpenses: 3150.0, startingCash: 1500.0, startingDebt: 0.0,
    inflation: 2.9, depositRate: 4.0, lendingRate: 12.0, mortgageRate: 6.5,
    stockReturn: 9.5, stockVolatility: 16.0, realEstateYield: 4.5,
    fxRisk: 2.0, taxRate: 22.0, financeAccess: 97,
    stockMarket: true, realEstate: true, blackMarket: false, capitalControls: false,
    specials: [CountrySpecial('med_student_debt', 'Медицина и студенческий долг', 'Лечение и образование дорогие: возможны счета на тысячи долларов. Хорошая кредитная история открывает дешёвый кредит, плохая — повышает ставки.'), CountrySpecial('401k', '401(k) и налоговые льготы', 'Часть дохода можно откладывать на пенсию с налоговой льготой — деньги работают вдолгую.')],
  ),
  Country(
    iso: 'JPN', name: 'Япония', tier: 1, difficulty: 2.8,
    currency: 'JPY', symbol: '¥', priceLevel: 0.69, genderEquality: 66.0,
    netIncome: 2300.0, essentialExpenses: 1850.0, startingCash: 2000.0, startingDebt: 0.0,
    inflation: 3.2, depositRate: 0.4, lendingRate: 3.0, mortgageRate: 1.8,
    stockReturn: 7.5, stockVolatility: 18.0, realEstateYield: 4.0,
    fxRisk: 15.0, taxRate: 20.0, financeAccess: 99,
    stockMarket: true, realEstate: true, blackMarket: false, capitalControls: false,
    specials: [CountrySpecial('lifetime_employment', 'Пожизненный найм', 'Доход стабильно растёт со стажем, но смена работы рискованна. Низкие ставки: деньги на вкладе почти не растут.'), CountrySpecial('karoshi', 'Переработки', 'Долгие часы на работе отнимают силы и здоровье — следи за балансом.')],
  ),
  Country(
    iso: 'CHN', name: 'Китай', tier: 2, difficulty: 3.7,
    currency: 'CNY', symbol: '¥', priceLevel: 0.48, genderEquality: 68.0,
    netIncome: 950.0, essentialExpenses: 650.0, startingCash: 1200.0, startingDebt: 0.0,
    inflation: 0.1, depositRate: 1.5, lendingRate: 4.5, mortgageRate: 3.3,
    stockReturn: 5.0, stockVolatility: 25.0, realEstateYield: 2.0,
    fxRisk: 8.0, taxRate: 10.0, financeAccess: 89,
    stockMarket: true, realEstate: true, blackMarket: false, capitalControls: true,
    specials: [CountrySpecial('hukou', 'Прописка (хукоу)', 'Доступ к школам, медицине и льготам зависит от прописки: мигранту из деревни сложнее закрепиться в городе.'), CountrySpecial('property_bubble', 'Пузырь недвижимости', 'Жильё долго росло, а теперь рынок остывает и может падать — актив не гарантирует богатство.'), CountrySpecial('capital_controls', 'Контроль капитала', 'Вывоз денег за границу ограничен: иностранные активы доступны с трудом.')],
  ),
  Country(
    iso: 'RUS', name: 'Россия', tier: 2, difficulty: 4.4,
    currency: 'RUB', symbol: '₽', priceLevel: 0.37, genderEquality: 72.0,
    netIncome: 1000.0, essentialExpenses: 800.0, startingCash: 800.0, startingDebt: 0.0,
    inflation: 8.7, depositRate: 15.0, lendingRate: 25.0, mortgageRate: 20.0,
    stockReturn: 12.0, stockVolatility: 30.0, realEstateYield: 5.5,
    fxRisk: 30.0, taxRate: 15.0, financeAccess: 79,
    stockMarket: true, realEstate: true, blackMarket: false, capitalControls: true,
    specials: [CountrySpecial('high_rate', 'Высокая ставка', 'Вклады дают высокий процент: деньги на депозите реально растут, но инфляция тоже высокая.'), CountrySpecial('fx_swings', 'Валютные качели', 'Рубль периодически девальвируется, а иностранные активы ограничены — думай о защите сбережений.'), CountrySpecial('family_mortgage', 'Льготная ипотека', 'Семьям с детьми доступны ипотечные программы с низкой ставкой.')],
  ),
  Country(
    iso: 'TUR', name: 'Турция', tier: 2, difficulty: 4.7,
    currency: 'TRY', symbol: '₺', priceLevel: 0.45, genderEquality: 64.0,
    netIncome: 900.0, essentialExpenses: 850.0, startingCash: 500.0, startingDebt: 0.0,
    inflation: 34.9, depositRate: 45.0, lendingRate: 45.0, mortgageRate: 40.0,
    stockReturn: 25.0, stockVolatility: 35.0, realEstateYield: 4.0,
    fxRisk: 55.0, taxRate: 20.0, financeAccess: 82,
    stockMarket: true, realEstate: true, blackMarket: false, capitalControls: false,
    specials: [CountrySpecial('inflation_race', 'Инфляционная гонка', 'Цены пересчитываются постоянно: наличные и вклады под 45% при инфляции 35%+ требуют считать реальную доходность.'), CountrySpecial('dollarization', 'Долларизация', 'Население держит сбережения в долларах, евро и золоте — валюта защищает от падения лиры.')],
  ),
  Country(
    iso: 'IND', name: 'Индия', tier: 3, difficulty: 4.8,
    currency: 'INR', symbol: '₹', priceLevel: 0.23, genderEquality: 64.0,
    netIncome: 420.0, essentialExpenses: 330.0, startingCash: 300.0, startingDebt: 0.0,
    inflation: 2.4, depositRate: 6.5, lendingRate: 11.0, mortgageRate: 8.5,
    stockReturn: 11.0, stockVolatility: 22.0, realEstateYield: 3.2,
    fxRisk: 18.0, taxRate: 10.0, financeAccess: 89,
    stockMarket: true, realEstate: true, blackMarket: false, capitalControls: false,
    specials: [CountrySpecial('family_network', 'Семья и IT', 'Семья может помочь деньгами, но и ждёт поддержки. Образование и IT — сильный социальный лифт.'), CountrySpecial('upi_scams', 'UPI и мошенники', 'Цифровые платежи бесплатны и повсюду, но телефонные мошенники — постоянный риск.')],
  ),
  Country(
    iso: 'EGY', name: 'Египет', tier: 3, difficulty: 5.6,
    currency: 'EGP', symbol: 'E£', priceLevel: 0.16, genderEquality: 62.0,
    netIncome: 300.0, essentialExpenses: 270.0, startingCash: 200.0, startingDebt: 0.0,
    inflation: 14.1, depositRate: 22.0, lendingRate: 25.0, mortgageRate: 25.0,
    stockReturn: 18.0, stockVolatility: 30.0, realEstateYield: 5.0,
    fxRisk: 45.0, taxRate: 15.0, financeAccess: 43,
    stockMarket: true, realEstate: true, blackMarket: false, capitalControls: false,
    specials: [CountrySpecial('subsidies_reforms', 'Субсидии и реформы', 'Хлеб и топливо субсидируются, но реформы периодически поднимают цены; девальвация фунта снижает реальные доходы.'), CountrySpecial('gold_dollar', 'Золото и доллар', 'Спасать сбережения помогают золото и валюта — но банковский доступ есть не у всех.')],
  ),
  Country(
    iso: 'NGA', name: 'Нигерия', tier: 3, difficulty: 6.9,
    currency: 'NGN', symbol: '₦', priceLevel: 0.21, genderEquality: 60.0,
    netIncome: 150.0, essentialExpenses: 130.0, startingCash: 100.0, startingDebt: 0.0,
    inflation: 23.0, depositRate: 16.0, lendingRate: 30.0, mortgageRate: 22.0,
    stockReturn: 20.0, stockVolatility: 35.0, realEstateYield: 6.0,
    fxRisk: 60.0, taxRate: 10.0, financeAccess: 63,
    stockMarket: true, realEstate: true, blackMarket: true, capitalControls: false,
    specials: [CountrySpecial('generator', 'Генератор', 'Электричество нестабильно: регулярные расходы на топливо и генератор.'), CountrySpecial('naira_devaluation', 'Девальвация найры', 'Найра резко дешевеет: сбережения в ней тают, крипто (P2P) и валюта — обход.')],
  ),
  Country(
    iso: 'TKM', name: 'Туркменистан', tier: 4, difficulty: 7.4,
    currency: 'TMT', symbol: 'm', priceLevel: 0.45, genderEquality: 63.0,
    netIncome: 230.0, essentialExpenses: 205.0, startingCash: 400.0, startingDebt: 0.0,
    inflation: 15.0, depositRate: 5.0, lendingRate: 15.0, mortgageRate: 10.0,
    stockReturn: 0.0, stockVolatility: 0.0, realEstateYield: 4.0,
    fxRisk: 60.0, taxRate: 10.0, financeAccess: 41,
    stockMarket: false, realEstate: true, blackMarket: true, capitalControls: true,
    specials: [CountrySpecial('dual_rate', 'Двойной курс', 'Официальный курс маната и чёрный рынок сильно расходятся: обменять деньги по официальному курсу почти нельзя.'), CountrySpecial('closed_economy', 'Закрытая экономика', 'Газовые субсидии и бесплатные коммунальные услуги сочетаются с дефицитом товаров, цензурой и отсутствием доступа к рынкам.')],
  ),
  Country(
    iso: 'VEN', name: 'Венесуэла', tier: 4, difficulty: 7.9,
    currency: 'VES', symbol: 'Bs', priceLevel: 0.4, genderEquality: 70.0,
    netIncome: 160.0, essentialExpenses: 148.0, startingCash: 60.0, startingDebt: 0.0,
    inflation: 252.0, depositRate: 15.0, lendingRate: 25.0, mortgageRate: 20.0,
    stockReturn: 0.0, stockVolatility: 0.0, realEstateYield: 5.0,
    fxRisk: 70.0, taxRate: 10.0, financeAccess: 87,
    stockMarket: false, realEstate: true, blackMarket: true, capitalControls: true,
    specials: [CountrySpecial('hyperinflation', 'Гиперинфляция', 'Боливары тают за недели: сбережения в местной валюте исчезают. Спасают доллары, крипта, золото.'), CountrySpecial('remittances', 'Ремитансы и миграция', 'Деньги из-за рубежа от родных и стратегия «уехать» — реальные финансовые инструменты выживания.')],
  ),
  Country(
    iso: 'PRK', name: 'Северная Корея', tier: 4, difficulty: 10,
    currency: 'KPW', symbol: '₩', priceLevel: 0.15, genderEquality: 64.0,
    netIncome: 35.0, essentialExpenses: 32.0, startingCash: 10.0, startingDebt: 0.0,
    inflation: 25.0, depositRate: 0.0, lendingRate: 0.0, mortgageRate: 0.0,
    stockReturn: 0.0, stockVolatility: 0.0, realEstateYield: 0.0,
    fxRisk: 30.0, taxRate: 0.0, financeAccess: 5,
    stockMarket: false, realEstate: false, blackMarket: true, capitalControls: true,
    specials: [CountrySpecial('system', 'Система', 'Доход фиксирован и низок, почти все активы запрещены; рычаги — чёрный рынок и связи. Риск конфискации и наказания.'), CountrySpecial('survival_goal', 'Цель — выжить', 'Здесь нет западной финансовой свободы: победа — накопить подушку в валюте, накормить и обеспечить семью, не потеряв всё.')],
  ),
];

const List<String> kTierNames = ['Лёгкий', 'Средний', 'Сложный', 'Экстрим'];
const List<String> kTierSubtitles = [
  'Высокий доход, сильные институты',
  'Догоняющие экономики: возможности и волатильность',
  'Низкий доход, слабая соцзащита, высокие риски',
  'Изоляция, гиперинфляция, тотальный контроль',
];
