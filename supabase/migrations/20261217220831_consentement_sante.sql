create or replace function public.donner_consentement_sante() returns jsonb
language plpgsql security definer set search_path = '' as $$
begin
  if auth.uid() is null then raise exception 'non_authentifie'; end if;
  update public.profiles
     set consentement_sante_le = coalesce(consentement_sante_le, now())
   where id = auth.uid() and supprime_le is null;
  return jsonb_build_object('code', 'ok');
end $$;

revoke all on function public.donner_consentement_sante from public, anon, authenticated;
grant execute on function public.donner_consentement_sante to authenticated;