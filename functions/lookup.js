// Read by more than one function, and kept for a while per instance.
const { getFirestore } = require('firebase-admin/firestore');

const cached = (ms, load) => {
  let value, at = 0;
  return async () => {
    if (Date.now() - at > ms) [value, at] = [await load(), Date.now()];
    return value;
  };
};

const products = cached(10 * 60e3, async () =>
  Object.fromEntries((await getFirestore().collection('materials').get()).docs.map((d) => [d.id, d.get('name') ?? d.id])));

/** Product names by id (materials). */
const productName = async (id) => (await products())[id] ?? 'منتج';

/** config/app.notifications: `functions` makes these functions write and send the notifications. Anything else leaves
 *  both to the phones and the Apps Script, so nobody gets one twice (docs/NOTIFICATIONS.md). */
const functionsNotify = cached(60e3, async () => (await getFirestore().doc('config/app').get()).get('notifications') === 'functions');

module.exports = { productName, functionsNotify };
