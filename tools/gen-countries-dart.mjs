// Генерирует lib/data/countries_data.dart из data/countries_game.json
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const src = JSON.parse(fs.readFileSync(path.join(root, 'data/countries_game.json'), 'utf8'));
const order = ['CHE', 'USA', 'JPN', 'CHN', 'RUS', 'TUR', 'IND', 'EGY', 'NGA', 'TKM', 'VEN', 'PRK'];
const q = (s) => "'" + String(s).replace(/\\/g, '\\\\').replace(/'/g, "\\'").replace(/\$/g, '\\$').replace(/\n/g, ' ') + "'";
const n = (x) => (Number.isInteger(x) ? x.toFixed(1) : String(x));

let out = `// GENERATED FILE — источник: data/countries_game.json (tools/gen-countries-dart.mjs).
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
`;

for (const iso of order) {
  const c = src.countries[iso];
  const st = c.start, m = c.macro, a = c.access;
  out += `  Country(
    iso: ${q(iso)}, name: ${q(c.name)}, tier: ${c.tier}, difficulty: ${c.difficulty},
    currency: ${q(c.currency)}, symbol: ${q(c.currencySymbol)}, priceLevel: ${c.priceLevel}, genderEquality: ${n(c.genderEqualityPct)},
    netIncome: ${n(st.netIncomeUsd)}, essentialExpenses: ${n(st.essentialExpensesUsd)}, startingCash: ${n(st.startingCashUsd)}, startingDebt: ${n(st.startingDebtUsd)},
    inflation: ${n(m.inflationPct)}, depositRate: ${n(m.depositRatePct)}, lendingRate: ${n(m.lendingRatePct)}, mortgageRate: ${n(m.mortgageRatePct)},
    stockReturn: ${n(m.stockReturnPct)}, stockVolatility: ${n(m.stockVolatilityPct)}, realEstateYield: ${n(m.realEstateYieldPct)},
    fxRisk: ${n(m.fxRiskPct)}, taxRate: ${n(m.taxRatePct)}, financeAccess: ${Math.round(a.finance)},
    stockMarket: ${!!a.stockMarket}, realEstate: ${!!a.realEstate}, blackMarket: ${!!a.blackMarket}, capitalControls: ${!!a.capitalControls},
    specials: [${c.specials.map((s) => `CountrySpecial(${q(s.id)}, ${q(s.name)}, ${q(s.text)})`).join(', ')}],
  ),
`;
}
out += '];\n\nconst List<String> kTierNames = [\'Лёгкий\', \'Средний\', \'Сложный\', \'Экстрим\'];\nconst List<String> kTierSubtitles = [\n  \'Высокий доход, сильные институты\',\n  \'Догоняющие экономики: возможности и волатильность\',\n  \'Низкий доход, слабая соцзащита, высокие риски\',\n  \'Изоляция, гиперинфляция, тотальный контроль\',\n];\n';
fs.writeFileSync(path.join(root, 'app/lib/data/countries_data.dart'), out);
console.log('written', out.length, 'chars');
