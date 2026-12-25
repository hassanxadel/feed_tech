// Phone notifications on the free plan (docs/NOTIFICATIONS.md): sends each new notification (notifications/{id}) to
// its business's phones and browsers through Firebase Cloud Messaging. Another file of the same Apps Script project as
// otp-mailer.gs, whose every-minute run() calls runPushes_() after the sign-up codes: one run for both keeps the
// project inside Google's 90 minutes of triggers a day. The message itself comes from functions/push-payload.js,
// pasted as a third file, the same one the Cloud Function uses.
//
// config/app.notifications in Firestore says who sends: `appsScript` this script (also `app`, its older name),
// `functions` the Cloud Function (Blaze), `off` nobody. No setting here changes.

var PUSH_PAGE = 100; // notifications read at once
var PUSH_OVERLAP_MS = 2 * 60000; // looks back this far, for one saved a moment after a newer one
var PUSH_STALE_MS = 3600000; // after an hour without a run, older ones stay in the app's list only
var PUSH_PER_PERSON = 5; // of one page: a burst does not ring twenty times
var PUSH_PER_DAY = 12000; // of Google's 20,000 web calls: the sign-up codes always have theirs
var PUSH_MAX_RUN_MS = 4 * 60000; // Google stops a run at 6 minutes

/** One run. Script properties: PUSH_FROM is where the last one ended, PUSH_SENT the day (UTC) and its sends so far. */
function runPushes_(cfg) {
  var props = PropertiesService.getScriptProperties();
  var saved = props.getProperty('PUSH_FROM');
  var day = new Date().toISOString().slice(0, 10), sent = (props.getProperty('PUSH_SENT') || '').split(' ');
  var left = cfg.left = PUSH_PER_DAY - (sent[0] === day ? Number(sent[1]) : 0);
  try {
    var next = sendPushes_(cfg, saved || new Date().toISOString()); // the first run: only what comes from now on
    if (next !== saved) props.setProperty('PUSH_FROM', next);
  } finally {
    if (cfg.left !== left) props.setProperty('PUSH_SENT', day + ' ' + (PUSH_PER_DAY - cfg.left));
  }
}

/** Sends what was saved since [from] (an ISO time) and has not been sent. Returns where the next run starts. */
function sendPushes_(cfg, from) {
  var root = 'projects/' + cfg.project + '/databases/(default)/documents';
  var docs = cfg.firestore + '/' + root;
  var began = Date.now();
  var floor = new Date(Math.max(Date.parse(from) - PUSH_OVERLAP_MS, began - PUSH_STALE_MS)).toISOString();
  var next = from, again = null, last = null, page;
  do {
    page = call_(cfg, 'post', docs + ':runQuery', {
      structuredQuery: {
        from: [{ collectionId: 'notifications' }],
        where: { fieldFilter: { field: { fieldPath: 'at' }, op: 'GREATER_THAN', value: { timestampValue: floor } } },
        orderBy: [{ field: { fieldPath: 'at' } }, { field: { fieldPath: '__name__' } }],
        startAt: last ? { values: [last.fields.at, { referenceValue: last.name }], before: false } : undefined,
        limit: PUSH_PAGE,
      },
    }).filter(function (r) { return r.document; }).map(function (r) { return r.document; });
    if (page.length === 0) break;
    last = page[page.length - 1];
    if (Date.parse(last.fields.at.timestampValue) > Date.parse(next)) next = last.fields.at.timestampValue;
    var retry = sendPage_(cfg, docs, root, page);
    again = again || retry;
  } while (page.length === PUSH_PAGE && Date.now() - began < PUSH_MAX_RUN_MS);
  return again || next;
}

