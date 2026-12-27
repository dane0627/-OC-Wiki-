-- 9.0.48 창작자 프로필: 전체 화면 프로필, 프로필 글, 갠홈 연동, 운영자 댓글 모아보기
create schema if not exists oc_profile9048;
revoke all on schema oc_profile9048 from public, anon, authenticated;

create table if not exists oc_profile9048.posts(
  id uuid primary key default gen_random_uuid(),
  uid uuid not null references auth.users(id) on delete cascade,
  body text not null default '' check (char_length(body) <= 2000),
  imgs text[] not null default '{}' check (cardinality(imgs) <= 4),
  wiki uuid,
  doc text check (char_length(doc) <= 100),
  doc_title text check (char_length(doc_title) <= 200),
  hidden boolean not null default false,
  created_at timestamptz not null default now(),
  edited_at timestamptz
);
create index if not exists posts_uid on oc_profile9048.posts(uid, created_at desc);
create table if not exists oc_profile9048.likes(
  post uuid not null references oc_profile9048.posts(id) on delete cascade,
  uid uuid not null references auth.users(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key(post, uid)
);
create index if not exists likes_uid on oc_profile9048.likes(uid);
create table if not exists oc_profile9048.talks(
  id uuid primary key default gen_random_uuid(),
  post uuid not null references oc_profile9048.posts(id) on delete cascade,
  uid uuid not null references auth.users(id) on delete cascade,
  name text not null,
  body text not null check (char_length(body) between 1 and 500),
  hidden boolean not null default false,
  created_at timestamptz not null default now()
);
create index if not exists talks_post on oc_profile9048.talks(post, created_at);
create index if not exists talks_uid on oc_profile9048.talks(uid, created_at desc);
alter table oc_profile9048.posts enable row level security;
alter table oc_profile9048.likes enable row level security;
alter table oc_profile9048.talks enable row level security;
revoke all on all tables in schema oc_profile9048 from public, anon, authenticated;

-- 갠홈 주인이 끌 수 있는 두 가지. 기본은 켜짐
alter table oc_home9041.homes add column if not exists pf_link boolean not null default true;
alter table oc_home9041.homes add column if not exists pf_sync boolean not null default true;

-- 프로필 글을 밖으로 내보내는 모양 (회원 번호는 넣지 않는다)
create or replace function oc_profile9048.out(t oc_profile9048.posts, u uuid) returns jsonb language sql stable set search_path to '' as $$
  select jsonb_strip_nulls(jsonb_build_object('id', 'x' || replace(t.id::text, '-', ''), 't', t.body, 'im', to_jsonb(t.imgs),
    'at', floor(extract(epoch from t.created_at) * 1000), 'ed', case when t.edited_at is not null then 1 end, 'hid', case when t.hidden then 1 end,
    'n', (select count(*) from oc_profile9048.likes l where l.post = t.id), 'me', case when exists(select 1 from oc_profile9048.likes l where l.post = t.id and l.uid = u) then 1 end,
    'c', (select count(*) from oc_profile9048.talks k where k.post = t.id and not k.hidden),
    'doc', case when t.wiki is not null then (select jsonb_build_object('w', c.id, 'k', c.link_key, 'd', t.doc, 't', t.doc_title)
      from public.oc_catalog8834 c join public.oc_shortshare8812 s on s.id = c.id where c.id = t.wiki and not c.hidden and s.expires_at > now()) end))
$$;
-- 갠홈에 공개로 쓴 글을 프로필에서 보여 주는 모양
create or replace function oc_profile9048.homeout(h oc_home9041.homes, t oc_home9041.docs, u uuid, chars jsonb, soc jsonb) returns jsonb language sql stable set search_path to '' as $$
  select jsonb_strip_nulls(jsonb_build_object('id', substr(t.path, 7), 'h', h.handle, 't', left(coalesce(t.data->>'t', ''), 4000), 'g', nullif(t.data->'g', 'null'::jsonb),
    'im', coalesce((select jsonb_agg(e->>'src') from (select e from jsonb_array_elements(case when jsonb_typeof(t.data->'im') = 'array' then t.data->'im' else '[]'::jsonb end
      || case when jsonb_typeof(t.data->'img') = 'object' then jsonb_build_array(t.data->'img') else '[]'::jsonb end) e limit 4) q where e->>'src' ~ '^a:h~[0-9a-f-]{36}~[0-9a-f]{32}\.[a-z]{3,4}$'), '[]'::jsonb),
    'at', (t.data->>'at')::bigint, 'as', (select left(c->>'name', 60) from jsonb_array_elements(chars) c where c->>'id' = t.data->>'as' and coalesce(c->>'pv', '') not in ('1', 'true') limit 1),
    'n', case when coalesce(soc->>'pl', '1') = '1' then (select count(*) from oc_home9041.likes l where l.home = h.uid and l.target = 'p/' || substr(t.path, 7)) end,
    'me', case when exists(select 1 from oc_home9041.likes l where l.home = h.uid and l.target = 'p/' || substr(t.path, 7) and l.author = u) then 1 end,
    'c', case when coalesce(soc->>'cm', '1') = '1' then (select count(*) from oc_home9041.comments c where c.home = h.uid and c.post = substr(t.path, 7)) end))
$$;
-- 한 사람의 글 묶음: 프로필 글과 갠홈 공개 글을 시간순으로
create or replace function oc_profile9048.feed(o uuid, u uuid, before bigint, lim integer) returns jsonb language plpgsql stable set search_path to '' as $$
declare h oc_home9041.homes%rowtype; r jsonb; ch jsonb := '[]'::jsonb; soc jsonb := '{}'::jsonb;
begin
  select * into h from oc_home9041.homes where uid = o and open and not hidden and pf_sync;
  if h.uid is not null then
    select case when jsonb_typeof(d.data->'chars') = 'array' then d.data->'chars' else '[]'::jsonb end, coalesce(d.data->'soc', '{}'::jsonb) into ch, soc
      from oc_home9041.docs d where d.uid = o and d.path = 'room/home';
    ch := coalesce(ch, '[]'::jsonb); soc := coalesce(soc, '{}'::jsonb);
  end if;
  select coalesce(jsonb_agg(q.x order by q.at desc, q.k), '[]'::jsonb) into r from (
    select z.* from (
      select floor(extract(epoch from t.created_at) * 1000)::bigint at, t.id::text k, oc_profile9048.out(t, u) x
        from oc_profile9048.posts t where t.uid = o and (not t.hidden or o = u) and (before is null or t.created_at < to_timestamp(before / 1000.0))
      union all
      select (t.data->>'at')::bigint, t.path, oc_profile9048.homeout(h, t, u, ch, soc)
        from oc_home9041.docs t where h.uid is not null and t.uid = o and t.path like 'posts/%' and coalesce(t.data->>'at', '') ~ '^[0-9]{12,14}$'
          and (before is null or (t.data->>'at')::bigint < before)
    ) z order by z.at desc, z.k limit lim) q;
  return r;
end $$;
revoke all on function oc_profile9048.out(oc_profile9048.posts, uuid), oc_profile9048.homeout(oc_home9041.homes, oc_home9041.docs, uuid, jsonb, jsonb), oc_profile9048.feed(uuid, uuid, bigint, integer) from public, anon, authenticated;

create or replace function public.oc_profile9048(p jsonb) returns jsonb language plpgsql security definer set search_path to '' as $$
declare
  u uuid := auth.uid(); a text := coalesce(p->>'action', ''); ok boolean;
  v oc_release8846.creator_profiles%rowtype; h oc_home9041.homes%rowtype; t oc_profile9048.posts%rowtype;
  o uuid; pid uuid; r jsonb; d jsonb; n integer; b bigint; s text; w uuid; nm text; s2 text; im text[];
  uuidre constant text := '^[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}$';
begin
  if jsonb_typeof(p) is distinct from 'object' or octet_length(p::text) > 160000 then return jsonb_build_object('ok', false, 'error', 'invalid'); end if;
  ok := oc_home9041.member(u); if not ok then u := null; end if;

  if a in ('open', 'feed', 'comments') then
    if coalesce(p->>'mine', '') = 'true' then
      if u is null then return jsonb_build_object('ok', false, 'error', 'login'); end if;
      select * into v from oc_release8846.creator_profiles where uid = u; o := u;
    elsif coalesce(p->>'id', '') ~ uuidre then select * into v from oc_release8846.creator_profiles where public_id = (p->>'id')::uuid;
    elsif coalesce(p->>'wiki', '') ~ uuidre then
      select cp.* into v from oc_release8846.creator_profiles cp join oc_release8846.creator_wikis cw on cw.uid = cp.uid join public.oc_catalog8834 c on c.id = cw.wiki join public.oc_shortshare8812 z on z.id = c.id
        where c.id = (p->>'wiki')::uuid and not c.hidden and z.expires_at > now();
    elsif coalesce(p->>'message', '') ~ uuidre then
      select cp.* into v from oc_release8846.creator_profiles cp join oc_release8846.creator_actors ca on ca.uid = cp.uid join public.oc_messages8834 m on m.owner_hash = ca.actor
        where m.id = (p->>'message')::uuid and not m.hidden and (m.parent_post is null or exists(select 1 from public.oc_messages8834 q where q.id = m.parent_post and not q.hidden));
    elsif coalesce(p->>'handle', '') ~ '^[a-z0-9_-]{3,32}$' then
      select cp.* into v from oc_release8846.creator_profiles cp join oc_home9041.homes z on z.uid = cp.uid where z.handle = p->>'handle' and z.open and not z.hidden and z.pf_link;
    end if;
    if o is null then
      if v.uid is null or (not v.visible and v.uid is distinct from u) then return jsonb_build_object('ok', true, 'profile', null); end if;
      o := v.uid;
    end if;
    if a = 'feed' then
      if coalesce(p->>'before', '') !~ '^[0-9]{1,14}$' then return jsonb_build_object('ok', false, 'error', 'invalid'); end if;
      return jsonb_build_object('ok', true, 'posts', oc_profile9048.feed(o, u, (p->>'before')::bigint, 20));
    end if;
    if a = 'comments' then
      return jsonb_build_object('ok', true, 'rows', coalesce((select jsonb_agg(to_jsonb(x) order by x.at desc) from (
        select * from (
          select 'm' k, m.id::text id, m.body, m.created_at at, m.wiki_id w, m.doc_id d, c.link_key, m.parent_post pp,
            coalesce((select left(e->>'title', 120) from jsonb_array_elements(case when jsonb_typeof(c.document_index8840) = 'array' then c.document_index8840 else '[]'::jsonb end) e where e->>'id' = m.doc_id limit 1), c.title,
              (select z.title from public.oc_messages8834 z where z.id = m.parent_post)) title
          from oc_release8846.creator_actors ca join public.oc_messages8834 m on m.owner_hash = ca.actor left join public.oc_catalog8834 c on c.id = m.wiki_id left join public.oc_shortshare8812 z on z.id = c.id
          where ca.uid = o and (m.kind = 'comment' or m.parent_post is not null) and not m.hidden
            and ((m.wiki_id is not null and not c.hidden and z.expires_at > now()) or (m.wiki_id is null and m.parent_post is not null and exists(select 1 from public.oc_messages8834 q where q.id = m.parent_post and not q.hidden)))
          union all
          select 't', k.id::text, k.body, k.created_at, cp.public_id, 'x' || replace(q.id::text, '-', ''), null, null, cp.name
          from oc_profile9048.talks k join oc_profile9048.posts q on q.id = k.post join oc_release8846.creator_profiles cp on cp.uid = q.uid
          where k.uid = o and not k.hidden and not q.hidden and cp.visible
        ) y order by y.at desc limit 100) x), '[]'::jsonb));
    end if;
    select * into h from oc_home9041.homes where uid = o;
    if h.uid is not null and o is distinct from u and (not h.open or h.hidden or not h.pf_link) then h := null; end if;
    return jsonb_build_object('ok', true, 'self', coalesce(o = u, false), 'member', u is not null, 'visible', coalesce(v.visible, false),
      'profile', case when v.uid is not null then jsonb_build_object('id', v.public_id, 'name', v.name, 'bio', v.bio, 'avatar', v.avatar, 'banner', v.banner, 'theme', v.theme) end,
      'followers', (select count(*) from oc_social8894.follows8897 f where f.creator = o),
      'following', exists(select 1 from oc_social8894.follows8897 f where f.creator = o and f.follower = u),
      'relation', (select z.state from oc_social8894.relations8897 z where z.sender = u and z.recipient = o),
      'blocked', exists(select 1 from oc_home9041.blocks z where z.uid = u and z.blocked = o),
      'home', case when h.uid is not null then jsonb_build_object('handle', h.handle, 'title', (select left(q.data->>'title', 60) from oc_home9041.docs q where q.uid = h.uid and q.path = 'room/home'), 'open', h.open) || case when o = u then jsonb_build_object('link', h.pf_link, 'sync', h.pf_sync) else '{}'::jsonb end end,
      'wikis', coalesce((select jsonb_agg(to_jsonb(x)) from (select c.id, c.title, c.summary, c.link_key, c.document_index8840 docs, floor(extract(epoch from c.created_at) * 1000) at
        from oc_release8846.creator_wikis cw join public.oc_catalog8834 c on c.id = cw.wiki join public.oc_shortshare8812 z on z.id = c.id where cw.uid = o and not c.hidden and z.expires_at > now() order by c.created_at desc limit 100) x), '[]'::jsonb),
      'sdocs', coalesce((select jsonb_agg(to_jsonb(x)) from (select q.id, q.source_id src, q.title, q.slug, left(q.body, 400) t, floor(extract(epoch from q.updated_at) * 1000) at from oc_group8861.search_docs8862 q where q.uid = o and q.published order by q.updated_at desc limit 100) x), '[]'::jsonb),
      'posts', oc_profile9048.feed(o, u, null, 20),
      'postn', (select count(*) from oc_profile9048.posts q where q.uid = o and not q.hidden) + (select count(*) from oc_home9041.docs q join oc_home9041.homes z on z.uid = q.uid and z.open and not z.hidden and z.pf_sync where q.uid = o and q.path like 'posts/%'));
  end if;

  -- 글 하나를 가리키는 일
  if a in ('talks', 'like', 'say', 'drop', 'edit', 'report') and coalesce(p->>'post', '') ~ '^x[0-9a-f]{32}$' then
    pid := substr(p->>'post', 2)::uuid;
    select q.* into t from oc_profile9048.posts q where q.id = pid and (q.uid = u or (not q.hidden and exists(select 1 from oc_release8846.creator_profiles cp where cp.uid = q.uid and cp.visible)));
    if t.id is null then return jsonb_build_object('ok', false, 'error', 'none'); end if;
  end if;
  if a = 'talks' then
    if t.id is null then return jsonb_build_object('ok', false, 'error', 'none'); end if;
    return jsonb_build_object('ok', true, 'items', coalesce((select jsonb_agg(jsonb_build_object('id', k.id, 'n', k.name, 't', k.body, 'at', floor(extract(epoch from k.created_at) * 1000), 'me', coalesce(k.uid = u, false), 'o', k.uid = t.uid,
      'h', (select z.handle from oc_home9041.homes z where z.uid = k.uid and z.open and not z.hidden and z.pf_link), 'pf', (select cp.public_id from oc_release8846.creator_profiles cp where cp.uid = k.uid and cp.visible)) order by k.created_at)
      from (select * from oc_profile9048.talks x where x.post = t.id and not x.hidden and not exists(select 1 from oc_home9041.blocks z where z.blocked = x.uid and z.uid in (t.uid, u)) order by x.created_at desc limit 200) k), '[]'::jsonb));
  end if;

  if u is null then return jsonb_build_object('ok', false, 'error', 'login'); end if;

  if a = 'post' then
    if not exists(select 1 from oc_release8846.creator_profiles cp where cp.uid = u and cp.visible) then return jsonb_build_object('ok', false, 'error', 'private'); end if;
    s := btrim(coalesce(p->>'body', ''));
    if jsonb_typeof(coalesce(p->'imgs', '[]'::jsonb)) <> 'array' or jsonb_array_length(coalesce(p->'imgs', '[]'::jsonb)) > 4 or char_length(s) > 2000 then return jsonb_build_object('ok', false, 'error', 'invalid'); end if;
    select coalesce(array_agg(x order by i), '{}') into im from jsonb_array_elements_text(coalesce(p->'imgs', '[]'::jsonb)) with ordinality e(x, i);
    if exists(select 1 from unnest(im) x where x !~ '^[0-9a-f]{32}\.(webp|jpg|png|gif)$' or not exists(select 1 from storage.objects ob where ob.bucket_id = 'oc-profile9048' and ob.name = x and ob.owner_id = u::text)) then return jsonb_build_object('ok', false, 'error', 'invalid'); end if;
    if coalesce(p->>'wiki', '') ~ uuidre then
      select cw.wiki into w from oc_release8846.creator_wikis cw where cw.wiki = (p->>'wiki')::uuid and cw.uid = u;
      if w is null then return jsonb_build_object('ok', false, 'error', 'invalid'); end if;
    end if;
    if s = '' and cardinality(im) = 0 and w is null then return jsonb_build_object('ok', false, 'error', 'empty'); end if;
    perform pg_advisory_xact_lock(hashtextextended(u::text, 9048));
    if (select count(*) from oc_profile9048.posts q where q.uid = u and q.created_at > now() - interval '10 minutes') >= 10 then return jsonb_build_object('ok', false, 'error', 'slow'); end if;
    if (select count(*) from oc_profile9048.posts q where q.uid = u) >= 2000 then return jsonb_build_object('ok', false, 'error', 'full'); end if;
    if pg_catalog.pg_database_size(pg_catalog.current_database()) > 6442450944 then return jsonb_build_object('ok', false, 'error', 'capacity'); end if;
    insert into oc_profile9048.posts(uid, body, imgs, wiki, doc, doc_title) values(u, s, im, w, case when w is not null then left(p->>'doc', 100) end, case when w is not null then left(p->>'title', 200) end) returning * into t;
    return jsonb_build_object('ok', true, 'post', oc_profile9048.out(t, u));
  end if;
  if a in ('edit', 'drop') then
    if t.id is null or t.uid <> u then return jsonb_build_object('ok', false, 'error', 'none'); end if;
    if a = 'drop' then delete from oc_profile9048.posts where id = t.id; return jsonb_build_object('ok', true, 'files', to_jsonb(t.imgs)); end if;
    s := btrim(coalesce(p->>'body', ''));
    if char_length(s) > 2000 or (s = '' and cardinality(t.imgs) = 0 and t.wiki is null) then return jsonb_build_object('ok', false, 'error', 'empty'); end if;
    update oc_profile9048.posts set body = s, edited_at = now() where id = t.id returning * into t;
    return jsonb_build_object('ok', true, 'post', oc_profile9048.out(t, u));
  end if;
  if a in ('like', 'say') then
    if t.id is null or exists(select 1 from oc_home9041.blocks z where (z.uid = t.uid and z.blocked = u) or (z.uid = u and z.blocked = t.uid)) then return jsonb_build_object('ok', false, 'error', 'none'); end if;
    if a = 'like' then
      if coalesce(p->>'on', 'true') = 'true' then insert into oc_profile9048.likes(post, uid) values(t.id, u) on conflict do nothing;
      else delete from oc_profile9048.likes l where l.post = t.id and l.uid = u; end if;
      return jsonb_build_object('ok', true, 'n', (select count(*) from oc_profile9048.likes l where l.post = t.id));
    end if;
    s := btrim(coalesce(p->>'body', ''));
    if char_length(s) not between 1 and 500 then return jsonb_build_object('ok', false, 'error', 'invalid'); end if;
    if (select count(*) from oc_profile9048.talks k where k.uid = u and k.created_at > now() - interval '1 minute') >= 10 then return jsonb_build_object('ok', false, 'error', 'slow'); end if;
    if (select count(*) from oc_profile9048.talks k where k.post = t.id) >= 500 then return jsonb_build_object('ok', false, 'error', 'full'); end if;
    if pg_catalog.pg_database_size(pg_catalog.current_database()) > 6442450944 then return jsonb_build_object('ok', false, 'error', 'capacity'); end if;
    insert into oc_profile9048.talks(post, uid, name, body) values(t.id, u, left(coalesce((select cp.name from oc_release8846.creator_profiles cp where cp.uid = u and cp.visible),
      (select nullif(btrim(coalesce(nullif(btrim(pr.nickname), ''), pr.username)), '') from oc_sync_private8845.profiles pr where pr.uid = u), '회원'), 60), s);
    return jsonb_build_object('ok', true);
  end if;
  if a = 'unsay' then
    if coalesce(p->>'id', '') !~ uuidre then return jsonb_build_object('ok', false, 'error', 'invalid'); end if;
    delete from oc_profile9048.talks k where k.id = (p->>'id')::uuid and (k.uid = u or exists(select 1 from oc_profile9048.posts q where q.id = k.post and q.uid = u));
    return jsonb_build_object('ok', true);
  end if;
  if a = 'report' then
    s := left(btrim(coalesce(p->>'reason', '')), 300); if s = '' then return jsonb_build_object('ok', false, 'error', 'invalid'); end if;
    if coalesce(p->>'talk', '') ~ uuidre then
      select 'pftalk:' || k.id, left(k.name || ': ' || k.body, 500) into nm, s2 from oc_profile9048.talks k where k.id = (p->>'talk')::uuid and k.uid <> u and not k.hidden;
    elsif t.id is not null and t.uid <> u then nm := 'pfpost:' || t.id; s2 := left(t.body, 500);
    elsif coalesce(p->>'id', '') ~ uuidre then select 'pf:' || cp.public_id, left(cp.name || ': ' || cp.bio, 500) into nm, s2 from oc_release8846.creator_profiles cp where cp.public_id = (p->>'id')::uuid and cp.visible and cp.uid <> u; end if;
    if nm is null then return jsonb_build_object('ok', false, 'error', 'none'); end if;
    if (select count(*) from public.oc_reports8834 q where q.reporter_hash = sha256(convert_to(u::text, 'UTF8')) and q.created_at > now() - interval '1 day') >= 30 then return jsonb_build_object('ok', false, 'error', 'slow'); end if;
    insert into public.oc_reports8834(reporter_hash, target, reason, excerpt) values(sha256(convert_to(u::text, 'UTF8')), nm, s, coalesce(s2, ''))
      on conflict(reporter_hash, target) do update set reason = excluded.reason, state = 'pending', created_at = now();
    return jsonb_build_object('ok', true);
  end if;
  if a = 'block' then
    if coalesce(p->>'id', '') ~ uuidre then select cp.uid into w from oc_release8846.creator_profiles cp where cp.public_id = (p->>'id')::uuid;
    elsif coalesce(p->>'talk', '') ~ uuidre then select k.uid into w from oc_profile9048.talks k where k.id = (p->>'talk')::uuid; end if;
    if w is null or w = u then return jsonb_build_object('ok', false, 'error', 'none'); end if;
    if coalesce(p->>'on', 'true') <> 'true' then delete from oc_home9041.blocks z where z.uid = u and z.blocked = w; return jsonb_build_object('ok', true, 'on', false); end if;
    if (select count(*) from oc_home9041.blocks z where z.uid = u) >= 500 then return jsonb_build_object('ok', false, 'error', 'full'); end if;
    insert into oc_home9041.blocks(uid, blocked, name) values(u, w, left(coalesce((select cp.name from oc_release8846.creator_profiles cp where cp.uid = w), '회원'), 60)) on conflict do nothing;
    delete from oc_social8894.follows8897 f where (f.follower = u and f.creator = w) or (f.follower = w and f.creator = u);
    return jsonb_build_object('ok', true, 'on', true);
  end if;

  -- 갠홈 연동: 끄고 켜기, 서로 맞추기
  select * into h from oc_home9041.homes where uid = u;
  if h.uid is null then return jsonb_build_object('ok', false, 'error', 'no_home'); end if;
  if a = 'set' then
    update oc_home9041.homes set pf_link = case when jsonb_typeof(p->'link') = 'boolean' then (p->>'link')::boolean else pf_link end,
      pf_sync = case when jsonb_typeof(p->'sync') = 'boolean' then (p->>'sync')::boolean else pf_sync end where uid = u returning * into h;
    return jsonb_build_object('ok', true, 'link', h.pf_link, 'sync', h.pf_sync);
  end if;
  if not h.pf_sync then return jsonb_build_object('ok', false, 'error', 'off'); end if;
  nm := btrim(coalesce(p->>'name', ''));
  if a = 'tohome' then -- 위키 프로필에서 고친 것을 갠홈에
    select q.data into d from oc_home9041.docs q where q.uid = u and q.path = 'room/home' for update;
    d := coalesce(d, '{}'::jsonb);
    if p ? 'name' and char_length(nm) between 1 and 40 then d := jsonb_set(d, '{owner}', to_jsonb(nm)); end if;
    if p ? 'bio' then d := jsonb_set(d, '{bio}', to_jsonb(left(coalesce(p->>'bio', ''), 300))); end if;
    foreach s in array array['ava', 'ban'] loop
      if p ? s then
        if p->>s = '' then d := jsonb_set(d, array[s], 'null'::jsonb);
        elsif p->>s ~ ('^a:h~' || u::text || '~[0-9a-f]{32}\.(webp|jpg|png)$') then d := jsonb_set(d, array[s], jsonb_build_object('src', p->>s, 'x', 50, 'y', 50, 'z', 1)); end if;
      end if;
    end loop;
    if octet_length(d::text) > 400000 then return jsonb_build_object('ok', false, 'error', 'size'); end if;
    insert into oc_home9041.docs(uid, path, data, bytes) values(u, 'room/home', d, octet_length(d::text)) on conflict(uid, path) do update set data = excluded.data, bytes = excluded.bytes, updated_at = now();
    update oc_home9041.homes set updated_at = now() where uid = u;
    return jsonb_build_object('ok', true);
  end if;
  if a = 'towiki' then -- 갠홈에서 고친 것을 위키 프로필에. 공개 여부는 바꾸지 않는다
    if (p ? 'avatar' and (length(p->>'avatar') > 48000 or (p->>'avatar' <> '' and p->>'avatar' !~ '^data:image/(webp|jpeg);base64,[A-Za-z0-9+/=]+$')))
      or (p ? 'banner' and (length(p->>'banner') > 80000 or (p->>'banner' <> '' and p->>'banner' !~ '^data:image/(webp|jpeg);base64,[A-Za-z0-9+/=]+$')))
      or (p ? 'name' and char_length(nm) > 40) then return jsonb_build_object('ok', false, 'error', 'invalid'); end if;
    if (select coalesce(sum(length(avatar) + length(banner)), 0) from oc_release8846.creator_profiles where uid <> u) > 41800000 then return jsonb_build_object('ok', false, 'error', 'capacity'); end if;
    insert into oc_release8846.creator_profiles(uid, name, bio, avatar, banner, theme, visible)
      values(u, coalesce(nullif(nm, ''), (select nullif(btrim(pr.nickname), '') from oc_sync_private8845.profiles pr where pr.uid = u), h.handle), left(coalesce(p->>'bio', ''), 300), coalesce(p->>'avatar', ''), coalesce(p->>'banner', ''), '', false)
      on conflict(uid) do update set name = case when nm <> '' then excluded.name else oc_release8846.creator_profiles.name end,
        bio = case when p ? 'bio' then excluded.bio else oc_release8846.creator_profiles.bio end,
        avatar = case when p ? 'avatar' then excluded.avatar else oc_release8846.creator_profiles.avatar end,
        banner = case when p ? 'banner' then excluded.banner else oc_release8846.creator_profiles.banner end, updated_at = now() returning * into v;
    if nm <> '' then perform public.oc_name9031(jsonb_build_object('action', 'set', 'name', nm)); end if;
    return jsonb_build_object('ok', true, 'visible', v.visible, 'id', v.public_id);
  end if;
  return jsonb_build_object('ok', false, 'error', 'invalid');
end $$;
revoke all on function public.oc_profile9048(jsonb) from public;
grant execute on function public.oc_profile9048(jsonb) to anon, authenticated;

-- 프로필 글에 올리는 사진. 파일 이름에 회원 번호가 들어가지 않는다
insert into storage.buckets(id, name, public, file_size_limit, allowed_mime_types)
  values('oc-profile9048', 'oc-profile9048', true, 5242880, array['image/jpeg', 'image/png', 'image/webp', 'image/gif']) on conflict(id) do nothing;
create or replace function public.oc_profile_ok9048() returns boolean language sql stable security definer set search_path to '' as $$
  select oc_home9041.member(auth.uid()) and exists(select 1 from oc_release8846.creator_profiles cp where cp.uid = auth.uid() and cp.visible)
    and (select count(*) < 600 and coalesce(sum((o.metadata->>'size')::bigint), 0) < 104857600 from storage.objects o where o.bucket_id = 'oc-profile9048' and o.owner_id = auth.uid()::text)
    and (select coalesce(sum((o.metadata->>'size')::bigint), 0) < 10737418240 from storage.objects o where o.bucket_id = 'oc-profile9048')
$$;
revoke all on function public.oc_profile_ok9048() from public, anon;
grant execute on function public.oc_profile_ok9048() to authenticated;
drop policy if exists oc_profile9048_insert on storage.objects;
drop policy if exists oc_profile9048_select on storage.objects;
drop policy if exists oc_profile9048_delete on storage.objects;
drop policy if exists oc_home9041_admin_select on storage.objects;
drop policy if exists oc_home9041_admin_delete on storage.objects;
create policy oc_profile9048_insert on storage.objects for insert to authenticated
  with check (bucket_id = 'oc-profile9048' and name ~ '^[0-9a-f]{32}\.(jpg|png|webp|gif)$' and public.oc_profile_ok9048());
create policy oc_profile9048_select on storage.objects for select to authenticated using (bucket_id = 'oc-profile9048' and (owner_id = auth.uid()::text or public.oc_sound_admin9026()));
create policy oc_profile9048_delete on storage.objects for delete to authenticated using (bucket_id = 'oc-profile9048' and (owner_id = auth.uid()::text or public.oc_sound_admin9026()));
-- 계정을 지울 때 갠홈 그림까지 지울 수 있게 한다
create policy oc_home9041_admin_select on storage.objects for select to authenticated using (bucket_id = 'oc-home9041' and public.oc_sound_admin9026());
create policy oc_home9041_admin_delete on storage.objects for delete to authenticated using (bucket_id = 'oc-home9041' and public.oc_sound_admin9026());
create or replace function public.oc_files9048(p_uid uuid) returns jsonb language plpgsql stable security definer set search_path to '' as $$
begin
  if not coalesce(oc_operator.admin_session_allowed(), false) then raise insufficient_privilege; end if;
  return coalesce((select jsonb_object_agg(q.b, q.l) from (select o.bucket_id b, jsonb_agg(o.name) l from storage.objects o where o.owner_id = p_uid::text and o.bucket_id in ('oc-home9041', 'oc-profile9048', 'oc-image9038') group by 1) q), '{}'::jsonb);
end $$;
revoke all on function public.oc_files9048(uuid) from public, anon;
grant execute on function public.oc_files9048(uuid) to authenticated;

-- 갠홈을 열 때: 위키 프로필 주소와 프로필에 쓴 글을 함께 준다
do $do$
declare d text := pg_get_functiondef('public.oc_home9041(jsonb)'::regprocedure); n text;
begin
  if position('''wp'',' in d) = 0 then
    n := replace(d, $a$    return jsonb_build_object('ok', true, 'handle', h.handle, 'mine', mine, 'open', h.open, 'hidden', mine and h.hidden,$a$,
      $b$    return jsonb_build_object('ok', true, 'handle', h.handle, 'mine', mine, 'open', h.open, 'hidden', mine and h.hidden,
      'pf', case when mine then jsonb_build_object('link', h.pf_link, 'sync', h.pf_sync) end,
      'pfid', (select cp.public_id from oc_release8846.creator_profiles cp where cp.uid = h.uid and cp.visible and h.pf_link),
      'wp', case when h.pf_sync then coalesce((select jsonb_agg(oc_profile9048.out(q, u) order by q.created_at desc) from (select * from oc_profile9048.posts z where z.uid = h.uid and not z.hidden
        and exists(select 1 from oc_release8846.creator_profiles cp where cp.uid = h.uid and cp.visible) order by z.created_at desc limit 200) q), '[]'::jsonb) else '[]'::jsonb end,$b$);
    if n = d then raise exception 'oc_home9041 open not patched'; end if;
    execute n;
  end if;
end $do$;

-- 운영자: 사람들이 쓴 댓글과 글을 한곳에서 본다. 닫혀 있는 갠홈 안의 글은 넣지 않는다
create or replace function public.oc_talks9048_admin(p jsonb) returns jsonb language plpgsql security definer set search_path to '' as $$
declare a text := coalesce(p->>'action', 'list'); sc text := coalesce(p->>'src', 'all'); q text := left(lower(btrim(coalesce(p->>'q', ''))), 80); st text := coalesce(p->>'state', 'all'); ofs integer := 0; r jsonb; x jsonb; i uuid; k text; gid text; f jsonb;
  uuidre constant text := '^[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}$';
begin
  if not oc_operator.admin_session_allowed() then raise insufficient_privilege; end if;
  if coalesce(p->>'offset', '') ~ '^[0-9]{1,5}$' then ofs := (p->>'offset')::integer; end if;
  if a = 'list' then
    with w as (
      select case when m.wiki_id is not null then 'wiki' else 'board' end src, m.id::text id, m.author, m.body, m.created_at at, m.hidden,
        coalesce((select left(e->>'title', 120) from jsonb_array_elements(case when jsonb_typeof(c.document_index8840) = 'array' then c.document_index8840 else '[]'::jsonb end) e where e->>'id' = m.doc_id limit 1), c.title, z.title) ctx,
        case when c.link_key is not null and not c.hidden then '/?shared=1#snapshot/s' || c.id || '.' || c.link_key || coalesce('/' || m.doc_id, '') when z.id is not null then '/#board8834/' || z.id end url,
        'message:' || m.id target, null::text img
      from public.oc_messages8834 m left join public.oc_catalog8834 c on c.id = m.wiki_id left join public.oc_messages8834 z on z.id = m.parent_post where m.kind = 'comment' or m.parent_post is not null
      union all select 'notice', n.id::text, n.author, n.body, n.created_at, false, t.title, '/#board8834', 'notice:' || n.id, null from oc_release8846.notice_comments8878 n join oc_release8846.notices t on t.id = n.notice_id
      union all select 'home', c.id::text, c.name, coalesce(nullif(c.body, ''), '(주사위나 가위바위보)'), c.created_at, false, '갠홈 ' || h.handle, '/home/' || h.handle || '#o-' || c.post, 'homec:' || c.id, null from oc_home9041.comments c join oc_home9041.homes h on h.uid = c.home where h.open
      union all select 'guest', g.home::text || ':' || g.author::text || ':' || (e->>'id'), coalesce(nullif(e->>'n', ''), '이름 없음'), e->>'t', to_timestamp((e->>'at')::bigint / 1000.0), false, '갠홈 ' || h.handle || ' 방명록', '/home/' || h.handle, 'guest', null
        from oc_home9041.guests g join oc_home9041.homes h on h.uid = g.home cross join lateral jsonb_array_elements(g.items) e where h.open
      union all select 'profile', k1.id::text, k1.name, k1.body, k1.created_at, k1.hidden, coalesce(cp.name, '') || ' 프로필', '/#profile/' || cp.public_id, 'pftalk:' || k1.id, null from oc_profile9048.talks k1 join oc_profile9048.posts z on z.id = k1.post left join oc_release8846.creator_profiles cp on cp.uid = z.uid
      union all select 'post', z.id::text, coalesce(cp.name, ''), z.body, z.created_at, z.hidden, '프로필 글' || case when cardinality(z.imgs) > 0 then ', 사진 ' || cardinality(z.imgs) || '장' else '' end, '/#profile/' || cp.public_id, 'pfpost:' || z.id, z.imgs[1] from oc_profile9048.posts z left join oc_release8846.creator_profiles cp on cp.uid = z.uid
      union all select 'tl', t.id::text, t.author_name || coalesce(' (' || nullif(t.oc_name, '') || ')', ''), t.body, t.created_at, t.hidden, case when t.reply_to is null then '타임라인 글' else '타임라인 답글' end, '/#timeline9014', 'tl:' || t.id, null from oc_tl9014.posts t where t.reblog_of is null
    ), v as (select w.*, (select count(*) from public.oc_reports8834 rp where rp.target = w.target) rep from w
      where (sc = 'all' or w.src = sc) and (q = '' or position(q in lower(coalesce(w.author, '') || ' ' || coalesce(w.body, '') || ' ' || coalesce(w.ctx, ''))) > 0) and (st <> 'hidden' or w.hidden))
    select jsonb_build_object('ok', true, 'total', (select count(*) from v where st <> 'reported' or v.rep > 0), 'n', (select coalesce(jsonb_object_agg(s.src, s.c), '{}'::jsonb) from (select w.src, count(*) c from w group by 1) s),
      'rows', coalesce((select jsonb_agg(to_jsonb(y) order by y.at desc, y.id) from (select * from v where st <> 'reported' or v.rep > 0 order by v.at desc, v.id limit 50 offset ofs) y), '[]'::jsonb)) into r;
    return r;
  end if;
  if a not in ('hide', 'restore', 'delete') then return jsonb_build_object('ok', false, 'error', 'invalid'); end if;
  k := split_part(coalesce(p->>'id', ''), ':', 1); if k !~ uuidre then return jsonb_build_object('ok', false, 'error', 'invalid'); end if; i := k::uuid;
  if sc = 'guest' and a = 'delete' then
    gid := split_part(p->>'id', ':', 3); if split_part(p->>'id', ':', 2) !~ uuidre then return jsonb_build_object('ok', false, 'error', 'invalid'); end if;
    update oc_home9041.guests g set items = coalesce((select jsonb_agg(o.value order by o.ordinality) from jsonb_array_elements(g.items) with ordinality o where o.value->>'id' <> gid), '[]'::jsonb) where g.home = i and g.author = split_part(p->>'id', ':', 2)::uuid;
    delete from oc_home9041.guests g where g.items = '[]'::jsonb;
  elsif a = 'delete' then
    if sc in ('board', 'wiki') then delete from public.oc_messages8834 m where m.id = i and (m.kind = 'comment' or m.parent_post is not null);
    elsif sc = 'notice' then delete from oc_release8846.notice_comments8878 n where n.id = i;
    elsif sc = 'home' then delete from oc_home9041.comments c where c.id = i;
    elsif sc = 'profile' then delete from oc_profile9048.talks t where t.id = i;
    elsif sc = 'post' then select to_jsonb(z.imgs) into f from oc_profile9048.posts z where z.id = i; delete from oc_profile9048.posts z where z.id = i;
    elsif sc = 'tl' then delete from oc_tl9014.posts t where t.id = i;
    else return jsonb_build_object('ok', false, 'error', 'invalid'); end if;
  elsif sc in ('board', 'wiki') then update public.oc_messages8834 m set hidden = (a = 'hide') where m.id = i;
  elsif sc = 'profile' then update oc_profile9048.talks t set hidden = (a = 'hide') where t.id = i;
  elsif sc = 'post' then update oc_profile9048.posts z set hidden = (a = 'hide') where z.id = i;
  elsif sc = 'tl' then update oc_tl9014.posts t set hidden = (a = 'hide') where t.id = i;
  else return jsonb_build_object('ok', false, 'error', 'invalid'); end if;
  insert into oc_operator.audit(admin_id, action, target) values(auth.uid(), 'talk_' || a, sc || ':' || left(p->>'id', 120));
  return jsonb_build_object('ok', true, 'files', coalesce(f, '[]'::jsonb));
end $$;
revoke all on function public.oc_talks9048_admin(jsonb) from public, anon;
grant execute on function public.oc_talks9048_admin(jsonb) to authenticated;
