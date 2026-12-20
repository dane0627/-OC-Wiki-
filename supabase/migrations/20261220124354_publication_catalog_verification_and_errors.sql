create table if not exists oc_operator.publish_errors8900 (
 day date not null, stage text not null check(stage in ('register','verify')),
 reason text not null check(reason in ('invalid','ownership','quota','capacity','moderated','blocked','missing','server','not_listed','index_mismatch','unknown')),
 hits bigint not null default 1 check(hits>0),
 first_at timestamptz not null default now(),last_at timestamptz not null default now(),
 primary key(day,stage,reason)
);
alter table oc_operator.publish_errors8900 enable row level security;
revoke all on table oc_operator.publish_errors8900 from public, anon, authenticated;
grant select,insert,update on table oc_operator.publish_errors8900 to service_role;
create or replace function oc_operator.record_publish_error8900(p_stage text,p_reason text) returns void language plpgsql set search_path='' as $f$
begin
 if p_stage not in ('register','verify') then return;end if;
 if p_reason is null or p_reason not in ('invalid','ownership','quota','capacity','moderated','blocked','missing','server','not_listed','index_mismatch') then p_reason:='unknown';end if;
 insert into oc_operator.publish_errors8900(day,stage,reason) values((now() at time zone 'Asia/Seoul')::date,p_stage,p_reason)
 on conflict (day,stage,reason) do update set hits=oc_operator.publish_errors8900.hits+1,last_at=now();
