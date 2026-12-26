-- 9.0.41 내 홈페이지
-- /home/아이디 에서 열리는 개인 홈의 꾸미기, 작품, 방명록을 저장한다.
-- 표는 API에 노출하지 않는 스키마에 두고, 모든 읽기·쓰기는 public.oc_home9041 하나로만 한다.
-- 기존 표와 기존 자료는 바꾸지 않는다.

create schema if not exists oc_home9041;
revoke all on schema oc_home9041 from public, anon, authenticated;

create table if not exists oc_home9041.homes(
  uid uuid primary key references auth.users(id) on delete cascade,
  handle text not null unique check (handle ~ '^[a-z0-9_-]{3,32}$'),
  open boolean not null default false,
  hidden boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create table if not exists oc_home9041.docs(
  uid uuid not null references oc_home9041.homes(uid) on delete cascade,
  path text not null check (path ~ '^(room/home|room/pref|priv/memo|(works|sites|posts|prv)/[A-Za-z0-9_-]{1,40})$'),
  data jsonb not null check (jsonb_typeof(data) = 'object'),
  bytes integer not null,
  updated_at timestamptz not null default now(),
  primary key(uid, path)
);
-- 방명록은 글쓴이마다 한 줄에 모아 둔다(본인 글만 고칠 수 있게).
create table if not exists oc_home9041.guests(
  home uuid not null references oc_home9041.homes(uid) on delete cascade,
  author uuid not null references auth.users(id) on delete cascade,
  items jsonb not null default '[]' check (jsonb_typeof(items) = 'array' and jsonb_array_length(items) <= 20 and octet_length(items::text) <= 30000),
  updated_at timestamptz not null default now(),
  primary key(home, author)
);
create table if not exists oc_home9041.reports(
  home uuid not null references oc_home9041.homes(uid) on delete cascade,
  reporter uuid not null references auth.users(id) on delete cascade,
  reason text not null default '' check (char_length(reason) <= 200),
  created_at timestamptz not null default now(),
  primary key(home, reporter)
);
alter table oc_home9041.homes enable row level security;
alter table oc_home9041.docs enable row level security;
alter table oc_home9041.guests enable row level security;
alter table oc_home9041.reports enable row level security;
revoke all on all tables in schema oc_home9041 from public, anon, authenticated;

-- 로그인한 회원인지(이메일 확인, 정지 아님)
create or replace function oc_home9041.member(u uuid) returns boolean
language sql stable set search_path = '' as $$
  select u is not null and exists(select 1 from auth.users a where a.id = u and a.email_confirmed_at is not null
    and coalesce(a.is_anonymous, false) = false and (a.banned_until is null or a.banned_until < now()))
$$;
revoke all on function oc_home9041.member(uuid) from public, anon, authenticated;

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
      'docs', coalesce((select jsonb_object_agg(t.path, t.data) from oc_home9041.docs t
        where t.uid = h.uid and (mine or (t.path not like 'priv/%' and t.path not like 'prv/%'))), '{}'::jsonb),
      'guests', coalesce((select jsonb_object_agg(g.author::text, g.items) from oc_home9041.guests g where g.home = h.uid), '{}'::jsonb));
  end if;

  if not oc_home9041.member(u) then return jsonb_build_object('ok', false, 'error', 'login'); end if;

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
    if v_path !~ '^(room/home|room/pref|priv/memo|(works|sites|posts|prv)/[A-Za-z0-9_-]{1,40})$' then return jsonb_build_object('ok', false, 'error', 'invalid'); end if;
    d := p->'data';
    if d is null or jsonb_typeof(d) = 'null' then
      delete from oc_home9041.docs t where t.uid = u and t.path = v_path;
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

-- 홈에 걸 그림(누구나 볼 수 있는 주소). 문서 속 사진 보관함(비공개)과는 따로 둔다.
insert into storage.buckets(id, name, public, file_size_limit, allowed_mime_types)
values('oc-home9041', 'oc-home9041', true, 5242880, array['image/jpeg', 'image/png', 'image/webp', 'image/gif'])
on conflict(id) do nothing;

create or replace function public.oc_home_ok9041() returns boolean
language sql stable security definer set search_path = '' as $$
  select oc_home9041.member(auth.uid())
    and exists(select 1 from oc_home9041.homes z where z.uid = auth.uid() and not z.hidden)
    and (select count(*) < 300 and coalesce(sum((o.metadata->>'size')::bigint), 0) < 31457280
         from storage.objects o where o.bucket_id = 'oc-home9041' and o.owner_id = auth.uid()::text)
    and (select coalesce(sum((o.metadata->>'size')::bigint), 0) < 891289600
         from storage.objects o where o.bucket_id in ('oc-home9041', 'oc-image9038', 'oc-sound9026'))
$$;
revoke all on function public.oc_home_ok9041() from public, anon;
grant execute on function public.oc_home_ok9041() to authenticated;

create policy oc_home9041_insert on storage.objects for insert to authenticated
  with check (bucket_id = 'oc-home9041' and name ~ ('^' || auth.uid()::text || '/[0-9a-f]{32}\.(jpg|png|webp|gif)$') and public.oc_home_ok9041());
create policy oc_home9041_select on storage.objects for select to authenticated
  using (bucket_id = 'oc-home9041' and owner_id = auth.uid()::text);
create policy oc_home9041_delete on storage.objects for delete to authenticated
  using (bucket_id = 'oc-home9041' and owner_id = auth.uid()::text);
