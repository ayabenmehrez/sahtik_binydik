-- « Disponible maintenant » (cahier §4.2) et horaires du médecin (§7).
-- Le client ne lit ni horaire_travail ni indisponibilite : ces fonctions ne donnent que le résultat.

-- Une ligne par professionnel vérifié.
create or replace function public.professionnels_disponibles()
returns table (id uuid, disponible boolean)
language sql stable security definer set search_path = '' as $$
  with t as (select now() as n, (now() at time zone 'Africa/Tunis') as l)
  -- médecin : dans une plage de travail, avec accueil sans rendez-vous ou un créneau libre dans les 2 heures
  select m.id, exists (
           select 1 from public.horaire_travail h
            where h.professionnel_id = m.id
              and h.jour = extract(isodow from t.l)::int
              and t.l::time >= h.heure_debut and t.l::time < h.heure_fin
              and not exists (select 1 from public.indisponibilite i
                               where i.professionnel_id = m.id and t.n >= i.debut and t.n < i.fin)
              and (h.mode = 'sans_rendez_vous' or exists (
                   select 1
                     from public.horaire_travail g
                    cross join lateral generate_series(
                        ((t.l::date + g.heure_debut) at time zone 'Africa/Tunis'),
                        (((t.l::date + g.heure_fin) at time zone 'Africa/Tunis')
                           - make_interval(mins => m.duree_consultation_min)),
                        make_interval(mins => m.duree_consultation_min)) as c(d)
                    where g.professionnel_id = m.id and g.mode = 'sur_rendez_vous' and g.jour = h.jour
                      and c.d >= t.n and c.d <= t.n + interval '2 hours'
                      and not exists (select 1 from public.indisponibilite i
                                       where i.professionnel_id = m.id
                                         and tstzrange(i.debut, i.fin)
                                             && tstzrange(c.d, c.d + make_interval(mins => m.duree_consultation_min)))
                      and not exists (select 1 from public.rendez_vous r
                                       where r.medecin_id = m.id and r.statut = 'confirme'
                                         and tstzrange(r.debut, r.fin)
                                             && tstzrange(c.d, c.d + make_interval(mins => m.duree_consultation_min))))))
    from public.medecin m
    join public.profiles p on p.id = m.id and p.identite_verifiee and p.supprime_le is null
   cross join t
   where auth.uid() is not null
  union all
  -- infirmier : dans ses horaires, sans indisponibilité ni visite en cours
  select f.id, exists (
           select 1 from public.horaire_travail h
            where h.professionnel_id = f.id
              and h.jour = extract(isodow from t.l)::int
              and t.l::time >= h.heure_debut and t.l::time < h.heure_fin)
         and not exists (select 1 from public.indisponibilite i
                          where i.professionnel_id = f.id and t.n >= i.debut and t.n < i.fin)
         and not exists (select 1 from public.visite v
                          where v.infirmier_id = f.id
                            and (v.statut in ('en_route', 'en_cours')
                                 or (v.statut = 'planifiee' and t.n >= v.debut_prevu and t.n < v.fin_prevue)))
    from public.infirmier f
    join public.profiles p on p.id = f.id and p.identite_verifiee and p.supprime_le is null
   cross join t
   where auth.uid() is not null
$$;

-- Horaires habituels d'un médecin vérifié, sans ses indisponibilités.
create or replace function public.horaires_medecin(p_medecin_id uuid)
returns table (jour smallint, heure_debut time, heure_fin time, mode public.mode_horaire_travail)
language sql stable security definer set search_path = '' as $$
  select h.jour, h.heure_debut, h.heure_fin, h.mode
    from public.horaire_travail h
    join public.medecin m on m.id = h.professionnel_id
    join public.profiles p on p.id = m.id and p.identite_verifiee and p.supprime_le is null
   where m.id = p_medecin_id and auth.uid() is not null
   order by h.jour, h.heure_debut
$$;

revoke all on function public.professionnels_disponibles, public.horaires_medecin from public, anon, authenticated;
grant execute on function public.professionnels_disponibles, public.horaires_medecin to authenticated;
