-- 9.0.58 바뀐 문서만 주고받기, 어떤 경로로도 문서가 조용히 사라지지 않게 표 자체에 잠금
alter table oc_sync_private8845.snapshots add column if not exists revs9058 jsonb not null default '{}'::jsonb;
alter table oc_sync_private8845.snapshots add column if not exists floor9058 bigint not null default 0;
update oc_sync_private8845.snapshots set floor9058=revision where floor9058=0 and revs9058='{}'::jsonb;

create or replace function oc_sync_private8845.bare9058(p text) returns text language sql immutable set search_path='' as $$
 select regexp_replace(p,'data:image/[a-z]+;base64,[A-Za-z0-9+/=]+|ocimg9036:[0-9a-f]{64}\.[a-z]+','I','g') $$;

-- 저장 마무리: 용량 확인, 바뀌기 전 문서 보관, 문서마다 마지막으로 바뀐 판 기록
create or replace function oc_sync_private8845.store9058(u uuid,s oc_sync_private8845.snapshots,nd jsonb,marks jsonb) returns jsonb language plpgsql set search_path='' as $fn$
declare total bigint; sz bigint:=octet_length(nd::text)+octet_length(marks::text); rv bigint:=coalesce(s.revision,0)+1; revs jsonb; r oc_sync_private8845.snapshots%rowtype;
begin
 select coalesce(sum(x.bytes9019),0) into total from oc_sync_private8845.snapshots x where x.uid<>u;
 if total+sz>2147483648 or pg_database_size(current_database())>6442450944 then return oc_sync_private8845.fail9056('server_capacity'); end if;
 if s.uid is not null then
  insert into oc_sync_private8845.history9056(uid,doc_id,title,typ,kind,doc,bytes,imgs)
  select u,o->>'id',left(coalesce(o->>'title',''),300),left(coalesce(o->>'type',''),40),case when x is null then 'gone' else 'edit' end,o,octet_length(o::text),oc_sync_private8845.imgs9056(o::text)
  from jsonb_array_elements(s.docs) o left join jsonb_array_elements(nd) x on x->>'id'=o->>'id'
  where x is distinct from o and (x is null or (not exists(select 1 from oc_sync_private8845.history9056 y where y.uid=u and y.doc_id=o->>'id' and y.kind='edit' and y.at>now()-interval '6 hours')
   and case when position(';base64,' in o::text)>0 then oc_sync_private8845.bare9058(o::text)<>oc_sync_private8845.bare9058(x::text) else true end));
 end if;
 select coalesce(jsonb_object_agg(x->>'id',case when o is null or o is distinct from x then rv else coalesce((s.revs9058->>(x->>'id'))::bigint,s.floor9058) end),'{}'::jsonb) into revs
  from jsonb_array_elements(nd) x left join jsonb_array_elements(coalesce(s.docs,'[]'::jsonb)) o on o->>'id'=x->>'id';
 insert into oc_sync_private8845.snapshots(uid,revision,docs,deleted_pages91,bytes9019,img9036,revs9058,floor9058) values(u,1,nd,marks,sz,position('ocimg9036:' in nd::text)>0,revs,0)
 on conflict(uid) do update set revision=oc_sync_private8845.snapshots.revision+1,docs=excluded.docs,deleted_pages91=excluded.deleted_pages91,bytes9019=excluded.bytes9019,img9036=excluded.img9036,revs9058=excluded.revs9058,updated_at=now() returning * into r;
 return jsonb_build_object('ok',true,'revision',r.revision,'updated',r.updated_at,'n',jsonb_array_length(nd));
end $fn$;

-- 마지막 잠금: 앞으로 어떤 기능이 고장 나도, 본인이 지웠다는 표시 없이 문서가 빠지는 저장은 표가 거절한다
create or replace function oc_sync_private8845.lock9058() returns trigger language plpgsql set search_path='' as $fn$
begin
 if new.docs is distinct from old.docs and exists(select 1 from jsonb_array_elements(old.docs) o where not exists(select 1 from jsonb_array_elements(new.docs) x where x->>'id'=o->>'id') and coalesce(new.deleted_pages91->>(o->>'id'),'')='') then
  raise exception 'sync_guard: documents would disappear without a deletion mark' using errcode='P0001';
 end if;
 return new;