exception when others then null;
end;$f$;
revoke all on function oc_operator.record_publish_error8900(text,text) from public,anon,authenticated;
grant execute on function oc_operator.record_publish_error8900(text,text) to service_role;
CREATE OR REPLACE FUNCTION public.oc_community8834_before8842(p jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare a text:=p->>'action'; q text:=left(coalesce(p->>'q',''),100); ofs int:=0; result jsonb; idx jsonb:=p->'documents'; item jsonb; ids jsonb:=p->'ids'; has_ids boolean:=p?'ids';
begin
 if a='catalog' then
  if coalesce(p->>'offset','') ~ '^[0-9]{1,5}$' then ofs:=least((p->>'offset')::int,10000);end if;
  if has_ids then
   if jsonb_typeof(ids) is distinct from 'array' then return jsonb_build_object('error','invalid');end if;
   if jsonb_array_length(ids)>100 then return jsonb_build_object('error','invalid');end if;
  end if;
  select coalesce(jsonb_agg(to_jsonb(x)),'[]'::jsonb) into result from
  (select c.id,c.link_key,c.title,c.author,c.summary,c.comments,c.created_at,s.expires_at,c.document_index8840 as documents
   from public.oc_catalog8834 c join public.oc_shortshare8812 s using(id)
   where not c.hidden and s.expires_at>now() and (not has_ids or ids ? c.id::text)
   and (q='' or c.title ilike '%'||q||'%' or c.summary ilike '%'||q||'%' or c.author ilike '%'||q||'%' or exists(select 1 from jsonb_array_elements(coalesce(c.document_index8840,'[]'::jsonb)) j where j->>'title' ilike '%'||q||'%'))
   order by c.created_at desc,c.id limit 50 offset ofs)x;
  return jsonb_build_object('ok',true,'rows',result);
 end if;
 if a='register' and p?'documents' then
  if jsonb_typeof(idx) is distinct from 'array' then return jsonb_build_object('error','invalid');end if;
  if jsonb_array_length(idx) not between 1 and 100 or octet_length(idx::text)>18000 then return jsonb_build_object('error','invalid');end if;
  for item in select value from jsonb_array_elements(idx) loop
   if jsonb_typeof(item) is distinct from 'object' or jsonb_typeof(item->'id') is distinct from 'string' or coalesce(item->>'id','') !~ '^[a-zA-Z0-9_-]{1,120}$' or jsonb_typeof(item->'title') is distinct from 'string' or char_length(btrim(coalesce(item->>'title',''))) not between 1 and 150 then return jsonb_build_object('error','invalid');end if;
   if exists(select 1 from jsonb_object_keys(item) k where k not in ('id','title')) then return jsonb_build_object('error','invalid');end if;
  end loop;
  if (select count(distinct x->>'id') from jsonb_array_elements(idx) x)<>jsonb_array_length(idx) then return jsonb_build_object('error','invalid');end if;
 end if;
 result:=public.oc_community8834_before8840(p);
 if a='register' and result->>'ok'='true' then
  update public.oc_catalog8834 set document_index8840=case when p?'documents' then idx else null end where id=(p->>'id')::uuid;
 end if;
 return result;
end;$function$
;
create or replace function public.oc_community8834_api(p jsonb) returns jsonb language plpgsql set search_path='' as $f$
declare a text:=p->>'action'; r jsonb; w jsonb; target uuid; expected jsonb; n integer; matched integer;
begin
 if a='catalog' and p->>'verify_public'='true' then
   if coalesce(p->>'id','') !~ '^[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}$' or coalesce(p->>'manage','') !~ '^[A-Za-z0-9_-]{43}$' then return jsonb_build_object('error','invalid');end if;
   target:=(p->>'id')::uuid; expected:=p->'expected_documents';
   if jsonb_typeof(expected) is distinct from 'array' then return jsonb_build_object('error','invalid');end if;
   n:=jsonb_array_length(expected);if n not between 1 and 100 or exists(select 1 from jsonb_array_elements(expected) x where jsonb_typeof(x)<>'string' or x#>>'{}' !~ '^[A-Za-z0-9_-]{1,120}$') or (select count(distinct x) from jsonb_array_elements(expected)x)<>n then return jsonb_build_object('error','invalid');end if;
   if not exists(select 1 from public.oc_shortshare8812 where id=target and manage_hash=sha256(convert_to(p->>'manage','UTF8')) and expires_at>now()) then return jsonb_build_object('error','ownership');end if;
   r:=public.oc_community8834_before8844(jsonb_build_object('action','catalog','ids',jsonb_build_array(target),'offset',0));
   w:=r->'rows'->0;
   if w is null or w->>'id' is distinct from target::text then
     perform oc_operator.record_publish_error8900('verify','not_listed');return jsonb_build_object('ok',true,'listed',false,'matched',0);
   end if;
   select count(*) into matched from jsonb_array_elements(case when jsonb_typeof(w->'documents')='array' then w->'documents' else '[]'::jsonb end) x where expected ? (x->>'id');
   if matched<>n or jsonb_array_length(case when jsonb_typeof(w->'documents')='array' then w->'documents' else '[]'::jsonb end)<>n then perform oc_operator.record_publish_error8900('verify','index_mismatch');end if;
   return jsonb_build_object('ok',true,'listed',matched=n and jsonb_array_length(w->'documents')=n,'matched',matched);
 end if;
 if a in ('register','post','comment') and coalesce(p->>'token','') ~ '^[A-Za-z0-9_-]{43}$' and exists(select 1 from oc_operator.blocks where actor=encode(sha256(convert_to(p->>'token','UTF8')),'hex')) then r:=jsonb_build_object('error','blocked');
 else
   if a='register' then
     begin r:=public.oc_community8834_before8844(p);exception when others then r:=jsonb_build_object('error','server');end;
   else r:=public.oc_community8834_before8844(p);end if;
 end if;
 if a='register' and coalesce(r->>'ok','false')<>'true' then perform oc_operator.record_publish_error8900('register',r->>'error');end if;
 return r;
end;$f$;
revoke all on function public.oc_community8834_api(jsonb) from public,anon,authenticated;
grant execute on function public.oc_community8834_api(jsonb) to service_role;
CREATE OR REPLACE FUNCTION public.oc_operator8844(p jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare u uuid:=auth.uid(); a text:=p->>'action'; i uuid; st text:=p->>'state'; target text:=coalesce(p->>'target',''); rows jsonb; v jsonb; b timestamptz:=date_trunc('hour',now()); ofs int:=0; actor_id text:=p->>'actor'; nm text; report_target text;
begin
 if not oc_operator.admin_session_allowed() then raise exception 'operator access denied' using errcode='42501';end if;
 if coalesce(p->>'offset','') ~ '^[0-9]{1,5}$' then ofs:=least((p->>'offset')::int,10000);end if;
 if a='publish_errors' then
  select coalesce(jsonb_agg(to_jsonb(x) order by x.last_at desc,x.stage,x.reason),'[]'::jsonb) into rows
  from (select day,stage,reason,hits,first_at,last_at from oc_operator.publish_errors8900 order by last_at desc,stage,reason limit 50 offset ofs)x;
  return jsonb_build_object('ok',true,'rows',rows);
 elsif a='stats' then
 select jsonb_build_object('db_bytes',pg_database_size(current_database()),'shares',(select count(*) from public.oc_shortshare8812 where expires_at>now()),'share_bytes',(select coalesce(sum(octet_length(cipher)),0) from public.oc_shortshare8812 where expires_at>now()),'catalog',(select count(*) from public.oc_catalog8834 c join public.oc_shortshare8812 s using(id) where not c.hidden and s.expires_at>now()),'indexed_docs',(select coalesce(sum(jsonb_array_length(c.document_index8840)),0) from public.oc_catalog8834 c join public.oc_shortshare8812 s using(id) where not c.hidden and s.expires_at>now()),'legacy_catalog',(select count(*) from public.oc_catalog8834 c join public.oc_shortshare8812 s using(id) where not c.hidden and s.expires_at>now() and c.document_index8840 is null),'registry',(select count(*) from public.oc_registry885),'auth_users',(select count(*) from auth.users),'posts',(select count(*) from public.oc_messages8834 where kind='board' and parent_post is null and not hidden),'comments',(select count(*) from public.oc_messages8834 where (kind='comment' or parent_post is not null) and not hidden),'messages_total',(select count(*) from public.oc_messages8834),'pending_reports',(select count(*) from public.oc_reports8834 where state='pending'),'reports_total',(select count(*) from public.oc_reports8834),'pending_categories',(select count(*) from public.oc_board_requests8839 where status='pending'),'writes',(select coalesce(max(writes),0) from public.oc_shortshare8812_quota where bucket=b),'reads',(select coalesce(max(reads),0) from public.oc_shortshare8812_quota where bucket=b),'read_bytes',(select coalesce(max(read_bytes),0) from public.oc_shortshare8812_quota where bucket=b),'community_writes',(select coalesce(max(hits),0) from public.oc_rate8834 where bucket=b and actor='all'),'hour',b,'at',now()) into v;
 select coalesce(jsonb_agg(to_jsonb(x) order by x.day),'[]'::jsonb) into rows from (select day,(select count(*) from public.oc_catalog8834 where (created_at at time zone 'Asia/Seoul')::date=day) as catalog,(select coalesce(sum(jsonb_array_length(document_index8840)),0) from public.oc_catalog8834 where (created_at at time zone 'Asia/Seoul')::date=day) as docs,(select count(*) from auth.users where (created_at at time zone 'Asia/Seoul')::date=day) as signups,(select count(*) from public.oc_messages8834 where (created_at at time zone 'Asia/Seoul')::date=day and kind='board' and parent_post is null) as posts,(select count(*) from public.oc_messages8834 where (created_at at time zone 'Asia/Seoul')::date=day and (kind='comment' or parent_post is not null)) as comments from (select generate_series((now() at time zone 'Asia/Seoul')::date-13,(now() at time zone 'Asia/Seoul')::date,'1 day'::interval)::date as day)d)x;
 return jsonb_build_object('ok',true,'stats',v,'daily',rows);
 elsif a='reports' then
 select coalesce(jsonb_agg(to_jsonb(x)),'[]'::jsonb) into rows from (select r.id,r.target,r.reason,r.excerpt,r.state,r.created_at,m.title as message_title,left(m.body,3000) as message_body,m.author as message_author,encode(m.owner_hash,'hex') as actor,m.hidden as message_hidden,c.title as wiki_title,c.author as wiki_author,c.hidden as wiki_hidden from public.oc_reports8834 r left join public.oc_messages8834 m on r.target='message:'||m.id::text left join public.oc_catalog8834 c on r.target='wiki:'||c.id::text where (st='all' or r.state=coalesce(st,'pending')) order by r.created_at desc,r.id limit 50 offset ofs)x;
 elsif a='actors' then
 select coalesce(jsonb_agg(to_jsonb(x)),'[]'::jsonb) into rows from (select s.actor,s.last_seen,s.messages,s.name,b.reason,b.created_at as blocked_at from (select encode(owner_hash,'hex') as actor,max(created_at) as last_seen,count(*) as messages,max(author) as name from public.oc_messages8834 group by owner_hash union all select actor,null::timestamptz,0,null from oc_operator.blocks where not exists(select 1 from public.oc_messages8834 where encode(owner_hash,'hex')=blocks.actor))s left join oc_operator.blocks b using(actor) order by s.last_seen desc nulls last,s.actor limit 50 offset ofs)x;
 elsif a='users' then
 select coalesce(jsonb_agg(to_jsonb(x) order by x.created_at desc,x.id),'[]'::jsonb) into rows from (
 select au.id,au.email,au.created_at,au.last_sign_in_at,au.email_confirmed_at,au.banned_until,
 coalesce(au.raw_app_meta_data->>'provider','') as signup_provider,
 coalesce((select jsonb_agg(distinct ai.provider order by ai.provider) from auth.identities ai where ai.user_id=au.id),'[]'::jsonb) as providers,
 pr.username,pr.nickname,(pr.uid is not null) as linked,(sn.uid is not null) as has_backup
 from auth.users au left join oc_sync_private8845.profiles pr on pr.uid=au.id left join oc_sync_private8845.snapshots sn on sn.uid=au.id
 where (coalesce(p->>'provider','all')='all' or (p->>'provider'='linked' and pr.uid is not null) or (p->>'provider'='unlinked' and pr.uid is null) or (p->>'provider' in ('google','email') and exists(select 1 from auth.identities ai where ai.user_id=au.id and ai.provider=p->>'provider')))
 and (coalesce(btrim(p->>'search'),'')='' or strpos(lower(coalesce(au.email,'')),lower(left(btrim(p->>'search'),120)))>0 or strpos(lower(coalesce(pr.username,'')),lower(left(btrim(p->>'search'),120)))>0 or strpos(lower(coalesce(pr.nickname,'')),lower(left(btrim(p->>'search'),120)))>0 or strpos(au.id::text,lower(left(btrim(p->>'search'),120)))>0)
 order by au.created_at desc,au.id limit 50 offset ofs)x;
 select jsonb_build_object('total',count(*),'google',count(*) filter(where exists(select 1 from auth.identities ai where ai.user_id=au.id and ai.provider='google')),'email',count(*) filter(where exists(select 1 from auth.identities ai where ai.user_id=au.id and ai.provider='email')),'linked',count(pr.uid)) into v from auth.users au left join oc_sync_private8845.profiles pr on pr.uid=au.id;
 return jsonb_build_object('ok',true,'rows',rows,'counts',v);
 elsif a='categories' then
 select coalesce(jsonb_agg(to_jsonb(x)),'[]'::jsonb) into rows from (select id,author,name,reason,status,created_at from public.oc_board_requests8839 where st='all' or status=coalesce(st,'pending') order by created_at desc,id limit 50 offset ofs)x;
 elsif a='content' then
 select coalesce(jsonb_agg(to_jsonb(x)),'[]'::jsonb) into rows from (select 'message:'||id::text as target,title,author,left(body,300) as summary,hidden,created_at,encode(owner_hash,'hex') as actor from public.oc_messages8834 union all select 'wiki:'||id::text,title,author,summary,hidden,created_at,null from public.oc_catalog8834 order by created_at desc,target limit 50 offset ofs)x;
 elsif a='audit' then
 select coalesce(jsonb_agg(to_jsonb(x)),'[]'::jsonb) into rows from (select action,target,created_at from oc_operator.audit order by id desc limit 50 offset ofs)x;
 elsif a in ('report_state','category_state','hide','restore','block','unblock') then
 if a in ('report_state','category_state') then
 if coalesce(p->>'id','') !~ '^[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}$' then raise exception 'invalid id';end if;i:=(p->>'id')::uuid;target:=i::text;
 if a='report_state' then if st is null or st not in ('pending','resolved','dismissed') then raise exception 'invalid state';end if;update public.oc_reports8834 set state=st where id=i;
 else if st is null or st not in ('approved','rejected') then raise exception 'invalid state';end if;select name into nm from public.oc_board_requests8839 where id=i and status='pending' for update;if not found then raise exception 'request not pending';end if;if st='approved' then if (select count(*) from public.oc_board_categories8839)>=50 then raise exception 'category limit';end if;insert into public.oc_board_categories8839(name) values(nm) on conflict do nothing;end if;update public.oc_board_requests8839 set status=st where id=i;end if;
 elsif a in ('hide','restore') then
 if target !~ '^(message|wiki):[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}$' then raise exception 'only shared content can be moderated';end if;i:=split_part(target,':',2)::uuid;
 if split_part(target,':',1)='message' then update public.oc_messages8834 set hidden=(a='hide') where id=i;else update public.oc_catalog8834 set hidden=(a='hide') where id=i;end if;if not found then raise exception 'target missing';end if;
 else
 if coalesce(actor_id,'') !~ '^[0-9a-f]{64}$' then raise exception 'invalid actor';end if;target:=actor_id;
 if a='block' then if not exists(select 1 from public.oc_messages8834 where encode(owner_hash,'hex')=actor_id) then raise exception 'actor missing';end if;insert into oc_operator.blocks(actor,reason) values(actor_id,left(coalesce(p->>'reason','운영 정책 위반'),300)) on conflict(actor) do update set reason=excluded.reason;else delete from oc_operator.blocks where actor=actor_id;end if;
 end if;
 insert into oc_operator.audit(admin_id,action,target) values(u,a||coalesce(':'||st,''),target);
 return jsonb_build_object('ok',true);
 else raise exception 'unknown action';end if;
 return jsonb_build_object('ok',true,'rows',rows);
end;$function$
;
revoke all on function public.oc_operator8844(jsonb) from public,anon;
grant execute on function public.oc_operator8844(jsonb) to authenticated,service_role;