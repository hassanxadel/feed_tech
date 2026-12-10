// Creating an account, resetting a password and the welcome message. Only this server creates phone
// accounts: it gives them the phoneVerified claim, without which the security rules refuse every profile write.

import { FieldValue } from 'firebase-admin/firestore';
import { useToken } from './otp.mjs';
import { loadPlan } from './plan.mjs';
import { ApiError, log, loginName, masked, passwordProblem, phoneOfLogin, westernDigits } from './util.mjs';

/** Claims stay as they were (staff have a role), plus phoneVerified. */
async function markVerified(d, user) {
  await d.auth.setCustomUserClaims(user.uid, { ...(user.customClaims ?? {}), phoneVerified: true });
}

/** POST /account/create {otpToken, password} → {customToken}: the account, pending until staff activate it. */
export async function createAccount(d, { otpToken, password }) {
  const pass = westernDigits(password ?? '');
  const weak = passwordProblem(pass);
  if (weak) throw new ApiError(400, weak);
  const e164 = await useToken(d, otpToken, 'signup');
  let user;
  try {
    user = await d.auth.createUser({ email: loginName(e164), password: pass });
  } catch (e) {
    if (e.code === 'auth/email-already-exists') throw new ApiError(409, 'already-registered');
    throw e;
  }
  await markVerified(d, user);
  await d.db.doc(`accounts/${user.uid}`).set({
    accountStatus: 'pending',
    createdAt: FieldValue.serverTimestamp(),
    statusUpdatedAt: FieldValue.serverTimestamp(),
  });
  log('info', 'account.created', { uid: user.uid, phone: masked(e164) });
  return { customToken: await d.auth.createCustomToken(user.uid) };
}

/** POST /account/reset-password {otpToken, newPassword}: a new password; every signed-in phone is signed out. */
export async function resetPassword(d, { otpToken, newPassword }) {
  const pass = westernDigits(newPassword ?? '');
  const weak = passwordProblem(pass);
  if (weak) throw new ApiError(400, weak);
  const e164 = await useToken(d, otpToken, 'reset');
  let user;
  try {
    user = await d.auth.getUserByEmail(loginName(e164));
  } catch (e) {
    if (e.code === 'auth/user-not-found') throw new ApiError(404, 'no-account');
    throw e;
  }
  await d.auth.updateUser(user.uid, { password: pass });
  await markVerified(d, user);
  await d.auth.revokeRefreshTokens(user.uid);
  log('info', 'account.password-reset', { uid: user.uid });
  return { ok: true };
}

/**
 * POST /account/welcome (signed in): the price and payment details on WhatsApp, once, after the business
 * has its profile (the message greets it by name). The app asks for it each time the pending screen opens;
 * after the first success it is a no-op.
 */
export async function sendWelcome(d, uid) {
  const accRef = d.db.doc(`accounts/${uid}`);
  const profile = await d.db.doc(`users/${uid}`).get();
  if (!profile.exists) throw new ApiError(409, 'no-profile');
  const claimed = await d.db.runTransaction(async (t) => {
    const a = (await t.get(accRef)).data();
    if (a?.accountStatus !== 'pending' || a.welcomeSentAt) return false;
    t.update(accRef, { welcomeSentAt: FieldValue.serverTimestamp() });
    return true;
  });
  if (!claimed) return { sent: false };
  try {
    const plan = await loadPlan(d);
    const e164 = phoneOfLogin((await d.auth.getUser(uid)).email);
    if (!e164) throw new ApiError(409, 'no-phone');
    await d.messages.welcome(e164, profile.data().name || profile.data().company, plan);
  } catch (e) {
    await accRef.update({ welcomeSentAt: FieldValue.delete() }); // tried again next time the screen opens
    throw e;
  }
  return { sent: true };
}
