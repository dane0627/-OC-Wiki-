-- 9.0.14 자캐 타임라인 (실험 기능)
-- 글·답글·리블로그·하트·신고를 공용 서버에 저장해 다른 이용자와 주고받는다.
-- 구독은 기존 창작자 구독 표(oc_social8894.follows8897)를 함께 쓴다.
-- 표는 API에 노출하지 않는 스키마에 두고, 모든 읽기·쓰기는 public.oc_timeline9014 하나로만 한다.

create schema if not exists oc_tl9014;
revoke all on schema oc_tl9014 from public, anon, authenticated;

create table if not exists oc_tl9014.posts(
  id uuid primary key default gen_random_uuid(),
  author_id uuid not null references auth.users(id) on delete cascade,
  author_name text not null check (char_length(author_name) between 1 and 40),
  oc_name text not null default '' check (char_length(oc_name) <= 60),
  oc_note text not null default '' check (char_length(oc_note) <= 80),
  oc_image text not null default '' check (octet_length(oc_image) <= 12000),
  body text not null default '' check (char_length(body) <= 1000),
  tags text[] not null default '{}' check (cardinality(tags) <= 8),
  reply_to uuid references oc_tl9014.posts(id) on delete cascade,
  reblog_of uuid references oc_tl9014.posts(id) on delete cascade,
  pinned_reply uuid,
  hidden boolean not null default false,
  created_at timestamptz not null default now()
);
create index if not exists tl9014_feed on oc_tl9014.posts(created_at desc) where reply_to is null and not hidden;
create index if not exists tl9014_replies on oc_tl9014.posts(reply_to, created_at) where reply_to is not null;
create index if not exists tl9014_author on oc_tl9014.posts(author_id, created_at desc);
create index if not exists tl9014_reblog on oc_tl9014.posts(reblog_of) where reblog_of is not null;
create index if not exists tl9014_tags on oc_tl9014.posts using gin(tags);

