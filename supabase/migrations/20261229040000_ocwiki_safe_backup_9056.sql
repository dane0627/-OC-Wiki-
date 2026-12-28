-- 9.0.56 안전 백업
-- 1) 기기 저장소가 비거나 오래된 탭이 저장해도 서버 문서를 지우지 않는다. 본인이 지웠다는 표시(64자리 해시)가 있을 때만 지운다.
-- 2) 지우거나 덮어쓴 문서는 30일 동안 본인만 되살릴 수 있게 따로 보관한다.
-- 3) 쓰던 글(초안)도 계정에 비공개로 보관한다.
create table if not exists oc_sync_private8845.history9056(
 id bigint generated always as identity primary key,
 uid uuid not null references auth.users(id) on delete cascade,
 doc_id text not null, title text not null default '', typ text not null default '',
 kind text not null check(kind in ('gone','edit')),
 doc jsonb not null, bytes integer not null, imgs text[] not null default '{}',
 at timestamptz not null default now());
create index if not exists history9056_uid on oc_sync_private8845.history9056(uid,at desc);
create index if not exists history9056_doc on oc_sync_private8845.history9056(uid,doc_id,at desc);
create index if not exists history9056_at on oc_sync_private8845.history9056(at);
create table if not exists oc_sync_private8845.drafts9056(
 uid uuid primary key references auth.users(id) on delete cascade,
 rows jsonb not null check(jsonb_typeof(rows)='array'), bytes integer not null, imgs text[] not null default '{}',
 updated_at timestamptz not null default now());
create table if not exists oc_operator.sync_errors9056(day date not null,reason text not null,hits integer not null default 1,last_at timestamptz not null default now(),primary key(day,reason));
alter table oc_sync_private8845.history9056 enable row level security;
alter table oc_sync_private8845.drafts9056 enable row level security;
alter table oc_operator.sync_errors9056 enable row level security;
revoke all on oc_sync_private8845.history9056,oc_sync_private8845.drafts9056,oc_operator.sync_errors9056 from public,anon,authenticated;

create or replace function oc_sync_private8845.imgs9056(p text) returns text[] language sql immutable set search_path='' as $$
 select coalesce(array_agg(distinct m[1]),'{}'::text[]) from regexp_matches(p,'ocimg9036:([0-9a-f]{64}\.(?:jpg|png|webp|gif))','g') m $$;
create or replace function oc_sync_private8845.fail9056(p_reason text) returns jsonb language plpgsql set search_path='' as $$
begin
 begin insert into oc_operator.sync_errors9056(day,reason) values((now() at time zone 'Asia/Seoul')::date,left(p_reason,40)) on conflict(day,reason) do update set hits=oc_operator.sync_errors9056.hits+1,last_at=now(); exception when others then null; end;
 return jsonb_build_object('ok',false,'error',p_reason);
end $$;
revoke all on function oc_sync_private8845.imgs9056(text),oc_sync_private8845.fail9056(text) from public,anon,authenticated;

