// node --test (from functions/): the server-side search rules agree with the app's.
const test = require('node:test');
const assert = require('node:assert/strict');
const { normalizeArabic, searchTokens, matchesSearch, dayLabel, fmt } = require('../text');
const { savedSearchFits } = require('../search');

test('Arabic folding matches lib/core/utils/arabic.dart', () => {
  assert.equal(normalizeArabic('الإسماعيلية'), normalizeArabic('الاسماعيليه'));
  assert.equal(normalizeArabic('ذُرَةٌ'), 'ذره');
  assert.equal(normalizeArabic('كسب صويا ٤٦٪'), 'كسب صويا 46');
  assert.deepEqual(searchTokens('الذره  صفراء'), ['ذره', 'صفراء']);
  assert.ok(matchesSearch('ذرة صفراء أرجنتيني المنوفية', searchTokens('منوفيه الذرة')));
  assert.ok(!matchesSearch('ذرة صفراء', searchTokens('برازيلي')));
});

test('numbers and days as the app writes them', () => {
  assert.equal(fmt(24900), '24,900');
  const now = new Date('2026-12-03T10:00:00Z');
  assert.equal(dayLabel(new Date('2026-12-03T20:00:00Z'), now), 'اليوم');
  assert.equal(dayLabel(new Date('2026-12-04T08:00:00Z'), now), 'غداً');
  assert.equal(dayLabel(new Date('2026-12-10T08:00:00Z'), now), 'الخميس 10 ديسمبر');
});

test('a saved search fits a new ad only when every filter agrees', () => {
  const ad = { materialId: 'yellow_corn', company: 'المتحدة', origin: 'أرجنتيني', area: 'السادات', gov: 'المنوفية',
    packaging: 'bulk', price: 24500, qty: 200, minOrder: 10, specs: '' };
  const ctx = { productName: 'ذرة صفراء', sellerVerified: false };
  const fits = (s, a = ad, c = ctx) => savedSearchFits(s, a, c);
  assert.ok(fits({ product: 'yellow_corn', words: [] }));
  assert.ok(fits({ product: '', words: searchTokens('ذره ارجنتيني') }));
  assert.ok(!fits({ product: 'soy_46', words: [] }));
  assert.ok(fits({ product: '', gov: 'المنوفية', maxPrice: 25000, minQty: 100 }));
  assert.ok(!fits({ product: '', maxPrice: 24000 }));
  assert.ok(!fits({ product: '', minPrice: 1 }, { ...ad, price: null })); // a hidden price fails a range
  assert.ok(fits({ product: '', origin: null, packaging: null })); // null = any
  assert.ok(!fits({ product: '', packaging: 'bagged' }));
  assert.ok(!fits({ product: '', area: 'بنها', gov: 'المنوفية' }));
  assert.ok(!fits({ product: '', verifiedOnly: true }));
  assert.ok(fits({ product: '', verifiedOnly: true }, ad, { ...ctx, sellerVerified: true }));
  assert.ok(!fits({ product: '', maxQty: 5 }));
});
