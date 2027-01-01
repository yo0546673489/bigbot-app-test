// Viewer and remote control of the throwaway phone. Never logs what is typed or shown.
const http = require('http');
const fs = require('fs');
const path = require('path');
const crypto = require('crypto');
const { execFile } = require('child_process');

const hash = (s) => crypto.createHash('sha256').update(String(s || '')).digest();
const KEY = hash(process.env.VIEW_KEY);
delete process.env.VIEW_KEY;
const allowed = (k) => crypto.timingSafeEqual(hash(k), KEY);

const ADB = path.join(process.env.ANDROID_HOME, 'platform-tools', 'adb');
const adb = (args, encoding = 'utf8', timeout = 60000) =>
  new Promise((done) =>
    execFile(ADB, ['-s', 'emulator-5554', ...args], { encoding, maxBuffer: 5e7, timeout }, (e, out, err) => done({ out, err })),
  );
const sh = (cmd, timeout) => adb(['shell', cmd], 'utf8', timeout);
const quote = (s) => `'${String(s).replace(/'/g, `'\\''`)}'`;
const int = (v) => String(Math.round(Number(v) || 0));
const state = () => {
  try { return fs.readFileSync('/tmp/phone-state', 'utf8').trim(); } catch { return 'starting'; }
};
let shot = null;
const frame = () => (shot ||= adb(['exec-out', 'screencap', '-p'], 'buffer', 15000).finally(() => { shot = null; }));

http.createServer(async (req, res) => {
  const url = new URL(req.url, 'http://x');
  const send = (code, body, type = 'application/json') => {
    res.writeHead(code, { 'content-type': type, 'cache-control': 'no-store', 'referrer-policy': 'no-referrer' });
    res.end(body);
  };
  if (req.method === 'GET' && url.pathname === '/') return send(200, fs.readFileSync(path.join(__dirname, 'view.html')), 'text/html; charset=utf-8');
  if (!allowed(req.headers['x-key'])) return send(403, '{}');
  if (url.pathname === '/state') return send(200, JSON.stringify({ state: state(), keep: fs.existsSync('/tmp/phone-save'), restored: fs.existsSync('/tmp/phone-restored') }));
  if (url.pathname === '/frame') {
    const r = await frame();
    return r.out && r.out.length > 100 ? send(200, r.out, 'image/png') : send(503, '{}');
  }
  let body = '';
  for await (const c of req) {
    body += c;
    if (body.length > 1e5) return send(413, '{}');
  }
  let d;
  try { d = JSON.parse(body || '{}'); } catch { return send(400, '{}'); }
  switch (url.pathname) {
    case '/tap': await sh(`input tap ${int(d.x)} ${int(d.y)}`); break;
    case '/swipe': await sh(`input swipe ${int(d.x)} ${int(d.y)} ${int(d.x2)} ${int(d.y2)} ${int(d.ms || 250)}`); break;
    case '/key': await sh(`input keyevent ${int(d.code)}`); break;
    case '/text':
      if (!/^[\x20-\x7e]{1,200}$/.test(d.text || '')) return send(400, '{"error":"ascii"}');
      await sh(`input text ${quote(d.text.replace(/ /g, '%s'))}`);
      break;
    case '/sh': {
      const r = await sh(String(d.cmd), 90000);
      return send(200, JSON.stringify(r));
    }
    case '/host': {
      // fixed host commands only, for finding out why the phone stopped
      const cmds = { log: 'tail -n 60 /tmp/emulator.log', health: 'df -h / | tail -1; free -m; uptime; nproc', oom: 'sudo dmesg | tail -n 15', restart: 'pkill -f qemu-system' };
      if (d.gpu && /^[a-z_]+$/.test(d.gpu)) fs.writeFileSync('/tmp/phone-gpu', d.gpu);
      if (!cmds[d.do]) return send(400, '{}');
      const r = await new Promise((done) => execFile('bash', ['-c', cmds[d.do]], { timeout: 20000 }, (e, out, err) => done({ out, err })));
      return send(200, JSON.stringify(r));
    }
    case '/save': if (d.on) fs.writeFileSync('/tmp/phone-save', '1'); else fs.rmSync('/tmp/phone-save', { force: true }); break;
    case '/stop': fs.writeFileSync('/tmp/phone-stop', '1'); break;
    default: return send(404, '{}');
  }
  send(200, '{"ok":true}');
}).listen(8899, '127.0.0.1');
