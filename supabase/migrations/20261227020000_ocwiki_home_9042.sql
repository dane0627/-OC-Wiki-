-- 9.0.42 내 홈페이지: 게시글, 좋아요, 댓글, 나만 보이는 작품과 글
-- 새 표 두 개(likes, comments)와 도움 함수 세 개를 더하고, public.oc_home9041 하나로만 읽고 쓴다.
-- 기존 위키 표와 자료는 바꾸지 않는다.

create table if not exists oc_home9041.likes(
  home uuid not null references oc_home9041.homes(uid) on delete cascade,
  target text not null check (target ~ '^(home|p/[A-Za-z0-9_-]{1,40})$'),
  author uuid not null references auth.users(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key(home, target, author)
);
create table if not exists oc_home9041.comments(
  id uuid primary key default gen_random_uuid(),
  home uuid not null references oc_home9041.homes(uid) on delete cascade,
  post text not null check (post ~ '^[A-Za-z0-9_-]{1,40}$'),
  author uuid not null references auth.users(id) on delete cascade,
  name text not null check (char_length(name) <= 60),
  body text not null default '' check (char_length(body) <= 500),
  game jsonb,
  created_at timestamptz not null default now()
);
create index if not exists comments_post9042 on oc_home9041.comments(home, post, created_at);
create index if not exists comments_author9042 on oc_home9041.comments(author, created_at);
create index if not exists likes_author9042 on oc_home9041.likes(author);
alter table oc_home9041.likes enable row level security;
alter table oc_home9041.comments enable row level security;
revoke all on all tables in schema oc_home9041 from public, anon, authenticated;

-- 나만 보이는 작품(wprv/)과 글(pprv/)
alter table oc_home9041.docs drop constraint if exists docs_path_check;
alter table oc_home9041.docs add constraint docs_path_check
  check (path ~ '^(room/home|room/pref|priv/memo|(works|sites|posts|prv|wprv|pprv)/[A-Za-z0-9_-]{1,40})$');

-- 방문자에게 보일 홈: 나만 보기(pv)로 둔 캐릭터와 그 캐릭터의 자관, 기념일을 뺀다
create or replace function oc_home9041.shown(d jsonb) returns jsonb
language sql immutable set search_path = '' as $$
  with c as (select x, o, coalesce(x->>'pv', '') in ('1', 'true') hid
    from jsonb_array_elements(case when jsonb_typeof(d->'chars') = 'array' then d->'chars' else '[]'::jsonb end) with ordinality e(x, o))
  select d
    || jsonb_build_object('chars', coalesce((select jsonb_agg(x order by o) from c where not hid), '[]'::jsonb))
    || jsonb_build_object('pairs', coalesce((select jsonb_agg(x order by o)
        from jsonb_array_elements(case when jsonb_typeof(d->'pairs') = 'array' then d->'pairs' else '[]'::jsonb end) with ordinality e(x, o)
        where coalesce(x->>'pv', '') not in ('1', 'true') and not exists(select 1 from c where hid and c.x->>'id' in (e.x->>'a', e.x->>'b'))), '[]'::jsonb))
    || jsonb_build_object('days', coalesce((select jsonb_agg(x order by o)
        from jsonb_array_elements(case when jsonb_typeof(d->'days') = 'array' then d->'days' else '[]'::jsonb end) with ordinality e(x, o)
        where not exists(select 1 from c where hid and c.x->>'w' = e.x->>'w')), '[]'::jsonb))
$$;
revoke all on function oc_home9041.shown(jsonb) from public, anon, authenticated;

-- 이 사람이 볼 수 있는 글인지
create or replace function oc_home9041.seen(owner uuid, u uuid, pid text) returns boolean
language sql stable set search_path = '' as $$
  select pid ~ '^[A-Za-z0-9_-]{1,40}$' and exists(select 1 from oc_home9041.docs t
    where t.uid = owner and (t.path = 'posts/' || pid or (owner = u and t.path = 'pprv/' || pid)))
$$;
revoke all on function oc_home9041.seen(uuid, uuid, text) from public, anon, authenticated;

-- 주사위, 동전, 가위바위보, 뽑기: 결과는 서버가 정한다
create or replace function oc_home9041.game(g jsonb) returns jsonb
language plpgsql volatile set search_path = '' as $$
declare k text; n integer; c integer; l text[];
begin
  if g is null or jsonb_typeof(g) <> 'object' then return null; end if;
  k := g->>'k';
  if k = 'dice' then
    n := case when g->>'n' ~ '^[0-9]{1,3}$' then least(greatest((g->>'n')::integer, 2), 100) else 6 end;
    c := case when g->>'c' ~ '^[0-9]$' then least(greatest((g->>'c')::integer, 1), 5) else 1 end;
    return jsonb_build_object('k', k, 'n', n, 'c', c, 'r', (select jsonb_agg(1 + floor(random() * n)::integer) from generate_series(1, c)));
  elsif k = 'coin' then
    return jsonb_build_object('k', k, 'r', floor(random() * 2)::integer);
  elsif k = 'rps' then
    return jsonb_build_object('k', k, 'r', floor(random() * 3)::integer);
  elsif k = 'pick' then
    select array_agg(left(btrim(v), 30)) into l from (select v from jsonb_array_elements_text(case when jsonb_typeof(g->'l') = 'array' then g->'l' else '[]'::jsonb end) v where btrim(v) <> '' limit 12) q;
    if coalesce(cardinality(l), 0) < 2 then return null; end if;
    return jsonb_build_object('k', k, 'l', to_jsonb(l), 'r', floor(random() * cardinality(l))::integer);
  end if;
  return null;
end $$;
revoke all on function oc_home9041.game(jsonb) from public, anon, authenticated;

create or replace function public.oc_home9041(p jsonb)
returns jsonb language plpgsql volatile security definer set search_path = '' as $$
declare
  u uuid := auth.uid();
  a text := coalesce(p->>'action', '');
  h oc_home9041.homes%rowtype;
  n text := lower(btrim(coalesce(p->>'handle', '')));
  d jsonb;
  x jsonb;
  w uuid;
  v_path text;
  size integer;
  mine boolean;
  soc jsonb;
  k integer;
  pid text;
  uuidre constant text := '^[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}$';
begin
  if jsonb_typeof(p) is distinct from 'object' or octet_length(p::text) > 420000 then
    return jsonb_build_object('ok', false, 'error', 'invalid');
  end if;

  -- 열기: 주소가 없으면 내 홈
  if a = 'open' then
    if n = '' then
      if not oc_home9041.member(u) then return jsonb_build_object('ok', false, 'error', 'login'); end if;
      select * into h from oc_home9041.homes where uid = u;
      if h.uid is null then
        return jsonb_build_object('ok', false, 'error', 'no_home',
          'suggest', (select pr.username from oc_sync_private8845.profiles pr where pr.uid = u));
      end if;
    else
      select * into h from oc_home9041.homes where handle = n;
    end if;
    mine := coalesce(h.uid = u, false); -- 로그인하지 않은 사람은 u가 비어 있다
    if h.uid is null or (not mine and (not h.open or h.hidden)) then
      return jsonb_build_object('ok', false, 'error', 'none');
    end if;
    return jsonb_build_object('ok', true, 'handle', h.handle, 'mine', mine, 'open', h.open, 'hidden', mine and h.hidden,
      'me', case when oc_home9041.member(u) then u end,
      'docs', coalesce((select jsonb_object_agg(t.path, case when mine or t.path <> 'room/home' then t.data else oc_home9041.shown(t.data) end) from oc_home9041.docs t
        where t.uid = h.uid and (mine or t.path !~ '^(priv|prv|wprv|pprv)/')), '{}'::jsonb),
      'likes', coalesce((select jsonb_object_agg(q.target, q.n) from (select l.target, count(*) n from oc_home9041.likes l where l.home = h.uid group by 1) q), '{}'::jsonb),
      'liked', coalesce((select jsonb_agg(l.target) from oc_home9041.likes l where l.home = h.uid and l.author = u), '[]'::jsonb),
      'cmts', coalesce((select jsonb_object_agg(q.post, q.n) from (select c.post, count(*) n from oc_home9041.comments c where c.home = h.uid group by 1) q), '{}'::jsonb),
      'guests', coalesce((select jsonb_object_agg(g.author::text, g.items) from oc_home9041.guests g where g.home = h.uid), '{}'::jsonb));
  end if;

  -- 댓글 읽기: 글을 볼 수 있는 사람이면 누구나
  if a = 'comments' then
    select * into h from oc_home9041.homes where handle = n;
    pid := coalesce(p->>'post', '');
    if h.uid is null or (h.uid is distinct from u and (not h.open or h.hidden)) or not oc_home9041.seen(h.uid, u, pid) then
      return jsonb_build_object('ok', false, 'error', 'none');
    end if;
    return jsonb_build_object('ok', true, 'items', coalesce((select jsonb_agg(jsonb_build_object('id', c.id, 'n', c.name, 'h', (select z.handle from oc_home9041.homes z where z.uid = c.author and z.open and not z.hidden),
      't', c.body, 'g', c.game, 'at', floor(extract(epoch from c.created_at) * 1000), 'me', coalesce(c.author = u, false), 'o', c.author = h.uid) order by c.created_at)
      from (select * from oc_home9041.comments x where x.home = h.uid and x.post = pid order by x.created_at desc limit 200) c), '[]'::jsonb));
  end if;

  if not oc_home9041.member(u) then return jsonb_build_object('ok', false, 'error', 'login'); end if;

  -- 좋아요와 댓글: 주인이 켜 둔 것만 받는다
  if a in ('like', 'comment', 'uncomment') then
    select * into h from oc_home9041.homes where handle = n;
    if h.uid is null or (h.uid <> u and (not h.open or h.hidden)) then return jsonb_build_object('ok', false, 'error', 'none'); end if;
    if a = 'uncomment' then
      if coalesce(p->>'id', '') !~ uuidre then return jsonb_build_object('ok', false, 'error', 'invalid'); end if;
      delete from oc_home9041.comments c where c.id = (p->>'id')::uuid and c.home = h.uid and (c.author = u or h.uid = u);
      return jsonb_build_object('ok', true);
    end if;
    soc := coalesce((select t.data->'soc' from oc_home9041.docs t where t.uid = h.uid and t.path = 'room/home'), '{}'::jsonb);
    pid := coalesce(p->>'post', '');
    if a = 'like' then
      if pid = '' then
        if coalesce(soc->>'hl', '1') <> '1' then return jsonb_build_object('ok', false, 'error', 'off'); end if;
      elsif coalesce(soc->>'pl', '1') <> '1' then return jsonb_build_object('ok', false, 'error', 'off');
      elsif not oc_home9041.seen(h.uid, u, pid) then return jsonb_build_object('ok', false, 'error', 'none');
      end if;
      v_path := case when pid = '' then 'home' else 'p/' || pid end;
      if coalesce((p->>'on')::boolean, true) then
        insert into oc_home9041.likes(home, target, author) values(h.uid, v_path, u) on conflict do nothing;
      else
        delete from oc_home9041.likes l where l.home = h.uid and l.target = v_path and l.author = u;
      end if;
      return jsonb_build_object('ok', true, 'n', (select count(*) from oc_home9041.likes l where l.home = h.uid and l.target = v_path));
    end if;
    if coalesce(soc->>'cm', '1') <> '1' then return jsonb_build_object('ok', false, 'error', 'off'); end if;
    if not oc_home9041.seen(h.uid, u, pid) then return jsonb_build_object('ok', false, 'error', 'none'); end if;
    d := oc_home9041.game(p->'game');
    n := btrim(coalesce(p->>'body', ''));
    if char_length(n) > 500 or (n = '' and d is null) then return jsonb_build_object('ok', false, 'error', 'invalid'); end if;
    select count(*) into k from oc_home9041.comments c where c.author = u and c.created_at > now() - interval '1 minute';
    if k >= 10 then return jsonb_build_object('ok', false, 'error', 'slow'); end if;
    select count(*) into k from oc_home9041.comments c where c.home = h.uid;
    if k >= 5000 or (select count(*) from oc_home9041.comments c where c.home = h.uid and c.post = pid) >= 500 then return jsonb_build_object('ok', false, 'error', 'full'); end if;
    if pg_catalog.pg_database_size(pg_catalog.current_database()) > 471859200 then return jsonb_build_object('ok', false, 'error', 'capacity'); end if;
    insert into oc_home9041.comments(home, post, author, name, body, game)
      values(h.uid, pid, u, coalesce((select nullif(btrim(coalesce(nullif(btrim(pr.nickname), ''), pr.username)), '') from oc_sync_private8845.profiles pr where pr.uid = u), '회원'), n, d);
    return jsonb_build_object('ok', true, 'g', d);
  end if;

  -- 위키 검은 칸 단추: 내 홈이 있는지
  if a = 'head' then
    select * into h from oc_home9041.homes where uid = u;
    return jsonb_build_object('ok', true, 'handle', h.handle, 'open', coalesce(h.open, false));
  end if;

  if a = 'create' then
    if n !~ '^[a-z0-9_-]{3,32}$' then return jsonb_build_object('ok', false, 'error', 'handle'); end if;
    if exists(select 1 from oc_home9041.homes z where z.uid = u) then return jsonb_build_object('ok', false, 'error', 'exists'); end if;
    -- 다른 사람의 위키 아이디로는 만들 수 없다
    if exists(select 1 from oc_sync_private8845.profiles pr where pr.username = n and pr.uid <> u) then
      return jsonb_build_object('ok', false, 'error', 'taken');
    end if;
    if pg_catalog.pg_database_size(pg_catalog.current_database()) > 471859200 then return jsonb_build_object('ok', false, 'error', 'capacity'); end if;
    begin
      insert into oc_home9041.homes(uid, handle) values(u, n);
    exception when unique_violation then
      return jsonb_build_object('ok', false, 'error', 'taken');
    end;
    return jsonb_build_object('ok', true, 'handle', n);
  end if;

  -- 방명록: 본인 글을 통째로 바꾸고, 집주인은 남의 글을 지울 수만 있다
  if a = 'guest' then
    select * into h from oc_home9041.homes where handle = n;
    if h.uid is null or (h.uid <> u and (not h.open or h.hidden)) then return jsonb_build_object('ok', false, 'error', 'none'); end if;
    d := p->'items';
    if jsonb_typeof(d) is distinct from 'array' or jsonb_array_length(d) > 20 then return jsonb_build_object('ok', false, 'error', 'full'); end if;
    for x in select value from jsonb_array_elements(d) loop
      if jsonb_typeof(x) is distinct from 'object' or coalesce(x->>'id', '') !~ '^[A-Za-z0-9_-]{1,40}$'
        or char_length(coalesce(x->>'n', '')) > 20 or char_length(coalesce(x->>'t', '')) not between 1 and 300
        or coalesce(x->>'at', '') !~ '^[0-9]{1,15}$' then
        return jsonb_build_object('ok', false, 'error', 'invalid');
      end if;
    end loop;
    if coalesce(p->>'author', '') = '' or p->>'author' = u::text then w := u;
    elsif p->>'author' ~ uuidre and h.uid = u then w := (p->>'author')::uuid;
    else return jsonb_build_object('ok', false, 'error', 'denied');
    end if;
    if w <> u then
      update oc_home9041.guests g set updated_at = now(), items = coalesce((select jsonb_agg(o.value order by o.ordinality)
        from jsonb_array_elements(g.items) with ordinality o
        where o.value->>'id' in (select k.value->>'id' from jsonb_array_elements(d) k)), '[]'::jsonb)
      where g.home = h.uid and g.author = w;
    else
      d := (select coalesce(jsonb_agg(jsonb_build_object('id', k.value->>'id', 'n', coalesce(k.value->>'n', ''), 't', k.value->>'t', 'at', (k.value->>'at')::bigint) order by k.ordinality), '[]'::jsonb)
        from jsonb_array_elements(d) with ordinality k);
      if (select count(*) from oc_home9041.guests g where g.home = h.uid) >= 500 and not exists(select 1 from oc_home9041.guests g where g.home = h.uid and g.author = u) then
        return jsonb_build_object('ok', false, 'error', 'full');
      end if;
      insert into oc_home9041.guests(home, author, items) values(h.uid, u, d)
        on conflict(home, author) do update set items = excluded.items, updated_at = now();
    end if;
    delete from oc_home9041.guests g where g.home = h.uid and g.items = '[]'::jsonb;
    return jsonb_build_object('ok', true);
  end if;

  if a = 'report' then
    select * into h from oc_home9041.homes where handle = n and open and not hidden;
    if h.uid is null or h.uid = u then return jsonb_build_object('ok', false, 'error', 'none'); end if;
    insert into oc_home9041.reports(home, reporter, reason) values(h.uid, u, left(btrim(coalesce(p->>'reason', '')), 200))
      on conflict(home, reporter) do update set reason = excluded.reason, created_at = now();
    return jsonb_build_object('ok', true);
  end if;

  -- 아래는 내 홈만
  select * into h from oc_home9041.homes where uid = u for update;
  if h.uid is null then return jsonb_build_object('ok', false, 'error', 'no_home'); end if;

  if a = 'publish' then
    update oc_home9041.homes set open = coalesce((p->>'open')::boolean, false), updated_at = now() where uid = u;
    return jsonb_build_object('ok', true, 'open', coalesce((p->>'open')::boolean, false));
  end if;

  if a = 'put' then
    v_path := coalesce(p->>'path', '');
    if v_path !~ '^(room/home|room/pref|priv/memo|(works|sites|posts|prv|wprv|pprv)/[A-Za-z0-9_-]{1,40})$' then return jsonb_build_object('ok', false, 'error', 'invalid'); end if;
    d := p->'data';
    if d is null or jsonb_typeof(d) = 'null' then
      delete from oc_home9041.docs t where t.uid = u and t.path = v_path;
      -- 글을 지우면 그 글의 좋아요와 댓글도 지운다(공개·비공개로 옮긴 때는 남긴다)
      if v_path ~ '^p(osts|prv)/' then
        pid := split_part(v_path, '/', 2);
        if not exists(select 1 from oc_home9041.docs t where t.uid = u and t.path in ('posts/' || pid, 'pprv/' || pid)) then
          delete from oc_home9041.likes l where l.home = u and l.target = 'p/' || pid;
          delete from oc_home9041.comments c where c.home = u and c.post = pid;
        end if;
      end if;
      return jsonb_build_object('ok', true);
    end if;
    if jsonb_typeof(d) <> 'object' then return jsonb_build_object('ok', false, 'error', 'invalid'); end if;
    size := octet_length(d::text);
    if size > (case when v_path = 'room/home' then 400000 else 30000 end) then return jsonb_build_object('ok', false, 'error', 'size'); end if;
    if (select coalesce(sum(t.bytes), 0) + size > 2097152 or count(*) >= 1500 from oc_home9041.docs t where t.uid = u and t.path <> v_path) then
      return jsonb_build_object('ok', false, 'error', 'full');
    end if;
    if pg_catalog.pg_database_size(pg_catalog.current_database()) > 471859200 then return jsonb_build_object('ok', false, 'error', 'capacity'); end if;
    insert into oc_home9041.docs(uid, path, data, bytes) values(u, v_path, d, size)
      on conflict(uid, path) do update set data = excluded.data, bytes = excluded.bytes, updated_at = now();
    update oc_home9041.homes set updated_at = now() where uid = u;
    return jsonb_build_object('ok', true);
  end if;

  if a = 'delete' then
    delete from oc_home9041.homes where uid = u;
    return jsonb_build_object('ok', true);
  end if;

  return jsonb_build_object('ok', false, 'error', 'invalid');
end $$;
revoke all on function public.oc_home9041(jsonb) from public;
grant execute on function public.oc_home9041(jsonb) to anon, authenticated;
