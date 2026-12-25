// FeedTech sign-up codes sent by hand: the helper that runs every minute (docs/MANUAL_OTP.md). The same run then sends
// the phone notifications, when push-sender.gs is in the project too (docs/NOTIFICATIONS.md).
// For each new request in otpRequests (status "pending") it makes the code, saves it in otpSecrets and marks the
// request "emailed", in one Firestore transaction, so a request is handled once even if two runs overlap. Then it
// sends one push to every staff phone in adminDevices (Firebase Cloud Messaging, free) and one email to this
// account as a backup. Staff still send the code on WhatsApp themselves.
//
// Free: Google Apps Script on the FeedTech Gmail account, Firestore and FCM over REST; nothing on Blaze.
// Script Properties (Project Settings → Script properties), never in the repository:
//   SERVICE_ACCOUNT  the whole JSON key of a service account with the roles "Cloud Datastore User" and
//                    "Firebase Cloud Messaging API Admin"
//   NOTIFY_EMAIL     optional: where the backup email goes (default: this account)
//   DASHBOARD_URL    optional: default https://feedtech-prod-admin.web.app

var MINUTES_VALID = 30; // firestore.rules accept 25 to 35
var STALE_MS = 24 * 3600 * 1000; // a request nobody handled for a day has ended (the dashboard says so too)

/** The every-minute trigger runs this. */
function run() {
  var lock = LockService.getScriptLock();
  if (!lock.tryLock(1000)) return; // the last run is still going
  try {
    var cfg = prodConfig_();
    try {
      processRequests_(cfg); // first: someone is waiting for the code
    } finally {
      if (typeof runPushes_ === 'function') runPushes_(cfg); // push-sender.gs (docs/NOTIFICATIONS.md)
    }
  } finally {
    lock.releaseLock();
  }
}

/** Run once by hand after pasting the script: makes the every-minute trigger (and removes old copies). */
function setUp() {
  ScriptApp.getProjectTriggers().forEach(function (t) {
    if (t.getHandlerFunction() === 'run') ScriptApp.deleteTrigger(t);
  });
  ScriptApp.newTrigger('run').timeBased().everyMinutes(1).create();
  run(); // proves the key works: an error here shows in the log
}

function prodConfig_() {
  var props = PropertiesService.getScriptProperties();
  var key = JSON.parse(props.getProperty('SERVICE_ACCOUNT'));
  return {
    project: key.project_id,
    firestore: 'https://firestore.googleapis.com/v1',
    fcm: 'https://fcm.googleapis.com/v1',
    token: accessToken_(key),
    email: props.getProperty('NOTIFY_EMAIL') || Session.getEffectiveUser().getEmail(),
    dashboard: props.getProperty('DASHBOARD_URL') || 'https://feedtech-prod-admin.web.app',
  };
}

/** Handles every new request once. Returns how many it handled. */
function processRequests_(cfg) {
  var docs = cfg.firestore + '/projects/' + cfg.project + '/databases/(default)/documents';
  var found = call_(cfg, 'post', docs + ':runQuery', {
    structuredQuery: {
      from: [{ collectionId: 'otpRequests' }],
      where: { fieldFilter: { field: { fieldPath: 'status' }, op: 'EQUAL', value: { stringValue: 'pending' } } },
      limit: 20,
    },
  });
  var handled = 0;
  found.forEach(function (row) {
    if (!row.document) return;
    var id = row.document.name.split('/').pop();
    try {
      var done = claim_(cfg, docs, id);
      if (!done) return;
      handled++;
      tellStaff_(cfg, docs, done);
    } catch (e) {
      console.error('request ' + id + ': ' + e); // the next run tries again only if it is still pending
    }
  });
  return handled;
}

/** In one transaction: still pending and recent → the code, the secret and "emailed". Null when not ours. */
function claim_(cfg, docs, id) {
  var tx = call_(cfg, 'post', docs + ':beginTransaction', { options: { readWrite: {} } }).transaction;
  var names = ['otpRequests/', 'otpSecrets/'].map(function (c) {
    return docs.substring(docs.indexOf('/projects/') + 1) + '/' + c + id;
  });
  var got = {};
  call_(cfg, 'post', docs + ':batchGet', { documents: names, transaction: tx }).forEach(function (r) {
    if (r.found) got[r.found.name.split('/').slice(-2, -1)[0]] = fields_(r.found.fields);
  });
  var req = got.otpRequests;
  var created = req && req.createdAt ? new Date(req.createdAt).getTime() : 0;
  if (!req || req.status !== 'pending' || !/^\+201[0125][0-9]{8}$/.test(req.phone) || Date.now() - created > STALE_MS) {
    call_(cfg, 'post', docs + ':rollback', { transaction: tx });
    return null;
  }
  var old = got.otpSecrets;
  var reuse = old && !old.used && new Date(old.expiresAt).getTime() > Date.now();
  var code = reuse ? old.code : newCode_();
  var until = reuse ? new Date(old.expiresAt) : new Date(Date.now() + MINUTES_VALID * 60000);
  var writes = [
    {
      update: {
        name: names[0],
        fields: { status: { stringValue: 'emailed' }, expiresAt: { timestampValue: until.toISOString() } },
      },
      updateMask: { fieldPaths: ['status', 'expiresAt'] },
      updateTransforms: [{ fieldPath: 'codeAt', setToServerValue: 'REQUEST_TIME' }],
      currentDocument: { exists: true },
    },
  ];
  if (!reuse) {
    writes.push({
      update: {
        name: names[1],
        fields: {
          code: { stringValue: code },
          phone: { stringValue: req.phone },
          expiresAt: { timestampValue: until.toISOString() },
          attempts: { integerValue: '0' },
          used: { booleanValue: false },
          by: { stringValue: 'apps-script' },
        },
      },
      updateTransforms: [{ fieldPath: 'at', setToServerValue: 'REQUEST_TIME' }],
    });
    writes.push({ delete: names[0].replace('/otpRequests/', '/otpAttempts/') }); // a new code starts the tries again
  }
  call_(cfg, 'post', docs + ':commit', { writes: writes, transaction: tx }); // fails if another run got there first
  return { id: id, phone: req.phone, code: code, until: until, at: new Date(created) };
}

