// Генерирует app/lib/data/balance_data.dart и docs/balance.js из data/balance.json.
import fs from 'node:fs';

const raw = JSON.parse(fs.readFileSync('D:/dev/finrun/data/balance.json', 'utf8'));

// Плоский список констант: [dartName, type, value].
const map = [
  ['monthsTarget', 'int', raw.time.monthsTarget],
  ['actionsPerMonth', 'int', raw.time.actionsPerMonth],

  ['baseExpensesShare', 'double', raw.expenses.baseShare],
  ['rentShare', 'double', raw.expenses.rentShare],

  ['skillStart', 'double', raw.skills.startLevel],
  ['skillMax', 'double', raw.skills.maxLevel],
  ['startSkillPoints', 'int', raw.skills.startSkillPoints],
  ['startSkillStep', 'double', raw.skills.startSkillStep],
  ['studyPriceBase', 'double', raw.skills.studyPriceBase],
  ['studyPricePerLevel', 'double', raw.skills.studyPricePerLevel],
  ['studyPriceMax', 'double', raw.skills.studyPriceMax],
  ['careerStudySalaryBonusPct', 'double', raw.skills.careerStudySalaryBonusPct],
  ['careerAnnualGrowthPct', 'double', raw.skills.careerAnnualGrowthPct],
  ['negotiationBaseThreshold', 'double', raw.skills.negotiationBaseThreshold],
  ['genderNegotiationPenalty', 'double', raw.skills.genderNegotiationPenalty],
  ['businessYieldBasePct', 'double', raw.skills.businessYieldBasePct],
  ['businessYieldPerInitiativePct', 'double', raw.skills.businessYieldPerInitiativePct],
  ['doodadResistThreshold', 'double', raw.skills.doodadResistThreshold],
  ['scamThreshold', 'double', raw.skills.scamThreshold],
  ['scamHardThreshold', 'double', raw.skills.scamHardThreshold],

  ['femaleIncomeBase', 'double', raw.gender.femaleIncomeBase],
  ['femaleIncomeEqualityShare', 'double', raw.gender.femaleIncomeEqualityShare],
  ['femaleCareerBase', 'double', raw.gender.femaleCareerBase],
  ['femaleCareerEqualityShare', 'double', raw.gender.femaleCareerEqualityShare],

  ['maxDtiBase', 'double', raw.credit.maxDtiBase],
  ['maxDtiSkillShare', 'double', raw.credit.maxDtiSkillShare],
  ['dtiRiskFree', 'double', raw.credit.dtiRiskFree],
  ['rateRiskMultPerDti', 'double', raw.credit.rateRiskMultPerDti],
  ['skillRateDiscountMax', 'double', raw.credit.skillRateDiscountMax],
  ['rateFloorMult', 'double', raw.credit.rateFloorMult],
  ['rateCapMult', 'double', raw.credit.rateCapMult],
  ['highLoadThreshold', 'double', raw.credit.highLoadThreshold],
  ['maxPti', 'double', raw.credit.maxPti],
  ['mortgageDownPaymentShare', 'double', raw.credit.mortgageDownPaymentShare],
  ['bankruptcyDebtToIncome', 'double', raw.credit.bankruptcyDebtToIncome],
  ['bankruptcyOverdueMonths', 'int', raw.credit.bankruptcyOverdueMonths],
  ['loanAmountsMonths', 'List<int>', raw.credit.loanAmountsMonths],

  ['incomeIndexShare', 'double', raw.inflation.incomeIndexShare],
  ['incomeLagMonths', 'int', raw.inflation.incomeLagMonths],
  ['expensesIndexShare', 'double', raw.inflation.expensesIndexShare],
  ['rentIndexShare', 'double', raw.inflation.rentIndexShare],
  ['worldInflationAnchorPct', 'double', raw.inflation.worldInflationAnchorPct],

  ['stockDividendPct', 'double', raw.assets.stockDividendPct],
  ['businessPriceExpensesMult', 'double', raw.assets.businessPriceExpensesMult],
  ['businessOpexPct', 'double', raw.assets.businessOpexPct],
  ['businessDemandSigma', 'double', raw.assets.businessDemandSigma],
  ['businessRiskPremiumPct', 'double', raw.assets.businessRiskPremiumPct],
  ['rentalVacancyPct', 'double', raw.assets.rentalVacancyPct],
  ['rentalRepairPct', 'double', raw.assets.rentalRepairPct],
  ['homeOwnershipCostPct', 'double', raw.assets.homeOwnershipCostPct],
  ['saleSpreadStocksPct', 'double', raw.assets.saleSpreadStocksPct],
  ['saleSpreadGoldPct', 'double', raw.assets.saleSpreadGoldPct],
  ['saleSpreadRentalPct', 'double', raw.assets.saleSpreadRentalPct],
  ['saleSpreadBusinessPct', 'double', raw.assets.saleSpreadBusinessPct],
  ['depositWithdrawPenaltyPct', 'double', raw.assets.depositWithdrawPenaltyPct],
  ['charityShareIncome', 'double', raw.assets.charityShareIncome],
  ['charityCooldownMonths', 'int', raw.assets.charityCooldownMonths],
  ['charityCharisma', 'double', raw.assets.charityCharisma],
  ['charityTurns', 'int', raw.assets.charityTurns],
  ['negotiationCooldownMonths', 'int', raw.assets.negotiationCooldownMonths],

  ['stressStart', 'double', raw.stress.start],
  ['stressMax', 'double', raw.stress.max],
  ['burnoutThreshold', 'double', raw.stress.burnoutThreshold],
  ['burnoutMonths', 'int', raw.stress.burnoutMonths],
  ['burnoutIncomeDropPct', 'double', raw.stress.burnoutIncomeDropPct],
  ['stressMonthlyBase', 'double', raw.stress.monthlyBase],
  ['stressMonthlyPerResilience', 'double', raw.stress.monthlyPerResilience],
  ['stressResilienceEventReductionPerLevel', 'double', raw.stress.eventReductionPerResilience],
  ['stressResilienceEventReductionCap', 'double', raw.stress.eventReductionCap],
  ['stressBurnoutRecovery', 'double', raw.stress.burnoutRecoveryStress],

  ['taxBrackets', 'List<double>', raw.tax.brackets],
  ['taxStepPp', 'double', raw.tax.stepPp],
  ['taxCapPct', 'double', raw.tax.capPct],
  ['passiveTaxRateShare', 'double', raw.tax.passiveTaxRateShare],
  ['capitalGainsTaxRateShare', 'double', raw.tax.capitalGainsTaxRateShare],

  ['scoreFreedom', 'double', raw.score.weights.freedom],
  ['scoreCapital', 'double', raw.score.weights.capital],
  ['scoreCushion', 'double', raw.score.weights.cushion],
  ['scoreSkills', 'double', raw.score.weights.skills],
  ['scoreTime', 'double', raw.score.weights.time],
  ['scoreDecisions', 'double', raw.score.weights.decisions],
  ['scoreWeights', 'List<double>', [
    raw.score.weights.freedom,
    raw.score.weights.capital,
    raw.score.weights.cushion,
    raw.score.weights.skills,
    raw.score.weights.time,
    raw.score.weights.decisions,
  ]],
  ['capitalScaleAnnualIncomes', 'double', raw.score.capitalScaleAnnualIncomes],
  ['cushionTargetMonths', 'double', raw.score.cushionTargetMonths],
  ['savingsRateTarget', 'double', raw.score.savingsRateTarget],
  ['idleCashPillows', 'double', raw.score.idleCashPillows],
  ['bankruptCap', 'int', raw.score.bankruptCap],
  ['freedomFloor', 'int', raw.score.freedomFloor],

  // События: выбор, доступность, кулдауны и поведенческие константы (v0.4).
  ['eventCooldown', 'int', raw.events.cooldown],
  ['eventHeavyCooldown', 'int', raw.events.heavyCooldown],
  ['eventWeightPositive', 'double', raw.events.weightPositive],
  ['eventWeightNegative', 'double', raw.events.weightNegative],
  ['eventWeightChoice', 'double', raw.events.weightChoice],
  ['scamLossShare', 'double', raw.events.scamLossShare],
  ['friendLoanShare', 'double', raw.events.friendLoanShare],
  ['friendReturnNetwork', 'double', raw.events.friendReturnNetwork],
  ['carPriceIncomeMult', 'double', raw.events.carPriceIncomeMult],
  ['carOwnershipCostPct', 'double', raw.events.carOwnershipCostPct],
  ['carAccidentIncomeShare', 'double', raw.events.carAccidentIncomeShare],
  ['depositPromoBonusPct', 'double', raw.events.depositPromoBonusPct],
  ['depositPromoMonths', 'int', raw.events.depositPromoMonths],
  ['depositFeeShare', 'double', raw.events.depositFeeShare],
  ['payCutPct', 'double', raw.events.payCutPct],
  ['payCutMonths', 'int', raw.events.payCutMonths],
  ['stockDropMinPct', 'double', raw.events.stockDropMinPct],
  ['stockDropMaxPct', 'double', raw.events.stockDropMaxPct],

  // Механики v3: «Расширенные финансы» (режим с флагом expanded; классика по умолчанию).
  ['rulesetVersion', 'int', raw.expansion.rulesetVersion],
  ['ratingStart', 'double', raw.expansion.ratingStart],
  ['ratingMax', 'double', raw.expansion.ratingMax],
  ['ratingBaseBonus', 'double', raw.expansion.ratingBaseBonus],
  ['ratingDisciplineDivisor', 'double', raw.expansion.ratingDisciplineDivisor],
  ['ratingReserveBonus', 'double', raw.expansion.ratingReserveBonus],
  ['ratingMissPenalty', 'double', raw.expansion.ratingMissPenalty],
  ['rateRatingCenter', 'double', raw.expansion.rateRatingCenter],
  ['rateRatingDivisor', 'double', raw.expansion.rateRatingDivisor],
  ['cardLimitBaseShare', 'double', raw.expansion.cardLimitBaseShare],
  ['cardLimitRatingShare', 'double', raw.expansion.cardLimitRatingShare],
  ['cardAprPct', 'double', raw.expansion.cardAprPct],
  ['cardMinPaymentShare', 'double', raw.expansion.cardMinPaymentShare],
  ['mfiAprPct', 'double', raw.expansion.mfiAprPct],
  ['mfiMaxIncomeShare', 'double', raw.expansion.mfiMaxIncomeShare],
  ['insurancePremiumPct', 'double', raw.expansion.insurancePremiumPct],
  ['insuranceDeductibleShare', 'double', raw.expansion.insuranceDeductibleShare],
  ['insuranceLimitIncomeMult', 'double', raw.expansion.insuranceLimitIncomeMult],
  ['autoReserveShare', 'double', raw.expansion.autoReserveShare],
  ['autoInvestShare', 'double', raw.expansion.autoInvestShare],
  ['subscriptionPct', 'double', raw.expansion.subscriptionPct],
  ['restCostShare', 'double', raw.expansion.restCostShare],
  ['restStressRelief', 'double', raw.expansion.restStressRelief],
  ['arrearsStress', 'double', raw.expansion.arrearsStress],
  ['stashStepShare', 'double', raw.expansion.stashStepShare],
  ['cardDrawShare', 'double', raw.expansion.cardDrawShare],
  ['mfiDrawShare', 'double', raw.expansion.mfiDrawShare],
  ['freedomStableMonths', 'int', raw.expansion.freedomStableMonths],
];

