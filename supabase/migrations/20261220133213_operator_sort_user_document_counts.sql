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
 -- Filter and sort the full matching account set before pagination. For the
 -- unfiltered latest order, stats only need to be calculated for the requested page.
 with matching as (
 select au.id,au.email,au.created_at,au.last_sign_in_at,au.email_confirmed_at,au.banned_until,
 coalesce(au.raw_app_meta_data->>'provider','') as signup_provider,
 coalesce((select jsonb_agg(distinct ai.provider order by ai.provider) from auth.identities ai where ai.user_id=au.id),'[]'::jsonb) as providers,
 pr.username,pr.nickname,(pr.uid is not null) as linked,(sn.uid is not null) as has_backup
 from auth.users au left join oc_sync_private8845.profiles pr on pr.uid=au.id left join oc_sync_private8845.snapshots sn on sn.uid=au.id
 where (coalesce(p->>'provider','all')='all' or (p->>'provider'='linked' and pr.uid is not null) or (p->>'provider'='unlinked' and pr.uid is null) or (p->>'provider' in ('google','email') and exists(select 1 from auth.identities ai where ai.user_id=au.id and ai.provider=p->>'provider')))
 and (coalesce(btrim(p->>'search'),'')='' or strpos(lower(coalesce(au.email,'')),lower(left(btrim(p->>'search'),120)))>0 or strpos(lower(coalesce(pr.username,'')),lower(left(btrim(p->>'search'),120)))>0 or strpos(lower(coalesce(pr.nickname,'')),lower(left(btrim(p->>'search'),120)))>0 or strpos(au.id::text,lower(left(btrim(p->>'search'),120)))>0)
 ), selected as (
 select * from matching order by created_at desc,id
 limit (case when coalesce(p->>'documents','all')='all' and coalesce(p->>'sort','latest')<>'documents' then 50 else null end)
 offset (case when coalesce(p->>'documents','all')='all' and coalesce(p->>'sort','latest')<>'documents' then ofs else 0 end)
 ), with_stats as materialized (
 select m.*,oc_operator.user_document_counts8901(m.id) as document_stats from selected m
 ), filtered as (
 select x.*,
 case when p->>'sort'='documents' and x.document_stats->>'known'='true' then (x.document_stats->>'total')::bigint else null end as sort_count
 from with_stats x
 where case coalesce(p->>'documents','all')
   when 'with_docs' then (x.document_stats->>'total')::bigint>0
   when 'unknown' then not coalesce((x.document_stats->>'known')::boolean,false)
   else true end
 ), page_rows as (
 select * from filtered order by sort_count desc nulls last,created_at desc,id
 limit 50 offset (case when coalesce(p->>'documents','all')='all' and coalesce(p->>'sort','latest')<>'documents' then 0 else ofs end)
 )
 select coalesce(jsonb_agg(to_jsonb(x)-'sort_count' order by x.sort_count desc nulls last,x.created_at desc,x.id),'[]'::jsonb) into rows from page_rows x;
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
