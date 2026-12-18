
create schema if not exists oc_social8894;
revoke all on schema oc_social8894 from public, anon, authenticated;
grant usage on schema oc_social8894 to anon, authenticated;
create table if not exists oc_social8894.likes (
 source text not null check (source in ('link','server')),
 wiki_id uuid not null,
 doc_id text not null default '' check (char_length(doc_id)<=200),
 user_id uuid not null references auth.users(id) on delete cascade,
 created_at timestamptz not null default now(),
 primary key(source,wiki_id,doc_id,user_id)
);
alter table oc_social8894.likes enable row level security;
revoke all on table oc_social8894.likes from public,anon,authenticated;
create index if not exists likes8894_user_idx on oc_social8894.likes(user_id);
create or replace function oc_social8894.available(src text,wid uuid,did text)
returns boolean language sql stable security invoker set search_path='' as $$
select case when did in ('3e1f4631-10b8-465b-a477-4f10b2fe708c','2ed42066-7a21-4bd4-b525-bd6b7498d1b3') or (did='' and wid='48e55fcb-dc26-4945-b32f-fd1c6afdd9f6'::uuid) then false
when src='link' then exists(
 select 1 from public.oc_catalog8834 c join public.oc_shortshare8812 s on s.id=c.id
 where c.id=wid and not c.hidden and s.expires_at>now()
 and (did='' or exists(select 1 from jsonb_array_elements(case when jsonb_typeof(c.document_index8840)='array' then c.document_index8840 else '[]'::jsonb end) d where d->>'id'=did))
)
when src='server' then exists(
 select 1 from public.oc_wikis w where w.share85=wid and w.visibility85 in ('public','partial')
 and (did='' or exists(select 1 from jsonb_array_elements(case when jsonb_typeof(w.shared_payload85->'docs')='array' then w.shared_payload85->'docs' else '[]'::jsonb end) d where d->>'id'=did and coalesce(d->>'private','false')<>'true' and coalesce(d->>'is_private','false')<>'true' and coalesce(d->>'isPrivate','false')<>'true' and coalesce(d->>'is_public','true')<>'false' and coalesce(d->>'public','true')<>'false' and lower(coalesce(d->>'visibility','')) not in ('private','link','draft')))
) else false end;
$$;
revoke all on function oc_social8894.available(text,uuid,text) from public,anon,authenticated;
create or replace function oc_social8894.likes_api(p jsonb)
returns jsonb language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid(); a text:=p->>'action'; t jsonb; src text; wid uuid; did text; n bigint; wk bigint; mine boolean; rows jsonb:='[]'::jsonb; targets jsonb;
begin
 if jsonb_typeof(p) is distinct from 'object' or octet_length(p::text)>65000 then return jsonb_build_object('ok',false,'error','invalid'); end if;
 if a='list' then
  targets:=p->'targets';
  if jsonb_typeof(targets) is distinct from 'array' then return jsonb_build_object('ok',false,'error','invalid'); end if;
  if jsonb_array_length(targets)>200 then return jsonb_build_object('ok',false,'error','limit'); end if;
 elsif a='set' then
  if u is null or not exists(select 1 from auth.users au where au.id=u and au.email_confirmed_at is not null and coalesce(au.is_anonymous,false)=false) then return jsonb_build_object('ok',false,'error','login_required'); end if;
  if jsonb_typeof(p->'liked') is distinct from 'boolean' then return jsonb_build_object('ok',false,'error','invalid'); end if;
  targets:=jsonb_build_array(p->'target');
 else return jsonb_build_object('ok',false,'error','invalid'); end if;
 for t in select distinct value from jsonb_array_elements(targets) loop
  src:=t->>'source'; did:=coalesce(t->>'doc_id','');
  if src is null or src not in ('link','server') or coalesce(t->>'wiki_id','') !~ '^[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}$' or char_length(did)>200 then
   if a='set' then return jsonb_build_object('ok',false,'error','invalid'); end if; continue;
  end if;
  wid:=(t->>'wiki_id')::uuid;
  if not oc_social8894.available(src,wid,did) then
   if a='set' then return jsonb_build_object('ok',false,'error','not_public'); end if; continue;
  end if;
  if a='set' then
   perform pg_advisory_xact_lock(hashtextextended(u::text,8894));
   if (p->>'liked')::boolean then
    if not exists(select 1 from oc_social8894.likes l where l.user_id=u and l.source=src and l.wiki_id=wid and l.doc_id=did) and (select count(*) from oc_social8894.likes l where l.user_id=u)>=3000 then return jsonb_build_object('ok',false,'error','limit'); end if;
    insert into oc_social8894.likes(source,wiki_id,doc_id,user_id) values(src,wid,did,u) on conflict do nothing;
   else delete from oc_social8894.likes l where l.source=src and l.wiki_id=wid and l.doc_id=did and l.user_id=u; end if;
  end if;
  select count(*),count(*) filter(where l.created_at>=now()-interval '7 days'),coalesce(bool_or(l.user_id=u),false)
   into n,wk,mine from oc_social8894.likes l where l.source=src and l.wiki_id=wid and l.doc_id=did;
  rows:=rows||jsonb_build_array(jsonb_build_object('source',src,'wiki_id',wid,'doc_id',did,'count',n,'week_count',wk,'liked',mine));
 end loop;
 return jsonb_build_object('ok',true,'rows',rows);
end $$;
revoke all on function oc_social8894.likes_api(jsonb) from public,anon,authenticated;
grant execute on function oc_social8894.likes_api(jsonb) to anon,authenticated;
create or replace function public.oc_likes8894(p jsonb)
returns jsonb language sql security invoker set search_path='' as $$select oc_social8894.likes_api(p)$$;
revoke all on function public.oc_likes8894(jsonb) from public,anon,authenticated;
grant execute on function public.oc_likes8894(jsonb) to anon,authenticated;
