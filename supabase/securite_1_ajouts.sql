-- =====================================================================================================
-- Sécurité, étape 1 : AJOUTS SEULEMENT (sûr tout de suite, les clients 2.6.0 continuent de marcher)
-- =====================================================================================================
-- A. Économie décidée par la base : catalogue (prix, Gachas, passe, défis) + fonctions qui seules modifient
--    xp, coquillages et objets. Le nouveau client n'écrit plus jamais profiles.progress directement.
-- B/C. Jetons de connexion pour TOUS les joueurs : l'invité déclare un jeton lié au salon visé, l'hôte légitime
--    de ce salon (table private.rooms) le vérifie une seule fois dans les 2 minutes et reçoit le vrai pseudo
--    (et les pouvoirs staff). Ancien jeton staff durci (pas de réécriture, 2 min, lié au premier hôte qui le lit).
-- D/I. Salons : un code = un hôte (private.rooms), canaux Realtime privés réservés à l'hôte, comptes bannis refusés.
--    Les canaux publics des anciens clients marchent toujours (verrouillage : étape 2 + réglage du tableau de bord).
-- E. mm_lobbies : updated_at forcé par la base, players borné, code d'un autre hôte refusé, TRUNCATE retiré.
-- F/G/H. Hiérarchie du staff, codes_list, e-mails masqués, chat_muted réservé aux hôtes.
-- J. RLS activée (sans politique) sur les 9 tables du schéma private signalées par l'advisor.
-- Rien ici ne retire de droit utilisé par le client 2.6.0 (les révocations sont dans securite_2_verrouillage.sql).

