// Îlot Zéro — version de bureau (Windows / macOS).
// Le jeu est servi par un protocole interne « app:// » pour que les modèles GLB,
// le décodeur Draco (WebAssembly) et le stockage local fonctionnent comme sur le web.
const { app, BrowserWindow, protocol, Menu, shell } = require('electron');
const path = require('path');
const fs = require('fs');
const http = require('http');

// Connexion Google : Google refuse les fenêtres intégrées, on passe donc par le navigateur du système,
// qui revient sur ce petit serveur local (adresse autorisée dans Supabase) avec les jetons dans l'URL.
// Le serveur n'écoute que pendant une connexion lancée depuis le jeu (10 min au plus) et n'accepte que
// le retour portant le « state » aléatoire de cette connexion ; il se ferme après usage.
const LOOPBACK_PORT = 53682;
const SB_HOST = 'kweiabsweqxwoiiqbkpa.supabase.co';
const OAUTH_TTL = 10 * 60 * 1000;
let mainWin = null;
let oauth = null; // { st, srv, timer } pendant une connexion en cours
function stopLoopback() {
  if (!oauth) return;
  clearTimeout(oauth.timer);
  try { oauth.srv.close(); } catch (err) {}
  oauth = null;
}
function startLoopback(st) {
  // connexion relancée : même serveur, nouveau state (l'ancien n'est plus accepté)
  if (oauth) { oauth.st = st; clearTimeout(oauth.timer); oauth.timer = setTimeout(stopLoopback, OAUTH_TTL); return; }
  const page = (body) => `<!doctype html><meta charset="utf-8"><title>Îlot Zéro</title><body style="font:18px system-ui;background:#0b1a20;color:#f2efe6;display:grid;place-items:center;height:100vh;margin:0">${body}</body>`;
  const srv = http.createServer((req, res) => {
    const u = new URL(req.url, 'http://127.0.0.1');
    const cur = oauth && oauth.srv === srv ? oauth : null;
    res.setHeader('cache-control', 'no-store');
    if (!cur) { res.writeHead(404, { 'content-type': 'text/plain; charset=utf-8' }); res.end('Introuvable'); return; }
    if (u.pathname === '/fin') {
      if (u.searchParams.get('st') !== cur.st) { res.writeHead(403, { 'content-type': 'text/html; charset=utf-8' }); res.end(page('<p>Lien de connexion invalide.</p>')); return; }
      const h = u.searchParams.get('h') || '';
      if (mainWin && !mainWin.isDestroyed()) {
        mainWin.webContents.executeJavaScript(`window.__ilotOAuth && window.__ilotOAuth(${JSON.stringify(h)},${JSON.stringify(cur.st)})`).catch(() => {});
        if (mainWin.isMinimized()) mainWin.restore();
        mainWin.focus();
      }
      res.writeHead(200, { 'content-type': 'text/html; charset=utf-8' });
      res.end(page(h.includes('access_token') ? '<p>Connexion réussie. Tu peux fermer cet onglet et revenir au jeu.</p>' : '<p>Connexion annulée. Tu peux fermer cet onglet.</p>'));
      stopLoopback(); // usage unique
      return;
    }
    if (u.pathname !== '/') { res.writeHead(404, { 'content-type': 'text/plain; charset=utf-8' }); res.end('Introuvable'); return; }
    // les jetons sont dans le fragment (#…), invisible pour le serveur : la page les renvoie en paramètre (avec le state)
    res.writeHead(200, { 'content-type': 'text/html; charset=utf-8' });
    res.end(page('<p>Connexion…</p><script>location.replace("/fin?st="+encodeURIComponent(new URLSearchParams(location.search).get("st")||"")+"&h="+encodeURIComponent(location.hash))</script>'));
  });
  srv.on('error', () => { if (oauth && oauth.srv === srv) { clearTimeout(oauth.timer); oauth = null; } });
  oauth = { st, srv, timer: setTimeout(stopLoopback, OAUTH_TTL) };
  srv.listen(LOOPBACK_PORT, '127.0.0.1');
}
// liens externes autorisés (ouverts dans le navigateur du système) : dépôt, site, crédits des modèles, connexion Supabase
const EXTERNAL_HOSTS = new Set(['github.com', 'enzo78360.github.io', 'sketchfab.com', SB_HOST]);
function openExternalSafe(raw) {
  let u;
  try { u = new URL(raw); } catch (err) { return; }
  if (u.protocol !== 'https:' || !EXTERNAL_HOSTS.has(u.hostname)) return;
  if (u.hostname === SB_HOST) {
    // seule l'ouverture de la connexion Google est permise ; elle arme le serveur local avec son state
    if (u.pathname !== '/auth/v1/authorize') return;
    let st = null;
    try {
      const r = new URL(u.searchParams.get('redirect_to') || '');
      if (r.protocol === 'http:' && r.hostname === '127.0.0.1' && r.port === String(LOOPBACK_PORT)) st = r.searchParams.get('st');
    } catch (err) {}
    if (!st || !/^[0-9a-f]{32}$/.test(st)) return;
    startLoopback(st);
  }
  shell.openExternal(u.toString());
}

