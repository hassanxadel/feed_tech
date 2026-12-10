// The subscription plan lives in ONE place, the Firestore document config/subscription, which the app,
// the dashboard and this backend all read (staff edit it in the dashboard's settings):
//   planName, price (EGP, int), currency ('EGP'), months (int), features (list of short lines),
//   instapayUrl, instapayHandle, supportPhone (+20…), supportEmail, headerImage (URL of the WhatsApp header).

import { ApiError } from './util.mjs';

export async function loadPlan(d) {
  const p = (await d.db.doc('config/subscription').get()).data();
  if (!p?.price || !p?.months || !p?.instapayUrl) throw new ApiError(503, 'not-configured');
  // In the messages, customer service is the phone as Egyptians write it, or "reply here" without one.
  const support = p.supportPhone ? `0${String(p.supportPhone).replace(/^\+20/, '')}` : 'الرد على الرسالة دي';
  return { ...p, support };
}