-- ---------------------------------------------------------------------------------------------------
-- J. RLS sur les tables private (authenticated n'a aucun droit de table dessus : vérifié, aucun effet)
-- ---------------------------------------------------------------------------------------------------
alter table private.staff_emails enable row level security;
alter table private.settings enable row level security;
alter table private.bans enable row level security;
alter table private.friendships enable row level security;
alter table private.promo_codes enable row level security;
alter table private.promo_redemptions enable row level security;
alter table private.lobby_invites enable row level security;
alter table private.player_grants enable row level security;
alter table private.chat_reports enable row level security;

-- ---------------------------------------------------------------------------------------------------
-- Tables nouvelles
-- ---------------------------------------------------------------------------------------------------
create table if not exists private.cat_items (
  item text primary key check (item ~ '^(skin|wrap|pick|gunskin|car|emote):[a-z0-9_]{1,40}$'),
  price int check (price is null or price > 0),      -- prix en boutique (null : pas en vente)
  base boolean not null default false,                -- offert à tout le monde
  staff_only boolean not null default false);
create table if not exists private.cat_gacha (
  gacha text not null, item text not null references private.cat_items(item) on delete cascade,
  weight int not null check (weight > 0), primary key (gacha, item));
create table if not exists private.cat_seasons (season int primary key, starts date not null);
create table if not exists private.cat_pass (
  season int not null references private.cat_seasons(season) on delete cascade,
  tier int not null check (tier between 1 and 50), coins int not null default 0,
  item text references private.cat_items(item) on delete set null, primary key (season, tier));
create table if not exists private.cat_daily (chal text primary key, xp int not null check (xp between 0 and 5000));
-- parties (pour plafonner l'XP par partie et par heure : l'hôte P2P et le client ne sont pas fiables)
create table if not exists private.matches (
  id bigint generated always as identity primary key,
  user_id uuid not null references auth.users(id) on delete cascade,
  game text not null default 'br', started_at timestamptz not null default now(),
  ended_at timestamptz, xp int not null default 0);
create index if not exists matches_user_idx on private.matches(user_id, started_at desc);
create table if not exists private.daily_claims (
  user_id uuid not null references auth.users(id) on delete cascade, day date not null, chal text not null,
  xp int not null, created_at timestamptz not null default now(), primary key (user_id, day, chal));
-- salons : un code = un hôte, un hôte = un salon (tous les salons, publics ou privés)
create table if not exists private.rooms (
  code text primary key check (code ~ '^[A-Z0-9]{4}$'),
  host uuid not null unique references auth.users(id) on delete cascade,
  seen_at timestamptz not null default now());
-- jetons de connexion des joueurs (vérification du pseudo et des pouvoirs staff par l'hôte)
create table if not exists private.peer_tokens (
  token text primary key check (token ~ '^[a-z0-9]{24,64}$'),
  uid uuid not null references auth.users(id) on delete cascade,
  lobby text not null check (lobby ~ '^[A-Z0-9]{4}$'),
  created_at timestamptz not null default now(),
  host uuid references auth.users(id) on delete cascade, used_at timestamptz);
create index if not exists peer_tokens_uid on private.peer_tokens(uid);
create index if not exists peer_tokens_host on private.peer_tokens(host);
alter table private.staff_peers add column if not exists host uuid references auth.users(id) on delete cascade;

do $$ declare t text; begin
  foreach t in array array['cat_items','cat_gacha','cat_seasons','cat_pass','cat_daily','matches','daily_claims','rooms','peer_tokens'] loop
    execute format('alter table private.%I enable row level security', t);
    execute format('revoke all on private.%I from public, anon, authenticated', t);
  end loop;
end $$;

-- ---------------------------------------------------------------------------------------------------
-- Catalogue (généré par supabase/catalogue_gen.cjs depuis index.html)
-- ---------------------------------------------------------------------------------------------------
-- ---------- catalogue (généré par supabase/catalogue_gen.cjs depuis index.html : ne pas modifier à la main) ----------
delete from private.cat_gacha; delete from private.cat_pass; delete from private.cat_seasons; delete from private.cat_daily; delete from private.cat_items;
insert into private.cat_items(item, price, base, staff_only) values
  ('skin:base',null,true,false),
  ('skin:corsaire',800,false,false),
  ('skin:plongeur',800,false,false),
  ('skin:ombre',1200,false,false),
  ('skin:chevalier',1500,false,false),
  ('skin:cosmo',1500,false,false),
  ('skin:automate',2000,false,false),
  ('skin:pecheur',null,false,false),
  ('skin:surfeur',null,false,false),
  ('skin:volcan',null,false,false),
  ('skin:roi',null,false,false),
  ('skin:touriste',600,false,false),
  ('skin:explorateur',700,false,false),
  ('skin:sauveteur',900,false,false),
  ('skin:ninja',1100,false,false),
  ('skin:agent',1300,false,false),
  ('skin:coureur',1600,false,false),
  ('skin:viking',1800,false,false),
  ('skin:capitaine',2000,false,false),
  ('skin:glacier',2200,false,false),
  ('skin:astre',2500,false,false),
  ('skin:jardinier',600,false,false),
  ('skin:pompier',800,false,false),
  ('skin:medecin',800,false,false),
  ('skin:cowboy',1000,false,false),
  ('skin:arlequin',1200,false,false),
  ('skin:zombie',1400,false,false),
  ('skin:zsoldat',null,false,false),
  ('skin:samourai',1900,false,false),
  ('skin:fantome',2100,false,false),
  ('skin:pharaon',2400,false,false),
  ('skin:scaphandrier',null,false,false),
  ('skin:phare',null,false,false),
  ('skin:requin',null,false,false),
  ('skin:triton',null,false,false),
  ('skin:meduse',null,false,false),
  ('skin:corsabysse',null,false,false),
  ('skin:pieuvre',null,false,false),
  ('skin:abyssal',null,false,false),
  ('skin:kraken',null,false,false),
  ('skin:neptune',null,false,false),
  ('skin:mecha',2800,false,false),
  ('skin:staff',null,false,true),
  ('skin:samourai_dragon',null,false,false),
  ('skin:lutin',null,false,false),
  ('skin:patineur',null,false,false),
  ('skin:bucheron',null,false,false),
  ('skin:ours_polaire',null,false,false),
  ('skin:chasseur_neige',null,false,false),
  ('skin:aurore_boreale',null,false,false),
  ('skin:yeti',null,false,false),
  ('skin:reine_glace',null,false,false),
  ('skin:pere_hiver',null,false,false),
  ('skin:roi_hiver',null,false,false),
  ('skin:livreur_neon',null,false,false),
  ('skin:hacker',null,false,false),
  ('skin:dj_laser',null,false,false),
  ('skin:motard_neon',null,false,false),
  ('skin:pilote_drone',null,false,false),
  ('skin:ronin_neon',null,false,false),
  ('skin:hologramme',null,false,false),
  ('skin:androide',null,false,false),
  ('skin:synthwave',null,false,false),
  ('skin:empereur_neon',null,false,false),
  ('wrap:base',null,true,false),
  ('wrap:camo',400,false,false),
  ('wrap:glace',700,false,false),
  ('wrap:neon',900,false,false),
  ('wrap:lave',1200,false,false),
  ('wrap:or',1500,false,false),
  ('wrap:corail',null,false,false),
  ('wrap:bambou',null,false,false),
  ('wrap:galaxie',null,false,false),
  ('wrap:aurore',null,false,false),
  ('wrap:damier',500,false,false),
  ('wrap:tigre',600,false,false),
  ('wrap:pixel',700,false,false),
  ('wrap:carbone',800,false,false),
  ('wrap:sakura',900,false,false),
  ('wrap:marbre',1000,false,false),
  ('wrap:circuit',1300,false,false),
  ('wrap:arcenciel',1400,false,false),
  ('wrap:toxique',1600,false,false),
  ('wrap:dragon',2200,false,false),
  ('wrap:zebre',500,false,false),
  ('wrap:rouille',500,false,false),
  ('wrap:bonbon',600,false,false),
  ('wrap:jungle',700,false,false),
  ('wrap:ocean',900,false,false),
  ('wrap:hexa',1000,false,false),
  ('wrap:cristal',1300,false,false),
  ('wrap:flammes',1500,false,false),
  ('wrap:foudre',1800,false,false),
  ('wrap:bulles',null,false,false),
  ('wrap:algue',null,false,false),
  ('wrap:sable',null,false,false),
  ('wrap:phareraye',null,false,false),
  ('wrap:lagon',null,false,false),
  ('wrap:peau_requin',null,false,false),
  ('wrap:perle',null,false,false),
  ('wrap:recif',null,false,false),
  ('wrap:plancton',null,false,false),
  ('wrap:meduse_w',null,false,false),
  ('wrap:courant',null,false,false),
  ('wrap:tentacules',null,false,false),
  ('wrap:ecailles',null,false,false),
  ('wrap:tresor',null,false,false),
  ('wrap:abysse',null,false,false),
  ('wrap:cyber',2400,false,false),
  ('wrap:flocon',null,false,false),
  ('wrap:givre',null,false,false),
  ('wrap:sapin',null,false,false),
  ('wrap:sucre_orge',null,false,false),
  ('wrap:neige',null,false,false),
  ('wrap:houx',null,false,false),
  ('wrap:chocolat',null,false,false),
  ('wrap:papier_cadeau',null,false,false),
  ('wrap:traineau',null,false,false),
  ('wrap:blizzard',null,false,false),
  ('wrap:guirlande',null,false,false),
  ('wrap:glace_noire',null,false,false),
  ('wrap:etoile_neige',null,false,false),
  ('wrap:aurore_w',null,false,false),
  ('wrap:cristal_glace',null,false,false),
  ('wrap:neon_rose',null,false,false),
  ('wrap:neon_bleu',null,false,false),
  ('wrap:grille_neon',null,false,false),
  ('wrap:asphalte_nuit',null,false,false),
  ('wrap:vapeur',null,false,false),
  ('wrap:laser',null,false,false),
  ('wrap:matrice',null,false,false),
  ('wrap:chrome_neon',null,false,false),
  ('wrap:glitch',null,false,false),
  ('wrap:pixel_neon',null,false,false),
  ('wrap:ville_nuit',null,false,false),
  ('wrap:uv',null,false,false),
  ('wrap:synth_w',null,false,false),
  ('wrap:plasma',null,false,false),
  ('wrap:neon_or',null,false,false),
  ('pick:base',null,true,false),
  ('pick:hache',700,false,false),
  ('pick:ancre',1300,false,false),
  ('pick:trident',2200,false,false),
  ('pick:karambit',null,false,false),
  ('gunskin:base',null,true,false),
  ('gunskin:distorsion',null,false,false),
  ('car:base',null,true,false),
  ('car:rebeca',null,false,false),
  ('emote:salut',null,true,false),
  ('emote:danse',null,true,false),
  ('emote:robot',null,true,false),
  ('emote:applaudir',300,false,false),
  ('emote:salut_militaire',500,false,false),
  ('emote:bras_croises',600,false,false),
  ('emote:flexions',null,false,false),
  ('emote:rire',900,false,false),
  ('emote:victoire',null,false,false),
  ('emote:vague',1100,false,false),
  ('emote:guitare',1600,false,false),
  ('emote:feu_artifice',null,false,false);
insert into private.cat_gacha(gacha, item, weight) values
  ('fete','emote:feu_artifice',3),
  ('fete','emote:flexions',10),
  ('fete','emote:victoire',10),
  ('fete','emote:applaudir',10),
  ('fete','emote:salut_militaire',10),
  ('fete','emote:bras_croises',10),
  ('fete','emote:rire',10),
  ('fete','emote:vague',10),
  ('fete','emote:guitare',10),
  ('fete','wrap:arcenciel',10),
  ('karambit','pick:karambit',3),
  ('karambit','pick:hache',10),
  ('karambit','pick:ancre',10),
  ('karambit','pick:trident',10),
  ('karambit','skin:ombre',10),
  ('karambit','skin:agent',10),
  ('karambit','skin:samourai',10),
  ('karambit','wrap:neon',10),
  ('karambit','wrap:cristal',10),
  ('karambit','wrap:cyber',10),
  ('zsoldat','skin:zsoldat',3),
  ('zsoldat','skin:zombie',10),
  ('zsoldat','skin:cowboy',10),
  ('zsoldat','skin:viking',10),
  ('zsoldat','skin:capitaine',10),
  ('zsoldat','wrap:camo',10),
  ('zsoldat','wrap:toxique',10),
  ('zsoldat','wrap:rouille',10),
  ('zsoldat','wrap:carbone',10),
  ('zsoldat','wrap:flammes',10),
  ('distorsion','gunskin:distorsion',3),
  ('distorsion','wrap:pixel',10),
  ('distorsion','wrap:circuit',10),
  ('distorsion','wrap:hexa',10),
  ('distorsion','wrap:carbone',10),
  ('distorsion','wrap:toxique',10),
  ('distorsion','wrap:foudre',10),
  ('distorsion','skin:coureur',10),
  ('distorsion','skin:mecha',10),
  ('distorsion','pick:trident',10);
insert into private.cat_seasons(season, starts) values (2,'2026-11-01'), (3,'2026-12-01'), (4,'2027-01-01');
insert into private.cat_pass(season, tier, coins, item) values
  (2,1,300,null),
  (2,2,0,'wrap:bulles'),
  (2,3,170,null),
  (2,4,0,'wrap:algue'),
  (2,5,0,'skin:scaphandrier'),
  (2,6,190,null),
  (2,7,0,'wrap:sable'),
  (2,8,200,null),
  (2,9,0,'wrap:phareraye'),
  (2,10,0,'skin:phare'),
  (2,11,220,null),
  (2,12,0,'wrap:lagon'),
  (2,13,230,null),
  (2,14,0,'wrap:peau_requin'),
  (2,15,0,'skin:requin'),
  (2,16,250,null),
  (2,17,0,'wrap:perle'),
  (2,18,260,null),
  (2,19,0,'wrap:recif'),
  (2,20,0,'skin:triton'),
  (2,21,280,null),
  (2,22,0,'wrap:plancton'),
  (2,23,290,null),
  (2,24,0,'wrap:meduse_w'),
  (2,25,0,'skin:meduse'),
  (2,26,310,null),
  (2,27,0,'wrap:courant'),
  (2,28,320,null),
  (2,29,320,null),
  (2,30,0,'skin:corsabysse'),
  (2,31,340,null),
  (2,32,0,'wrap:tentacules'),
  (2,33,350,null),
  (2,34,350,null),
  (2,35,0,'skin:pieuvre'),
  (2,36,370,null),
  (2,37,0,'wrap:ecailles'),
  (2,38,380,null),
  (2,39,380,null),
  (2,40,0,'skin:abyssal'),
  (2,41,400,null),
  (2,42,0,'wrap:tresor'),
  (2,43,410,null),
  (2,44,410,null),
  (2,45,0,'skin:kraken'),
  (2,46,430,null),
  (2,47,0,'wrap:abysse'),
  (2,48,440,null),
  (2,49,440,null),
  (2,50,0,'skin:neptune'),
  (3,1,300,null),
  (3,2,0,'wrap:flocon'),
  (3,3,170,null),
  (3,4,0,'wrap:givre'),
  (3,5,0,'skin:lutin'),
  (3,6,190,null),
  (3,7,0,'wrap:sapin'),
  (3,8,200,null),
  (3,9,0,'wrap:sucre_orge'),
  (3,10,0,'skin:patineur'),
  (3,11,220,null),
  (3,12,0,'wrap:neige'),
  (3,13,230,null),
  (3,14,0,'wrap:houx'),
  (3,15,0,'skin:bucheron'),
  (3,16,250,null),
  (3,17,0,'wrap:chocolat'),
  (3,18,260,null),
  (3,19,0,'wrap:papier_cadeau'),
  (3,20,0,'skin:ours_polaire'),
  (3,21,280,null),
  (3,22,0,'wrap:traineau'),
  (3,23,290,null),
  (3,24,0,'wrap:blizzard'),
  (3,25,0,'skin:chasseur_neige'),
  (3,26,310,null),
  (3,27,0,'wrap:guirlande'),
  (3,28,320,null),
  (3,29,320,null),
  (3,30,0,'skin:aurore_boreale'),
  (3,31,340,null),
  (3,32,0,'wrap:glace_noire'),
  (3,33,350,null),
  (3,34,350,null),
  (3,35,0,'skin:yeti'),
  (3,36,370,null),
  (3,37,0,'wrap:etoile_neige'),
  (3,38,380,null),
  (3,39,380,null),
  (3,40,0,'skin:reine_glace'),
  (3,41,400,null),
  (3,42,0,'wrap:aurore_w'),
  (3,43,410,null),
  (3,44,410,null),
  (3,45,0,'skin:pere_hiver'),
  (3,46,430,null),
  (3,47,0,'wrap:cristal_glace'),
  (3,48,440,null),
  (3,49,440,null),
  (3,50,0,'skin:roi_hiver'),
  (4,1,300,null),
  (4,2,0,'wrap:neon_rose'),
  (4,3,170,null),
  (4,4,0,'wrap:neon_bleu'),
  (4,5,0,'skin:livreur_neon'),
  (4,6,190,null),
  (4,7,0,'wrap:grille_neon'),
  (4,8,200,null),
  (4,9,0,'wrap:asphalte_nuit'),
  (4,10,0,'skin:hacker'),
  (4,11,220,null),
  (4,12,0,'wrap:vapeur'),
  (4,13,230,null),
  (4,14,0,'wrap:laser'),
  (4,15,0,'skin:dj_laser'),
  (4,16,250,null),
  (4,17,0,'wrap:matrice'),
  (4,18,260,null),
  (4,19,0,'wrap:chrome_neon'),
  (4,20,0,'skin:motard_neon'),
  (4,21,280,null),
  (4,22,0,'wrap:glitch'),
  (4,23,290,null),
  (4,24,0,'wrap:pixel_neon'),
  (4,25,0,'skin:pilote_drone'),
  (4,26,310,null),
  (4,27,0,'wrap:ville_nuit'),
  (4,28,320,null),
  (4,29,320,null),
  (4,30,0,'skin:ronin_neon'),
  (4,31,340,null),
  (4,32,0,'wrap:uv'),
  (4,33,350,null),
  (4,34,350,null),
  (4,35,0,'skin:hologramme'),
  (4,36,370,null),
  (4,37,0,'wrap:synth_w'),
  (4,38,380,null),
  (4,39,380,null),
  (4,40,0,'skin:androide'),
  (4,41,400,null),
  (4,42,0,'wrap:plasma'),
  (4,43,410,null),
  (4,44,410,null),
  (4,45,0,'skin:synthwave'),
  (4,46,430,null),
  (4,47,0,'wrap:neon_or'),
  (4,48,440,null),
  (4,49,440,null),
  (4,50,0,'skin:empereur_neon');
insert into private.cat_daily(chal, xp) values ('elim',300), ('degats',250), ('ramasser',200), ('voiture',250), ('top10',200), ('survie',250), ('recolte',220), ('largage',300);
-- coût d'un tirage de Gacha : 1000 coquillages (constante dans public.gacha_pull)
-- ---------- fin du catalogue ----------

-- ---------------------------------------------------------------------------------------------------
-- Outils internes de l'économie
-- ---------------------------------------------------------------------------------------------------
create or replace function private.me_ok() returns uuid
language plpgsql stable security definer set search_path to '' as $$
declare me uuid := (select auth.uid());
begin
  if me is null then raise exception 'connexion requise' using errcode = '42501'; end if;
  if private.is_banned(me) then raise exception 'compte suspendu' using errcode = '42501'; end if;
  return me;
end; $$;

-- nombre entier lu dans le JSON (borné à ±2 milliards : le client calcule en entiers 32 bits)
create or replace function private.jint(j jsonb, dflt bigint) returns bigint
language sql immutable set search_path to '' as $$
  select case when jsonb_typeof(j) = 'number'
    then greatest(-2000000000::numeric, least(2000000000::numeric, floor((j #>> '{}')::numeric)))::bigint else dflt end; $$;

-- liste d'objets d'une sorte : seulement ceux du catalogue, sans doublon, dans l'ordre
create or replace function private.jlist(a jsonb, k text) returns jsonb
language sql stable security definer set search_path to '' as $$
  select coalesce(jsonb_agg(to_jsonb(s.x) order by s.o), '[]'::jsonb) from (
    select e.x, min(e.o) as o
    from jsonb_array_elements_text(case when jsonb_typeof(a) = 'array' then a else '[]'::jsonb end) with ordinality as e(x, o)
    where exists (select 1 from private.cat_items i where i.item = k || ':' || e.x)
    group by e.x) s; $$;

-- saison du passe en cours (dates du client, heure de Paris)
create or replace function private.season_now() returns int
language sql stable security definer set search_path to '' as $$
  select coalesce(
    (select s.season from private.cat_seasons s where s.starts <= (now() at time zone 'Europe/Paris')::date order by s.starts desc limit 1),
    (select min(s.season) from private.cat_seasons s)); $$;

-- progression propre (même logique que cleanProf du client) ; la tenue staff n'existe que pour le staff
create or replace function private.prog_norm(p jsonb, u uuid) returns jsonb
language plpgsql stable security definer set search_path to '' as $$
declare
  d jsonb := case when jsonb_typeof(p) = 'object' then p else '{}'::jsonb end;
  fresh boolean := jsonb_typeof(d->'xp') is distinct from 'number';
  sk jsonb; wr jsonb; pk jsonb; gk jsonb; ca jsonb; em jsonb; sel jsonb; o jsonb;
  vskin text := d->>'skin'; vwrap text := d->>'wrap'; vpick text := d->>'pick'; vgun text := d->>'gunskin'; vcar text := d->>'car';
begin
  sk := private.jlist(d->'skins', 'skin') - 'staff';
  if not sk ? 'base' then sk := '["base"]'::jsonb || sk; end if;
  if private.rank_of(u) > 0 then sk := sk || '["staff"]'::jsonb; end if;
  wr := private.jlist(d->'wraps', 'wrap'); if not wr ? 'base' then wr := '["base"]'::jsonb || wr; end if;
  pk := private.jlist(d->'picks', 'pick'); if not pk ? 'base' then pk := '["base"]'::jsonb || pk; end if;
  gk := private.jlist(d->'gunskins', 'gunskin'); if not gk ? 'base' then gk := '["base"]'::jsonb || gk; end if;
  ca := private.jlist(d->'cars', 'car') - 'base';
  select coalesce(jsonb_agg(to_jsonb(split_part(i.item, ':', 2)) order by i.item), '[]'::jsonb) into em
    from private.cat_items i where i.base and i.item like 'emote:%';
  em := em || (private.jlist(d->'emotes', 'emote') - array(select jsonb_array_elements_text(em)));
  select coalesce(jsonb_agg(to_jsonb(s.x) order by s.o), '[]'::jsonb) into sel from (
    select e.x, min(e.o) as o
    from jsonb_array_elements_text(case when jsonb_typeof(d->'emoteSel') = 'array' then d->'emoteSel' else em end) with ordinality as e(x, o)
    where em ? e.x group by e.x order by min(e.o) limit 6) s;
  o := jsonb_build_object(
    'xp', greatest(0, private.jint(d->'xp', 0)),
    'coins', case when fresh then 500 else greatest(0, private.jint(d->'coins', 0)) end,
    'skins', sk, 'wraps', wr, 'picks', pk, 'gunskins', gk, 'cars', ca, 'emotes', em, 'emoteSel', sel,
    'skin', case when sk ? vskin then vskin else 'base' end,
    'wrap', case when wr ? vwrap then vwrap else 'base' end,
    'pick', case when pk ? vpick then vpick else 'base' end,
    'gunskin', case when gk ? vgun then vgun else 'base' end,
    'car', case when ca ? vcar then vcar else '' end,
    'claimed', greatest(1, private.jint(d->'claimed', 1)),
    'sxp', greatest(0, private.jint(d->'sxp', 0)),
    'pclaimed', greatest(0, private.jint(d->'pclaimed', 0)),
    'rev', greatest(0, private.jint(d->'rev', 0)));
  if jsonb_typeof(d->'season') = 'number' then o := o || jsonb_build_object('season', private.jint(d->'season', 0)); end if;
  if jsonb_typeof(d->'loadout') = 'object' and pg_column_size(d->'loadout') < 20000 then o := o || jsonb_build_object('loadout', d->'loadout'); end if;
  if jsonb_typeof(d->'daily') = 'object' and pg_column_size(d->'daily') < 4000 then o := o || jsonb_build_object('daily', d->'daily'); end if;
  return o;
end; $$;

-- récompenses du passe (même logique que claimRewards du client) ; la liste des récompenses reçues est mise dans _got
create or replace function private.prog_claim(d jsonb) returns jsonb
language plpgsql stable security definer set search_path to '' as $$
declare
  cur int := private.season_now(); vxp bigint := (d->>'xp')::bigint; vcoins bigint := (d->>'coins')::bigint;
  vsxp bigint; pc bigint; lv bigint; got jsonb := '[]'::jsonb; r record; k text; id text;
begin
  if cur is not null and (d->>'season' is null or (d->>'season')::int <> cur) then
    d := d || jsonb_build_object('season', cur, 'sxp', vxp, 'pclaimed', 0); end if;
  vsxp := least(coalesce((d->>'sxp')::bigint, vxp), vxp);
  pc := greatest(0, coalesce((d->>'pclaimed')::bigint, 0));
  lv := (vxp - vsxp) / 1000 + 1;
  d := d || jsonb_build_object('sxp', vsxp, 'claimed', greatest(coalesce((d->>'claimed')::bigint, 1), vxp / 1000 + 1));
  while pc < lv and pc < 50 loop
    pc := pc + 1;
    select p.coins, p.item into r from private.cat_pass p where p.season = cur and p.tier = pc;
    if not found then vcoins := vcoins + 100; got := got || jsonb_build_array(jsonb_build_object('coins', 100)); continue; end if;
    vcoins := vcoins + r.coins;
    if r.item is not null then
      k := split_part(r.item, ':', 1); id := split_part(r.item, ':', 2);
      if not coalesce(d->(k || 's') ? id, false) then d := jsonb_set(d, array[k || 's'], coalesce(d->(k || 's'), '[]'::jsonb) || to_jsonb(id)); end if;
      got := got || jsonb_build_array(jsonb_build_object(k, id));
    else got := got || jsonb_build_array(jsonb_build_object('coins', r.coins)); end if;
  end loop;
  if pc < lv then  -- passe terminé : 100 coquillages par niveau en plus
    vcoins := vcoins + 100 * (lv - pc); got := got || jsonb_build_array(jsonb_build_object('coins', 100 * (lv - pc))); pc := lv; end if;
  return d || jsonb_build_object('coins', least(vcoins, 2000000000), 'pclaimed', pc, '_got', got);
end; $$;

-- lit et verrouille la progression du joueur (crée la ligne de profil si besoin)
create or replace function private.prog_lock(u uuid) returns jsonb
language plpgsql security definer set search_path to '' as $$
declare p jsonb;
begin
  insert into public.profiles(id) values (u) on conflict (id) do nothing;
  select progress into p from public.profiles where id = u for update;
  return private.prog_norm(p, u);
end; $$;

-- enregistre (numéro de version « rev » +1 : le client ignore une réponse plus ancienne que ce qu'il a)
create or replace function private.prog_save(u uuid, d jsonb) returns jsonb
language plpgsql security definer set search_path to '' as $$
begin
  d := (d - '_got') || jsonb_build_object('rev', private.jint(d->'rev', 0) + 1);
  update public.profiles set progress = d, updated_at = now() where id = u;
  return d;
end; $$;

-- ajoute ou retire un objet de la liste de sa sorte
create or replace function private.prog_item(d jsonb, it text, add boolean) returns jsonb
language sql immutable set search_path to '' as $$
  select case
    when add and not coalesce(d->(split_part(it, ':', 1) || 's') ? split_part(it, ':', 2), false)
      then jsonb_set(d, array[split_part(it, ':', 1) || 's'], coalesce(d->(split_part(it, ':', 1) || 's'), '[]'::jsonb) || to_jsonb(split_part(it, ':', 2)))
    when not add then jsonb_set(d, array[split_part(it, ':', 1) || 's'], coalesce(d->(split_part(it, ':', 1) || 's'), '[]'::jsonb) - split_part(it, ':', 2))
    else d end; $$;

-- ---------------------------------------------------------------------------------------------------
-- A. Fonctions de l'économie appelées par le client
-- ---------------------------------------------------------------------------------------------------
-- progression à jour (connexion) : nettoyée, passe réclamé, tenue staff ajoutée ou retirée
create or replace function public.prog_sync() returns jsonb
language plpgsql security definer set search_path to '' as $$
declare me uuid := private.me_ok();
begin
  return private.prog_save(me, private.prog_claim(private.prog_lock(me)));
end; $$;

-- préférences seules (équipement, roue d'emotes, accessoires d'armes, progression des défis) ;
-- ce qui est équipé doit être possédé (sinon tenue de base), xp/coquillages/objets ne bougent pas
create or replace function public.prefs_save(p jsonb) returns jsonb
language plpgsql security definer set search_path to '' as $$
declare me uuid := private.me_ok(); d jsonb; k text;
begin
  if jsonb_typeof(p) is distinct from 'object' or pg_column_size(p) > 30000 then raise exception 'préférences invalides' using errcode = '22023'; end if;
  d := private.prog_lock(me);
  foreach k in array array['skin','wrap','car','pick','gunskin','emoteSel','loadout','daily'] loop
    if p ? k then d := jsonb_set(d, array[k], p->k); end if;
  end loop;
  return private.prog_save(me, private.prog_claim(private.prog_norm(d, me)));
end; $$;

-- achat en boutique : prix connu de la base
create or replace function public.shop_buy(p_item text) returns jsonb
language plpgsql security definer set search_path to '' as $$
declare me uuid := private.me_ok(); pr int; d jsonb;
begin
  select i.price into pr from private.cat_items i where i.item = p_item and i.price is not null and not i.staff_only;
  if pr is null then raise exception 'cet objet n''est pas en vente' using errcode = '22023'; end if;
  d := private.prog_claim(private.prog_lock(me));
  if coalesce(d->(split_part(p_item, ':', 1) || 's') ? split_part(p_item, ':', 2), false) then raise exception 'tu as déjà cet objet' using errcode = '22023'; end if;
  if (d->>'coins')::bigint < pr then raise exception 'pas assez de coquillages' using errcode = '22023'; end if;
  d := private.prog_item(d || jsonb_build_object('coins', (d->>'coins')::bigint - pr), p_item, true);
  return private.prog_save(me, d);
end; $$;

-- tirage de Gacha : 1000 coquillages, objet pas encore possédé, chances du catalogue (principal 3, autres 10)
create or replace function public.gacha_pull(p_gacha text) returns jsonb
language plpgsql security definer set search_path to '' as $$
declare me uuid := private.me_ok(); d jsonb; win text; rnd float8 := random();
begin
  if not exists (select 1 from private.cat_gacha g where g.gacha = p_gacha) then raise exception 'Gacha inconnu' using errcode = 'P0002'; end if;
  d := private.prog_claim(private.prog_lock(me));
  if (d->>'coins')::bigint < 1000 then raise exception 'pas assez de coquillages' using errcode = '22023'; end if;
  select s.item into win from (
    select g.item, sum(g.weight) over (order by g.item) as c, sum(g.weight) over () as t
    from private.cat_gacha g
    where g.gacha = p_gacha and not coalesce(d->(split_part(g.item, ':', 1) || 's') ? split_part(g.item, ':', 2), false)) s
  where s.c > rnd * s.t order by s.c limit 1;
  if win is null then raise exception 'Gacha terminé : tu as déjà tout' using errcode = '22023'; end if;
  d := private.prog_item(d || jsonb_build_object('coins', (d->>'coins')::bigint - 1000), win, true);
  return jsonb_build_object('item', win, 'progress', private.prog_save(me, d));
end; $$;

-- début de partie : la base note l'heure (l'XP de survie ne peut pas dépasser le temps réel écoulé)
create or replace function public.match_start(p_game text) returns bigint
language plpgsql security definer set search_path to '' as $$
declare me uuid := private.me_ok(); nid bigint;
begin
  if (select count(*) from private.matches m where m.user_id = me and m.started_at > now() - interval '1 hour') >= 60 then
    raise exception 'trop de parties, réessaie plus tard' using errcode = '54000'; end if;
  delete from private.matches m where m.user_id = me and m.started_at < now() - interval '2 days';
  update private.matches m set ended_at = now() where m.user_id = me and m.ended_at is null;
  insert into private.matches(user_id, game) values (me, case when p_game = 'zombie' then 'zombie' else 'br' end) returning id into nid;
  return nid;
end; $$;

-- fin de partie : chaque ligne d'XP est plafonnée selon le temps réel de la partie, 15 000 XP par partie,
-- 20 000 XP par heure glissante (hors défis du jour, comptés par daily_claim)
create or replace function public.match_end(p_match bigint, p_mx jsonb) returns jsonb
language plpgsql security definer set search_path to '' as $$
declare
  me uuid := private.me_ok(); m record; el int; zm boolean; cap jsonb; cr jsonb := '{}'::jsonb; k text; v jsonb;
  n bigint; tot bigint := 0; hr bigint; rb text; d jsonb; lv0 bigint; c0 bigint; got jsonb;
begin
  select * into m from private.matches x where x.id = p_match and x.user_id = me and x.ended_at is null for update;
  if not found then raise exception 'partie inconnue ou déjà comptée' using errcode = 'P0002'; end if;
  el := least(7200, extract(epoch from now() - m.started_at))::int; zm := m.game = 'zombie';
  cap := jsonb_build_object(
    'Éliminations', 120 * least(25, 2 + el / 10), 'Mises à terre', 40 * least(25, 2 + el / 10),
    'Réanimations', 75 * least(10, 1 + el / 30), 'Rappels', 150 * least(5, 1 + el / 60), 'Récolte', 150,
    'Zombies', case when zm then 15 * least(600, 5 + el / 2) else 0 end,
    'Survie', el, 'Survie aux zombies', case when zm then (el / 60) * 100 else 0 end,
    'Victoire', case when not zm and el >= 60 then 600 else 0 end,
    'Podium', case when not zm and el >= 60 then 250 else 0 end,
    'Bon classement', case when not zm and el >= 60 then 100 else 0 end);
  -- un seul bonus de classement (le plus haut demandé)
  rb := case when private.jint(p_mx->'Victoire', 0) > 0 then 'Victoire' when private.jint(p_mx->'Podium', 0) > 0 then 'Podium'
             when private.jint(p_mx->'Bon classement', 0) > 0 then 'Bon classement' end;
  for k, v in select e.key, e.value from jsonb_each(cap) e loop
    if k in ('Victoire', 'Podium', 'Bon classement') and k is distinct from rb then continue; end if;
    n := least(greatest(private.jint(case when jsonb_typeof(p_mx) = 'object' then p_mx->k end, 0), 0), (v #>> '{}')::bigint);
    if n > 0 then cr := cr || jsonb_build_object(k, n); tot := tot + n; end if;
  end loop;
  select coalesce(sum(x.xp), 0) into hr from private.matches x where x.user_id = me and x.ended_at > now() - interval '1 hour';
  tot := least(tot, 15000, greatest(0, 20000 - hr));
  update private.matches x set ended_at = now(), xp = tot where x.id = m.id;
  d := private.prog_claim(private.prog_lock(me));
  lv0 := (d->>'xp')::bigint / 1000 + 1; c0 := (d->>'coins')::bigint;
  d := private.prog_claim(d || jsonb_build_object('xp', least(2000000000, (d->>'xp')::bigint + tot)));
  got := d->'_got';
  d := private.prog_save(me, d);
  return jsonb_build_object('mx', cr, 'total', tot, 'lv0', lv0, 'lv1', (d->>'xp')::bigint / 1000 + 1,
    'coins', (d->>'coins')::bigint - c0, 'got', got, 'progress', d);
end; $$;

-- défi du jour terminé : XP du catalogue, 3 défis au plus par jour (heure de Paris), chacun une fois
create or replace function public.daily_claim(p_chal text) returns jsonb
language plpgsql security definer set search_path to '' as $$
declare me uuid := private.me_ok(); x int; dy date := (now() at time zone 'Europe/Paris')::date; d jsonb;
begin
  select c.xp into x from private.cat_daily c where c.chal = p_chal;
  if x is null then raise exception 'défi inconnu' using errcode = 'P0002'; end if;
  perform 1 from public.profiles where id = me for update;  -- sérialise les réclamations du joueur
  if (select count(*) from private.daily_claims c where c.user_id = me and c.day = dy) >= 3 then
    raise exception 'tes 3 défis du jour sont déjà comptés' using errcode = '22023'; end if;
  insert into private.daily_claims(user_id, day, chal, xp) values (me, dy, p_chal, x) on conflict do nothing;
  if not found then raise exception 'ce défi est déjà compté aujourd''hui' using errcode = '22023'; end if;
  d := private.prog_claim(private.prog_lock(me));
  d := private.prog_claim(d || jsonb_build_object('xp', least(2000000000, (d->>'xp')::bigint + x)));
  return jsonb_build_object('xp', x, 'got', d->'_got', 'progress', private.prog_save(me, d));
end; $$;

-- cadeaux du staff : réclamés et appliqués par la base, renvoyés au client pour les notifications
create or replace function public.grants_claim() returns jsonb
language plpgsql security definer set search_path to '' as $$
declare me uuid := private.me_ok(); d jsonb; g record; out jsonb := '[]'::jsonb; k text; st boolean := private.rank_of(me) > 0;
begin
  d := private.prog_lock(me);
  for g in select x.id, x.kind, x.amount, x.item, s.pseudo as by_pseudo
      from private.player_grants x left join public.profiles s on s.id = x.granted_by
      where x.user_id = me and x.claimed_at is null and (not private.is_owner_uid(me) or x.granted_by = me)
      order by x.id for update of x loop
    update private.player_grants set claimed_at = now() where id = g.id;
    if g.kind in ('item_add', 'item_remove') then
      if g.item is null or split_part(g.item, ':', 2) = 'base'
         or not exists (select 1 from private.cat_items i where i.item = g.item and (st or not i.staff_only)) then continue; end if;
      d := private.prog_item(d, g.item, g.kind = 'item_add');
    else
      k := case when g.kind like 'coins%' then 'coins' else 'xp' end;
      d := d || jsonb_build_object(k, least(2000000000, greatest(0, case when g.kind like '%_set' then g.amount else (d->>k)::bigint + g.amount end)));
    end if;
    out := out || jsonb_build_array(jsonb_build_object('kind', g.kind, 'amount', g.amount, 'item', g.item, 'by_pseudo', g.by_pseudo));
  end loop;
  if jsonb_array_length(out) = 0 then return jsonb_build_object('grants', out, 'progress', null); end if;
  return jsonb_build_object('grants', out, 'progress', private.prog_save(me, private.prog_claim(private.prog_norm(d, me))));
end; $$;

-- code cadeau : vérifié, consommé ET appliqué par la base (remplace code_redeem + application côté client)
create or replace function public.code_use(p_code text) returns jsonb
language plpgsql security definer set search_path to '' as $$
declare me uuid := private.me_ok(); c private.promo_codes; d jsonb;
begin
  select * into c from private.promo_codes where code = upper(trim(p_code)) for update;
  if not found then raise exception 'code inconnu' using errcode = 'P0002'; end if;
  if c.expires_at is not null and c.expires_at <= now() then raise exception 'ce code a expiré' using errcode = '22023'; end if;
  if c.max_uses is not null and c.uses >= c.max_uses then raise exception 'ce code n''est plus disponible' using errcode = '22023'; end if;
  if exists (select 1 from private.promo_redemptions where code = c.code and user_id = me) then raise exception 'tu as déjà utilisé ce code' using errcode = '22023'; end if;
  if c.reward_type not in ('coquillages', 'xp') and not exists (select 1 from private.cat_items i where i.item = c.reward_type and not i.staff_only) then
    raise exception 'objet inconnu : le jeu doit être mis à jour' using errcode = '22023'; end if;
  insert into private.promo_redemptions (code, user_id) values (c.code, me);
  update private.promo_codes set uses = uses + 1 where code = c.code;
  d := private.prog_claim(private.prog_lock(me));
  if c.reward_type = 'coquillages' then d := d || jsonb_build_object('coins', least(2000000000, (d->>'coins')::bigint + c.amount));
  elsif c.reward_type = 'xp' then d := d || jsonb_build_object('xp', least(2000000000, (d->>'xp')::bigint + c.amount));
  else d := private.prog_item(d, c.reward_type, true);
    if c.reward_type like 'car:%' then d := d || jsonb_build_object('car', split_part(c.reward_type, ':', 2)); end if;
  end if;
  return jsonb_build_object('reward_type', c.reward_type, 'amount', c.amount, 'progress', private.prog_save(me, private.prog_claim(d)));
end; $$;

-- pouvoirs staff sur son propre compte (menu Espace staff) : coquillages illimités, passe débloqué
create or replace function public.staff_self(p_what text) returns jsonb
language plpgsql security definer set search_path to '' as $$
declare me uuid := private.me_ok(); d jsonb;
begin
  if p_what = 'coins' then perform private.need_p('pw_coins');
  elsif p_what = 'xp' then perform private.need_p('pw_xp');
  else raise exception 'pouvoir inconnu' using errcode = '22023'; end if;
  d := private.prog_claim(private.prog_lock(me));
  if p_what = 'coins' then
    if (d->>'coins')::bigint >= 999999 then return d - '_got'; end if;
    d := d || jsonb_build_object('coins', 999999);
  else d := private.prog_claim(d || jsonb_build_object('xp', greatest((d->>'xp')::bigint, (d->>'sxp')::bigint + 49 * 1000)));
  end if;
  perform private.log(case when p_what = 'coins' then 'pouvoir staff : coquillages' else 'pouvoir staff : passe débloqué' end, me, '');
  return private.prog_save(me, d);
end; $$;

-- la tenue staff ne peut pas être gardée ni portée par un non-staff, même écrite directement par un ancien client
create or replace function private.profiles_guard() returns trigger
language plpgsql security definer set search_path to '' as $$
begin
  if new.role is distinct from 'staff' and jsonb_typeof(new.progress) = 'object' then
    if jsonb_typeof(new.progress->'skins') = 'array' and new.progress->'skins' ? 'staff' then
      new.progress := jsonb_set(new.progress, '{skins}', (new.progress->'skins') - 'staff'); end if;
    if new.progress->>'skin' = 'staff' then new.progress := jsonb_set(new.progress, '{skin}', '"base"'); end if;
  end if;
  return new;
end; $$;
drop trigger if exists profiles_staff_skin on public.profiles;
-- nommé après profiles_set_role : le rôle est déjà recalculé quand il s'exécute
create trigger profiles_staff_skin before insert or update of progress on public.profiles
  for each row execute function private.profiles_guard();

-- ---------------------------------------------------------------------------------------------------
-- D/I. Salons et canaux Realtime privés
-- ---------------------------------------------------------------------------------------------------
-- l'hôte réserve son code (refusé s'il est tenu par un autre hôte vu depuis moins de 5 min) ; rappelé à chaque présence
create or replace function public.room_claim(p_code text) returns boolean
language plpgsql security definer set search_path to '' as $$
declare me uuid := private.me_ok(); c text := upper(trim(coalesce(p_code, ''))); ok boolean;
begin
  if c !~ '^[A-Z0-9]{4}$' then raise exception 'code de salon invalide' using errcode = '22023'; end if;
  delete from private.rooms r where r.seen_at < now() - interval '5 minutes';
  delete from private.rooms r where r.host = me and r.code <> c;
  insert into private.rooms(code, host) values (c, me)
    on conflict (code) do update set seen_at = now() where private.rooms.host = excluded.host
    returning true into ok;
  return coalesce(ok, false);
end; $$;
-- libère son salon (seulement ce code : une ancienne demande arrivée en retard ne libère pas le nouveau salon)
create or replace function public.room_release(p_code text) returns void
language sql security definer set search_path to '' as $$
  delete from private.rooms where host = (select auth.uid()) and code = upper(trim(coalesce(p_code, ''))); $$;

-- règles des canaux de mise en relation (appelée par les politiques de realtime.messages)
--   iz-sig-ilotzero-v1-CODE : seul l'hôte du salon CODE l'écoute et y signale sa présence ; tout joueur non banni peut y
--                             déposer une demande de connexion (broadcast)
--   iz-sig-<uid sans tirets><aléa> : canal de réponse d'un invité ; seul cet invité l'écoute, seuls des hôtes y répondent
create or replace function private.rt_allowed(p_topic text, p_ext text, p_write boolean) returns boolean
language plpgsql stable security definer set search_path to '' as $$
declare me uuid := (select auth.uid()); h text;
begin
  if me is null or p_topic is null or private.is_banned(me) then return false; end if;
  if p_topic like 'iz-sig-ilotzero-v1-%' then
    if exists (select 1 from private.rooms r where r.host = me and 'iz-sig-ilotzero-v1-' || r.code = p_topic) then return true; end if;
    return p_write and p_ext = 'broadcast';
  end if;
  if p_ext is distinct from 'broadcast' then return false; end if;
  h := 'iz-sig-' || replace(me::text, '-', '');
  if not p_write then return left(p_topic, length(h)) = h and length(p_topic) >= length(h) + 8; end if;
  return p_topic ~ '^iz-sig-[0-9a-f]{32}[a-z0-9]{8,32}$' and exists (select 1 from private.rooms r where r.host = me);
end; $$;
drop policy if exists iz_sig_read on realtime.messages;
drop policy if exists iz_sig_write on realtime.messages;
create policy iz_sig_read on realtime.messages for select to authenticated
  using (private.rt_allowed((select realtime.topic()), extension, false));
create policy iz_sig_write on realtime.messages for insert to authenticated
  with check (private.rt_allowed((select realtime.topic()), extension, true));

-- ---------------------------------------------------------------------------------------------------
-- B/C. Jetons de connexion (pseudo vérifié + pouvoirs staff), pour tous les joueurs
-- ---------------------------------------------------------------------------------------------------
-- l'invité déclare un jeton tiré au hasard pour le salon qu'il rejoint (jamais réécrit)
create or replace function public.peer_token_claim(p_token text, p_lobby text) returns void
language plpgsql security definer set search_path to '' as $$
declare me uuid := private.me_ok();
begin
  if coalesce(p_token, '') !~ '^[a-z0-9]{24,64}$' or upper(coalesce(p_lobby, '')) !~ '^[A-Z0-9]{4}$' then
    raise exception 'jeton invalide' using errcode = '22023'; end if;
  delete from private.peer_tokens t where t.created_at < now() - interval '1 day' or (t.uid = me and t.host is null and t.token <> p_token);
  if (select count(*) from private.peer_tokens t where t.uid = me and t.created_at > now() - interval '10 minutes') >= 40 then
    raise exception 'trop de connexions, réessaie plus tard' using errcode = '54000'; end if;
  insert into private.peer_tokens(token, uid, lobby) values (p_token, me, upper(p_lobby)) on conflict (token) do nothing;
  if not found then raise exception 'jeton déjà utilisé' using errcode = '23505'; end if;
end; $$;

-- l'hôte vérifie les jetons reçus dans ses connexions : un jeton n'est accepté que par l'hôte du salon pour lequel il a été
-- déclaré, une seule fois, dans les 2 minutes ; ensuite il reste lié à cet hôte (re-vérification des pouvoirs, 12 h au plus).
-- Renvoie le vrai pseudo, le statut staff et les pouvoirs pw_* (["*"] pour le propriétaire). Les comptes bannis sont exclus.
create or replace function public.peer_tokens_check(p_tokens text[]) returns table(tok text, pseudo text, staff boolean, perms jsonb)
language plpgsql security definer set search_path to '' as $$
declare me uuid := (select auth.uid());
begin
  if me is null then return; end if;
  update private.peer_tokens t set host = me, used_at = now()
    where t.token = any(p_tokens[1:40]) and t.host is null and t.uid <> me and t.created_at > now() - interval '2 minutes'
      and exists (select 1 from private.rooms r where r.host = me and r.code = t.lobby);
  return query
    select t.token, p.pseudo, private.rank_of(t.uid) > 0,
      case when private.rank_of(t.uid) = 0 then null
           when private.is_owner_uid(t.uid) then '["*"]'::jsonb
           else coalesce((select jsonb_agg(x) from private.roles r, jsonb_array_elements_text(r.perms) x
                          where r.id = private.role_of(t.uid) and x like 'pw\_%'), '[]'::jsonb) end
    from private.peer_tokens t join public.profiles p on p.id = t.uid
    where t.token = any(p_tokens[1:40]) and t.host = me and t.used_at > now() - interval '12 hours'
      and p.pseudo is not null and not private.is_banned(t.uid);
end; $$;

-- ancien jeton staff (clients 2.6.0) durci : pas de réécriture d'un jeton existant, utilisable 2 min,
-- lié au premier hôte qui le vérifie (un hôte ne peut plus le rejouer dans un autre salon après l'avoir utilisé)
create or replace function public.staff_peer_claim(p_peer text) returns void
language plpgsql security definer set search_path to '' as $$
declare me uuid := (select auth.uid());
begin
  perform private.need(1);
  delete from private.staff_peers where uid = me or at < now() - interval '1 day';
  insert into private.staff_peers(peer, uid) values (p_peer, me) on conflict (peer) do nothing;
  if not found then raise exception 'jeton déjà utilisé' using errcode = '23505'; end if;
end; $$;
create or replace function public.staff_peers_check(p_peers text[]) returns table(peer text, perms jsonb)
language plpgsql security definer set search_path to '' as $$
declare me uuid := (select auth.uid());
begin
  if me is null then return; end if;
  update private.staff_peers s set host = me
    where s.peer = any(p_peers[1:40]) and s.host is null and s.uid <> me and s.at > now() - interval '2 minutes';
  return query select s.peer,
    case when private.is_owner_uid(s.uid) then '["*"]'::jsonb
      else coalesce((select jsonb_agg(x) from private.roles r, jsonb_array_elements_text(r.perms) x
        where r.id = private.role_of(s.uid) and x like 'pw\_%'), '[]'::jsonb) end
  from private.staff_peers s
  where s.peer = any(p_peers[1:40]) and s.host = me and s.at > now() - interval '12 hours' and private.rank_of(s.uid) > 0;
end; $$;

-- ---------------------------------------------------------------------------------------------------
-- E. mm_lobbies : la base décide de updated_at, borne players, refuse le code d'un autre hôte
-- ---------------------------------------------------------------------------------------------------
create or replace function private.mm_guard() returns trigger
language plpgsql security definer set search_path to '' as $$
declare me uuid := (select auth.uid());
begin
  if me is not null then
    if private.is_banned(me) then raise exception 'compte suspendu' using errcode = '42501'; end if;
    if exists (select 1 from private.rooms r where r.code = new.code and r.host <> new.host and r.seen_at > now() - interval '5 minutes') then
      raise exception 'ce code de salon appartient à un autre hôte' using errcode = '42501'; end if;
  end if;
  new.updated_at := now();
  new.players := greatest(1, least(25, coalesce(new.players, 1)));
  return new;
end; $$;
drop trigger if exists mm_lobbies_guard on public.mm_lobbies;
create trigger mm_lobbies_guard before insert or update on public.mm_lobbies for each row execute function private.mm_guard();
-- TRUNCATE ignore la RLS : personne côté client n'en a besoin
revoke truncate, trigger, references on public.mm_lobbies from authenticated, anon;

-- ---------------------------------------------------------------------------------------------------
-- F. Hiérarchie : on n'agit que sur soi-même ou sur un joueur de niveau strictement inférieur (le propriétaire peut tout)
-- ---------------------------------------------------------------------------------------------------
create or replace function private.target_or_self(p text) returns uuid
language plpgsql stable security definer set search_path to '' as $$
declare t uuid := private.uid_by_pseudo(p);
begin
  if t is null then raise exception 'aucun joueur avec ce pseudo' using errcode = 'P0002'; end if;
  if t = (select auth.uid()) then return t; end if;
  return private.target(p);
end; $$;

create or replace function public.staff_grant(target_pseudo text, p_kind text, p_amount integer) returns void
language plpgsql security definer set search_path to '' as $$
declare t uuid;
begin
  perform private.need_p('economy');
  t := private.target_or_self(target_pseudo);
  if p_kind not in ('coins_add', 'xp_add', 'coins_set', 'xp_set') then raise exception 'type de cadeau invalide' using errcode = '22023'; end if;
  if private.is_owner_uid(t) and t <> (select auth.uid()) then
    raise exception 'seul le propriétaire peut modifier son niveau et ses coquillages' using errcode = '42501'; end if;
  if p_kind in ('coins_set', 'xp_set') and p_amount < 0 then raise exception 'valeur négative impossible' using errcode = '22023'; end if;
  insert into private.player_grants (user_id, kind, amount, granted_by) values (t, p_kind, p_amount, (select auth.uid()));
  perform private.log('cadeau', t, p_kind || ' ' || p_amount);
end; $$;

create or replace function public.staff_item(target_pseudo text, p_item text, p_add boolean) returns void
language plpgsql security definer set search_path to '' as $$
declare t uuid;
begin
  perform private.need_p('inventory');
  t := private.target_or_self(target_pseudo);
  if p_item !~ '^(skin|wrap|pick|gunskin|car|emote):[a-z0-9_]{1,40}$' then raise exception 'objet invalide' using errcode = '22023'; end if;
  if p_item = 'skin:staff' then raise exception 'la tenue staff est réservée au staff' using errcode = '42501'; end if;
  if private.is_owner_uid(t) and t <> (select auth.uid()) then raise exception 'seul le propriétaire modifie son inventaire' using errcode = '42501'; end if;
  insert into private.player_grants (user_id, kind, amount, granted_by, item) values (t, case when p_add then 'item_add' else 'item_remove' end, 0, (select auth.uid()), p_item);
  perform private.log(case when p_add then 'objet donné' else 'objet retiré' end, t, p_item);
end; $$;

create or replace function public.staff_inventory(target_pseudo text)
returns table(skins jsonb, wraps jsonb, picks jsonb, cars jsonb, emotes jsonb, pending jsonb)
language plpgsql stable security definer set search_path to '' as $$
declare t uuid;
begin
  perform private.need_p('inventory');
  t := private.target_or_self(target_pseudo);
  return query select coalesce(p.progress->'skins', '[]'), coalesce(p.progress->'wraps', '[]'), coalesce(p.progress->'picks', '[]'),
      coalesce(p.progress->'cars', '[]'), coalesce(p.progress->'emotes', '[]'),
      coalesce((select jsonb_agg(jsonb_build_object('kind', g.kind, 'item', g.item) order by g.id) from private.player_grants g
                where g.user_id = t and g.claimed_at is null and g.item is not null), '[]')
    from public.profiles p where p.id = t;
end; $$;

create or replace function public.mod_note_add(target_pseudo text, p_note text) returns void
language plpgsql security definer set search_path to '' as $$
declare t uuid;
begin
  perform private.need_p('notes');
  t := private.target(target_pseudo);
  if coalesce(trim(p_note), '') = '' then raise exception 'note vide' using errcode = '22023'; end if;
  insert into private.player_notes(user_id, note, by_user) values (t, left(trim(p_note), 500), (select auth.uid()));
  perform private.log('note ajoutée', t, left(trim(p_note), 120));
end; $$;

-- on ne supprime que ses propres notes ou celles d'un membre de niveau inférieur
create or replace function public.mod_note_delete(nid bigint) returns void
language plpgsql security definer set search_path to '' as $$
declare t uuid; a uuid; me uuid := (select auth.uid());
begin
  perform private.need_p('notes');
  select n.user_id, n.by_user into t, a from private.player_notes n where n.id = nid;
  if not found then raise exception 'note introuvable' using errcode = 'P0002'; end if;
  if a is distinct from me and not private.is_owner_uid(me) and private.rank_of(a) >= private.rank_of(me) then
    raise exception 'impossible : note écrite par un membre de niveau égal ou supérieur au tien' using errcode = '42501'; end if;
  delete from private.player_notes where id = nid;
  perform private.log('note supprimée', t, '');
end; $$;

create or replace function public.mod_unban(target_pseudo text) returns void
language plpgsql security definer set search_path to '' as $$
declare t uuid;
begin
  perform private.need_p('ban');
  t := private.target(target_pseudo);
  delete from private.bans where user_id = t;
  perform private.log('débannissement', t, '');
end; $$;

-- ---------------------------------------------------------------------------------------------------
-- G. codes_list : pouvoir « codes » ; staff_list : e-mails visibles seulement avec le pouvoir « staff »
-- ---------------------------------------------------------------------------------------------------
create or replace function public.codes_list()
returns table(code text, reward_type text, amount integer, expires_at timestamptz, max_uses integer, uses integer)
language plpgsql stable security definer set search_path to '' as $$
begin
  perform private.need_p('codes');
  return query select c.code, c.reward_type, c.amount, c.expires_at, c.max_uses, c.uses from private.promo_codes c order by c.created_at desc;
end; $$;

create or replace function public.staff_list()
returns table(email text, name text, connected boolean, owner boolean, role_id bigint, role_name text, role_color text, role_level integer)
language plpgsql stable security definer set search_path to '' as $$
declare see boolean := private.can('staff');
begin
  perform private.need(1);
  return query
    select case when see then s.email else null end, p.name, (u.id is not null), s.email = (select value from private.settings where key = 'owner_email'),
           r.id, r.name, r.color, r.level
    from private.staff_emails s left join auth.users u on lower(u.email) = s.email left join public.profiles p on p.id = u.id
    left join private.roles r on r.id = s.role_id
    order by (s.email = (select value from private.settings where key = 'owner_email')) desc, r.level desc nulls last, s.added_at;
end; $$;

-- ---------------------------------------------------------------------------------------------------
-- H. chat_muted : seulement pour un joueur qui héberge un salon
-- ---------------------------------------------------------------------------------------------------
create or replace function public.chat_muted(pseudos text[]) returns setof text
language sql stable security definer set search_path to '' as $$
  select p.pseudo from private.timeouts x join public.profiles p on p.id = x.user_id
  where x.until > now() and (select auth.uid()) is not null
    and (exists (select 1 from private.rooms r where r.host = (select auth.uid()))
         or exists (select 1 from public.profiles h where h.id = (select auth.uid()) and h.lobby_code is not null))
    and lower(p.pseudo) = any (select lower(unnest(pseudos[1:40]))); $$;

-- ---------------------------------------------------------------------------------------------------
-- Droits : outils internes fermés, fonctions publiques réservées aux comptes connectés
-- ---------------------------------------------------------------------------------------------------
revoke all on function private.me_ok(), private.jint(jsonb, bigint), private.jlist(jsonb, text), private.season_now(),
  private.prog_norm(jsonb, uuid), private.prog_claim(jsonb), private.prog_lock(uuid), private.prog_save(uuid, jsonb),
  private.prog_item(jsonb, text, boolean), private.profiles_guard(), private.mm_guard(), private.target_or_self(text),
  private.rt_allowed(text, text, boolean) from public, anon, authenticated;
-- les politiques Realtime s'exécutent avec le rôle du joueur : il doit pouvoir appeler rt_allowed (et rien d'autre)
grant execute on function private.rt_allowed(text, text, boolean) to authenticated;
do $$ declare f text; begin
  foreach f in array array['prog_sync()','prefs_save(jsonb)','shop_buy(text)','gacha_pull(text)','match_start(text)','match_end(bigint,jsonb)',
    'daily_claim(text)','grants_claim()','code_use(text)','staff_self(text)','room_claim(text)','room_release(text)',
    'peer_token_claim(text,text)','peer_tokens_check(text[])','staff_peer_claim(text)','staff_peers_check(text[])',
    'staff_grant(text,text,integer)','staff_item(text,text,boolean)','staff_inventory(text)','mod_note_add(text,text)',
    'mod_note_delete(bigint)','mod_unban(text)','codes_list()','staff_list()','chat_muted(text[])'] loop
    execute format('revoke all on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
end $$;
