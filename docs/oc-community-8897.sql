
create table if not exists oc_social8894.follows8897 (
 follower uuid not null references auth.users(id) on delete cascade,
 creator uuid not null references auth.users(id) on delete cascade,
 created_at timestamptz not null default now(),
 primary key(follower,creator), check(follower<>creator)
);
create index if not exists follows8897_creator_idx on oc_social8894.follows8897(creator,created_at desc);
create table if not exists oc_social8894.owners8897 (
 wiki uuid primary key references public.oc_catalog8834(id) on delete cascade,
 uid uuid not null references auth.users(id) on delete cascade,
 created_at timestamptz not null default now()
);
create index if not exists owners8897_uid_idx on oc_social8894.owners8897(uid);
create table if not exists oc_social8894.seen8897 (
 uid uuid primary key references auth.users(id) on delete cascade,
 seen_at timestamptz not null default now()
);
create table if not exists oc_social8894.relations8897 (
 id uuid primary key default gen_random_uuid(),
 sender uuid not null references auth.users(id) on delete cascade,
 recipient uuid not null references auth.users(id) on delete cascade,
 message text not null check(char_length(message) between 1 and 300),
 state text not null default 'pending' check(state in ('pending','accepted','declined','cancelled')),
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now(),
 unique(sender,recipient), check(sender<>recipient)
);
create index if not exists relations8897_recipient_idx on oc_social8894.relations8897(recipient,created_at desc);
alter table oc_social8894.follows8897 enable row level security;
alter table oc_social8894.owners8897 enable row level security;
alter table oc_social8894.seen8897 enable row level security;
alter table oc_social8894.relations8897 enable row level security;
revoke all on oc_social8894.follows8897,oc_social8894.owners8897,oc_social8894.seen8897,oc_social8894.relations8897 from public,anon,authenticated;