// Плоский JS-объект для docs/balance.js (тот же camelCase).
const flat = {};
// В JS-версии имена без префикса score: удобно для HTML (data-b="freedom").
const jsNames = {
  scoreFreedom: 'freedom', scoreCapital: 'capital', scoreCushion: 'cushion',
  scoreSkills: 'skills', scoreTime: 'time', scoreDecisions: 'decisions',
};
for (const [name, type, value] of map) {
  if (type === 'int' || type === 'double') flat[jsNames[name] ?? name] = value;
  else if (type === 'List<int>') flat[jsNames[name] ?? name] = value.map((x) => Number(x));
  else flat[jsNames[name] ?? name] = value.map((x) => Number(x));
}
flat.scoreWeights = raw.score.weights;

// ---------- Dart ----------
const dartVal = (type, v) => {
  if (type === 'int') return String(Math.round(v));
  if (type === 'double') return Number.isInteger(v) ? v.toFixed(1) : String(v);
  if (type === 'List<int>') return '[' + v.map((x) => Math.round(x)).join(', ') + ']';
  return '[' + v.map((x) => (Number.isInteger(x) ? x.toFixed(1) : String(x))).join(', ') + ']';
};

let dart = `// GENERATED FILE — источник: data/balance.json (tools/gen-balance.mjs).
// Не редактировать вручную: правь data/balance.json и перегенерируй.

/// Все константы баланса «ФинБег» в одном месте.
class Balance {
  Balance._();
`;
for (const [name, type, value] of map) {
  dart += `  static const ${type} ${name} = ${dartVal(type, value)};\n`;
}
dart += '}\n';
fs.writeFileSync('D:/dev/finrun/app/lib/data/balance_data.dart', dart);

// ---------- JS для схемы ----------
const js = `// GENERATED FILE — источник: data/balance.json (tools/gen-balance.mjs).\nwindow.FINRUN_BALANCE = ${JSON.stringify(flat, null, 2)};\n`;
fs.writeFileSync('D:/dev/finrun/docs/balance.js', js);

console.log('balance: written balance_data.dart (' + dart.length + ' chars) and docs/balance.js, constants:', map.length);
