// Génère le catalogue côté base (prix de la boutique, Gachas, passe de combat, défis du jour) à partir de index.html.
// À relancer à chaque ajout d'objet, de Gacha ou de saison dans le jeu :
//   node supabase/catalogue_gen.cjs > /tmp/catalogue.sql   puis appliquer ce SQL (il remplace tout le catalogue).
// Le même bloc est recopié dans securite_1_ajouts.sql (section « catalogue »).
const fs = require('fs'), path = require('path'), vm = require('vm');
const src = fs.readFileSync(path.join(__dirname, '..', 'index.html'), 'utf8');
const cut = (a, b) => { const i = src.indexOf(a), j = src.indexOf(b, i); if (i < 0 || j < 0) throw new Error('bloc introuvable : ' + a); return src.slice(i, j); };
const code = cut('const XP_LVL', 'const SITE_URL') + '\n' + cut('const CHAL=[', 'function dayKey');
const ctx = {};
vm.runInNewContext(code + '\n;this.R={XP_LVL,PASS_TIERS,EMOTE_DEF,SKINS,WRAPS,CARSKINS,PICKS,GUNSKINS,GACHAS,GACHA_COST,GACHA_W,GACHA_MAIN_W,SEASONS,buildPass,CHAL};', ctx);
const R = ctx.R, q = s => "'" + String(s).replace(/'/g, "''") + "'";
const items = [];
const add = (kind, src) => { for (const id in src) { const it = src[id];
  const shop = it.price && !it.secret && !it.staffOnly && !it.gacha ? it.price : null;
  items.push(`(${q(kind + ':' + id)},${shop || 'null'},${it.base || id === 'base' ? 'true' : 'false'},${it.staffOnly ? 'true' : 'false'})`); } };
add('skin', R.SKINS); add('wrap', R.WRAPS); add('pick', R.PICKS); add('gunskin', R.GUNSKINS); add('car', R.CARSKINS); add('emote', R.EMOTE_DEF);
const gacha = [];
for (const g of R.GACHAS) { gacha.push(`(${q(g.id)},${q(g.main)},${R.GACHA_MAIN_W})`); for (const k of g.pool) gacha.push(`(${q(g.id)},${q(k)},${R.GACHA_W})`); }
const seasons = [], pass = [];
for (const s of R.SEASONS) { seasons.push(`(${s.n},${q(s.from)})`); const P = R.buildPass(s);
  for (let t = 1; t <= R.PASS_TIERS; t++) { const r = P[t] || { coins: 100 };
    pass.push(`(${s.n},${t},${r.coins || 0},${r.skin ? q('skin:' + r.skin) : r.wrap ? q('wrap:' + r.wrap) : 'null'})`); } }
const daily = R.CHAL.map(c => `(${q(c.id)},${c.xp})`);
const out = [
  '-- ---------- catalogue (généré par supabase/catalogue_gen.cjs depuis index.html : ne pas modifier à la main) ----------',
  'delete from private.cat_gacha; delete from private.cat_pass; delete from private.cat_seasons; delete from private.cat_daily; delete from private.cat_items;',
  'insert into private.cat_items(item, price, base, staff_only) values\n  ' + items.join(',\n  ') + ';',
  'insert into private.cat_gacha(gacha, item, weight) values\n  ' + gacha.join(',\n  ') + ';',
  'insert into private.cat_seasons(season, starts) values ' + seasons.join(', ') + ';',
  'insert into private.cat_pass(season, tier, coins, item) values\n  ' + pass.join(',\n  ') + ';',
  'insert into private.cat_daily(chal, xp) values ' + daily.join(', ') + ';',
  `-- coût d'un tirage de Gacha : ${R.GACHA_COST} coquillages (constante dans public.gacha_pull)`,
  '-- ---------- fin du catalogue ----------'];
process.stdout.write(out.join('\n') + '\n');
