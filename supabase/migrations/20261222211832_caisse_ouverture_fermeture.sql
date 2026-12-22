alter table public.pharmacie
  add column caisse_active boolean not null default true;
grant select (caisse_active) on public.pharmacie to authenticated;

create or replace function public.basculer_caisse(p_active boolean)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if public.ma_pharmacie_id() is null then raise exception 'non_pharmacien'; end if;
  update public.pharmacie set caisse_active = p_active
   where id = public.ma_pharmacie_id();
end $$;
revoke all on function public.basculer_caisse(boolean) from public, anon, authenticated;
grant execute on function public.basculer_caisse(boolean) to authenticated;

-- Caisse fermée : la clé est refusée, mais elle est conservée.
create or replace function public.verifier_cle_api(p_cle text) returns uuid
language sql stable security definer set search_path = '' as $$
  select id from public.pharmacie
   where active and caisse_active and api_key_hash is not null
     and api_key_hash = encode(sha256(convert_to(trim(p_cle), 'UTF8')), 'hex')
$$;