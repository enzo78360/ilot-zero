-- =====================================================================================================
-- Sécurité, étape 2 : VERROUILLAGE (à appliquer quand le nouveau client est publié et que la 2.6.0 est abandonnée)
-- =====================================================================================================
-- Prérequis : securite_1_ajouts.sql appliqué. Après ce fichier, un client 2.6.0 ne peut plus sauvegarder sa progression,
-- ni utiliser un code cadeau ou réclamer un cadeau du staff, ni donner ses pouvoirs staff à un hôte 2.6.0.

-- A. Plus aucune écriture directe de la progression : seules les fonctions de la base (prefs_save, shop_buy, gacha_pull,
--    match_end, daily_claim, grants_claim, code_use, staff_self, prog_sync) la modifient.
revoke insert (progress), update (progress) on public.profiles from authenticated, anon;

-- E. mm_lobbies : le client ne choisit plus host ni updated_at (host = auth.uid() par défaut, updated_at forcé par la base)
revoke insert, update on public.mm_lobbies from authenticated, anon;
grant insert (code, game, mode, players), update (code, game, mode, players) on public.mm_lobbies to authenticated;

-- Anciennes fonctions remplacées par code_use, grants_claim et peer_token_claim / peer_tokens_check
-- (les garder ouvertes « consommerait » un code ou un cadeau sans rien donner à un ancien client)
revoke execute on function public.code_redeem(text), public.grant_claim(bigint),
  public.staff_peer_claim(text), public.staff_peers_check(text[]) from authenticated, anon, public;

-- H. chat_muted : seulement pour les joueurs dont l'hôte a vérifié le jeton (présents dans son salon)
create or replace function public.chat_muted(pseudos text[]) returns setof text
language sql stable security definer set search_path to '' as $$
  select p.pseudo from private.timeouts x join public.profiles p on p.id = x.user_id
  where x.until > now() and (select auth.uid()) is not null
    and exists (select 1 from private.peer_tokens t where t.uid = p.id and t.host = (select auth.uid())
                and t.used_at > now() - interval '12 hours')
    and lower(p.pseudo) = any (select lower(unnest(pseudos[1:40]))); $$;
revoke all on function public.chat_muted(text[]) from public, anon;
grant execute on function public.chat_muted(text[]) to authenticated;

-- D/I. Canaux Realtime : À FAIRE À LA MAIN dans le tableau de bord Supabase (ce n'est pas du SQL) :
--   Realtime → Settings → désactiver « Allow public access ». Seuls les canaux privés (politiques iz_sig_read /
--   iz_sig_write de l'étape 1) restent alors utilisables : plus d'écoute du canal d'un salon par un autre que son hôte,
--   plus de comptes bannis sur la mise en relation. Le repli PeerJS reste possible (il ne passe pas par Supabase).
