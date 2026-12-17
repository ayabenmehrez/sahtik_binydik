-- ========== CHAQUE MINUTE : rendez-vous et soins ==========
create or replace function public.traiter_rdv_et_soins_echus() returns void
language plpgsql security definer set search_path = '' as $$
declare v_r record; v_v record;
begin
  -- 1. Rendez-vous sans réponse (médecin ou patient) : expiré, créneau libéré
  for v_r in
    select id, client_id, medecin_id from public.rendez_vous
     where statut in ('en_attente', 'contre_propose') and expire_le <= now()
       for update skip locked
  loop
    update public.proposition_creneau set statut = 'expiree'
     where rendez_vous_id = v_r.id and statut = 'en_attente';
    update public.rendez_vous set statut = 'expire', motif = 'sans_reponse' where id = v_r.id;
    perform public.notifier(v_r.client_id, 'rdv_expire', 'rendez_vous', v_r.id);
    perform public.notifier(v_r.medecin_id, 'rdv_expire', 'rendez_vous', v_r.id);
  end loop;

  -- 2. Rappel de rendez-vous : une seule fois, dans les 24 h qui précèdent,
  --    pour les rendez-vous pris au moins 24 h à l'avance
  for v_r in
    select r.id, r.client_id, r.medecin_id, r.debut from public.rendez_vous r
     where r.statut = 'confirme' and r.debut > now() and r.debut <= now() + interval '24 hours'
       and r.cree_le <= r.debut - interval '24 hours'
       and not exists (select 1 from public.notification n
                        where n.type = 'rdv_rappel' and n.reference_id = r.id)
       for update of r skip locked
  loop
    perform public.notifier(v_r.client_id, 'rdv_rappel', 'rendez_vous', v_r.id,
                            jsonb_build_object('debut', v_r.debut));
    perform public.notifier(v_r.medecin_id, 'rdv_rappel', 'rendez_vous', v_r.id,
                            jsonb_build_object('debut', v_r.debut));
  end loop;

  -- 3. Demandes de soin sans réponse : expirées, destinataires clos
  for v_r in
    select id, client_id from public.demande_soin
     where statut = 'en_attente' and expire_le <= now()
       for update skip locked
  loop
    update public.demande_soin_destinataire set reponse = 'clos'
     where demande_id = v_r.id and reponse in ('en_attente', 'contre_propose');
    update public.demande_soin set statut = 'expiree' where id = v_r.id;
    perform public.notifier(v_r.client_id, 'soin_expiree', 'demande_soin', v_r.id);
  end loop;

  -- 4. Visites jamais démarrées, 2 h après l'heure de fin prévue : annulées
  for v_v in
    select v.id, v.client_id, v.infirmier_id, v.demande_id from public.visite v
     where v.statut in ('planifiee', 'en_route')
       and v.fin_prevue + interval '2 hours' <= now()
       for update of v skip locked
  loop
    update public.visite set statut = 'annulee' where id = v_v.id;
    perform public.notifier(v_v.client_id, 'soin_annulee', 'visite', v_v.id,
                            jsonb_build_object('motif', 'visite_non_effectuee'));
    perform public.notifier(v_v.infirmier_id, 'soin_annulee', 'visite', v_v.id,
                            jsonb_build_object('motif', 'visite_non_effectuee'));
    -- plus aucune visite à venir : la demande est terminée si au moins une a eu lieu, sinon annulée
    if not exists (select 1 from public.visite
                    where demande_id = v_v.demande_id
                      and statut in ('planifiee', 'en_route', 'en_cours')) then
      update public.demande_soin
         set statut = case when exists (select 1 from public.visite
                                         where demande_id = v_v.demande_id and statut = 'realisee')
                           then 'terminee'::public.statut_demande_soin
                           else 'annulee'::public.statut_demande_soin end
       where id = v_v.demande_id and statut = 'acceptee';
    end if;
  end loop;
end $$;

revoke all on function public.traiter_rdv_et_soins_echus from public, anon, authenticated;

select cron.schedule('traiter-rdv-et-soins-echus', '* * * * *',
                     $$select public.traiter_rdv_et_soins_echus()$$);