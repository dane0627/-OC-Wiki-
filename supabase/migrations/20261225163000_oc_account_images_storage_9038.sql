-- 9.0.38: 계정 문서 속 사진을 비공개 보관함(oc-image9038)에 나눠 저장한다. 기존 저장 자료는 바꾸지 않는다.
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types) values('oc-image9038','oc-image9038',false,8388608,array['image/jpeg','image/png','image/webp','image/gif']) on conflict (id) do nothing;

create or replace function public.oc_image_ok9038() returns boolean
language sql stable security definer set search_path to '' as $f$
 select auth.uid() is not null
  and exists(select 1 from auth.users where id=auth.uid() and email_confirmed_at is not null and coalesce(is_anonymous,false)=false and (banned_until is null or banned_until<now()))
  and (select count(*)<400 and coalesce(sum((o.metadata->>'size')::bigint),0)<31457280 from storage.objects o where o.bucket_id='oc-image9038' and o.owner_id=auth.uid()::text)
  and (select coalesce(sum((o.metadata->>'size')::bigint),0)<891289600 from storage.objects o where o.bucket_id in ('oc-image9038','oc-sound9026'))
$f$;
revoke all on function public.oc_image_ok9038() from public,anon;
grant execute on function public.oc_image_ok9038() to authenticated;

create policy oc_image9038_insert on storage.objects for insert to authenticated
 with check (bucket_id='oc-image9038' and name ~ ('^'||auth.uid()::text||'/[0-9a-f]{64}\.(jpg|png|webp|gif)$') and public.oc_image_ok9038());
create policy oc_image9038_select on storage.objects for select to authenticated
 using (bucket_id='oc-image9038' and (owner_id=auth.uid()::text or public.oc_sound_admin9026()));
create policy oc_image9038_delete on storage.objects for delete to authenticated
 using (bucket_id='oc-image9038' and public.oc_sound_admin9026());

-- 계정 삭제 뒤 운영자가 지울 사진 목록
create or replace function public.oc_image_names9038(p_uid uuid) returns jsonb
language plpgsql stable security definer set search_path to '' as $f$
begin
 if not coalesce(oc_operator.admin_session_allowed(),false) then raise insufficient_privilege; end if;
 return coalesce((select jsonb_agg(o.name) from storage.objects o where o.bucket_id='oc-image9038' and o.owner_id=p_uid::text),'[]'::jsonb);
end $f$;
revoke all on function public.oc_image_names9038(uuid) from public,anon;
grant execute on function public.oc_image_names9038(uuid) to authenticated,service_role;

-- 문서가 가리키는 사진이 보관함에 없으면 저장하지 않는다
do $m$
declare d text; e text;
begin
 d:=pg_get_functiondef('public.oc_sync8845(jsonb)'::regprocedure);
 if position('image_missing' in d)=0 then
  e:=replace(d,$q$ if coalesce(p->>'revision','') !~ '^[0-9]{1,12}$' then$q$,$q$ if position('ocimg9036:' in d::text)>0 and exists(select 1 from (select distinct m[1] f from regexp_matches(d::text,'ocimg9036:([0-9a-f]{64}\.(?:jpg|png|webp|gif))','g') m) w where not exists(select 1 from storage.objects o where o.bucket_id='oc-image9038' and o.name=u::text||'/'||w.f)) then return jsonb_build_object('ok',false,'error','image_missing'); end if;
 if coalesce(p->>'revision','') !~ '^[0-9]{1,12}$' then$q$);
  if e=d then raise exception 'put patch'; end if;
  execute e;
 end if;
end $m$;

-- 쓰지 않기로 한 R2 준비물 정리 (비어 있음)
drop function if exists public.oc_image_claim9036(text,integer);
drop function if exists public.oc_image_drop9036(uuid,boolean);
do $m$ begin
 if to_regclass('oc_image9036.files') is not null and not exists(select 1 from oc_image9036.files) then drop table oc_image9036.files; drop table oc_image9036.owners; drop schema oc_image9036; end if;
end $m$;