create or replace function oc_social8894.community_api8897(p jsonb)
returns jsonb language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid(); a text:=p->>'action'; v uuid; n integer:=0; w jsonb; wid uuid; r jsonb; rows jsonb; ids jsonb; q text; t timestamptz; seen timestamptz; asof timestamptz:=now(); isverified boolean:=false; pid uuid; st text;
begin
 if jsonb_typeof(p) is distinct from 'object' or octet_length(p::text)>65000 then return jsonb_build_object('ok',false,'error','invalid'); end if;
 isverified:=u is not null and exists(select 1 from auth.users au where au.id=u and au.email_confirmed_at is not null and coalesce(au.is_anonymous,false)=false and (au.banned_until is null or au.banned_until<now()));
 if not isverified then u:=null;end if;
 if a='discover' then
  q:=left(lower(coalesce(p->>'q','')),80);
  select coalesce(jsonb_agg(to_jsonb(x)),'[]'::jsonb) into rows from (
    select cp.public_id id,cp.name, left(cp.bio,160) bio, exists(select 1 from oc_social8894.follows8897 f where f.follower=u and f.creator=cp.uid) following,
      (select count(*) from oc_social8894.follows8897 f where f.creator=cp.uid) followers
    from oc_release8846.creator_profiles cp where cp.visible and (q='' or position(q in lower(cp.name||' '||coalesce(cp.bio,'')))>0)
    order by cp.updated_at desc,cp.public_id limit 100
  ) x;
  return jsonb_build_object('ok',true,'rows',rows);
 end if;
 if a in ('profile','follow','relation_send') then
  if coalesce(p->>'id','') !~ '^[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}$' then return jsonb_build_object('ok',false,'error','invalid');end if;
  select cp.uid into v from oc_release8846.creator_profiles cp where cp.public_id=(p->>'id')::uuid and cp.visible;
  if v is null then return jsonb_build_object('ok',false,'error','not_public');end if;
  if a='profile' then
    return jsonb_build_object('ok',true,'following',exists(select 1 from oc_social8894.follows8897 f where f.follower=u and f.creator=v),'followers',(select count(*) from oc_social8894.follows8897 f where f.creator=v),'self',coalesce(u=v,false),'relation',(select rr.state from oc_social8894.relations8897 rr where rr.sender=u and rr.recipient=v));
  end if;
 end if;
 if not isverified then return jsonb_build_object('ok',false,'error','login_required');end if;
 if a='follow' then
  if u=v or jsonb_typeof(p->'following') is distinct from 'boolean' then return jsonb_build_object('ok',false,'error','invalid');end if;
  perform pg_advisory_xact_lock(hashtextextended(u::text,8897));
  if (p->>'following')::boolean then
    if not exists(select 1 from oc_social8894.follows8897 where follower=u and creator=v) and (select count(*) from oc_social8894.follows8897 where follower=u)>=200 then return jsonb_build_object('ok',false,'error','limit');end if;
    insert into oc_social8894.follows8897(follower,creator) values(u,v) on conflict do nothing;
  else delete from oc_social8894.follows8897 where follower=u and creator=v;end if;
  return jsonb_build_object('ok',true,'following',(p->>'following')::boolean,'followers',(select count(*) from oc_social8894.follows8897 where creator=v));
 elsif a='claim' then
  if jsonb_typeof(p->'wikis') is distinct from 'array' or jsonb_array_length(p->'wikis')>100 then return jsonb_build_object('ok',false,'error','invalid');end if;
  perform pg_advisory_xact_lock(889700);
  for w in select value from jsonb_array_elements(p->'wikis') loop
   if coalesce(w->>'id','') !~ '^[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}$' or coalesce(w->>'manage','') !~ '^[A-Za-z0-9_-]{43}$' then continue;end if;
   wid:=(w->>'id')::uuid;
   if not oc_social8894.available('link',wid,'') or not exists(select 1 from public.oc_shortshare8812 s where s.id=wid and s.manage_hash=sha256(convert_to(w->>'manage','UTF8'))) then continue;end if;
   if exists(select 1 from oc_release8846.creator_wikis cw where cw.wiki=wid and cw.uid<>u) then continue;end if;
   insert into oc_social8894.owners8897(wiki,uid) values(wid,u) on conflict(wiki) do nothing;
   if exists(select 1 from oc_social8894.owners8897 o where o.wiki=wid and o.uid=u) then
    n:=n+1;
    if exists(select 1 from oc_release8846.creator_profiles cp where cp.uid=u and cp.visible) then
     insert into oc_release8846.creator_wikis(wiki,uid) values(wid,u) on conflict(wiki) do nothing;
    end if;
   end if;
  end loop;
  return jsonb_build_object('ok',true,'linked',n);
 elsif a='following' then
  select coalesce(jsonb_agg(to_jsonb(x)),'[]'::jsonb) into rows from (
   select cp.public_id id,cp.name,left(cp.bio,160) bio from oc_social8894.follows8897 f join oc_release8846.creator_profiles cp on cp.uid=f.creator where f.follower=u and cp.visible order by f.created_at desc limit 200
  ) x;
  select coalesce(jsonb_agg(z.wiki),'[]'::jsonb) into ids from (
   select distinct cw.wiki from oc_social8894.follows8897 f join oc_release8846.creator_profiles cp on cp.uid=f.creator and cp.visible join oc_release8846.creator_wikis cw on cw.uid=cp.uid where f.follower=u and oc_social8894.available('link',cw.wiki,'') limit 1000
  ) z;
  return jsonb_build_object('ok',true,'rows',rows,'wiki_ids',ids);
 elsif a='relation_send' then
  q:=btrim(coalesce(p->>'message',''));
  if u=v or char_length(q) not between 1 and 300 then return jsonb_build_object('ok',false,'error','invalid');end if;
  if not exists(select 1 from oc_release8846.creator_profiles cp where cp.uid=u and cp.visible) then return jsonb_build_object('ok',false,'error','profile_required');end if;
  perform pg_advisory_xact_lock(hashtextextended(u::text,8897));
  if (select count(*) from oc_social8894.relations8897 rr where rr.sender=u and rr.created_at>now()-interval '1 day')>=10 or (select count(*) from oc_social8894.relations8897 rr where rr.sender=u)>=200 then return jsonb_build_object('ok',false,'error','limit');end if;
  if (select count(*) from oc_social8894.relations8897 rr where rr.recipient=v and rr.state='pending')>=100 then return jsonb_build_object('ok',false,'error','limit');end if;
  insert into oc_social8894.relations8897(sender,recipient,message) values(u,v,q) on conflict(sender,recipient) do nothing returning id into pid;
  if pid is null then return jsonb_build_object('ok',false,'error','already_requested');end if;
  return jsonb_build_object('ok',true,'id',pid);
 elsif a='relation_respond' then
  if coalesce(p->>'id','') !~ '^[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}$' or coalesce(p->>'state','') not in ('accepted','declined','cancelled') then return jsonb_build_object('ok',false,'error','invalid');end if;
  st:=p->>'state';
  update oc_social8894.relations8897 rr set state=st,updated_at=now() where rr.id=(p->>'id')::uuid and rr.state='pending' and ((rr.recipient=u and st in ('accepted','declined')) or (rr.sender=u and st='cancelled')) returning id into pid;
  return jsonb_build_object('ok',pid is not null);
 elsif a='relations' then
  select coalesce(jsonb_agg(to_jsonb(x)),'[]'::jsonb) into rows from (
   select rr.id,rr.message,rr.state,rr.created_at,rr.updated_at,rr.recipient=u received,cp.public_id profile_id,cp.name
   from oc_social8894.relations8897 rr left join oc_release8846.creator_profiles cp on cp.uid=case when rr.recipient=u then rr.sender else rr.recipient end and cp.visible
   where rr.recipient=u or rr.sender=u order by (rr.state='pending' and rr.recipient=u) desc,rr.updated_at desc limit 100
  ) x;
  return jsonb_build_object('ok',true,'rows',rows);
 elsif a='read' then
  begin t:=(p->>'as_of')::timestamptz;exception when others then return jsonb_build_object('ok',false,'error','invalid');end;
  if t is null or t>now() or t<now()-interval '30 days' then return jsonb_build_object('ok',false,'error','invalid');end if;
  insert into oc_social8894.seen8897(uid,seen_at) values(u,t) on conflict(uid) do update set seen_at=greatest(oc_social8894.seen8897.seen_at,excluded.seen_at);
  return jsonb_build_object('ok',true);
 elsif a='notifications' then
  select s.seen_at into seen from oc_social8894.seen8897 s where s.uid=u;
  seen:=coalesce(seen,now()-interval '30 days');
  with ownerlinks as (
    select wiki from oc_social8894.owners8897 o where o.uid=u
    union select wiki from oc_release8846.creator_wikis cw where cw.uid=u
  ), linkdocs as (
    select c.id,c.title,c.link_key,c.comments from ownerlinks o join public.oc_catalog8834 c on c.id=o.wiki where oc_social8894.available('link',c.id,'')
  ), events as (
    select 'like' kind,l.created_at at,c.id wiki_id,l.doc_id,c.title,c.link_key,null::uuid profile_id,null::text name,'link' source
    from linkdocs c join oc_social8894.likes l on l.source='link' and l.wiki_id=c.id
    where l.user_id<>u and l.created_at>=now()-interval '30 days' and oc_social8894.available('link',c.id,l.doc_id)
    union all
    select 'like',l.created_at,w.share85,l.doc_id,w.title,null::text,null::uuid,null::text,'server'
    from public.oc_wikis w join oc_social8894.likes l on l.source='server' and l.wiki_id=w.share85 where w.owner_id=u and l.user_id<>u and l.created_at>=now()-interval '30 days' and oc_social8894.available('server',w.share85,l.doc_id)
    union all
    select 'comment',m.created_at,c.id,m.doc_id,c.title,c.link_key,null::uuid,m.author,'link'
    from linkdocs c join public.oc_messages8834 m on m.wiki_id=c.id
    where m.kind='comment' and not m.hidden and c.comments and m.created_at>=now()-interval '30 days' and not exists(select 1 from oc_release8846.creator_actors ca where ca.actor=m.owner_hash and ca.uid=u) and oc_social8894.available('link',c.id,coalesce(m.doc_id,''))
    union all
    select 'comment',m.created_at,w.share85,m.doc_id,w.title,null::text,null::uuid,m.display_name,'server'
    from public.oc_wikis w join public.oc_comments m on m.wiki_id=w.id where w.owner_id=u and w.allow_comments and m.author_id<>u and m.created_at>=now()-interval '30 days' and oc_social8894.available('server',w.share85,coalesce(m.doc_id,''))
    union all
    select 'follow',f.created_at,null::uuid,null::text,null::text,null::text,cp.public_id,cp.name,null::text
    from oc_social8894.follows8897 f left join oc_release8846.creator_profiles cp on cp.uid=f.follower and cp.visible where f.creator=u and f.created_at>=now()-interval '30 days'
    union all
    select 'relation',rr.created_at,null::uuid,null::text,null::text,null::text,cp.public_id,cp.name,null::text
    from oc_social8894.relations8897 rr left join oc_release8846.creator_profiles cp on cp.uid=rr.sender and cp.visible where rr.recipient=u and rr.state='pending' and rr.created_at>=now()-interval '30 days'
    union all
    select 'relation_result',rr.updated_at,null::uuid,null::text,null::text,null::text,cp.public_id,cp.name,null::text
    from oc_social8894.relations8897 rr left join oc_release8846.creator_profiles cp on cp.uid=rr.recipient and cp.visible where rr.sender=u and rr.state in ('accepted','declined') and rr.updated_at>=now()-interval '30 days'
  ), limited as (select *,at>seen unread from events order by at desc limit 60)
  select coalesce(jsonb_agg(to_jsonb(x) order by x.at desc),'[]'::jsonb),count(*) filter(where x.unread)::int into rows,n from limited x;
  return jsonb_build_object('ok',true,'rows',rows,'unread',n,'as_of',asof);
 end if;
 return jsonb_build_object('ok',false,'error','invalid');
end $$;
revoke all on function oc_social8894.community_api8897(jsonb) from public,anon,authenticated;
grant execute on function oc_social8894.community_api8897(jsonb) to anon,authenticated;
create or replace function public.oc_community8897(p jsonb) returns jsonb language sql security invoker set search_path='' as $$select oc_social8894.community_api8897(p)$$;
revoke all on function public.oc_community8897(jsonb) from public,anon,authenticated;
grant execute on function public.oc_community8897(jsonb) to anon,authenticated;
