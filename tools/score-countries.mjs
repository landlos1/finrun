// Расчёт композитного индекса сложности страны для «ФинБег».
// Вход: факты Всемирного банка (2025/2024) + экспертные оценки (CPI Transparency Int., пропуски — оценка).
// Выход: data/scores.json + таблица в консоль.
import fs from 'node:fs';

const clamp = (x, a = 0, b = 1) => Math.max(a, Math.min(b, x));

// fact: gdpPpp — ВВП на душу по ППС, $ (WB, 2025 или оценка);
// infl — инфляция, % (WB); account — доля владельцев счёта, % (Findex/WB);
// internet — % (WB); tertiary — охват третичным образованием, % (WB);
// gini — индекс Джини (WB); life — ОПЖ, лет (WB); healthPc — расходы на здравоохранение $/чел (WB);
// cpi — антикоррупционный индекс 0–100 (Transparency International, оценка);
// growth — рост ВВП на душу, % (WB); priceLevel — уровень цен к США (ППС/курс WB);
// riskAdjust — экспертная поправка на изоляцию/контроль/экспроприацию (от 0 до -0.25).
const C = {
  USA: { tier: 1, gdpPpp: 90027, infl: 2.9, account: 97.0, internet: 94.7, tertiary: 84.7, gini: 41.8, life: 78.9, healthPc: 13473, cpi: 65, growth: 1.63, priceLevel: 1.00, riskAdjust: 0, iso: 'USA' },
  JPN: { tier: 1, gdpPpp: 55422, infl: 3.2, account: 98.5, internet: 85.5, tertiary: 65.2, gini: 32.3, life: 84.0, healthPc: 3638, cpi: 71, growth: 1.69, priceLevel: 0.69, riskAdjust: 0, iso: 'JPN' },
  CHE: { tier: 1, gdpPpp: 102567, infl: 0.2, account: 98.4, internet: 97.3, tertiary: 73.5, gini: 33.5, life: 84.4, healthPc: 11784, cpi: 81, growth: 0.40, priceLevel: 1.28, riskAdjust: 0, iso: 'CHE' },
  CHN: { tier: 2, gdpPpp: 29333, infl: 0.1, account: 89.4, internet: 91.8, tertiary: 75.8, gini: 36.0, life: 78.0, healthPc: 763, cpi: 43, growth: 5.14, priceLevel: 0.48, riskAdjust: 0, iso: 'CHN' },
  RUS: { tier: 2, gdpPpp: 49568, infl: 8.7, account: 79.3, internet: 95.6, tertiary: 106.1, gini: 33.0, life: 73.4, healthPc: 1003, cpi: 22, growth: 1.11, priceLevel: 0.37, riskAdjust: 0, iso: 'RUS' },
  TUR: { tier: 2, gdpPpp: 45446, infl: 34.9, account: 81.6, internet: 89.8, tertiary: 112.7, gini: 43.7, life: 77.4, healthPc: 548, cpi: 34, growth: 3.30, priceLevel: 0.45, riskAdjust: 0, iso: 'TUR' },
  IND: { tier: 3, gdpPpp: 11825, infl: 2.4, account: 89.0, internet: 70.0, tertiary: 34.4, gini: 23.0, life: 72.2, healthPc: 85, cpi: 38, growth: 6.87, priceLevel: 0.23, riskAdjust: 0, iso: 'IND' },
  EGY: { tier: 3, gdpPpp: 20204, infl: 14.1, account: 43.1, internet: 74.6, tertiary: 41.8, gini: 28.5, life: 71.8, healthPc: 141, cpi: 30, growth: 2.78, priceLevel: 0.16, riskAdjust: 0, iso: 'EGY' },
  NGA: { tier: 3, gdpPpp: 9532, infl: 23.0, account: 63.3, internet: 41.2, tertiary: 11.3, gini: 33.9, life: 54.6, healthPc: 67, cpi: 26, growth: 1.89, priceLevel: 0.21, riskAdjust: 0, iso: 'NGA' },
  TKM: { tier: 4, gdpPpp: 15000, infl: 15.0, account: 40.6, internet: 18.0, tertiary: 20.8, gini: 40.0, life: 70.2, healthPc: 581, cpi: 17, growth: 4.57, priceLevel: 0.45, riskAdjust: -0.12, iso: 'TKM', note: 'ВВП/чел ППС — экспертная оценка (WB завышает); инфляция, gini — оценки; поправка за закрытую экономику' },
  VEN: { tier: 4, gdpPpp: 7500, infl: 252.0, account: 87.3, internet: 76.7, tertiary: 45.0, gini: 45.0, life: 72.7, healthPc: 186, cpi: 10, growth: 1.17, priceLevel: 0.40, riskAdjust: -0.10, iso: 'VEN', note: 'ВВП/чел ППС, tert, gini — оценки; поправка за экспроприацию/санкции/эмиграцию' },
  PRK: { tier: 4, gdpPpp: 1800, infl: 25.0, account: 5.0, internet: 0.0, tertiary: 26.7, gini: 30.0, life: 73.7, healthPc: 50, cpi: 8, growth: 0.5, priceLevel: 0.15, riskAdjust: -0.22, iso: 'PRK', note: 'большинство показателей — экспертные оценки; поправка за изоляцию и мобилизационную экономику' },
};

