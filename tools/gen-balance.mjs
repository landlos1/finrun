// Генерирует app/lib/data/balance_data.dart и docs/balance.js из data/balance.json.
// Запуск: node tools/gen-balance.mjs [--check]
//   --check — ничего не пишет, сверяет сгенерированное с файлами и выходит с кодом 1
//   при расхождении (используется в тестах/CI: генерация не должна менять файлы).
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const check = process.argv.includes('--check');
const raw = JSON.parse(fs.readFileSync(path.join(root, 'data/balance.json'), 'utf8'));

// Плоский список констант: [dartName, type, value].
const map = [
  ['appVersion', 'String', raw.meta.version],
  ['monthsTarget', 'int', raw.time.monthsTarget],
  ['actionsPerMonth', 'int', raw.time.actionsPerMonth],
  ['openEnded', 'int', raw.time.openEnded],
  ['baseFreedomStableMonths', 'int', raw.time.freedomStableMonths],
  ['survivalPillowMonths', 'int', raw.time.survivalPillowMonths],
  ['freedomTargetShareByTier', 'List<double>', raw.time.freedomTargetShareByTier],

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
  ['doodadResistThreshold', 'double', raw.skills.doodadResistThreshold],
  ['scamThreshold', 'double', raw.skills.scamThreshold],
  ['scamHardThreshold', 'double', raw.skills.scamHardThreshold],
  // v0.7: формула проверки навыка 35% + 10 п.п. × (уровень − порог), 15…85%;
  // смягчение ущерба 5% за 1.0 навыка выше порога, максимум 25%.
  ['skillCheckBaseChance', 'double', raw.skills.checkBaseChance],
  ['skillCheckPerLevelPp', 'double', raw.skills.checkPerLevelPp],
  ['skillCheckMinChance', 'double', raw.skills.checkMinChance],
  ['skillCheckMaxChance', 'double', raw.skills.checkMaxChance],
  ['skillMitigationPerLevelPct', 'double', raw.skills.mitigationPerLevelPct],
  ['skillMitigationMaxPct', 'double', raw.skills.mitigationMaxPct],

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
  ['loanTermOptionsMonths', 'List<int>', raw.credit.loanTermOptionsMonths],
  ['loanDefaultTermMonths', 'int', raw.credit.loanDefaultTermMonths],

  ['incomeIndexShare', 'double', raw.inflation.incomeIndexShare],
  ['incomeLagMonths', 'int', raw.inflation.incomeLagMonths],
  ['expensesIndexShare', 'double', raw.inflation.expensesIndexShare],
  ['expensesIndexShareHyper', 'double', raw.inflation.expensesIndexShareHyper],
  ['hyperInflationThresholdPct', 'double', raw.inflation.hyperInflationThresholdPct],
  ['rentIndexShare', 'double', raw.inflation.rentIndexShare],
  ['worldInflationAnchorPct', 'double', raw.inflation.worldInflationAnchorPct],

  ['stockDividendPct', 'double', raw.assets.stockDividendPct],
  ['stockUnitPricePct', 'double', raw.assets.stockUnitPricePct],
  ['tradeStepShare', 'double', raw.assets.tradeStepShare],
  ['rentalVacancyPct', 'double', raw.assets.rentalVacancyPct],
  ['rentalRepairPct', 'double', raw.assets.rentalRepairPct],
  ['homeOwnershipCostPct', 'double', raw.assets.homeOwnershipCostPct],
  ['saleSpreadStocksPct', 'double', raw.assets.saleSpreadStocksPct],
  ['saleSpreadGoldPct', 'double', raw.assets.saleSpreadGoldPct],
  ['saleSpreadRentalPct', 'double', raw.assets.saleSpreadRentalPct],
  ['saleSpreadBusinessPct', 'double', raw.assets.saleSpreadBusinessPct],
  ['depositWithdrawPenaltyPct', 'double', raw.assets.depositWithdrawPenaltyPct],
  ['depositBonusCapPct', 'double', raw.assets.depositBonusCapPct],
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

  // Бизнесы (v0.6): каталог из 7 видов, порядок = BusinessKind.values.
  ['businessPriceMonths', 'List<double>', raw.business.priceMonths],
  ['businessBaseMonthlyPct', 'List<double>', raw.business.baseMonthlyPct],
  ['businessMonthlySigmaPct', 'List<double>', raw.business.monthlySigmaPct],
  ['businessMinMonthlyPct', 'List<double>', raw.business.minMonthlyPct],
  ['businessMaxMonthlyPct', 'List<double>', raw.business.maxMonthlyPct],
  ['businessSkillBonusPct', 'List<double>', raw.business.skillBonusPct],
  ['businessSkillIndex', 'List<int>', raw.business.skillIndex],
  ['businessRampMonths', 'List<int>', raw.business.rampMonths],
  ['businessRampFactor', 'List<double>', raw.business.rampFactor],

  // События: выбор, доступность, кулдауны и поведенческие константы (v0.5).
  ['eventCooldown', 'int', raw.events.cooldown],
  ['eventHeavyCooldown', 'int', raw.events.heavyCooldown],
  ['eventNegativeRunLimit', 'int', raw.events.negativeRunLimit],
  ['eventToneWeightPositive', 'List<double>', raw.events.toneWeights.map((t) => t.positive)],
  ['eventToneWeightNegative', 'List<double>', raw.events.toneWeights.map((t) => t.negative)],
  ['eventToneWeightChoice', 'List<double>', raw.events.toneWeights.map((t) => t.choice)],
  ['scamLossShare', 'double', raw.events.scamLossShare],
  ['friendLoanShare', 'double', raw.events.friendLoanShare],
  ['depositPromoBonusPct', 'double', raw.events.depositPromoBonusPct],
  ['depositPromoMonths', 'int', raw.events.depositPromoMonths],
  ['depositFeeShare', 'double', raw.events.depositFeeShare],
  ['payCutPct', 'double', raw.events.payCutPct],
  ['payCutMonths', 'int', raw.events.payCutMonths],
  ['payCutKeepCareer', 'double', raw.events.payCutKeepCareer],
  ['jobBonusBaseShare', 'double', raw.events.jobBonusBaseShare],
  ['jobBonusPerCareer', 'double', raw.events.jobBonusPerCareer],
  ['jobBonusMinCareer', 'double', raw.events.jobBonusMinCareer],
  ['pyramidInvestIncomeShare', 'double', raw.events.pyramidInvestIncomeShare],
  ['pyramidRecognizeLiteracy', 'double', raw.events.pyramidRecognizeLiteracy],
  ['stockDropMinPct', 'double', raw.events.stockDropMinPct],
  ['stockDropMaxPct', 'double', raw.events.stockDropMaxPct],
  // v0.7: явные веса карточек внутри категории (id → вес); покрытие всех карточек — в тестах.
  ['eventCardWeights', 'Map<String, double>', raw.events.cardWeights],

  // Автомобиль (v0.8): классы (эконом/универсал/дорогая), амортизация, содержание, такси/курьер.
  ['carPriceIncomeMult', 'double', raw.car.priceIncomeMult],
  ['carClassPriceMult', 'List<double>', raw.car.classPriceMult],
  ['carDepreciationAnnualPct', 'List<double>', raw.car.depreciationAnnualPct],
  ['carOwnershipCostPct', 'double', raw.car.ownershipCostPct],
  ['carAccidentIncomeShare', 'double', raw.car.accidentIncomeShare],
  ['carTaxiGrossIncomeShare', 'double', raw.car.taxiGrossIncomeShare],
  ['carTaxiCostsIncomeShare', 'double', raw.car.taxiCostsIncomeShare],
  ['carCourierGrossIncomeShare', 'double', raw.car.courierGrossIncomeShare],
  ['carCourierCostsIncomeShare', 'double', raw.car.courierCostsIncomeShare],
  ['carSidejobInitiativeThreshold', 'double', raw.car.sidejobInitiativeThreshold],
  ['carSidejobInitiativeBonusShare', 'double', raw.car.sidejobInitiativeBonusShare],

  // Экономический цикл (v1.0): фазы по cycle.phaseMonths месяцев и множители фаз.
  ['cycleEnabled', 'int', raw.cycle.enabled],
  ['cyclePhaseMonths', 'int', raw.cycle.phaseMonths],
  ['cycleGrowthStockMult', 'double', raw.cycle.growthStockMult],
  ['cycleGrowthBusinessMult', 'double', raw.cycle.growthBusinessMult],
  ['cyclePeakRentalMult', 'double', raw.cycle.peakRentalMult],
  ['cycleBustBusinessMult', 'double', raw.cycle.bustBusinessMult],
  ['cycleBustStockMult', 'double', raw.cycle.bustStockMult],
  ['cycleBottomBuyDiscountPct', 'double', raw.cycle.bottomBuyDiscountPct],

  // Сделки с плечом (v1.0): ипотека, венчур, франшиза, продажа бизнеса, флип, субаренда, сроки потребкредита.
  ['dealsMortgageLtvShare', 'double', raw.deals.mortgageLtvShare],
  ['dealsMortgageTermMonths', 'List<int>', raw.deals.mortgageTermMonths],
  ['dealsRefinanceFeeShare', 'double', raw.deals.refinanceFeeShare],
  ['dealsVentureStakeShare', 'double', raw.deals.ventureStakeShare],
  ['dealsVentureProfitMultiple', 'double', raw.deals.ventureProfitMultiple],
  ['dealsVentureCycleFactor', 'double', raw.deals.ventureCycleFactor],
  ['dealsFranchisePriceMult', 'double', raw.deals.franchisePriceMult],
  ['dealsBusinessSaleShare', 'double', raw.deals.businessSaleShare],
  ['dealsBusinessSaleMaxShare', 'double', raw.deals.businessSaleMaxShare],
  ['dealsFlipDiscountShare', 'double', raw.deals.flipDiscountShare],
  ['dealsFlipEarlyExitPct', 'double', raw.deals.flipEarlyExitPct],
  ['dealsFlipHoldMonths', 'int', raw.deals.flipHoldMonths],
  ['dealsFlipProfitPct', 'double', raw.deals.flipProfitPct],
  ['dealsFlipProfitSigma', 'double', raw.deals.flipProfitSigma],
  ['dealsFlipCooldownMonths', 'int', raw.deals.flipCooldownMonths],
  ['dealsFlipMaxCashShare', 'double', raw.deals.flipMaxCashShare],
  ['dealsSubletCapShare', 'double', raw.deals.subletCapShare],
  ['dealsConsumerLoanTermMonths', 'List<int>', raw.deals.consumerLoanTermMonths],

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

  // Карточки §4 (v0.9): параметры 18 карточек — пороги навыков, шансы, доли и сроки.
  ['cardRaiseCareerThreshold', 'double', raw.cards.raiseCareerThreshold],
  ['cardRaiseSalaryPct', 'double', raw.cards.raiseSalaryPct],
  ['cardRaiseFailBonusIncomeShare', 'double', raw.cards.raiseFailBonusIncomeShare],
  ['cardGrantSkillThreshold', 'double', raw.cards.grantSkillThreshold],
  ['cardGrantDiscountHighPct', 'double', raw.cards.grantDiscountHighPct],
  ['cardGrantDiscountLowPct', 'double', raw.cards.grantDiscountLowPct],
  ['cardDividendEventShare', 'double', raw.cards.dividendEventShare],
  ['cardDividendReinvestLiteracy', 'double', raw.cards.dividendReinvestLiteracy],
  ['cardDepositPromoFeeShare', 'double', raw.cards.depositPromoFeeShare],
  ['cardDepositPromoFeeWaiveLiteracy', 'double', raw.cards.depositPromoFeeWaiveLiteracy],
  ['cardDepositPromoCooldownMonths', 'int', raw.cards.depositPromoCooldownMonths],
  ['cardOrderSkillMin', 'double', raw.cards.orderSkillMin],
  ['cardOrderSkillHigh', 'double', raw.cards.orderSkillHigh],
  ['cardOrderIncomeShare', 'double', raw.cards.orderIncomeShare],
  ['cardOrderIncomeHighShare', 'double', raw.cards.orderIncomeHighShare],
  ['cardRepairDiscountPct', 'double', raw.cards.repairDiscountPct],
  ['cardSupplierDiscountSkillThreshold', 'double', raw.cards.supplierDiscountSkillThreshold],
  ['cardPhishingLiteracyMid', 'double', raw.cards.phishingLiteracyMid],
  ['cardPhishingLiteracyHigh', 'double', raw.cards.phishingLiteracyHigh],
  ['cardPhishingLossChanceLow', 'double', raw.cards.phishingLossChanceLow],
  ['cardPhishingLossChanceMid', 'double', raw.cards.phishingLossChanceMid],
  ['cardPhishingLossChanceHigh', 'double', raw.cards.phishingLossChanceHigh],
  ['cardMedicalBillBaseShare', 'double', raw.cards.medicalBillBaseShare],
  ['cardPayCutKeepMonths', 'int', raw.cards.payCutKeepMonths],
  ['cardPayCutSidejobNetwork', 'double', raw.cards.payCutSidejobNetwork],
  ['cardPayCutSidejobIncomeShare', 'double', raw.cards.payCutSidejobIncomeShare],
  ['cardStockDropCalmLiteracy', 'double', raw.cards.stockDropCalmLiteracy],
  ['cardInflationShockPct', 'double', raw.cards.inflationShockPct],
  ['cardInflationShockMonths', 'int', raw.cards.inflationShockMonths],
  ['cardInflationCutPct', 'double', raw.cards.inflationCutPct],
  ['cardInflationCutDiscipline', 'double', raw.cards.inflationCutDiscipline],
  ['cardBreakdownBillBaseShare', 'double', raw.cards.breakdownBillBaseShare],
  ['cardBreakdownBusinessDropPct', 'double', raw.cards.breakdownBusinessDropPct],
  ['cardBreakdownSkillThreshold', 'double', raw.cards.breakdownSkillThreshold],
  ['cardBreakdownDowntimeMonths', 'int', raw.cards.breakdownDowntimeMonths],
  ['cardSuspiciousBonusShare', 'double', raw.cards.suspiciousBonusShare],
  ['cardSuspiciousCheckThreshold', 'double', raw.cards.suspiciousCheckThreshold],
  ['cardFriendReturnBaseChance', 'double', raw.cards.friendReturnBaseChance],
  ['cardFriendReturnPerLevel', 'double', raw.cards.friendReturnPerLevel],
  ['cardFriendReturnNetworkThreshold', 'double', raw.cards.friendReturnNetworkThreshold],
  ['cardFriendReturnCap', 'double', raw.cards.friendReturnCap],
  ['cardFriendLoanMinDelayMonths', 'int', raw.cards.friendLoanMinDelayMonths],
  ['cardFriendLoanMaxDelayMonths', 'int', raw.cards.friendLoanMaxDelayMonths],
  ['cardBizInvestExpenseShare', 'double', raw.cards.bizInvestExpenseShare],
  ['cardBizInvestSuccessBase', 'double', raw.cards.bizInvestSuccessBase],
  ['cardBizInvestSuccessSkill', 'double', raw.cards.bizInvestSuccessSkill],
  ['cardBizInvestSkillThreshold', 'double', raw.cards.bizInvestSkillThreshold],
  ['cardBizInvestPaybackMult', 'double', raw.cards.bizInvestPaybackMult],
  ['cardAssetChoiceSellShare', 'double', raw.cards.assetChoiceSellShare],
  ['cardAssetChoiceScenarioPct', 'double', raw.cards.assetChoiceScenarioPct],
  ['cardAssetChoiceLiteracy', 'double', raw.cards.assetChoiceLiteracy],
  ['cardCreditOfferIncomeShare', 'double', raw.cards.creditOfferIncomeShare],
  ['cardCreditOfferLiteracy', 'double', raw.cards.creditOfferLiteracy],
  ['cardCreditOfferDisciplineRisk', 'double', raw.cards.creditOfferDisciplineRisk],
  ['cardCreditOfferStress', 'double', raw.cards.creditOfferStress],

  // Реестр единиц измерения (v0.7): все числовые листья balance.json описаны в units.map.
  ['unitMap', 'Map<String, String>', raw.units.map],
  ['unitLegend', 'Map<String, String>', raw.units.legend],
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
  else if (type.startsWith('List<')) flat[jsNames[name] ?? name] = value.map((x) => Number(x));
  else if (type === 'Map<String, double>') flat[jsNames[name] ?? name] = Object.fromEntries(Object.entries(value).map(([k, v]) => [k, Number(v)]));
  else flat[jsNames[name] ?? name] = { ...value };
}
flat.scoreWeights = raw.score.weights;

