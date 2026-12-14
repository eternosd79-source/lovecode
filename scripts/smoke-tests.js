/* eslint-disable no-console */
function parsePlanPrice(planLabel) {
  if (typeof planLabel !== 'string') return 0;
  const match = planLabel.match(/\$([0-9]+(?:[.,][0-9]+)?)/);
  if (!match) return 0;
  return Number.parseFloat(match[1].replace(',', '.')) || 0;
}

function getPlanTier(planLabel) {
  const plan = (planLabel || '').toLowerCase();
  const price = parsePlanPrice(planLabel);
  if (price === 0 || /gratis|demo/.test(plan)) return 'free';
  if (price === 1.5 || /básico|basico/.test(plan)) return 'basic';
  if (price === 3 || /personalizado|fotograf/.test(plan)) return 'personalized';
  if (price === 5 || (/premium/.test(plan) && !/ultra/.test(plan))) return 'premium';
  if (price === 14.99 || price === 4.5 || /ultra/.test(plan)) return 'ultra';
  return 'unknown';
}

function assertEqual(actual, expected, label) {
  if (actual !== expected) {
    throw new Error(`${label} -> esperado: ${expected}, actual: ${actual}`);
  }
}

function run() {
  assertEqual(parsePlanPrice('Básico ($1.50)'), 1.5, 'price basic');
  assertEqual(parsePlanPrice('Premium ($5.00)'), 5, 'price premium');
  assertEqual(parsePlanPrice('Ultra ($14.99)'), 14.99, 'price ultra source code');
  assertEqual(parsePlanPrice('Ultra antiguo ($4,50)'), 4.5, 'price legacy ultra comma decimal');
  assertEqual(parsePlanPrice('Demo Gratis ($0)'), 0, 'price free');
  assertEqual(getPlanTier('Básico ($1.50)'), 'basic', 'tier basic');
  assertEqual(getPlanTier('Membresía Hub ($2.50)'), 'unknown', 'retired Hub plan');
  assertEqual(getPlanTier('Personalizado ($3)'), 'personalized', 'tier personalized');
  assertEqual(getPlanTier('Premium ($5.00)'), 'premium', 'tier premium');
  assertEqual(getPlanTier('Ultra — Código Fuente ($14.99)'), 'ultra', 'tier ultra source code');
  assertEqual(getPlanTier('Ultra antiguo ($4.50)'), 'ultra', 'tier legacy ultra');
  assertEqual(getPlanTier('Demo Gratis ($0)'), 'free', 'tier free');
  console.log('OK: smoke tests passed');
}

run();