const NAMES = { USA: 'США', JPN: 'Япония', CHE: 'Швейцария', CHN: 'Китай', RUS: 'Россия', TUR: 'Турция', IND: 'Индия', EGY: 'Египет', NGA: 'Нигерия', TKM: 'Туркменистан', VEN: 'Венесуэла', PRK: 'Северная Корея' };

const W = { income: 0.30, stability: 0.14, access: 0.15, human: 0.12, institutions: 0.20, equality: 0.05, growth: 0.04 };
const lmin = Math.log(1800), lmax = Math.log(105000);
const out = { generatedAt: new Date().toISOString(), formula: 'ease = 0.30*income + 0.14*stability + 0.15*access + 0.12*human + 0.20*institutions + 0.05*equality + 0.04*growth + riskAdjust (negative); difficulty = 1 + 9*(1 - clamp(ease))', weights: W, countries: {} };

const rows = [];
for (const [iso, c] of Object.entries(C)) {
  const income = clamp((Math.log(c.gdpPpp) - lmin) / (lmax - lmin));
  const stability = clamp(1 / (1 + Math.max(0, c.infl) / 12)); // 0% → 1; 12% → 0.5; 100% → 0.107; 252% → 0.045
  const access = clamp(0.5 * (c.account / 100) + 0.25 * (c.internet / 100) + 0.25 * clamp(c.tertiary / 100));
  const lifeN = clamp((c.life - 55) / 30);
  const healthN = clamp((Math.log(c.healthPc) - Math.log(50)) / (Math.log(14000) - Math.log(50)));
  const human = 0.6 * lifeN + 0.4 * healthN;
  const institutions = clamp(c.cpi / 100);
  const equality = clamp(1 - (c.gini - 25) / 35);
  const growth = clamp((c.growth + 1) / 8); // -1% → 0; 7% → 1
  const rawEase = W.income * income + W.stability * stability + W.access * access + W.human * human + W.institutions * institutions + W.equality * equality + W.growth * growth;
  const ease = clamp(rawEase + (c.riskAdjust || 0));
  const difficulty = Math.round((1 + 9 * (1 - ease)) * 10) / 10;
  out.countries[iso] = { name: NAMES[iso], tier: c.tier, difficulty, components: { income: +income.toFixed(3), stability: +stability.toFixed(3), access: +access.toFixed(3), human: +human.toFixed(3), institutions: +institutions.toFixed(3), equality: +equality.toFixed(3), growth: +growth.toFixed(3), rawEase: +rawEase.toFixed(3), riskAdjust: c.riskAdjust || 0, ease: +ease.toFixed(3) }, facts: c };
  rows.push({ iso, name: NAMES[iso], tier: c.tier, difficulty, income: income.toFixed(2), stability: stability.toFixed(2), access: access.toFixed(2), human: human.toFixed(2), inst: institutions.toFixed(2), equal: equality.toFixed(2), growth: growth.toFixed(2), ease: ease.toFixed(3) });
}
fs.writeFileSync('D:/dev/finrun/data/scores.json', JSON.stringify(out, null, 1));
console.log('ISO  Страна            Ур. Сложн. | income stab access human inst equal growth | ease');
for (const r of rows) {
  console.log(`${r.iso}  ${r.name.padEnd(15)} ${r.tier}   ${String(r.difficulty).padStart(4)}   |  ${r.income}  ${r.stability}  ${r.access}  ${r.human}  ${r.inst}  ${r.equal}  ${r.growth}  | ${r.ease}`);
}
