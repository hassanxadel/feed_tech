// Sends a phone push for every in-app notification. Needs the Blaze plan:
//   cd functions && npm install && cd .. && firebase deploy --only functions --project <project-id>
const { onDocumentCreated } = require('firebase-functions/v2/firestore');
const { initializeApp } = require('firebase-admin/app');
const { getFirestore, FieldValue } = require('firebase-admin/firestore');
const { getMessaging } = require('firebase-admin/messaging');

initializeApp();

exports.pushNotification = onDocumentCreated('notifications/{id}', async (event) => {
  const n = event.data?.data();
  if (!n) return;
  // Tokens are private to the user (users/{uid}/private/push), never on the public profile.
  const ref = getFirestore().doc(`users/${n.to}/private/push`);
  const tokens = (await ref.get()).get('tokens') || [];
  if (tokens.length === 0) return;
  const res = await getMessaging().sendEachForMulticast({
    tokens,
    notification: { title: 'فيد تك', body: n.text },
    // Opens the right screen when tapped (see lib/presentation/screens/notifications).
    data: { kind: String(n.kind || ''), target: String(n.target || '') },
    android: { priority: 'high', notification: { sound: 'default' } },
    apns: { payload: { aps: { sound: 'default' } } },
    webpush: { fcmOptions: { link: '/' }, notification: { icon: '/icons/Icon-192.png', dir: 'rtl', lang: 'ar' } },
  });
  // Forget tokens of phones and browsers that uninstalled the app or blocked notifications.
  const dead = tokens.filter((_, i) => !res.responses[i].success &&
    ['messaging/registration-token-not-registered', 'messaging/invalid-registration-token']
      .includes(res.responses[i].error?.code));
  if (dead.length) await ref.update({ tokens: FieldValue.arrayRemove(...dead) });
});