create table if not exists oc_tl9014.hearts(
  post_id uuid not null references oc_tl9014.posts(id) on delete cascade,
  uid uuid not null references auth.users(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key(post_id, uid)
);
create table if not exists oc_tl9014.reports(
  post_id uuid not null references oc_tl9014.posts(id) on delete cascade,
  reporter uuid not null references auth.users(id) on delete cascade,
  reason text not null default '' check (char_length(reason) <= 200),
  created_at timestamptz not null default now(),
  primary key(post_id, reporter)
);
alter table oc_tl9014.posts enable row level security;
alter table oc_tl9014.hearts enable row level security;
alter table oc_tl9014.reports enable row level security;
revoke all on all tables in schema oc_tl9014 from public, anon, authenticated;

create or replace function oc_tl9014.card(x oc_tl9014.posts, viewer uuid)
returns jsonb language sql stable set search_path = '' as $$
  select jsonb_build_object(
    'id', x.id, 'author_id', x.author_id, 'author_name', x.author_name,
    'oc_name', x.oc_name, 'oc_note', x.oc_note, 'oc_image', x.oc_image,
    'body', x.body, 'tags', to_jsonb(x.tags), 'reply_to', x.reply_to,
    'pinned_reply', x.pinned_reply, 'created_at', x.created_at,
    'hearts', (select count(*) from oc_tl9014.hearts h where h.post_id = x.id),
    'replies', (select count(*) from oc_tl9014.posts c where c.reply_to = x.id and not c.hidden),
    'reblogs', (select count(*) from oc_tl9014.posts b where b.reblog_of = x.id and not b.hidden),
    'liked', viewer is not null and exists(select 1 from oc_tl9014.hearts h where h.post_id = x.id and h.uid = viewer),
    'reblogged', viewer is not null and exists(select 1 from oc_tl9014.posts b where b.reblog_of = x.id and b.author_id = viewer),
    'reblog', (select jsonb_build_object('id', o.id, 'author_id', o.author_id, 'author_name', o.author_name,
                 'oc_name', o.oc_name, 'oc_note', o.oc_note, 'oc_image', o.oc_image, 'body', o.body,
                 'tags', to_jsonb(o.tags), 'created_at', o.created_at,
                 'hearts', (select count(*) from oc_tl9014.hearts h where h.post_id = o.id),
                 'liked', viewer is not null and exists(select 1 from oc_tl9014.hearts h where h.post_id = o.id and h.uid = viewer))
               from oc_tl9014.posts o where o.id = x.reblog_of and not o.hidden)
  )
$$;
revoke all on function oc_tl9014.card(oc_tl9014.posts, uuid) from public, anon, authenticated;

create or replace function public.oc_timeline9014(p jsonb)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  u uuid := auth.uid();
  a text := coalesce(p->>'action', '');
  verified boolean := false;
  mode text := coalesce(p->>'mode', 'all');
  lim int := 30;
  before0 timestamptz;
  who uuid;
  pid uuid;
  target uuid;
  rows0 jsonb;
  row0 oc_tl9014.posts;
  body0 text := btrim(coalesce(p->>'body', ''));
  name0 text := btrim(coalesce(p->>'name', ''));
  ocname0 text := btrim(coalesce(p->>'oc_name', ''));
  ocnote0 text := btrim(coalesce(p->>'oc_note', ''));
  ocimg0 text := coalesce(p->>'oc_image', '');
  tags0 text[] := '{}';
  t text;
  n int;
  uuidre constant text := '^[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}$';
begin
  if jsonb_typeof(p) is distinct from 'object' or octet_length(p::text) > 40000 then
    return jsonb_build_object('ok', false, 'error', '요청 형식이 올바르지 않아요.');
  end if;
  verified := u is not null and exists(
    select 1 from auth.users au where au.id = u and au.email_confirmed_at is not null
      and coalesce(au.is_anonymous, false) = false and (au.banned_until is null or au.banned_until < now()));
  if not verified then u := null; end if;
  if coalesce(p->>'before', '') <> '' then
    begin before0 := (p->>'before')::timestamptz; exception when others then before0 := null; end;
  end if;

  -- 읽기: 로그인하지 않아도 볼 수 있다
  if a = 'feed' then
    if mode = 'user' or mode = 'oc' then
      if coalesce(p->>'uid', '') !~ uuidre then return jsonb_build_object('ok', false, 'error', '사람을 찾을 수 없어요.'); end if;
      who := (p->>'uid')::uuid;
    end if;
    if mode = 'tag' then t := left(btrim(coalesce(p->>'tag', '')), 20); end if;
    select coalesce(jsonb_agg(oc_tl9014.card(x, u) order by x.created_at desc), '[]'::jsonb) into rows0
    from (
      select x.id from oc_tl9014.posts x
      where x.reply_to is null and not x.hidden
        and (before0 is null or x.created_at < before0)
        and case mode
              when 'following' then u is not null and (x.author_id = u or x.author_id in (select f.creator from oc_social8894.follows8897 f where f.follower = u))
              when 'user' then x.author_id = who
              when 'oc' then x.author_id = who and x.oc_name = ocname0
              when 'tag' then x.tags @> array[t]
              else true end
      order by x.created_at desc limit lim) s
    join oc_tl9014.posts x on x.id = s.id;
    return jsonb_build_object('ok', true, 'uid', u, 'rows', rows0);
  end if;

  if a = 'thread' then
    if coalesce(p->>'id', '') !~ uuidre then return jsonb_build_object('ok', false, 'error', '글을 찾을 수 없어요.'); end if;
    select * into row0 from oc_tl9014.posts where id = (p->>'id')::uuid and not hidden;
    if row0.id is null then return jsonb_build_object('ok', false, 'error', '지워졌거나 가려진 글이에요.'); end if;
    if row0.reply_to is not null then
      select * into row0 from oc_tl9014.posts where id = row0.reply_to and not hidden;
      if row0.id is null then return jsonb_build_object('ok', false, 'error', '지워졌거나 가려진 글이에요.'); end if;
    end if;
    select coalesce(jsonb_agg(oc_tl9014.card(r, u) order by coalesce(r.id = row0.pinned_reply, false) desc, r.created_at), '[]'::jsonb) into rows0
      from (select s.id from oc_tl9014.posts s where s.reply_to = row0.id and not s.hidden order by s.created_at limit 200) s
      join oc_tl9014.posts r on r.id = s.id;
    return jsonb_build_object('ok', true, 'uid', u, 'post', oc_tl9014.card(row0, u), 'replies', rows0);
  end if;

  if a = 'profile' then
    if coalesce(p->>'uid', '') !~ uuidre then return jsonb_build_object('ok', false, 'error', '사람을 찾을 수 없어요.'); end if;
    who := (p->>'uid')::uuid;
    return jsonb_build_object('ok', true, 'uid', u,
      'name', (select author_name from oc_tl9014.posts where author_id = who order by created_at desc limit 1),
      'posts', (select count(*) from oc_tl9014.posts where author_id = who and reply_to is null and not hidden),
      'followers', (select count(*) from oc_social8894.follows8897 f where f.creator = who),
      'following', (select count(*) from oc_social8894.follows8897 f where f.follower = who),
      'followed', u is not null and exists(select 1 from oc_social8894.follows8897 f where f.follower = u and f.creator = who),
      'ocs', coalesce((select jsonb_agg(jsonb_build_object('name', o.oc_name, 'note', o.oc_note, 'image', o.oc_image, 'posts', o.n) order by o.last desc)
                 from (select oc_name, (array_agg(oc_note order by created_at desc))[1] oc_note, (array_agg(oc_image order by created_at desc))[1] oc_image,
                              count(*) n, max(created_at) last
                       from oc_tl9014.posts where author_id = who and oc_name <> '' and not hidden group by oc_name order by max(created_at) desc limit 24) o), '[]'::jsonb));
  end if;

  -- 쓰기: 이메일 인증을 마친 공용 계정만
  if u is null then return jsonb_build_object('ok', false, 'error', 'login'); end if;
  if exists(select 1 from oc_operator.blocks b where b.actor = u::text) then
    return jsonb_build_object('ok', false, 'error', '이용이 제한된 계정이에요.');
  end if;
  if coalesce(p->>'id', '') <> '' then
    if (p->>'id') !~ uuidre then return jsonb_build_object('ok', false, 'error', '글을 찾을 수 없어요.'); end if;
    pid := (p->>'id')::uuid;
  end if;

  if a = 'post' then
    if char_length(name0) not between 1 and 40 then return jsonb_build_object('ok', false, 'error', '이름은 1~40자로 써 주세요.'); end if;
    if char_length(ocname0) > 60 or char_length(ocnote0) > 80 then return jsonb_build_object('ok', false, 'error', '자캐 이름이 너무 길어요.'); end if;
    if ocimg0 <> '' and (octet_length(ocimg0) > 12000 or ocimg0 !~ '^data:image/(jpeg|webp|png);base64,[A-Za-z0-9+/]+={0,2}$') then ocimg0 := ''; end if;
    if char_length(body0) > 1000 then return jsonb_build_object('ok', false, 'error', '글은 1,000자까지 쓸 수 있어요.'); end if;
    if jsonb_typeof(p->'tags') = 'array' then
      for t in select btrim(value) from jsonb_array_elements_text(p->'tags') loop
        t := left(regexp_replace(t, '^#+', ''), 20);
        if t <> '' and not t = any(tags0) and cardinality(tags0) < 8 then tags0 := tags0 || t; end if;
      end loop;
    end if;
    if coalesce(p->>'reply_to', '') <> '' then
      if (p->>'reply_to') !~ uuidre then return jsonb_build_object('ok', false, 'error', '답글을 달 글을 찾을 수 없어요.'); end if;
      select id into target from oc_tl9014.posts where id = (p->>'reply_to')::uuid and reply_to is null and not hidden;
      if target is null then return jsonb_build_object('ok', false, 'error', '지워졌거나 가려진 글이에요.'); end if;
      if body0 = '' then return jsonb_build_object('ok', false, 'error', '내용을 써 주세요.'); end if;
      if (select count(*) from oc_tl9014.posts where reply_to = target) >= 500 then return jsonb_build_object('ok', false, 'error', '답글이 너무 많아요.'); end if;
    elsif coalesce(p->>'reblog_of', '') <> '' then
      if (p->>'reblog_of') !~ uuidre then return jsonb_build_object('ok', false, 'error', '글을 찾을 수 없어요.'); end if;
      select coalesce(reblog_of, id) into target from oc_tl9014.posts where id = (p->>'reblog_of')::uuid and reply_to is null and not hidden;
      if target is null then return jsonb_build_object('ok', false, 'error', '지워졌거나 가려진 글이에요.'); end if;
      if exists(select 1 from oc_tl9014.posts where reblog_of = target and author_id = u) then return jsonb_build_object('ok', false, 'error', '이미 리블로그한 글이에요.'); end if;
    elsif body0 = '' then
      return jsonb_build_object('ok', false, 'error', '내용을 써 주세요.');
    end if;
    perform pg_advisory_xact_lock(9014, 1);
    if (select count(*) from oc_tl9014.posts where author_id = u and created_at > now() - interval '10 minutes') >= 15
       or (select count(*) from oc_tl9014.posts where author_id = u and created_at > now() - interval '1 day') >= 300 then
      return jsonb_build_object('ok', false, 'error', '잠깐 쉬었다가 다시 올려 주세요.');
    end if;
    if pg_database_size(current_database()) >= 400000000 or (select count(*) from oc_tl9014.posts) >= 200000 then
      return jsonb_build_object('ok', false, 'error', '서버 저장 공간이 가득 찼어요.');
    end if;
    insert into oc_tl9014.posts(author_id, author_name, oc_name, oc_note, oc_image, body, tags, reply_to, reblog_of)
    values (u, name0, ocname0, ocnote0, ocimg0, body0, tags0,
            case when coalesce(p->>'reply_to', '') <> '' then target end,
            case when coalesce(p->>'reblog_of', '') <> '' then target end)
    returning * into row0;
    return jsonb_build_object('ok', true, 'post', oc_tl9014.card(row0, u));
  end if;

  if a = 'delete' then
    delete from oc_tl9014.posts where id = pid and author_id = u;
    if not found then return jsonb_build_object('ok', false, 'error', '내가 쓴 글만 지울 수 있어요.'); end if;
    return jsonb_build_object('ok', true);
  end if;

  if a = 'unreblog' then
    delete from oc_tl9014.posts where reblog_of = pid and author_id = u;
    return jsonb_build_object('ok', true, 'reblogs', (select count(*) from oc_tl9014.posts where reblog_of = pid and not hidden));
  end if;

  if a = 'heart' then
    if not exists(select 1 from oc_tl9014.posts where id = pid and not hidden) then return jsonb_build_object('ok', false, 'error', '지워졌거나 가려진 글이에요.'); end if;
    if exists(select 1 from oc_tl9014.hearts where post_id = pid and uid = u) then
      delete from oc_tl9014.hearts where post_id = pid and uid = u;
    else
      insert into oc_tl9014.hearts(post_id, uid) values (pid, u) on conflict do nothing;
    end if;
    return jsonb_build_object('ok', true,
      'liked', exists(select 1 from oc_tl9014.hearts where post_id = pid and uid = u),
      'hearts', (select count(*) from oc_tl9014.hearts where post_id = pid));
  end if;

  if a = 'pin' then
    select * into row0 from oc_tl9014.posts where id = pid and author_id = u and reply_to is null;
    if row0.id is null then return jsonb_build_object('ok', false, 'error', '내 글의 답글만 고정할 수 있어요.'); end if;
    if coalesce(p->>'reply', '') = '' or (p->>'reply') !~ uuidre then
      update oc_tl9014.posts set pinned_reply = null where id = pid;
    else
      if not exists(select 1 from oc_tl9014.posts where id = (p->>'reply')::uuid and reply_to = pid) then return jsonb_build_object('ok', false, 'error', '답글을 찾을 수 없어요.'); end if;
      update oc_tl9014.posts set pinned_reply = case when pinned_reply = (p->>'reply')::uuid then null else (p->>'reply')::uuid end where id = pid;
    end if;
    return jsonb_build_object('ok', true, 'pinned', (select pinned_reply from oc_tl9014.posts where id = pid));
  end if;

  if a = 'follow' then
    if coalesce(p->>'uid', '') !~ uuidre then return jsonb_build_object('ok', false, 'error', '사람을 찾을 수 없어요.'); end if;
    who := (p->>'uid')::uuid;
    if who = u then return jsonb_build_object('ok', false, 'error', '나는 구독할 수 없어요.'); end if;
    if not exists(select 1 from oc_tl9014.posts where author_id = who) then return jsonb_build_object('ok', false, 'error', '사람을 찾을 수 없어요.'); end if;
    if exists(select 1 from oc_social8894.follows8897 where follower = u and creator = who) then
      delete from oc_social8894.follows8897 where follower = u and creator = who;
    else
      if (select count(*) from oc_social8894.follows8897 where follower = u) >= 1000 then return jsonb_build_object('ok', false, 'error', '더 구독할 수 없어요.'); end if;
      insert into oc_social8894.follows8897(follower, creator) values (u, who) on conflict do nothing;
    end if;
    return jsonb_build_object('ok', true, 'followed', exists(select 1 from oc_social8894.follows8897 where follower = u and creator = who));
  end if;

  if a = 'report' then
    if not exists(select 1 from oc_tl9014.posts where id = pid and author_id <> u) then return jsonb_build_object('ok', false, 'error', '글을 찾을 수 없어요.'); end if;
    insert into oc_tl9014.reports(post_id, reporter, reason) values (pid, u, left(btrim(coalesce(p->>'reason', '')), 200)) on conflict do nothing;
    get diagnostics n = row_count;
    if (select count(*) from oc_tl9014.reports where post_id = pid) >= 3 then
      update oc_tl9014.posts set hidden = true where id = pid;
    end if;
    return jsonb_build_object('ok', true, 'new', n > 0);
  end if;

  return jsonb_build_object('ok', false, 'error', '알 수 없는 요청이에요.');
end $$;

revoke all on function public.oc_timeline9014(jsonb) from public;
grant execute on function public.oc_timeline9014(jsonb) to anon, authenticated;