create or replace function public.oc_sync8845(p jsonb) returns jsonb language plpgsql security definer set search_path='' as $fn$
declare u uuid:=auth.uid(); a text:=p->>'action'; n text:=lower(btrim(p->>'username')); nick text:=btrim(p->>'nickname'); pr oc_sync_private8845.profiles%rowtype; s oc_sync_private8845.snapshots%rowtype; d jsonb; rev bigint; total bigint; size9019 bigint; marks jsonb; incoming jsonb; added jsonb; omitted jsonb; live_ids jsonb; h oc_sync_private8845.history9056%rowtype; lost integer;
begin
 if u is null or not exists(select 1 from auth.users where id=u and email_confirmed_at is not null and (banned_until is null or banned_until<now())) then return jsonb_build_object('ok',false,'error','verified_email_required'); end if;
 select * into pr from oc_sync_private8845.profiles where uid=u;
 if a='link' then
  if pr.uid is null then
   if n is null or n !~ '^[a-z0-9_-]{3,32}$' or nick is null or char_length(nick) not between 1 and 40 then return oc_sync_private8845.fail9056('invalid_profile'); end if;
   begin insert into oc_sync_private8845.profiles(uid,username,nickname) values(u,n,nick) returning * into pr;
   exception when unique_violation then select * into pr from oc_sync_private8845.profiles where uid=u; if pr.uid is null then return jsonb_build_object('ok',false,'error','duplicate_username'); end if; end;
  end if;
 end if;
 if pr.uid is null then return jsonb_build_object('ok',false,'error','not_linked'); end if;
 if a='head' then
  return (select jsonb_build_object('ok',true,'username',pr.username,'nickname',pr.nickname,'revision',coalesce(max(x.revision),0),'updated',max(x.updated_at),'img',coalesce(bool_or(x.img9036),false),
   'draft',(select g.updated_at from oc_sync_private8845.drafts9056 g where g.uid=u and jsonb_array_length(g.rows)>0)) from oc_sync_private8845.snapshots x where x.uid=u);
 elsif a in ('get','link') then
  select * into s from oc_sync_private8845.snapshots where uid=u;
  if a='get' and coalesce(s.img9036,false) and p->>'img' is distinct from '1' then return jsonb_build_object('ok',false,'error','새 버전이 필요해요. 페이지를 새로고침해 주세요.'); end if;
  return jsonb_build_object('ok',true,'username',pr.username,'nickname',pr.nickname,'revision',coalesce(s.revision,0),'docs',coalesce(s.docs,'[]'::jsonb),'deleted',coalesce(s.deleted_pages91,'{}'::jsonb),'updated',s.updated_at);
 elsif a='put' then
  d:=p->'docs';
  if d is null or jsonb_typeof(d)<>'array' then return oc_sync_private8845.fail9056('document_capacity'); end if;
  size9019:=octet_length(d::text);
  if size9019>8388608 then return oc_sync_private8845.fail9056('document_capacity'); end if;
  if jsonb_array_length(d)>3000 or exists(select 1 from jsonb_array_elements(d) x where jsonb_typeof(x)<>'object' or coalesce(x->>'id','') !~ '^[a-zA-Z0-9_-]{1,128}$' or coalesce(btrim(x->>'title'),'')='') then return oc_sync_private8845.fail9056('invalid_documents'); end if;
  if (select count(distinct x->>'id') from jsonb_array_elements(d) x)<>jsonb_array_length(d) then return oc_sync_private8845.fail9056('invalid_documents'); end if;
  if coalesce(p->>'revision','') !~ '^[0-9]{1,12}$' then return oc_sync_private8845.fail9056('invalid_revision'); end if;
  rev:=(p->>'revision')::bigint;
  perform pg_advisory_xact_lock(884502,hashtext(u::text));
  if position('ocimg9036:' in d::text)>0 and exists(select 1 from unnest(oc_sync_private8845.imgs9056(d::text)) w(f) where not exists(select 1 from storage.objects o where o.bucket_id='oc-image9038' and o.name=u::text||'/'||w.f)) then return jsonb_build_object('ok',false,'error','image_missing'); end if;
  select * into s from oc_sync_private8845.snapshots where uid=u;
  if rev<>coalesce(s.revision,0) then return jsonb_build_object('ok',false,'error','conflict'); end if;
  marks:=coalesce(s.deleted_pages91,'{}'::jsonb);
  incoming:=coalesce(p->'deleted','{}'::jsonb);
  if jsonb_typeof(incoming)<>'object' or octet_length(incoming::text)>4194304 then return oc_sync_private8845.fail9056('invalid_deletions'); end if;
  if exists(select 1 from jsonb_each(incoming) k where k.key !~ '^[a-zA-Z0-9_-]{1,128}$' or jsonb_typeof(k.value)<>'string' or (k.value#>>'{}') !~ '^([a-f0-9]{64})?$') then return oc_sync_private8845.fail9056('invalid_deletions'); end if;
  select coalesce(jsonb_object_agg(x->>'id',true),'{}'::jsonb) into live_ids from jsonb_array_elements(d) x;
  if exists(select 1 from jsonb_object_keys(marks) k(id) where live_ids ? k.id) then return jsonb_build_object('ok',false,'error','deleted_conflict'); end if;
  -- 지웠다는 표시 없이 빠진 문서가 있으면 저장하지 않는다. 기기는 conflict를 받으면 서버 문서를 내려받아 합친다.
  select count(*) into lost from jsonb_array_elements(coalesce(s.docs,'[]'::jsonb)) x where not(live_ids ? (x->>'id')) and coalesce(incoming->>(x->>'id'),'')='';
  if lost>0 then perform oc_sync_private8845.fail9056('guarded_loss'); return jsonb_build_object('ok',false,'error','conflict','kept',lost); end if;
  select coalesce(jsonb_object_agg(x->>'id',incoming->>(x->>'id')),'{}'::jsonb) into omitted from jsonb_array_elements(coalesce(s.docs,'[]'::jsonb)) x where not(live_ids ? (x->>'id'));
  select coalesce(jsonb_object_agg(k.key,k.value),'{}'::jsonb) into added from jsonb_each(incoming) k where not(live_ids ? k.key) and (k.value#>>'{}')<>'' and coalesce(marks->>k.key,'')='';
  marks:=marks||added||omitted;
  if octet_length(marks::text)>4194304 then return oc_sync_private8845.fail9056('deletion_capacity'); end if;
  if s.uid is not null and s.docs=d and s.deleted_pages91=marks then return jsonb_build_object('ok',true,'revision',s.revision,'updated',s.updated_at); end if;
  size9019:=size9019+octet_length(marks::text);
  select coalesce(sum(x.bytes9019),0) into total from oc_sync_private8845.snapshots x where x.uid<>u;
  if total+size9019>2147483648 or pg_database_size(current_database())>6442450944 then return oc_sync_private8845.fail9056('server_capacity'); end if;
  -- 바뀌기 전 문서를 남긴다: 지운 문서는 항상, 고친 문서는 6시간에 한 번
  if s.uid is not null then
   insert into oc_sync_private8845.history9056(uid,doc_id,title,typ,kind,doc,bytes,imgs)
   select u,o->>'id',left(coalesce(o->>'title',''),300),left(coalesce(o->>'type',''),40),case when w.x is null then 'gone' else 'edit' end,o,octet_length(o::text),oc_sync_private8845.imgs9056(o::text)
   from jsonb_array_elements(s.docs) o left join lateral (select x from jsonb_array_elements(d) x where x->>'id'=o->>'id') w on true
   where w.x is distinct from o and (w.x is null or not exists(select 1 from oc_sync_private8845.history9056 y where y.uid=u and y.doc_id=o->>'id' and y.kind='edit' and y.at>now()-interval '6 hours'));
  end if;
  insert into oc_sync_private8845.snapshots(uid,revision,docs,deleted_pages91,bytes9019,img9036) values(u,1,d,marks,size9019,position('ocimg9036:' in d::text)>0) on conflict(uid) do update set revision=oc_sync_private8845.snapshots.revision+1,docs=excluded.docs,deleted_pages91=excluded.deleted_pages91,bytes9019=excluded.bytes9019,img9036=excluded.img9036,updated_at=now() returning * into s;
  return jsonb_build_object('ok',true,'revision',s.revision,'updated',s.updated_at);
 elsif a='draft_put' then
  d:=p->'rows';
  if d is null or jsonb_typeof(d)<>'array' or jsonb_array_length(d)>50 or octet_length(d::text)>8388608 then return oc_sync_private8845.fail9056('draft_capacity'); end if;
  perform pg_advisory_xact_lock(884502,hashtext(u::text));
  if exists(select 1 from unnest(oc_sync_private8845.imgs9056(d::text)) w(f) where not exists(select 1 from storage.objects o where o.bucket_id='oc-image9038' and o.name=u::text||'/'||w.f)) then return jsonb_build_object('ok',false,'error','image_missing'); end if;
  insert into oc_sync_private8845.drafts9056(uid,rows,bytes,imgs) values(u,d,octet_length(d::text),oc_sync_private8845.imgs9056(d::text)) on conflict(uid) do update set rows=excluded.rows,bytes=excluded.bytes,imgs=excluded.imgs,updated_at=clock_timestamp();
  return (select jsonb_build_object('ok',true,'updated',case when jsonb_array_length(g.rows)>0 then g.updated_at end) from oc_sync_private8845.drafts9056 g where g.uid=u);
 elsif a='draft_get' then
  return coalesce((select jsonb_build_object('ok',true,'rows',g.rows,'updated',g.updated_at) from oc_sync_private8845.drafts9056 g where g.uid=u),jsonb_build_object('ok',true,'rows','[]'::jsonb,'updated',null));
 elsif a='history' then
  return jsonb_build_object('ok',true,'rows',coalesce((select jsonb_agg(jsonb_build_object('id',y.id,'doc',y.doc_id,'title',y.title,'type',y.typ,'kind',y.kind,'at',y.at) order by y.at desc,y.id desc) from (select * from oc_sync_private8845.history9056 where uid=u and at>now()-interval '30 days' order by at desc,id desc limit 200) y),'[]'::jsonb));
 elsif a='history_get' then
  select * into h from oc_sync_private8845.history9056 y where y.uid=u and y.id::text=p->>'id';
  if h.id is null then return jsonb_build_object('ok',false,'error','missing'); end if;
  return jsonb_build_object('ok',true,'docs',jsonb_build_array(h.doc),'kind',h.kind,'at',h.at);
 end if;
 return jsonb_build_object('ok',false,'error','invalid_action');
end $fn$;
revoke all on function public.oc_sync8845(jsonb) from public,anon;
grant execute on function public.oc_sync8845(jsonb) to authenticated;

-- 사진: 보관 중인 지난 문서와 초안이 쓰는 사진도 지우지 않는다. 계정마다 100MB, 2000장
create or replace function public.oc_image_unused9039(p_name text) returns boolean language plpgsql security definer set search_path='' as $fn$
declare u uuid:=auth.uid(); f text:=split_part(p_name,'/',2);
begin
 if u is null or coalesce(p_name,'') !~ ('^'||u::text||'/[0-9a-f]{64}\.(jpg|png|webp|gif)$') then return false; end if;
 perform pg_advisory_xact_lock(884502,hashtext(u::text));
 return not exists(select 1 from oc_sync_private8845.snapshots s where s.uid=u and position('ocimg9036:'||f in s.docs::text)>0)
  and not exists(select 1 from oc_sync_private8845.history9056 y where y.uid=u and f=any(y.imgs))
  and not exists(select 1 from oc_sync_private8845.drafts9056 g where g.uid=u and f=any(g.imgs));
end $fn$;
create or replace function public.oc_storage9039() returns jsonb language plpgsql stable security definer set search_path='' as $fn$
declare u uuid:=auth.uid(); r jsonb;
begin
 if u is null then return jsonb_build_object('ok',false,'error','login_required'); end if;
 with s as (select docs::text t, bytes9019 b from oc_sync_private8845.snapshots where uid=u),
 refs as (select unnest(oc_sync_private8845.imgs9056(s.t)) f from s union select unnest(y.imgs) from oc_sync_private8845.history9056 y where y.uid=u union select unnest(g.imgs) from oc_sync_private8845.drafts9056 g where g.uid=u),
 files as (select o.bucket_id k, o.name, coalesce((o.metadata->>'size')::bigint,0) z, o.created_at c from storage.objects o where o.bucket_id in ('oc-image9038','oc-sound9026') and o.owner_id=u::text),
 loose as (select name,z from files where k='oc-image9038' and c<now()-interval '10 minutes' and split_part(name,'/',2) not in (select f from refs))
 select jsonb_build_object('ok',true,
  'text',coalesce((select b from s),0),'textMax',8388608,
  'photos',(select count(*) from files where k='oc-image9038'),'photoBytes',(select coalesce(sum(z),0) from files where k='oc-image9038'),'photoMax',104857600,'photoCountMax',2000,
  'soundBytes',(select coalesce(sum(z),0) from files where k='oc-sound9026'),'soundMax',62914560,
  'unused',coalesce((select jsonb_agg(name) from loose),'[]'::jsonb),'unusedBytes',(select coalesce(sum(z),0) from loose)) into r;
 return r;
end $fn$;
create or replace function public.oc_image_ok9038() returns boolean language sql stable security definer set search_path='' as $fn$
 select auth.uid() is not null
  and exists(select 1 from auth.users where id=auth.uid() and email_confirmed_at is not null and coalesce(is_anonymous,false)=false and (banned_until is null or banned_until<now()))
  and (select count(*)<2000 and coalesce(sum((o.metadata->>'size')::bigint),0)<104857600 from storage.objects o where o.bucket_id='oc-image9038' and o.owner_id=auth.uid()::text)
  and (select coalesce(sum((o.metadata->>'size')::bigint),0)<21474836480 from storage.objects o where o.bucket_id in ('oc-image9038','oc-sound9026'))
$fn$;
