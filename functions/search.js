// Saved searches: a new ad that fits one tells its owner. The filters mirror adMatches() in
// lib/features/market/domain/ad_search.dart (keep the two in step). The delivery day is never saved.
const { matchesSearch } = require('./text');

/** The words a buyer can search an ad by (adSearchText in ad_search.dart). */
const adSearchText = (ad, productName) =>
  [productName, ad.company, ad.origin ?? '', ad.area, ad.gov, ad.specs ?? ''].join(' ');

/** Whether a saved search [s] (users/{uid}/searches/{id}) fits a new [ad]. */
function savedSearchFits(s, ad, { productName, sellerVerified }) {
  const p = ad.price ?? null;
  const has = (k) => s[k] !== undefined && s[k] !== null;
  return (!s.product || s.product === ad.materialId)
    && (!has('origin') || s.origin === ad.origin)
    && (!has('packaging') || s.packaging === ad.packaging)
    && (has('area') ? s.area === ad.area : (!has('gov') || s.gov === ad.gov))
    && (!s.visiblePriceOnly || p !== null)
    && (!has('minPrice') || (p !== null && p >= s.minPrice))
    && (!has('maxPrice') || (p !== null && p <= s.maxPrice))
    && (!has('minQty') || ad.qty >= s.minQty)
    && (!has('maxQty') || (ad.minOrder ?? 1) <= s.maxQty)
    && (!s.verifiedOnly || sellerVerified)
    && matchesSearch(adSearchText(ad, productName), s.words ?? []);
}

module.exports = { savedSearchFits, adSearchText };
