create or replace function public.inscrire_professionnel(
  p_user_id uuid, p_role public.role_profil, p_cin_hash text,
  p_nom text, p_prenom text, p_nom_cin text, p_prenom_cin text,
  p_diplome_langue text, p_intitule text, p_etablissement text,
  p_nom_extrait text, p_prenom_extrait text, p_date_obtention date
) returns text
language plpgsql security definer set search_path = '' as $$
declare
  v_role public.role_profil;
  v_verifiee boolean;
begin
  if p_role not in ('pharmacien','medecin','infirmier') then
    raise exception 'role_invalide';
  end if;

  -- verrou sur le profil : empêche deux inscriptions simultanées
  select role, identite_verifiee into v_role, v_verifiee
    from public.profiles where id = p_user_id and supprime_le is null for update;
  if not found then raise exception 'profil_introuvable'; end if;

  if v_role = p_role and v_verifiee then return 'ok'; end if;        -- réessai : déjà fait
  if v_role <> 'client' then return 'compte_non_vide'; end if;        -- autre rôle déjà attribué

  if exists (select 1 from public.profiles where cin_hash = p_cin_hash and id <> p_user_id) then
    return 'cin_deja_utilisee';
  end if;

  -- le compte doit être sans données (une adresse ou l'usage de l'IA ne bloquent pas)
  if exists (select 1 from public.reservation where client_id = p_user_id)
     or exists (select 1 from public.rendez_vous where client_id = p_user_id)
     or exists (select 1 from public.demande_soin where client_id = p_user_id)
     or exists (select 1 from public.alerte_retour_stock where client_id = p_user_id)
     or exists (select 1 from public.document_patient where client_id = p_user_id)
     or exists (select 1 from public.antecedent_medical where client_id = p_user_id)
     or exists (select 1 from public.dossier_medical d
                 where d.client_id = p_user_id
                   and (d.groupe_sanguin is not null or d.taille_cm is not null
                        or d.poids_kg is not null or coalesce(trim(d.notes), '') <> ''))
  then
    return 'compte_non_vide';
  end if;

  begin
    update public.profiles
       set role = p_role, nom = p_nom, prenom = p_prenom,
           nom_cin = p_nom_cin, prenom_cin = p_prenom_cin,
           cin_hash = p_cin_hash, identite_verifiee = true
     where id = p_user_id;

    insert into public.diplome_professionnel
      (profile_id, langue, intitule, etablissement, nom_extrait, prenom_extrait, date_obtention)
    values
      (p_user_id, p_diplome_langue, p_intitule, p_etablissement, p_nom_extrait, p_prenom_extrait, p_date_obtention);

    -- un compte a un seul rôle : on retire la fiche client (adresses et usage_ia suivent en cascade)
    delete from public.dossier_medical where client_id = p_user_id;
    delete from public.client where id = p_user_id;

    if p_role = 'pharmacien' then insert into public.pharmacien (id) values (p_user_id);
    elsif p_role = 'medecin' then insert into public.medecin (id) values (p_user_id);
    else insert into public.infirmier (id) values (p_user_id);
    end if;
  exception when unique_violation then
    return 'cin_deja_utilisee';          -- course entre deux inscriptions avec la même CIN
  end;

  return 'ok';
end $$;

-- Exécutable par le rôle de service uniquement (Edge Function)
revoke all on function public.inscrire_professionnel from public, anon, authenticated;
grant execute on function public.inscrire_professionnel to service_role;