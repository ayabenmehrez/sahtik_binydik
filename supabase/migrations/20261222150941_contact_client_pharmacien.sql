create or replace function public.lire_contact_patient(p_client_id uuid)
returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare v_uid uuid := auth.uid(); v_soignant boolean; v_pharmacien boolean;
begin
  v_soignant := exists (select 1 from public.rendez_vous
                   where medecin_id = v_uid and client_id = p_client_id
                     and statut in ('confirme', 'termine', 'absent'))
       or exists (select 1 from public.visite
                   where infirmier_id = v_uid and client_id = p_client_id
                     and statut <> 'annulee');
  -- RG64 : réservation en cours, ou clôturée depuis 7 jours au plus
  v_pharmacien := exists (select 1 from public.reservation
                   where pharmacie_id = public.ma_pharmacie_id()
                     and client_id = p_client_id
                     and (statut in ('en_attente', 'confirmee')
                          or maj_le > now() - interval '7 days'));
  if not (v_soignant or v_pharmacien) then raise exception 'acces_refuse'; end if;
  return (select jsonb_build_object('nom', p.nom, 'prenom', p.prenom,
                   'telephone', p.telephone,
                   'whatsapp', case when v_soignant then p.whatsapp end)
            from public.profiles p where p.id = p_client_id);
end $$;