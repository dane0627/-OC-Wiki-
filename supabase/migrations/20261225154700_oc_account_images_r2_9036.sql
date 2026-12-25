-- 9.0.36: 계정 문서 속 사진을 Cloudflare R2에 따로 보관하기 위한 준비.
-- 기존 저장 자료는 바꾸지 않는다. 새 화면이 사진을 분리해 저장할 때부터 쓰인다.
create schema if not exists oc_image9036;
revoke all on schema oc_image9036 from public,anon,authenticated;
create table if not exists oc_image9036.owners(uid uuid primary key, folder text not null unique default replace(gen_random_uuid()::text,'-',''), created_at timestamptz not null default now());
create table if not exists oc_image9036.files(uid uuid not null references oc_image9036.owners(uid) on delete cascade, name text not null check(name ~ '^[0-9a-f]{64}\.(jpg|png|webp|gif)$'), bytes integer not null check(bytes between 1 and 8388608), created_at timestamptz not null default now(), primary key(uid,name));
alter table oc_image9036.owners enable row level security;
alter table oc_image9036.files enable row level security;
revoke all on all tables in schema oc_image9036 from public,anon,authenticated;

create or replace function public.oc_image_claim9036(p_name text,p_bytes integer) returns jsonb
language plpgsql security definer set search_path to '' as $f$
declare u uuid:=auth.uid(); f text; mine bigint; everyone bigint;
begin
 if u is null or not exists(select 1 from auth.users x where x.id=u and x.email_confirmed_at is not null and coalesce(x.is_anonymous,false)=false and (x.banned_until is null or x.banned_until<now())) or not exists(select 1 from oc_sync_private8845.profiles pr where pr.uid=u) then return jsonb_build_object('ok',false,'error','login_required'); end if;
 if coalesce(p_name,'') !~ '^[0-9a-f]{64}\.(jpg|png|webp|gif)$' or p_bytes is null or p_bytes not between 1 and 8388608 then return jsonb_build_object('ok',false,'error','invalid'); end if;
 perform pg_advisory_xact_lock(hashtextextended(u::text,9036));
 insert into oc_image9036.owners(uid) values(u) on conflict do nothing;
 select o.folder into f from oc_image9036.owners o where o.uid=u;
 if exists(select 1 from oc_image9036.files x where x.uid=u and x.name=p_name) then return jsonb_build_object('ok',true,'folder',f); end if;
 select coalesce(sum(x.bytes),0) into mine from oc_image9036.files x where x.uid=u;
 if mine+p_bytes>20971520 then return jsonb_build_object('ok',false,'error','account_capacity'); end if;
 select coalesce(sum(x.bytes),0) into everyone from oc_image9036.files x;
 if everyone+p_bytes>8589934592 then return jsonb_build_object('ok',false,'error','capacity'); end if;
 insert into oc_image9036.files(uid,name,bytes) values(u,p_name,p_bytes);
 return jsonb_build_object('ok',true,'folder',f);
end $f$;
revoke all on function public.oc_image_claim9036(text,integer) from public,anon;
grant execute on function public.oc_image_claim9036(text,integer) to authenticated,service_role;

-- 계정이 이미 삭제된 경우에만 운영자가 사진 폴더 이름을 받아 지운다
create or replace function public.oc_image_drop9036(p_uid uuid,p_done boolean default false) returns text
language plpgsql security definer set search_path to '' as $f$
declare f text;
begin
 if not oc_operator.admin_session_allowed() then raise exception 'operator access denied' using errcode='42501'; end if;
 if exists(select 1 from auth.users x where x.id=p_uid) then return null; end if;
 select o.folder into f from oc_image9036.owners o where o.uid=p_uid;
 if p_done then delete from oc_image9036.owners o where o.uid=p_uid; end if;
 return f;
end $f$;
revoke all on function public.oc_image_drop9036(uuid,boolean) from public,anon;
grant execute on function public.oc_image_drop9036(uuid,boolean) to authenticated,service_role;

alter table oc_sync_private8845.snapshots add column if not exists img9036 boolean not null default false;
do $m$
declare d text; e text;
begin
 d:=pg_get_functiondef('public.oc_sync8845(jsonb)'::regprocedure);
 if position('img9036' in d)=0 then
  e:=replace(d,$q$'updated',max(x.updated_at)) from$q$,$q$'updated',max(x.updated_at),'img',coalesce(bool_or(x.img9036),false)) from$q$);
  if e=d then raise exception 'head patch'; end if; d:=e;
  e:=replace(d,$q$ select * into s from oc_sync_private8845.snapshots where uid=u;
 return jsonb_build_object('ok',true,'username'$q$,$q$ select * into s from oc_sync_private8845.snapshots where uid=u;
 if a='get' and coalesce(s.img9036,false) and p->>'img' is distinct from '1' then return jsonb_build_object('ok',false,'error','새 버전이 필요해요. 페이지를 새로고침해 주세요.'); end if;
 return jsonb_build_object('ok',true,'username'$q$);
  if e=d then raise exception 'get patch'; end if; d:=e;
  e:=replace(d,'snapshots(uid,revision,docs,deleted_pages91,bytes9019) values(u,1,d,marks,size9019)',$q$snapshots(uid,revision,docs,deleted_pages91,bytes9019,img9036) values(u,1,d,marks,size9019,position('ocimg9036:' in d::text)>0)$q$);
  if e=d then raise exception 'insert patch'; end if; d:=e;
  e:=replace(d,'bytes9019=excluded.bytes9019,updated_at=now()','bytes9019=excluded.bytes9019,img9036=excluded.img9036,updated_at=now()');
  if e=d then raise exception 'update patch'; end if;
  execute e;
 end if;
end $m$;