/** One push to each staff device and one email. Devices that left are removed. */
function tellStaff_(cfg, docs, r) {
  var local = '0' + r.phone.substring(3);
  var time = Utilities.formatDate(r.at, 'Africa/Cairo', 'HH:mm');
  var text = 'كود تفعيل حسابك في فيد تك هو: ' + r.code + '. صالح لمدة ' + MINUTES_VALID + ' دقيقة. متشاركهوش مع أي حد.';
  var wa = 'https://wa.me/' + r.phone.substring(1) + '?text=' + encodeURIComponent(text);
  var page = cfg.dashboard + '/otp-requests/' + r.id;

  var devices = call_(cfg, 'post', docs + ':runQuery', {
    structuredQuery: { from: [{ collectionId: 'tokens', allDescendants: true }] },
  });
  devices.forEach(function (row) {
    if (!row.document || row.document.name.indexOf('/adminDevices/') < 0) return;
    var token = row.document.name.split('/').pop();
    var res = fetch_(cfg, 'post', cfg.fcm + '/projects/' + cfg.project + '/messages:send', {
      message: {
        token: token,
        // Data only: the dashboard's worker shows it so it pops up, rings and stays until tapped.
        data: { kind: 'otp', id: r.id, phone: local, body: local + ' · ' + time },
        webpush: { headers: { Urgency: 'high', TTL: '1800' } },
      },
    });
    var status = res.getResponseCode();
    if (status === 404 || (status === 400 && /UNREGISTERED|registration token/i.test(res.getContentText()))) {
      // That phone turned push off. In the body, not the URL: a token holds ":", which REST paths read as a verb.
      call_(cfg, 'post', docs + ':commit', { writes: [{ delete: row.document.name }] });
    } else if (status >= 300) {
      console.error('push ' + status + ': ' + res.getContentText());
    }
  });

  MailApp.sendEmail({
    to: cfg.email,
    subject: 'FeedTech OTP: ' + local,
    body:
      'طلب تفعيل جديد\n\nالرقم: ' + local + '\nالكود: ' + r.code +
      '\nصالح حتى: ' + Utilities.formatDate(r.until, 'Africa/Cairo', 'HH:mm') + ' (بتوقيت القاهرة)' +
      '\n\nافتح واتساب بالرسالة جاهزة (من رقم فيد تك فقط):\n' + wa +
      '\n\nبعد الإرسال اضغط "اتبعت" في لوحة التحكم:\n' + page,
  });
}

/** 6 random digits. Apps Script has no crypto.getRandomValues; a version-4 UUID's first 32 bits are random. */
function newCode_() {
  for (;;) {
    var n = parseInt(Utilities.getUuid().replace(/-/g, '').substring(0, 8), 16);
    if (n < 4294000000) return ('00000' + (n % 1000000)).slice(-6); // drop the top sliver so no digit is likelier
  }
}

/** Firestore's typed fields as plain values (only the kinds these documents use). */
function fields_(f) {
  var out = {};
  Object.keys(f || {}).forEach(function (k) { out[k] = plain_(f[k]); });
  return out;
}

function plain_(v) {
  return 'stringValue' in v ? v.stringValue :
    'timestampValue' in v ? v.timestampValue :
    'integerValue' in v ? Number(v.integerValue) :
    'booleanValue' in v ? v.booleanValue :
    'arrayValue' in v ? (v.arrayValue.values || []).map(plain_) : null;
}

function fetch_(cfg, method, url, body) {
  var o = { method: method, muteHttpExceptions: true, headers: { Authorization: 'Bearer ' + cfg.token } };
  if (body) {
    o.contentType = 'application/json';
    o.payload = JSON.stringify(body);
  }
  return UrlFetchApp.fetch(url, o);
}

/** A Firestore call that must work; its JSON answer. */
function call_(cfg, method, url, body) {
  var res = fetch_(cfg, method, url, body);
  if (res.getResponseCode() >= 300) throw new Error(method + ' ' + url + ' → ' + res.getResponseCode() + ' ' + res.getContentText());
  var text = res.getContentText();
  return text ? JSON.parse(text) : {};
}

/** An OAuth token for the service account (signed JWT), kept 50 minutes. */
function accessToken_(key) {
  var cache = CacheService.getScriptCache();
  var saved = cache.get('token');
  if (saved) return saved;
  var now = Math.floor(Date.now() / 1000);
  var enc = function (o) {
    return Utilities.base64EncodeWebSafe(JSON.stringify(o)).replace(/=+$/, '');
  };
  var unsigned = enc({ alg: 'RS256', typ: 'JWT' }) + '.' + enc({
    iss: key.client_email,
    scope: 'https://www.googleapis.com/auth/datastore https://www.googleapis.com/auth/firebase.messaging',
    aud: 'https://oauth2.googleapis.com/token',
    iat: now,
    exp: now + 3600,
  });
  var sig = Utilities.base64EncodeWebSafe(Utilities.computeRsaSha256Signature(unsigned, key.private_key)).replace(/=+$/, '');
  var res = UrlFetchApp.fetch('https://oauth2.googleapis.com/token', {
    method: 'post',
    payload: { grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer', assertion: unsigned + '.' + sig },
  });
  var token = JSON.parse(res.getContentText()).access_token;
  cache.put('token', token, 3000);
  return token;
}
