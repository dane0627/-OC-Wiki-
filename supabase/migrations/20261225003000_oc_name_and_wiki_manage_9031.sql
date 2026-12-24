-- 9.0.31: 바꾼 이름을 내가 쓴 댓글·게시글·타임라인·공개 위키에 함께 적용하고,
-- 내 계정으로 올린 공개 위키를 다른 기기에서도 자동 갱신할 수 있게 한다.
-- 모든 변경은 로그인한 본인이 자기 이름을 바꿀 때, 본인이 쓴 항목에만 적용된다.
alter table oc_sync_private8845.profiles add column if not exists name_at9031 timestamptz;

create table if not exists oc_sync_private8845.old_names9031(
  uid uuid not null references auth.users(id) on delete cascade,
  name text not null check(char_length(name) between 1 and 40),
  created_at timestamptz not null default now(),
  primary key(uid,name));
alter table oc_sync_private8845.old_names9031 enable row level security;
revoke all on oc_sync_private8845.old_names9031 from public,anon,authenticated;

create table if not exists oc_social8894.manage9031(
  wiki uuid not null references public.oc_catalog8834(id) on delete cascade,
  hash bytea not null,
  uid uuid not null references auth.users(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key(wiki,hash));
alter table oc_social8894.manage9031 enable row level security;
revoke all on oc_social8894.manage9031 from public,anon,authenticated;

-- 계정 소유자가 새 기기에서 받은 관리 키인지 확인
create or replace function public.oc_manages9031(p_id uuid,p_hash bytea) returns boolean
language sql stable security definer set search_path to '' as $f$
 select exists(select 1 from oc_social8894.manage9031 g join oc_social8894.owners8897 o on o.wiki=g.wiki and o.uid=g.uid where g.wiki=p_id and g.hash=p_hash)
$f$;
revoke all on function public.oc_manages9031(uuid,bytea) from public,anon,authenticated;
grant execute on function public.oc_manages9031(uuid,bytea) to service_role;

create or replace function public.oc_name9031(p jsonb) returns jsonb
language plpgsql security definer set search_path to '' as $f$
declare u uuid:=auth.uid(); a text:=p->>'action'; nm text:=btrim(coalesce(p->>'name','')); pr oc_sync_private8845.profiles%rowtype;
 hs bytea[]; olds text[]; mine uuid[]; w jsonb; wid uuid; n int; c int:=0; m int:=0; b int:=0; r jsonb; cpname text;
begin
 if jsonb_typeof(p) is distinct from 'object' or octet_length(p::text)>65000 then return jsonb_build_object('ok',false,'error','invalid'); end if;
 if u is null or not exists(select 1 from auth.users x where x.id=u and x.email_confirmed_at is not null and coalesce(x.is_anonymous,false)=false and (x.banned_until is null or x.banned_until<now())) then return jsonb_build_object('ok',false,'error','login_required'); end if;
 select * into pr from oc_sync_private8845.profiles where uid=u;
 if pr.uid is null then return jsonb_build_object('ok',false,'error','not_linked'); end if;

 if a='get' then
  select cp.name into cpname from oc_release8846.creator_profiles cp where cp.uid=u and cp.visible;
  return jsonb_build_object('ok',true,'name',pr.nickname,'at',pr.name_at9031,'profile',cpname);
 end if;

 if a='wikis' then
  select coalesce(jsonb_agg(to_jsonb(x)),'[]'::jsonb) into r from (
   select ct.id,ct.link_key,ct.title,ct.document_index8840 documents,s.expires_at
   from oc_social8894.owners8897 o join public.oc_catalog8834 ct on ct.id=o.wiki join public.oc_shortshare8812 s on s.id=ct.id
   where o.uid=u and not ct.hidden and s.expires_at>now() order by ct.created_at desc limit 100) x;
  return jsonb_build_object('ok',true,'rows',r);
 end if;

 if a='grant' then
  if jsonb_typeof(p->'wikis') is distinct from 'array' or jsonb_array_length(p->'wikis')>100 then return jsonb_build_object('ok',false,'error','invalid'); end if;
  perform pg_advisory_xact_lock(hashtextextended(u::text,9031));
  r:='[]'::jsonb;
  for w in select value from jsonb_array_elements(p->'wikis') loop
   if coalesce(w->>'id','') !~ '^[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}$' or coalesce(w->>'manage','') !~ '^[A-Za-z0-9_-]{43}$' then continue; end if;
   wid:=(w->>'id')::uuid;
   if not exists(select 1 from oc_social8894.owners8897 o join public.oc_catalog8834 ct on ct.id=o.wiki where o.wiki=wid and o.uid=u and not ct.hidden) then continue; end if;
   insert into oc_social8894.manage9031(wiki,hash,uid) values(wid,sha256(convert_to(w->>'manage','UTF8')),u) on conflict do nothing;
   delete from oc_social8894.manage9031 g where g.wiki=wid and g.hash not in (select z.hash from oc_social8894.manage9031 z where z.wiki=wid order by z.created_at desc limit 20);
   r:=r||to_jsonb(wid::text);
  end loop;
  return jsonb_build_object('ok',true,'ids',r);
 end if;

 if a not in ('set','apply') or a is null then return jsonb_build_object('ok',false,'error','invalid'); end if;
 perform pg_advisory_xact_lock(hashtextextended(u::text,9031));
 select * into pr from oc_sync_private8845.profiles where uid=u for update;
 if a='set' then
  if char_length(nm) not between 1 and 40 then return jsonb_build_object('ok',false,'error','invalid'); end if;
  if nm<>pr.nickname and (select count(*) from oc_sync_private8845.old_names9031 o where o.uid=u and o.created_at>now()-interval '1 day')>=20 then return jsonb_build_object('ok',false,'error','limit'); end if;
  insert into oc_sync_private8845.old_names9031(uid,name) values(u,pr.nickname) on conflict do nothing;
  insert into oc_sync_private8845.old_names9031(uid,name) select u,left(btrim(cp.name),40) from oc_release8846.creator_profiles cp where cp.uid=u and btrim(cp.name)<>'' on conflict do nothing;
  if jsonb_typeof(p->'old')='array' then
   insert into oc_sync_private8845.old_names9031(uid,name) select distinct u,left(btrim(x),40) from (select value x from jsonb_array_elements_text(p->'old') limit 5) q where btrim(x)<>'' on conflict do nothing;
  end if;
  update oc_sync_private8845.profiles set nickname=nm,name_at9031=now() where uid=u;
  update oc_release8846.creator_profiles cp set name=nm where cp.uid=u and cp.name<>nm;
 else nm:=pr.nickname; end if;

 -- 이 계정이 쓴 것으로 확인되는 작성자 키
 select coalesce(array_agg(distinct h),'{}') into hs from (
  select ca.actor h from oc_release8846.creator_actors ca where ca.uid=u
  union select sha256(convert_to(t.value,'UTF8')) from jsonb_array_elements_text(case when jsonb_typeof(p->'actors')='array' then p->'actors' else '[]'::jsonb end) with ordinality t(value,o)
   where t.o<=5 and t.value ~ '^[A-Za-z0-9_-]{43}$' and not exists(select 1 from oc_release8846.creator_actors z where z.actor=sha256(convert_to(t.value,'UTF8')) and z.uid<>u)) q;
 -- 댓글 이름은 항상 계정 이름이었으므로 예전 이름으로 함께 인정한다
 select coalesce(array_agg(distinct x),'{}') into olds from (
  select o.name x from oc_sync_private8845.old_names9031 o where o.uid=u
  union select ms.author from public.oc_messages8834 ms where ms.owner_hash=any(hs) and (ms.kind='comment' or ms.parent_post is not null)) q where x<>nm;
 select coalesce(array_agg(distinct x),'{}') into mine from (
  select o.wiki x from oc_social8894.owners8897 o where o.uid=u
  union select cw.wiki from oc_release8846.creator_wikis cw where cw.uid=u
  union select s.id from jsonb_array_elements(case when jsonb_typeof(p->'wikis')='array' and jsonb_array_length(p->'wikis')<=100 then p->'wikis' else '[]'::jsonb end) e(v)
   join public.oc_shortshare8812 s on s.id::text=lower(e.v->>'id') and s.manage_hash=sha256(convert_to(coalesce(e.v->>'manage',''),'UTF8'))
   where not exists(select 1 from oc_social8894.owners8897 z where z.wiki=s.id and z.uid<>u)) q;

 update public.oc_messages8834 ms set author=nm where ms.owner_hash=any(hs) and ms.author<>nm and (ms.kind='comment' or ms.parent_post is not null or ms.author=any(olds));
 get diagnostics c=row_count;
 update public.oc_catalog8834 ct set author=nm where ct.id=any(mine) and ct.author<>nm and ct.author=any(olds);
 get diagnostics m=row_count;
 update oc_tl9014.posts t set author_name=nm where t.author_id=u and t.author_name<>nm;
 get diagnostics b=row_count;
 update oc_release8846.notice_comments8878 t set author=nm where t.uid=u and t.author=any(olds);
 get diagnostics n=row_count; c:=c+n;
 update public.oc_comments t set display_name=nm where t.author_id=u and t.display_name=any(olds);
 get diagnostics n=row_count; c:=c+n;
 update public.oc_wikis t set author=nm where t.owner_id=u and t.author=any(olds);
 get diagnostics n=row_count; m:=m+n;
 return jsonb_build_object('ok',true,'name',nm,'comments',c,'wikis',m,'posts',b);
end $f$;
revoke all on function public.oc_name9031(jsonb) from public,anon;
grant execute on function public.oc_name9031(jsonb) to authenticated,service_role;

-- 기존 관리 키 확인에 '내 계정으로 받은 키'를 더한다 (다른 내용은 그대로)
do $m$
declare d text; e text;
begin
 d:=pg_get_functiondef('public.oc_shortshare8812_api(text,uuid,text,text,integer)'::regprocedure);
 if position('oc_manages9031' in d)=0 then
  e:=replace(d,'where id=p_id and manage_hash=h and expires_at>now() for update','where id=p_id and (manage_hash=h or public.oc_manages9031(p_id,h)) and expires_at>now() for update');
  if e=d then raise exception 'shortshare patch'; end if; execute e;
 end if;
 d:=pg_get_functiondef('public.oc_community8834_legacy8839(jsonb)'::regprocedure);
 if position('oc_manages9031' in d)=0 then
  e:=replace(d,$q$where id=i and manage_hash=sha256(convert_to(p->>'manage','UTF8')) and expires_at>now()$q$,$q$where id=i and (manage_hash=sha256(convert_to(p->>'manage','UTF8')) or public.oc_manages9031(i,sha256(convert_to(p->>'manage','UTF8')))) and expires_at>now()$q$);
  if e=d then raise exception 'register patch'; end if; execute e;
 end if;
 d:=pg_get_functiondef('public.oc_community8834_api(jsonb)'::regprocedure);
 if position('oc_manages9031' in d)=0 then
  e:=replace(d,$q$where id=target and manage_hash=sha256(convert_to(p->>'manage','UTF8')) and expires_at>now()$q$,$q$where id=target and (manage_hash=sha256(convert_to(p->>'manage','UTF8')) or public.oc_manages9031(target,sha256(convert_to(p->>'manage','UTF8')))) and expires_at>now()$q$);
  if e=d then raise exception 'verify patch'; end if; execute e;
 end if;
end $m$;