// ---------- Проверка целостности: ни одна константа не потеряна и не равна undefined ----------
for (const [name, type, value] of map) {
  const isList = type.startsWith('List<');
  const isMap = type.startsWith('Map<');
  let bad;
  if (isList) bad = !Array.isArray(value) || value.some((x) => typeof x !== 'number' || !Number.isFinite(x));
  else if (isMap) {
    const entries = value && typeof value === 'object' && !Array.isArray(value) ? Object.values(value) : [];
    bad = entries.length === 0;
    if (!bad) {
      if (type === 'Map<String, double>') bad = entries.some((x) => typeof x !== 'number' || !Number.isFinite(x));
      else bad = entries.some((x) => typeof x !== 'string' || x.length === 0);
    }
  } else if (type === 'String') bad = typeof value !== 'string' || value.length === 0;
  else bad = typeof value !== 'number' || !Number.isFinite(value);
  if (bad) {
    console.error('balance: некорректное или отсутствующее значение для константы ' + name + ' (' + type + ')');
    process.exit(1);
  }
}

// ---------- Реестр единиц измерения (v0.7): полнота покрытия всех числовых листьев ----------
const unitLegend = raw.units && raw.units.legend;
const unitMap = raw.units && raw.units.map;
const FLAT_MAP_PATHS = new Set(['events.cardWeights']);
const isNum = (x) => typeof x === 'number' && Number.isFinite(x);
const collectLeaves = (obj, prefix = '') => {
  const out = [];
  if (Array.isArray(obj)) {
    const flatNums = obj.length > 0 && obj.every(isNum);
    const flatMaps = obj.length > 0 && obj.every((x) => x && typeof x === 'object' && !Array.isArray(x) && Object.values(x).every(isNum));
    if (flatNums || flatMaps) out.push(prefix);
    else { console.error('balance: неожиданный список в units-проверке: ' + prefix); process.exit(1); }
  } else if (obj && typeof obj === 'object') {
    if (FLAT_MAP_PATHS.has(prefix)) {
      if (!Object.values(obj).every(isNum)) { console.error('balance: карта весов должна быть числовой: ' + prefix); process.exit(1); }
      out.push(prefix);
    } else {
      for (const [k, v] of Object.entries(obj)) out.push(...collectLeaves(v, prefix ? prefix + '.' + k : k));
    }
  } else if (isNum(obj)) out.push(prefix);
  return out;
};
if (!unitLegend || !unitMap || typeof unitLegend !== 'object' || typeof unitMap !== 'object') {
  console.error('balance: нет секции units (legend + map)');
  process.exit(1);
}
{
  const src = {};
  for (const [k, v] of Object.entries(raw)) if (k !== 'meta' && k !== 'units') src[k] = v;
  const leaves = new Set(collectLeaves(src));
  const mapped = new Set(Object.keys(unitMap));
  const missing = [...leaves].filter((x) => !mapped.has(x));
  const extra = [...mapped].filter((x) => !leaves.has(x));
  const badCodes = [...new Set(Object.values(unitMap))].filter((x) => !(x in unitLegend));
  if (missing.length || extra.length || badCodes.length) {
    console.error('balance: units.map не совпадает с константами — не описаны: [' + missing.join(', ') + '], лишние: [' + extra.join(', ') + '], неизвестные единицы: [' + badCodes.join(', ') + ']');
    process.exit(1);
  }
  flat.unitLegend = { ...unitLegend };
}
const names = new Set();
for (const [name] of map) {
  if (names.has(name)) {
    console.error('balance: дублируется константа ' + name);
    process.exit(1);
  }
  names.add(name);
}

