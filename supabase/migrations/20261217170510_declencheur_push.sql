-- Chaque nouvelle notification déclenche un appel asynchrone à l'Edge Function « envoyer-push ».
-- L'adresse et le secret sont lus dans le coffre (Vault) : rien de secret dans le dépôt.
-- Si le coffre n'est pas rempli, ou si l'appel échoue, la notification est créée quand même.
create or replace function public.envoyer_push_notification() returns trigger
language plpgsql security definer set search_path = '' as $$
declare v_url text; v_secret text;
begin
  select decrypted_secret into v_url from vault.decrypted_secrets where name = 'push_function_url';
  select decrypted_secret into v_secret from vault.decrypted_secrets where name = 'push_webhook_secret';
  if v_url is null or v_secret is null then return null; end if;
  perform net.http_post(
    url := v_url,
    headers := jsonb_build_object('Content-Type', 'application/json', 'x-webhook-secret', v_secret),
    body := jsonb_build_object('notification_id', new.id));
  return null;
exception when others then
  return null;
end $$;

revoke all on function public.envoyer_push_notification from public, anon, authenticated;

create trigger trg_notification_push after insert on public.notification
  for each row execute function public.envoyer_push_notification();