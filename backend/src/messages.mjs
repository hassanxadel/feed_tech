// WhatsApp messages. Everything goes through a MessageSender, so the transport can change (WhatsApp Cloud API
// today; the same code inside Cloud Functions after a Blaze upgrade) without touching the account logic.
//
//   MessageSender = { send(to: '+20…', template: string, components: object[]): Promise<void> }
//
// Only approved templates can start a conversation, so every message here is a template. Their exact texts
// are in backend/templates.md; the names below must match the names approved in WhatsApp Manager.

import { ApiError, arabicDate, log, masked, money } from './util.mjs';

export const TEMPLATES = {
  otp: 'feedtech_otp', // authentication, copy-code button
  welcome: 'feedtech_welcome', // utility, header image: how to activate, price, InstaPay
  active: 'feedtech_account_active', // utility: active until a date (activation and renewal)
  rejected: 'feedtech_account_rejected', // utility: polite refusal with the support contact
  reminder: 'feedtech_renew_reminder', // utility: the subscription ends on a date
  papersVerified: 'feedtech_papers_verified', // utility: the papers were checked, the badge is on
  papersRejected: 'feedtech_papers_rejected', // utility: papers refused (or badge removed), with the reason
};

const text = (v) => ({ type: 'text', text: String(v) });
const body = (...values) => ({ type: 'body', parameters: values.map(text) });

/** The messages the account logic sends, built on [sender]. [plan] is config/subscription (see plan.mjs). */
export function messagesFor(sender) {
  return {
    otp: (to, code) =>
      sender.send(to, TEMPLATES.otp, [body(code), { type: 'button', sub_type: 'url', index: '0', parameters: [text(code)] }]),
    welcome: (to, name, plan) =>
      sender.send(to, TEMPLATES.welcome, [
        { type: 'header', parameters: [{ type: 'image', image: { link: plan.headerImage } }] },
        body(name, money(plan.price), plan.instapayUrl, plan.instapayHandle, plan.support),
      ]),
    active: (to, name, until, plan) => sender.send(to, TEMPLATES.active, [body(name, arabicDate(until), plan.support)]),
    rejected: (to, name, plan) => sender.send(to, TEMPLATES.rejected, [body(name, plan.support)]),
    papersVerified: (to, name, plan) => sender.send(to, TEMPLATES.papersVerified, [body(name, plan.support)]),
    papersRejected: (to, name, reason, plan) => sender.send(to, TEMPLATES.papersRejected, [body(name, reason, plan.support)]),
    reminder: (to, name, until, plan) =>
      sender.send(to, TEMPLATES.reminder, [body(name, arabicDate(until), money(plan.price), plan.instapayUrl, plan.instapayHandle)]),
  };
}

/**
 * The WhatsApp Business Cloud API (Meta). [allowedTo]: while testing, the only numbers it may send to
 * (anything else is refused before it leaves the server); empty = everyone.
 */
export function whatsAppSender({ token, phoneNumberId, apiVersion = 'v23.0', language = 'ar', allowedTo = [], fetchImpl = fetch }) {
  if (!token || !phoneNumberId) throw new Error('WHATSAPP_TOKEN and WHATSAPP_PHONE_NUMBER_ID are required');
  return {
    async send(to, template, components) {
      if (allowedTo.length && !allowedTo.includes(to)) {
        log('warn', 'whatsapp.blocked-recipient', { to: masked(to), template });
        throw new ApiError(403, 'recipient-not-allowed');
      }
      const r = await fetchImpl(`https://graph.facebook.com/${apiVersion}/${phoneNumberId}/messages`, {
        method: 'POST',
        headers: { Authorization: `Bearer ${token}`, 'Content-Type': 'application/json' },
        body: JSON.stringify({
          messaging_product: 'whatsapp',
          to: to.slice(1),
          type: 'template',
          template: { name: template, language: { code: language }, components },
        }),
      });
      if (!r.ok) {
        const e = (await r.json().catch(() => ({})))?.error ?? {};
        log('error', 'whatsapp.failed', { to: masked(to), template, status: r.status, code: e.code, detail: e.error_data?.details ?? e.message });
        throw new ApiError(502, 'send-failed');
      }
      log('info', 'whatsapp.sent', { to: masked(to), template });
    },
  };
}

/** For the emulator and local runs: logs that a message would go out, without its content. */
export const logSender = () => ({
  async send(to, template) {
    log('info', 'message.not-sent', { to: masked(to), template, why: 'MESSAGE_SENDER=log' });
  },
});

/** For tests: keeps every message; set [fail] to make the next sends fail. */
export function memorySender() {
  const sent = [];
  return {
    sent,
    fail: false,
    async send(to, template, components) {
      if (this.fail) throw new ApiError(502, 'send-failed');
      sent.push({ to, template, values: components.flatMap((c) => (c.parameters ?? []).map((p) => p.text ?? p.image?.link)) });
    },
  };
}