// ---------- Dart ----------
const escDartStr = (s) => "'" + String(s).replace(/\\/g, '\\\\').replace(/'/g, "\\'").replace(/\$/g, '\\$') + "'";
const dartVal = (type, v) => {
  if (type === 'String') return escDartStr(v);
  if (type === 'int') return String(Math.round(v));
  if (type === 'double') return Number.isInteger(v) ? v.toFixed(1) : String(v);
  if (type === 'List<int>') return '[' + v.map((x) => Math.round(x)).join(', ') + ']';
  if (type.startsWith('List<')) return '[' + v.map((x) => (Number.isInteger(x) ? x.toFixed(1) : String(x))).join(', ') + ']';
  if (type === 'Map<String, double>') {
    return '{' + Object.keys(v).sort().map((k) => escDartStr(k) + ': ' + (Number.isInteger(v[k]) ? v[k].toFixed(1) : String(v[k]))).join(', ') + '}';
  }
  if (type === 'Map<String, String>') {
    return '{' + Object.keys(v).sort().map((k) => escDartStr(k) + ': ' + escDartStr(v[k])).join(', ') + '}';
  }
  throw new Error('unknown type ' + type);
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

// ---------- JS для схемы ----------
const js = `// GENERATED FILE — источник: data/balance.json (tools/gen-balance.mjs).\nwindow.FINRUN_BALANCE = ${JSON.stringify(flat, null, 2)};\n`;

const targets = [
  [path.join(root, 'app/lib/data/balance_data.dart'), dart],
  [path.join(root, 'docs/balance.js'), js],
];

if (check) {
  let ok = true;
  for (const [file, content] of targets) {
    const current = fs.existsSync(file) ? fs.readFileSync(file, 'utf8') : '';
    if (current !== content) {
      ok = false;
      console.error('balance: OUT OF SYNC — ' + path.relative(root, file));
    }
  }
  if (!ok) {
    console.error('Запусти: node tools/gen-balance.mjs');
    process.exit(1);
  }
  console.log('balance: OK — balance_data.dart и docs/balance.js соответствуют balance.json (' + map.length + ' констант)');
} else {
  for (const [file, content] of targets) fs.writeFileSync(file, content);
  console.log('balance: written balance_data.dart (' + dart.length + ' chars) and docs/balance.js, constants:', map.length);
}