/** Sends one page. Returns the time of the oldest one to try again (Firebase was busy), or null. */
function sendPage_(cfg, docs, root, page) {
  var fresh = page.map(function (d) {
    return { name: d.name, updateTime: d.updateTime, id: d.name.split('/').pop(), n: fields_(d.fields) };
  }).filter(function (x) { return !x.n.pushedAt && !x.n.read; });
  if (fresh.length === 0) return null;

  // The switch, each reader's devices and the products' names, in one call.
  var pushOf = function (uid) { return root + '/users/' + uid + '/private/push'; };
  var names = [root + '/config/app'];
  fresh.forEach(function (x) {
    names.push(pushOf(x.n.to));
    if (x.n.materialId) names.push(root + '/materials/' + x.n.materialId);
  });
  var got = {};
  call_(cfg, 'post', docs + ':batchGet', {
    documents: names.filter(function (n, i) { return names.indexOf(n) === i; }),
  }).forEach(function (r) { if (r.found) got[r.found.name] = fields_(r.found.fields); });
  var who = (got[root + '/config/app'] || {}).notifications || 'appsScript';
  if (who !== 'appsScript' && who !== 'app') return null;

  var ready = fresh.filter(function (x) {
    x.tokens = pushTokens(x.n, got[pushOf(x.n.to)]);
    return x.tokens.length > 0;
  });
  if (ready.length === 0) return null;

  // Claimed before it is sent, and only if nobody touched it since it was read: whatever happens next, no other run and
  // no other sender sends it too.
  var claims = call_(cfg, 'post', docs + ':batchWrite', {
    writes: ready.map(function (x) {
      return {
        transform: { document: x.name, fieldTransforms: [{ fieldPath: 'pushedAt', setToServerValue: 'REQUEST_TIME' }] },
        currentDocument: { updateTime: x.updateTime },
      };
    }),
  });
  var sentTo = {};
  var mine = ready.filter(function (x, i) {
    if ((claims.status[i] || {}).code) return false; // changed meanwhile (read, deleted): the next run looks again
    sentTo[x.n.to] = (sentTo[x.n.to] || 0) + 1;
    if (sentTo[x.n.to] > PUSH_PER_PERSON) return false;
    if (x.tokens.length > cfg.left) {
      console.error('push ' + x.id + ': the ' + PUSH_PER_DAY + ' of today are used, it stays in the app only');
      return false;
    }
    cfg.left -= x.tokens.length;
    return true;
  });

  var sends = [];
  mine.forEach(function (x) {
    var product = (got[root + '/materials/' + x.n.materialId] || {}).name;
    x.tokens.forEach(function (token) {
      sends.push({ x: x, token: token, message: pushMessage(token, x.id, x.n, product) });
    });
  });
  for (var i = 0; i < sends.length; i += 100) {
    var part = sends.slice(i, i + 100);
    UrlFetchApp.fetchAll(part.map(function (s) {
      return {
        url: cfg.fcm + '/projects/' + cfg.project + '/messages:send',
        method: 'post',
        contentType: 'application/json',
        headers: { Authorization: 'Bearer ' + cfg.token },
        payload: JSON.stringify({ message: s.message }),
        muteHttpExceptions: true,
      };
    })).forEach(function (res, k) {
      part[k].status = res.getResponseCode();
      part[k].error = part[k].status < 300 ? '' : res.getContentText();
    });
  }

  var after = [], oldest = null, gone = {}; // gone: the devices that removed the app, per person
  mine.forEach(function (x) {
    var its = sends.filter(function (s) { return s.x === x; });
    // Firebase took none of them because it was busy: the claim is given back and the next run tries again.
    if (its.every(function (s) { return s.status === 429 || s.status >= 500; })) {
      after.push({ update: { name: x.name, fields: {} }, updateMask: { fieldPaths: ['pushedAt'] }, currentDocument: { exists: true } });
      if (!oldest || Date.parse(x.n.at) < Date.parse(oldest)) oldest = x.n.at;
    }
    its.forEach(function (s) {
      if (deadToken(s.error)) (gone[x.n.to] = gone[x.n.to] || []).push({ stringValue: s.token });
      else if (s.error) console.error('push ' + x.id + ' → ' + s.status + ': ' + s.error);
    });
  });
  Object.keys(gone).forEach(function (uid) {
    after.push({
      transform: { document: pushOf(uid), fieldTransforms: [{ fieldPath: 'tokens', removeAllFromArray: { values: gone[uid] } }] },
      currentDocument: { exists: true }, // never brings back the document of a deleted account
    });
  });
  if (after.length) call_(cfg, 'post', docs + ':batchWrite', { writes: after });
  return oldest;
}
