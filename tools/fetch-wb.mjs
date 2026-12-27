// Скачивает данные Всемирного банка (World Bank API) для стран проекта «ФинБег».
// Запуск: node D:\dev\finrun\tools\fetch-wb.mjs
import fs from 'node:fs';
import path from 'node:path';

const COUNTRIES = {
  USA: { ru: 'США', tier: 1 },
  JPN: { ru: 'Япония', tier: 1 },
  CHE: { ru: 'Швейцария', tier: 1 },
  RUS: { ru: 'Россия', tier: 2 },
  CHN: { ru: 'Китай', tier: 2 },
  TUR: { ru: 'Турция', tier: 2 },
  IND: { ru: 'Индия', tier: 3 },
  NGA: { ru: 'Нигерия', tier: 3 },
  EGY: { ru: 'Египет', tier: 3 },
  PRK: { ru: 'Северная Корея', tier: 4 },
  VEN: { ru: 'Венесуэла', tier: 4 },
  TKM: { ru: 'Туркменистан', tier: 4 },
};

const INDICATORS = {
  'NY.GDP.PCAP.PP.CD': 'ВВП на душу по ППС (междунар. $, текущий)',
  'NY.GDP.PCAP.CD': 'ВВП на душу (номинальный US$)',
  'NY.GDP.PCAP.KD.ZG': 'Рост ВВП на душу, % в год',
  'FP.CPI.TOTL.ZG': 'Инфляция ИПЦ, % в год',
  'SL.UEM.TOTL.ZS': 'Безработица, % от рабочей силы (МОТ)',
  'SI.POV.GINI': 'Индекс Джини (0–100)',
  'SP.DYN.LE00.IN': 'Ожидаемая продолжительность жизни, лет',
  'IT.NET.USER.ZS': 'Пользователи интернета, % населения',
  'FX.OWN.TOTL.ZS': 'Владельцы счёта в фин. организации, % 15+ (Findex)',
  'FR.INR.LEND': 'Ставка по кредитам, % годовых',
  'FR.INR.RINR': 'Реальная процентная ставка, % годовых',
  'PA.NUS.PPPC.RF': 'Коэффициент пересчёта по ППС (частное потребление, LCU за $)',
  'PA.NUS.FCRF': 'Официальный курс, LCU за US$ (среднегодовой)',
  'PA.NUS.PPP': 'Коэффициент ППС (ВВП), LCU за международный $',
  'PA.NUS.PRVT.PP': 'Коэффициент ППС (частное потребление), LCU за международный $',
  'SE.TER.ENRR': 'Охват третичным образованием, %',
  'SH.XPD.CHEX.PC.CD': 'Расходы на здравоохранение на душу, US$',
  'SP.POP.TOTL': 'Население, чел.',
  'SP.URB.TOTL.IN.ZS': 'Городское население, %',
  'SL.TLF.ACTI.ZS': 'Участие в рабочей силе, % 15+',
  'SP.POP.65UP.TO.ZS': 'Население 65+, %',
  'NY.GDP.MKTP.PP.CD': 'ВВП по ППС, всего (междунар. $)',
};

const OUT_DIR = path.resolve('D:/dev/finrun/data');
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const codes = Object.keys(COUNTRIES).join(';');

const raw = { fetchedAt: new Date().toISOString(), source: 'https://api.worldbank.org/v2', countries: COUNTRIES, indicators: INDICATORS, data: {} };
const latest = {};

for (const [id, title] of Object.entries(INDICATORS)) {
  const url = `https://api.worldbank.org/v2/country/${codes}/indicator/${id}?format=json&per_page=2000&date=2015:2026`;
  let rows = null;
  for (let attempt = 1; attempt <= 4 && !rows; attempt++) {
    try {
      const res = await fetch(url, { headers: { 'User-Agent': 'FinRunAnalytics/1.0' } });
      const j = await res.json();
      if (Array.isArray(j) && j[1]) rows = j[1];
    } catch (e) {
      await sleep(800 * attempt);
    }
  }
  if (!rows) { console.log('NO DATA', id); continue; }
  raw.data[id] = rows.map((r) => ({ iso3: r.countryiso3code, date: Number(r.date), value: r.value }));
  for (const iso of Object.keys(COUNTRIES)) {
    const vals = rows.filter((r) => r.countryiso3code === iso && r.value != null).sort((a, b) => Number(b.date) - Number(a.date));
    latest[iso] = latest[iso] || {};
    latest[iso][id] = vals.length ? { value: Number(vals[0].value), year: Number(vals[0].date) } : null;
  }
  console.log('OK', id, rows.filter((r) => r.value != null).length);
  await sleep(150);
}

fs.writeFileSync(path.join(OUT_DIR, 'wb_raw.json'), JSON.stringify(raw));
fs.writeFileSync(path.join(OUT_DIR, 'wb_latest.json'), JSON.stringify({ fetchedAt: raw.fetchedAt, latest }, null, 1));

// Краткая сводка
const f = (v, d = 1) => (v == null ? '—' : Number(v).toFixed(d));
console.log('\n=== Последние доступные значения (год) ===');
for (const iso of Object.keys(COUNTRIES)) {
  const L = latest[iso];
  const g = (id, d = 1) => { const x = L[id]; return x ? `${f(x.value, d)} (${x.year})` : '—'; };
  console.log(`\n${iso} ${COUNTRIES[iso].ru} [уровень ${COUNTRIES[iso].tier}]`);
  console.log('  ВВП/чел ППС:      ', g('NY.GDP.PCAP.PP.CD', 0));
  console.log('  ВВП/чел номин.:   ', g('NY.GDP.PCAP.CD', 0));
  console.log('  Рост ВВП/чел:     ', g('NY.GDP.PCAP.KD.ZG', 2));
  console.log('  Инфляция:         ', g('FP.CPI.TOTL.ZG', 1));
  console.log('  Безработица:      ', g('SL.UEM.TOTL.ZS', 1));
  console.log('  Джини:            ', g('SI.POV.GINI', 1));
  console.log('  ОПЖ:              ', g('SP.DYN.LE00.IN', 1));
  console.log('  Интернет:         ', g('IT.NET.USER.ZS', 1));
  console.log('  Счёт в банке:     ', g('FX.OWN.TOTL.ZS', 1));
  console.log('  Ставка по кредитам:', g('FR.INR.LEND', 1));
  console.log('  Реальная ставка:  ', g('FR.INR.RINR', 1));
  console.log('  ППС-фактор:       ', g('PA.NUS.PPPC.RF', 2));
  console.log('  Курс LCU/USD:     ', g('PA.NUS.FCRF', 2));
  console.log('  Tertiary enroll:  ', g('SE.TER.ENRR', 1));
  console.log('  Здравоохр./чел:   ', g('SH.XPD.CHEX.PC.CD', 0));
  console.log('  Городское насел.: ', g('SP.URB.TOTL.IN.ZS', 1));
  console.log('  Раб. сила:        ', g('SL.TLF.ACTI.ZS', 1));
  console.log('  65+:              ', g('SP.POP.65UP.TO.ZS', 1));
}
