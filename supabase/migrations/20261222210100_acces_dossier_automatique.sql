-- Cahier §10.3 : l'accès au dossier est créé à la confirmation d'un rendez-vous ou à l'acceptation d'un soin,
-- et reste valable 30 jours après le rendez-vous ou la dernière visite. Le patient peut le révoquer.
-- Les rendez-vous et soins déjà confirmés avant cette migration ne sont pas modifiés.
create or replace function public.ouvrir_acces_dossier(
  p_client uuid, p_professionnel uuid, p_niveau public.niveau_acces, p_expire timestamptz
) returns void language plpgsql security definer set search_path = '' as $$
begin
  perform pg_advisory_xact_lock(hashtextextended(p_client::text, 2));     -- même verrou que accorder_acces
  -- accès déjà actif : prolongé, jamais raccourci
  update public.autorisation_acces_dossier
     set expire_le = greatest(expire_le, p_expire)
   where client_id = p_client and professionnel_id = p_professionnel and niveau = p_niveau
     and revoque_le is null and (expire_le is null or expire_le > now());
  if not found then
    insert into public.autorisation_acces_dossier (client_id, professionnel_id, niveau, expire_le)
    values (p_client, p_professionnel, p_niveau, p_expire);
  end if;
end $$;
revoke all on function public.ouvrir_acces_dossier from public, anon, authenticated;

create or replace function public.acces_apres_rendez_vous() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  perform public.ouvrir_acces_dossier(new.client_id, new.medecin_id, 'dossier_complet', new.fin + interval '30 days');
  return null;
end $$;
revoke all on function public.acces_apres_rendez_vous from public, anon, authenticated;
create trigger trg_rdv_acces_dossier after update of statut on public.rendez_vous
  for each row when (new.statut = 'confirme' and old.statut is distinct from new.statut)
  execute function public.acces_apres_rendez_vous();

-- confirmer_demande_soin crée les visites avant de passer la demande à « acceptee »
create or replace function public.acces_apres_soin() returns trigger
language plpgsql security definer set search_path = '' as $$
declare v_fin timestamptz;
begin
  select max(fin_prevue) into v_fin from public.visite where demande_id = new.id and statut <> 'annulee';
  perform public.ouvrir_acces_dossier(new.client_id, new.infirmier_id, 'instructions_soin',
                                      coalesce(v_fin, now()) + interval '30 days');
  return null;
end $$;
revoke all on function public.acces_apres_soin from public, anon, authenticated;
create trigger trg_soin_acces_dossier after update of statut on public.demande_soin
  for each row when (new.statut = 'acceptee' and old.statut is distinct from new.statut)
  execute function public.acces_apres_soin();
