// Zalo Glass server: zero dependencies, Node 18+.
// Run:  ZALO_OA_TOKEN=... APP_KEY=choose-a-secret node server.js
// Optional auto-refresh: ZALO_REFRESH, ZALO_APP_ID, ZALO_SECRET
// Open: http://localhost:3000/?k=<APP_KEY>
// Zalo webhook URL: https://your-domain/webhook?k=<APP_KEY>
const http = require('http'), fs = require('fs');
const { ZALO_OA_TOKEN, ZALO_REFRESH, ZALO_APP_ID, ZALO_SECRET, APP_KEY, PORT = 3000 } = process.env;
if (!APP_KEY) { console.error('Set APP_KEY first'); process.exit(1); }

let tok = { access: ZALO_OA_TOKEN, refresh: ZALO_REFRESH };
try { tok = JSON.parse(fs.readFileSync('tokens.json')); } catch {}

async function refresh() {
  const r = await (await fetch('https://oauth.zaloapp.com/v4/oa/access_token', {
    method: 'POST',
    headers: { secret_key: ZALO_SECRET, 'content-type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams({ refresh_token: tok.refresh, app_id: ZALO_APP_ID, grant_type: 'refresh_token' })
  })).json();
  if (!r.access_token) throw Error('Token refresh failed');
  tok = { access: r.access_token, refresh: r.refresh_token }; // refresh tokens are single-use
  fs.writeFileSync('tokens.json', JSON.stringify(tok));
}

async function zalo(path, body, retry = 1) {
  const o = { headers: { access_token: tok.access } };
  if (body instanceof FormData) { o.method = 'POST'; o.body = body; }
  else if (body) { o.method = 'POST'; o.body = JSON.stringify(body); o.headers['content-type'] = 'application/json'; }
  const r = await (await fetch('https://openapi.zalo.me/' + path, o)).json();
  if ((r.error == -216 || r.error == -124) && retry && tok.refresh) { await refresh(); return zalo(path, body, 0); }
  return r;
}

const subs = new Set(), enc = o => encodeURIComponent(JSON.stringify(o));
const out = (res, o, c = 200) => (res.writeHead(c, { 'content-type': 'application/json' }), res.end(JSON.stringify(o)));
const read = async q => { let b = ''; for await (const c of q) b += c; return b; };
const buf = async q => { const a = []; for await (const c of q) a.push(c); return Buffer.concat(a); };

http.createServer(async (q, res) => {
  const u = new URL(q.url, 'http://x'), p = u.pathname;
  try {
    if (p == '/') {
      res.writeHead(200, { 'content-type': 'text/html;charset=utf-8' });
      return res.end(fs.readFileSync(__dirname + '/index.html'));
    }
    if (u.searchParams.get('k') !== APP_KEY) return out(res, { error: 401, message: 'Wrong key' }, 401);
    if (p == '/webhook') {
      const e = JSON.parse((await read(q)) || '{}');
      subs.forEach(s => s.write('data:' + JSON.stringify(e) + '\n\n'));
      return res.end('ok');
    }
    if (p == '/api/events') {
      res.writeHead(200, { 'content-type': 'text/event-stream', 'cache-control': 'no-cache' });
      res.write(':\n\n'); subs.add(res);
      return q.on('close', () => subs.delete(res));
    }
    if (p == '/api/chats') return out(res, await zalo('v2.0/oa/listrecentchat?data=' + enc({ offset: 0, count: 30 })));
    if (p == '/api/messages')
      return out(res, await zalo('v2.0/oa/conversation?data=' + enc({ user_id: u.searchParams.get('user'), offset: 0, count: 30 })));
    if (p == '/api/upload') { // original bytes straight through to Zalo: no re-encoding
      const k = u.searchParams.get('kind'), name = u.searchParams.get('name') || 'file';
      if (!['image', 'gif', 'file'].includes(k)) return out(res, { error: 400, message: 'Bad kind' }, 400);
      const mime = { png: 'image/png', jpg: 'image/jpeg', jpeg: 'image/jpeg', gif: 'image/gif', pdf: 'application/pdf',
        doc: 'application/msword', docx: 'application/vnd.openxmlformats-officedocument.wordprocessingml.document' };
      const f = new FormData();
      f.append('file', new Blob([await buf(q)], { type: mime[name.split('.').pop().toLowerCase()] || '' }), name);
      return out(res, await zalo('v2.0/oa/upload/' + k, f));
    }
    if (p == '/api/send') {
      const { user_id, text, attachment } = JSON.parse(await read(q));
      return out(res, await zalo('v3.0/oa/message/cs', { recipient: { user_id }, message: attachment ? { attachment } : { text } }));
    }
    out(res, { error: 404 }, 404);
  } catch (e) { out(res, { error: 500, message: String(e.message || e) }, 500); }
}).listen(PORT, () => console.log('http://localhost:' + PORT + '/?k=' + APP_KEY));
setInterval(() => subs.forEach(s => s.write(':\n\n')), 25000);
