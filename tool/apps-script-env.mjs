// Runs the Apps Script files as written, for the tests: Apps Script's services are stood in for here. Firestore calls
// go to the emulator; what is sent to Firebase Cloud Messaging (https://fcm.test/) goes to [fcm] instead.
import { execFileSync } from 'node:child_process';
import { randomUUID } from 'node:crypto';
import { readFileSync } from 'node:fs';
import vm from 'node:vm';

// Apps Script's UrlFetchApp waits for the answer; a child process makes the emulator call the same way.
const child = `let s='';process.stdin.on('data',d=>s+=d).on('end',async()=>{const r=JSON.parse(s);
const res=await fetch(r.url,{method:r.method,headers:r.headers,body:r.body});
process.stdout.write(JSON.stringify({status:res.status,text:await res.text()}))})`;
const answer = (status, text) => ({ getResponseCode: () => status, getContentText: () => text });

/** [files]: names in tool/apps-script, or paths from tool/. [fcm] gets each message and returns [status, text]. */
export function appsScript(files, { fcm, ...services }) {
  const fetch = (url, o) => {
    if (url.startsWith('https://fcm.test/')) return answer(...fcm(JSON.parse(o.payload).message));
    const headers = { ...o.headers, ...(o.contentType ? { 'Content-Type': o.contentType } : {}) };
    const out = execFileSync(process.execPath, ['-e', child], {
      input: JSON.stringify({ url, method: o.method.toUpperCase(), headers, body: o.payload }),
    });
    const r = JSON.parse(out);
    return answer(r.status, r.text);
  };
  const ctx = vm.createContext({
    UrlFetchApp: { fetch, fetchAll: (l) => l.map(({ url, ...o }) => fetch(url, o)) },
    Utilities: {
      getUuid: randomUUID,
      formatDate: (d, tz) => new Intl.DateTimeFormat('en-GB', { timeZone: tz, hour: '2-digit', minute: '2-digit' }).format(d),
    },
    console,
    ...services,
  });
  for (const f of files) {
    vm.runInContext(readFileSync(new URL(f.includes('/') ? f : `./apps-script/${f}`, import.meta.url), 'utf8'), ctx, { filename: f });
  }
  return ctx;
}