const MIME = { '.html': 'text/html; charset=utf-8', '.js': 'text/javascript; charset=utf-8', '.json': 'application/json', '.svg': 'image/svg+xml',
  '.png': 'image/png', '.glb': 'model/gltf-binary', '.wasm': 'application/wasm', '.css': 'text/css; charset=utf-8' };

// le nom accentué de l'app se retrouve dans le User-Agent, or les en-têtes HTTP doivent rester en ASCII
app.userAgentFallback = app.userAgentFallback.normalize('NFD').replace(/[\u0300-\u036f]/g, '').replace(/[^\x20-\x7e]/g, '');

// fluidité : carte graphique dédiée si l'ordinateur en a deux, accélération GPU même sur les pilotes « non recommandés »,
// pas de limite d'images en arrière-plan
app.commandLine.appendSwitch('force_high_performance_gpu');
app.commandLine.appendSwitch('ignore-gpu-blocklist');
app.commandLine.appendSwitch('enable-gpu-rasterization');
app.commandLine.appendSwitch('enable-zero-copy');
app.commandLine.appendSwitch('disable-renderer-backgrounding');

protocol.registerSchemesAsPrivileged([
  { scheme: 'app', privileges: { standard: true, secure: true, supportFetchAPI: true, corsEnabled: true, stream: true } },
]);

const ROOT = path.join(__dirname, '..');

function createWindow() {
  const win = mainWin = new BrowserWindow({
    width: 1600, height: 900, minWidth: 960, minHeight: 540,
    backgroundColor: '#0b1a20', title: 'Îlot Zéro', autoHideMenuBar: true,
    webPreferences: { contextIsolation: true, nodeIntegration: false, sandbox: true, backgroundThrottling: false },
  });
  // les liens externes autorisés s'ouvrent dans le navigateur ; la fenêtre du jeu ne quitte jamais app://jeu/
  win.webContents.setWindowOpenHandler(({ url }) => { openExternalSafe(url); return { action: 'deny' }; });
  win.webContents.on('will-navigate', (e, url) => { const to = e.url || url || ''; if (!to.startsWith('app://jeu/')) { e.preventDefault(); openExternalSafe(to); } });
  win.webContents.on('will-redirect', (e, url) => { const to = e.url || url || ''; if (!to.startsWith('app://jeu/')) e.preventDefault(); });
  win.webContents.on('before-input-event', (e, input) => {
    if (input.type === 'keyDown' && input.key === 'F11') { win.setFullScreen(!win.isFullScreen()); e.preventDefault(); }
  });
  win.loadURL('app://jeu/index.html');
  // test automatique : ILOT_SMOKE=1 charge le jeu, vérifie les modèles puis quitte
  if (process.env.ILOT_SMOKE) win.webContents.on('console-message', (e) => { if (e.level === 'error' || e.level === 'warning') console.log('CONSOLE', e.level, e.message); });
  if (process.env.ILOT_SMOKE) win.webContents.once('did-finish-load', () => setTimeout(async () => {
    const r = await win.webContents.executeJavaScript("Promise.all(['models/armes.glb','vendor/draco/draco_decoder.wasm']).then(()=>Promise.all(['models/armes.glb','vendor/draco/draco_decoder.wasm'].map(u=>fetch(u).then(r=>u+':'+r.status+':'+r.headers.get('content-type'))))).then(st=>JSON.stringify({three: typeof THREE, peer: typeof Peer, menu: !document.getElementById('menu').hidden, st, res: performance.getEntriesByType('resource').filter(e=>/glb|wasm/.test(e.name)).length}))").catch(e => 'ERR ' + e);
    console.log('SMOKE', r); app.exit(0);
  }, 8000));
}

app.whenReady().then(() => {
  protocol.handle('app', async (req) => {
    let rel;
    try { rel = decodeURIComponent(new URL(req.url).pathname).replace(/^\/+/, '') || 'index.html'; }
    catch (err) { return new Response('Requête invalide', { status: 400 }); }
    const file = path.normalize(path.join(ROOT, rel));
    if (!file.startsWith(ROOT + path.sep)) return new Response('Interdit', { status: 403 });
    try {
      const body = await fs.promises.readFile(file);
      return new Response(body, { headers: { 'content-type': MIME[path.extname(file).toLowerCase()] || 'application/octet-stream' } });
    } catch (err) { return new Response('Introuvable', { status: 404 }); }
  });
  if (process.platform !== 'darwin') Menu.setApplicationMenu(null);
  createWindow();
  app.on('activate', () => { if (BrowserWindow.getAllWindows().length === 0) createWindow(); });
});
app.on('window-all-closed', () => { if (process.platform !== 'darwin') app.quit(); });
