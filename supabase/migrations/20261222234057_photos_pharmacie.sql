-- Deux colonnes pour les adresses des images
alter table public.pharmacie
  add column logo_url text,
  add column couverture_url text;

grant select (logo_url, couverture_url) on public.pharmacie to authenticated;
grant update (logo_url, couverture_url) on public.pharmacie to authenticated;

-- Espace de stockage : images visibles par leur lien, 5 Mo maximum
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('photos-pharmacie', 'photos-pharmacie', true, 5242880,
        array['image/jpeg', 'image/png', 'image/webp'])
on conflict (id) do nothing;

-- Chaque pharmacien ne gère que le dossier de SA pharmacie
create policy photos_ph_lecture on storage.objects for select to authenticated
  using (bucket_id = 'photos-pharmacie'
         and (storage.foldername(name))[1] = public.ma_pharmacie_id()::text);
create policy photos_ph_ajout on storage.objects for insert to authenticated
  with check (bucket_id = 'photos-pharmacie'
              and (storage.foldername(name))[1] = public.ma_pharmacie_id()::text);
create policy photos_ph_suppression on storage.objects for delete to authenticated
  using (bucket_id = 'photos-pharmacie'
         and (storage.foldername(name))[1] = public.ma_pharmacie_id()::text);