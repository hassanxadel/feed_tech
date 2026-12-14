// The market both demo seeds share (seed.mjs, demo-data.mjs): places, the 20-product catalogue with reference prices,
// a 30-day price trend, and repeatable randomness.
import { readFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

export const root = join(dirname(fileURLToPath(import.meta.url)), '..');

/** A sample paper (tool/samples, watermarked "test data") as the app stores a page: the JPEG and its size. */
export function samplePage(file) {
  const jpeg = readFileSync(join(root, 'tool/samples', file));
  // The size is in the first start-of-frame marker (FFC0..FFC2): height then width, after the precision byte.
  let i = 2;
  while (!(jpeg[i] === 0xff && jpeg[i + 1] >= 0xc0 && jpeg[i + 1] <= 0xc2)) i += 2 + jpeg.readUInt16BE(i + 2);
  return { bytes: jpeg, width: jpeg.readUInt16BE(i + 7), height: jpeg.readUInt16BE(i + 5), sizeBytes: jpeg.length };
}

// ── Places: read from the app's own list so there is one source ─────────────
const placesSrc = readFileSync(join(root, 'lib/core/constants/egypt_places.dart'), 'utf8');
export const places = {};
for (const m of placesSrc.matchAll(/'([^']+)':\s*\[([^\]]*)\]/g)) places[m[1]] = [...m[2].matchAll(/'([^']+)'/g)].map((x) => x[1]);
export const govOf = (city) => places[city] ? city : (Object.entries(places).find(([, c]) => c.includes(city))?.[0] ?? '');

// ── Deterministic randomness, dates ─────────────────────────────────────────
let seed = 20261130;
export const rand = () => { seed |= 0; seed = (seed + 0x6d2b79f5) | 0; let t = Math.imul(seed ^ (seed >>> 15), 1 | seed); t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t; return ((t ^ (t >>> 14)) >>> 0) / 4294967296; };
export const pick = (a) => a[Math.floor(rand() * a.length)];
export const now = new Date();
export const dayStart = (d) => new Date(now.getFullYear(), now.getMonth(), now.getDate() - d);
export const daysAhead = (d) => new Date(now.getFullYear(), now.getMonth(), now.getDate() + d);
export const hoursAgo = (h) => new Date(now.getTime() - h * 3600e3);
export const dayKey = (d) => `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`;
export const r50 = (x) => Math.round(x / 50) * 50;
export const DAY = 24 * 3600e3;

// ── Catalogue: the product is the grade; prices are mid-November 2026 references per origin/type ──
// packaging: how it is usually sold (صب أرضه = bulk, معبأ أرضه = bagged, معبأ واصل = delivered).
export const products = [
  ['yellow_corn', 'ذرة صفراء', 'corn', { 'أرجنتيني': 14100, 'برازيلي': 14100, 'أوكراني': 13600, 'أمريكي': 13900 }, 'bulk'],
  ['corn_flakes', 'كورن فليك', 'corn', { 'ذرة أرجنتيني': 15600 }, 'bulk'],
  ['soybeans', 'بذرة الصويا', 'soy', { 'أمريكي': 26500 }, 'bulk'],
  ['soybean_meal_44', 'كسب صويا 44%', 'meal', { 'محلي': 24200 }, 'bulk'],
  ['soybean_meal_46', 'كسب صويا 46%', 'meal', { 'محلي': 25200 }, 'bulk'],
  ['soybean_meal_47', 'كسب صويا 47%', 'meal', { 'مستورد': 25200 }, 'bulk'],
  ['full_fat_soy', 'صويا فول فات', 'soy', { 'بذرة مستوردة': 27800, 'بذرة محلية': 27300 }, 'bagged'],
  ['high_fat_soy_43', 'صويا هاي فات 43%', 'soy', { 'بذرة مستوردة': 26800, 'بذرة محلية': 26300 }, 'bagged'],
  ['wheat_115', 'قمح 11.5%', 'wheat', { 'أوكراني': 16200, 'روسي': 16300 }, 'bulk'],
  ['wheat_125', 'قمح 12.5%', 'wheat', { 'أوكراني': 16400, 'روسي': 16500 }, 'bulk'],
  ['sunflower_meal_36', 'كسب عباد 36%', 'meal', { 'مستورد': 20000 }, 'bagged'],
  ['ddgs', 'دي دي جي (DDGS)', 'meal', { 'أمريكي': 17500 }, 'bagged'],
  ['bran', 'ردة', 'bran', { 'محلي': 13000 }, 'delivered'],
  ['gluten', 'جلوتين', 'meal', { 'محلي': 42500, 'مستورد': 44000 }, 'bagged'],
  ['flour', 'دقيق', 'flour', { '24': 19700, '27': 20100 }, 'delivered'],
  ['soybean_oil', 'زيت صويا', 'oil', { 'خام': 76000, 'منزوع': 77000, 'مكرر': 82000 }, 'bulk'],
  ['glutofeed', 'جلوتوفيد', 'meal', { 'محلي': 15200 }, 'bagged'],
  ['olein_oil', 'زيت أولين', 'oil', { 'RBD': 70000 }, 'bulk'],
  ['corn_oil', 'زيت ذرة', 'oil', { 'مكرر': 90000 }, 'bulk'],
  ['sunflower_oil', 'زيت عباد', 'oil', { 'مكرر': 98000 }, 'bulk'],
].map(([id, name, icon, refs, packaging], i) => ({ id, name, icon, refs, packaging, order: i + 1, origins: Object.keys(refs) }));
export const P = Object.fromEntries(products.map((p) => [p.id, p]));

// Prices were ~2.5% higher a month ago and have eased since (the 14 Nov bulletin shows −200 on most).
export const trend = {};
for (const p of products) {
  const f = [];
  f[29] = 1.025 + (rand() - 0.5) * 0.01;
  for (let d = 28; d >= 0; d--) f[d] = f[d + 1] - 0.025 / 29 + (rand() - 0.5) * 0.006;
  trend[p.id] = f.map((x) => x / f[0]);
}
