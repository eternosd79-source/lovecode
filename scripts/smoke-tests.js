/* eslint-disable no-console */
const fs = require('node:fs');
const path = require('node:path');
const ROOT = path.resolve(__dirname, '..');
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
  if (price === 4.5 || /ultra/.test(plan)) return 'ultra';
  return 'unknown';
}

function assertEqual(actual, expected, label) {
  if (actual !== expected) {
    throw new Error(`${label} -> esperado: ${expected}, actual: ${actual}`);
  }
}

function readProjectFile(relativePath) {
  const absolutePath = path.join(ROOT, relativePath);
  if (!fs.existsSync(absolutePath)) {
    throw new Error(`Missing project file: ${relativePath}`);
  }
  return fs.readFileSync(absolutePath, 'utf8');
}

function assertIncludes(source, expected, label) {
  if (!source.includes(expected)) {
    throw new Error(`${label} -> falta contenido esperado: ${expected}`);
  }
}

function testQrAcquisitionStage() {
  const landing = readProjectFile('regalo-gratis.html');
  const poster = readProjectFile('cartel-qr-restaurante.html');
  const home = readProjectFile('index.html');
  const initializer = readProjectFile('js/main-fixed.js');

  assertIncludes(landing, 'Ver regalos gratuitos', 'QR landing CTA');
  assertIncludes(landing, 'utm_campaign', 'QR landing campaign propagation');
  assertIncludes(landing, 'categoria', 'QR landing free category route');
  assertIncludes(poster, 'utm_source=restaurante', 'printed QR campaign source');
  assertIncludes(poster, 'new QRCode', 'printed QR generator');
  assertIncludes(initializer, "pageParams.get('categoria')", 'catalog deep-link parser');
  assertIncludes(initializer, 'button.dataset.cat', 'catalog filter data-cat compatibility');
  assertIncludes(home, 'regalo-gratis.html', 'homepage promotional entry point');

  if (home.includes('PROPUESTA B2B: REGALOS DIGITALES EN RESTAURANTES')) {
    throw new Error('Homepage still presents restaurants as B2B customers.');
  }

  console.log('OK: QR acquisition landing, print poster and free catalog deep link passed');
}

function testCatalogIntegrity() {
  const catalog = readProjectFile('js/catalog.js');
  const home = readProjectFile('index.html');
  const initializer = readProjectFile('js/main-fixed.js');
  const coverGirl = readProjectFile('cover_girl/index.html');
  const perdonOsito = readProjectFile('perdon_osito/index.html');
  const legacyCustomizer = readProjectFile('personalizar.html');
  const previewScript = readProjectFile('js/preview.js');

  const listStart = catalog.indexOf('const catalogData = [');
  const listEnd = catalog.indexOf('\n];', listStart);
  if (listStart < 0 || listEnd < 0) throw new Error('Catalog data array not found.');

  const listBody = catalog.slice(listStart, listEnd);
  const productBlocks = listBody.split('\n    {').slice(1).map(entry => {
    let end = entry.indexOf('\n    },');
    if (end < 0) end = entry.indexOf('\n    }');
    return entry.slice(0, end < 0 ? entry.length : end);
  });
  const readStringField = (block, field) => {
    const marker = field + ': "';
    const startAt = block.indexOf(marker);
    if (startAt < 0) return '';
    const valueStart = startAt + marker.length;
    const valueEnd = block.indexOf('"', valueStart);
    return valueEnd < 0 ? '' : block.slice(valueStart, valueEnd);
  };
  const products = productBlocks.map(block => ({
    id: readStringField(block, 'id'),
    path: readStringField(block, 'path'),
    reconciliation: block.includes('badge: "Reconciliación"')
      || block.includes('categories: ["Reconciliación"]')
  })).filter(product => product.id);

  assertEqual(products.length, 32, 'published catalog product count');

  products.forEach(product => {
    if (!product.path || !fs.existsSync(path.join(ROOT, product.path))) {
      throw new Error(`Catalog product path is missing: ${product.id} -> ${product.path}`);
    }
  });

  assertEqual(products.filter(product => product.reconciliation).length, 1, 'reconciliation filter has a real product');
  assertEqual(products.filter(product => product.id === 'perdon_osito').length, 1, 'apology experience is listed');
  assertEqual(products.filter(product => product.id === 'cover_girl').length, 1, 'Cover Girl experience is listed');

  assertIncludes(home, 'id="catalogResultCount"', 'live catalog result count');
  assertIncludes(home, 'aria-pressed="false"', 'accessible filter state');
  assertIncludes(initializer, 'normalizeCategory', 'accent-insensitive catalog deep links');
  assertIncludes(catalog, 'categories.some', 'secondary catalog categories');
  assertIncludes(coverGirl, 'id="magazine-title"', 'Cover Girl editable title target');
  assertIncludes(coverGirl, 'id="sub-highlight"', 'Cover Girl editable subtitle target');
  assertIncludes(readProjectFile('cover_girl/app.js'), "photo.src = imageUrl.href", 'Cover Girl uses the delivered private photo');
  assertIncludes(perdonOsito, 'id="msgText"', 'reconciliation experience editable message');
  assertIncludes(catalog, 'class="btn-comprar" data-id=', 'catalog purchase uses a button action');
  assertIncludes(previewScript, 'openCheckoutWizard(template.name)', 'catalog purchase opens secure checkout');
  assertIncludes(legacyCustomizer, "window.location.replace(target.href)", 'legacy customizer redirects to secure checkout');
  if (legacyCustomizer.includes(".from('orders').insert(")) {
    throw new Error('Legacy customizer must not insert orders directly from the browser.');
  }

  console.log('OK: 32 catalog routes, reconciliation filter and editable experience fields passed');
}

function run() {
  assertEqual(parsePlanPrice('Básico ($1.50)'), 1.5, 'price basic');
  assertEqual(parsePlanPrice('Ultra ($4,50)'), 4.5, 'price comma decimal');
  assertEqual(parsePlanPrice('Demo Gratis ($0)'), 0, 'price free');
  assertEqual(getPlanTier('Básico ($1.50)'), 'basic', 'tier basic');
  assertEqual(getPlanTier('Membresía Hub ($2.50)'), 'unknown', 'retired Hub plan');
  assertEqual(getPlanTier('Personalizado ($3)'), 'personalized', 'tier personalized');
  assertEqual(getPlanTier('Ultra Premium ($4.50)'), 'ultra', 'tier ultra');
  assertEqual(getPlanTier('Demo Gratis ($0)'), 'free', 'tier free');
  testQrAcquisitionStage();
  testCatalogIntegrity();
  console.log('OK: smoke tests passed');
}

run();
