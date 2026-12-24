-- 9.0.26: sounds follow the account to other devices; search-published pages also appear in the public wiki feed.
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values('oc-sound9026','oc-sound9026',true,15728640,array['audio/*','video/mp4','video/webm'])
on conflict(id) do nothing;

create or replace function public.oc_sound_ok9026()
returns boolean language sql stable security definer set search_path to '' as $$
 select auth.uid() is not null
  and exists(select 1 from auth.users where id=auth.uid() and email_confirmed_at is not null and (banned_until is null or banned_until<now()))
  and (select count(*)<200 and coalesce(sum((o.metadata->>'size')::bigint),0)<62914560 from storage.objects o where o.bucket_id='oc-sound9026' and o.owner_id=auth.uid()::text)
  and (select coalesce(sum((o.metadata->>'size')::bigint),0)<838860800 from storage.objects o where o.bucket_id='oc-sound9026');
$$;
revoke all on function public.oc_sound_ok9026() from public,anon;
grant execute on function public.oc_sound_ok9026() to authenticated;

create or replace function public.oc_sound_admin9026()
returns boolean language sql stable security definer set search_path to '' as $$ select coalesce(oc_operator.admin_session_allowed(),false) $$;
revoke all on function public.oc_sound_admin9026() from public,anon;
grant execute on function public.oc_sound_admin9026() to authenticated;

create policy oc_sound9026_insert on storage.objects for insert to authenticated
 with check (bucket_id='oc-sound9026' and name ~ '^[a-z0-9]{32}\.[a-z0-9]{2,5}$' and public.oc_sound_ok9026());
create policy oc_sound9026_select on storage.objects for select to authenticated
 using (bucket_id='oc-sound9026' and (owner_id=auth.uid()::text or public.oc_sound_admin9026()));
create policy oc_sound9026_delete on storage.objects for delete to authenticated
 using (bucket_id='oc-sound9026' and (owner_id=auth.uid()::text or public.oc_sound_admin9026()));

-- Public feed of pages their authors already published to everyone. Pages also listed in the public wiki are left out so nothing shows twice.
create or replace function public.oc_searchfeed9026()
returns jsonb language sql stable security definer set search_path to '' as $$
 select jsonb_build_object('ok',true,'rows',coalesce((select jsonb_agg(to_jsonb(x)) from (
  select d.id,d.title,d.slug,d.updated_at,left(d.body,400) as excerpt from oc_group8861.search_docs8862 d
  where d.published and not exists(select 1 from public.oc_catalog8834 c join public.oc_shortshare8812 s using(id)
   where not c.hidden and s.expires_at>now() and c.document_index8840 @> jsonb_build_array(jsonb_build_object('id',d.source_id)))
  order by d.updated_at desc limit 1000)x),'[]'::jsonb));
$$;
revoke all on function public.oc_searchfeed9026() from public;
grant execute on function public.oc_searchfeed9026() to anon,authenticated;

-- Lets the operator gateway remove an account's sound files after the account itself is deleted.
create or replace function public.oc_sound_names9026(p_uid uuid)
returns jsonb language plpgsql stable security definer set search_path to '' as $$
begin
 if not coalesce(oc_operator.admin_session_allowed(),false) then raise insufficient_privilege; end if;
 return coalesce((select jsonb_agg(o.name) from storage.objects o where o.bucket_id='oc-sound9026' and o.owner_id=p_uid::text),'[]'::jsonb);
end $$;
revoke all on function public.oc_sound_names9026(uuid) from public,anon;
grant execute on function public.oc_sound_names9026(uuid) to authenticated;