end $fn$;
create or replace trigger snapshots_lock9058 before update on oc_sync_private8845.snapshots for each row execute function oc_sync_private8845.lock9058();
revoke all on function oc_sync_private8845.bare9058(text),oc_sync_private8845.store9058(uuid,oc_sync_private8845.snapshots,jsonb,jsonb),oc_sync_private8845.lock9058() from public,anon,authenticated;

create or replace function public.oc_sync8845(p jsonb) returns jsonb language plpgsql security definer set search_path='' as $fn$
declare u uuid:=auth.uid(); a text:=p->>'action'; n text:=lower(btrim(p->>'username')); nick text:=btrim(p->>'nickname'); pr oc_sync_private8845.profiles%rowtype; s oc_sync_private8845.snapshots%rowtype; d jsonb; rev bigint; total bigint; size9019 bigint; marks jsonb; incoming jsonb; added jsonb; omitted jsonb; live_ids jsonb; h oc_sync_private8845.history9056%rowtype; lost integer; nd jsonb; since bigint;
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
 elsif a='link' then
  -- 연결할 때는 이름만 돌려준다. 문서는 바로 뒤의 맞추기에서 한 번만 받는다
  return jsonb_build_object('ok',true,'username',pr.username,'nickname',pr.nickname);
 elsif a='get' then
  select * into s from oc_sync_private8845.snapshots where uid=u;
  if coalesce(s.img9036,false) and p->>'img' is distinct from '1' then return jsonb_build_object('ok',false,'error','새 버전이 필요해요. 페이지를 새로고침해 주세요.'); end if;
  if s.uid is not null and coalesce(p->>'since','') ~ '^[0-9]{1,12}$' then
   since:=(p->>'since')::bigint;
   if since>=s.floor9058 and since<=s.revision then
    return jsonb_build_object('ok',true,'partial',true,'username',pr.username,'nickname',pr.nickname,'revision',s.revision,
     'docs',(select coalesce(jsonb_agg(x order by n0),'[]'::jsonb) from jsonb_array_elements(s.docs) with ordinality t(x,n0) where coalesce((s.revs9058->>(x->>'id'))::bigint,s.floor9058)>since),
     'ids',(select coalesce(jsonb_agg(x->>'id'),'[]'::jsonb) from jsonb_array_elements(s.docs) x),'deleted',s.deleted_pages91,'updated',s.updated_at);
   end if;
  end if;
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
  return oc_sync_private8845.store9058(u,s,d,marks);
 elsif a='patch' then
  -- 바뀐 문서만 받는다. 보내지 않은 문서는 그대로 두므로 빈 기기가 보내도 지워질 것이 없다.
  d:=coalesce(p->'put','[]'::jsonb); incoming:=coalesce(p->'gone','{}'::jsonb);
  if jsonb_typeof(d)<>'array' or jsonb_typeof(incoming)<>'object' or coalesce(p->>'revision','') !~ '^[0-9]{1,12}$' then return oc_sync_private8845.fail9056('invalid_documents'); end if;
  if octet_length(d::text)>8388608 then return oc_sync_private8845.fail9056('document_capacity'); end if;
  if jsonb_array_length(d)>3000 or exists(select 1 from jsonb_array_elements(d) x where jsonb_typeof(x)<>'object' or coalesce(x->>'id','') !~ '^[a-zA-Z0-9_-]{1,128}$' or coalesce(btrim(x->>'title'),'')='')
   or (select count(distinct x->>'id') from jsonb_array_elements(d) x)<>jsonb_array_length(d) then return oc_sync_private8845.fail9056('invalid_documents'); end if;
  if exists(select 1 from jsonb_each(incoming) k where k.key !~ '^[a-zA-Z0-9_-]{1,128}$' or jsonb_typeof(k.value)<>'string' or (k.value#>>'{}') !~ '^[a-f0-9]{64}$') or exists(select 1 from jsonb_array_elements(d) x where incoming ? (x->>'id')) then return oc_sync_private8845.fail9056('invalid_deletions'); end if;
  perform pg_advisory_xact_lock(884502,hashtext(u::text));
  if position('ocimg9036:' in d::text)>0 and exists(select 1 from unnest(oc_sync_private8845.imgs9056(d::text)) w(f) where not exists(select 1 from storage.objects o where o.bucket_id='oc-image9038' and o.name=u::text||'/'||w.f)) then return jsonb_build_object('ok',false,'error','image_missing'); end if;
  select * into s from oc_sync_private8845.snapshots where uid=u;
  if (p->>'revision')::bigint<>coalesce(s.revision,0) then return jsonb_build_object('ok',false,'error','conflict'); end if;
  marks:=coalesce(s.deleted_pages91,'{}'::jsonb);
  if exists(select 1 from jsonb_array_elements(d) x where marks ? (x->>'id')) then return jsonb_build_object('ok',false,'error','deleted_conflict'); end if;
  marks:=marks||incoming;
  if octet_length(marks::text)>4194304 then return oc_sync_private8845.fail9056('deletion_capacity'); end if;
  with old as (select x,n0 from jsonb_array_elements(coalesce(s.docs,'[]'::jsonb)) with ordinality t(x,n0)),
   new as (select x,n0 from jsonb_array_elements(d) with ordinality t(x,n0)),
   al as (select coalesce(n.x,o.x) x,0 g,o.n0 from old o left join new n on n.x->>'id'=o.x->>'id' where not(incoming ? (o.x->>'id'))
    union all select n.x,1,n.n0 from new n where not exists(select 1 from old o where o.x->>'id'=n.x->>'id'))
  select coalesce(jsonb_agg(x order by g,n0),'[]'::jsonb) into nd from al;
  if octet_length(nd::text)>8388608 then return oc_sync_private8845.fail9056('document_capacity'); end if;
  if jsonb_array_length(nd)>3000 then return oc_sync_private8845.fail9056('invalid_documents'); end if;
  if s.uid is not null and s.docs=nd and s.deleted_pages91=marks then return jsonb_build_object('ok',true,'revision',s.revision,'updated',s.updated_at,'n',jsonb_array_length(nd)); end if;
  return oc_sync_private8845.store9058(u,s,nd,marks);
 elsif a='draft_patch' then
  -- 쓰던 글도 바뀐 것만. ids는 지금 기기에 있는 초안 전체의 번호다.
  d:=p->'rows'; incoming:=p->'ids';
  if d is null or jsonb_typeof(d)<>'array' or jsonb_typeof(coalesce(incoming,'0'::jsonb))<>'array' or jsonb_array_length(incoming)>50 or octet_length(d::text)>8388608 then return oc_sync_private8845.fail9056('draft_capacity'); end if;
  perform pg_advisory_xact_lock(884502,hashtext(u::text));
  if exists(select 1 from unnest(oc_sync_private8845.imgs9056(d::text)) w(f) where not exists(select 1 from storage.objects o where o.bucket_id='oc-image9038' and o.name=u::text||'/'||w.f)) then return jsonb_build_object('ok',false,'error','image_missing'); end if;
  select g.rows into nd from oc_sync_private8845.drafts9056 g where g.uid=u;
  select coalesce(jsonb_agg(coalesce(n.x,o.x) order by i.n0) filter(where coalesce(n.x,o.x) is not null),'[]'::jsonb) into nd from jsonb_array_elements_text(incoming) with ordinality i(id,n0)
   left join jsonb_array_elements(d) n(x) on n.x->'draft'->>'id'=i.id left join jsonb_array_elements(coalesce(nd,'[]'::jsonb)) o(x) on o.x->'draft'->>'id'=i.id;
  if octet_length(nd::text)>8388608 then return oc_sync_private8845.fail9056('draft_capacity'); end if;
  insert into oc_sync_private8845.drafts9056(uid,rows,bytes,imgs) values(u,nd,octet_length(nd::text),oc_sync_private8845.imgs9056(nd::text)) on conflict(uid) do update set rows=excluded.rows,bytes=excluded.bytes,imgs=excluded.imgs,updated_at=clock_timestamp();
  return (select jsonb_build_object('ok',true,'n',jsonb_array_length(g.rows),'updated',case when jsonb_array_length(g.rows)>0 then g.updated_at end) from oc_sync_private8845.drafts9056 g where g.uid=u);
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
