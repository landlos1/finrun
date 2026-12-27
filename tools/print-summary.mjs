import fs from 'node:fs';
const j = JSON.parse(fs.readFileSync('D:/dev/finrun/data/wb_latest.json', 'utf8'));
const L = j.latest;
const order = ['USA','JPN','CHE','RUS','CHN','TUR','IND','NGA','EGY','PRK','VEN','TKM'];
const names = {USA:'США',JPN:'Япония',CHE:'Швейцария',RUS:'Россия',CHN:'Китай',TUR:'Турция',IND:'Индия',NGA:'Нигерия',EGY:'Египет',PRK:'КНДР',VEN:'Венесуэла',TKM:'Туркменистан'};
const g = (iso, id, d = 1) => { const x = L[iso][id]; return x ? Number(x.value).toFixed(d) + '(' + x.year + ')' : '—'; };
for (const iso of order) {
  console.log('=== ' + names[iso] + ' (' + iso + ') ===');
  console.log(' GDP/чел ППС: ' + g(iso,'NY.GDP.PCAP.PP.CD',0) + ' | ном: ' + g(iso,'NY.GDP.PCAP.CD',0) + ' | рост: ' + g(iso,'NY.GDP.PCAP.KD.ZG',2) + ' | ВВП всего ППС: ' + g(iso,'NY.GDP.MKTP.PP.CD',0));
  console.log(' инфл: ' + g(iso,'FP.CPI.TOTL.ZG',1) + ' | безр: ' + g(iso,'SL.UEM.TOTL.ZS',1) + ' | Джини: ' + g(iso,'SI.POV.GINI',1) + ' | ОПЖ: ' + g(iso,'SP.DYN.LE00.IN',1));
  console.log(' интернет: ' + g(iso,'IT.NET.USER.ZS',1) + ' | счёт: ' + g(iso,'FX.OWN.TOTL.ZS',1) + ' | tert: ' + g(iso,'SE.TER.ENRR',1) + ' | здоровье $/чел: ' + g(iso,'SH.XPD.CHEX.PC.CD',0));
  console.log(' кредит %: ' + g(iso,'FR.INR.LEND',1) + ' | реальная %: ' + g(iso,'FR.INR.RINR',1) + ' | курс: ' + g(iso,'PA.NUS.FCRF',2));
  console.log(' PPP(ВВП): ' + g(iso,'PA.NUS.PPP',3) + ' | PPP(потреб): ' + g(iso,'PA.NUS.PRVT.PP',3));
  console.log(' город: ' + g(iso,'SP.URB.TOTL.IN.ZS',1) + ' | раб.сила: ' + g(iso,'SL.TLF.ACTI.ZS',1) + ' | 65+: ' + g(iso,'SP.POP.65UP.TO.ZS',1) + ' | население: ' + g(iso,'SP.POP.TOTL',0));
}
