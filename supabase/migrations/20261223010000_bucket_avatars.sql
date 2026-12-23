-- Photos de profil des patients. Bucket public en lecture par URL ; chacun ne gère que son dossier.
-- Déjà créé en ligne le 2026-12-23 : ce fichier peut être rejoué sans erreur.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('avatars', 'avatars', true, 2097152, array['image/jpeg', 'image/png'])
on conflict (id) do update
  set public = excluded.public,
      file_size_limit = excluded.file_size_limit,
      allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists "avatars_lire_les_siens" on storage.objects;
create policy "avatars_lire_les_siens" on storage.objects
  for select to authenticated
  using (bucket_id = 'avatars' and (storage.foldername(name))[1] = (select auth.uid())::text);

drop policy if exists "avatars_ajouter_les_siens" on storage.objects;
create policy "avatars_ajouter_les_siens" on storage.objects
  for insert to authenticated
  with check (bucket_id = 'avatars' and (storage.foldername(name))[1] = (select auth.uid())::text);

drop policy if exists "avatars_supprimer_les_siens" on storage.objects;
create policy "avatars_supprimer_les_siens" on storage.objects
  for delete to authenticated
  using (bucket_id = 'avatars' and (storage.foldername(name))[1] = (select auth.uid())::text);
