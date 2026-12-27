-- 9.0.52 갠홈 둘러보기: 주인이 고른 홈만 카드로 보여 준다.
-- listed가 비어 있으면 아직 묻지 않은 것. 이때는 공개 프로필에 이미 주소를 걸어 둔 홈만 보인다.
alter table oc_home9041.homes add column if not exists listed boolean;

create or replace function oc_home9041.around(h oc_home9041.homes) returns boolean language sql stable set search_path to '' as $$
  select h.open and not h.hidden and coalesce(h.listed, h.pf_link and exists(select 1 from oc_release8846.creator_profiles c where c.uid = h.uid and c.visible))
$$;
revoke all on function oc_home9041.around(oc_home9041.homes) from public, anon, authenticated;

create or replace function public.oc_homes9052(p jsonb) returns jsonb language plpgsql security definer set search_path to '' as $$
declare u uuid := auth.uid(); a text := coalesce(p->>'action', ''); h oc_home9041.homes%rowtype; k integer; r jsonb;
begin
  if jsonb_typeof(p) is distinct from 'object' or octet_length(p::text) > 2000 then return jsonb_build_object('ok', false, 'error', 'invalid'); end if;
  if not oc_home9041.member(u) then u := null; end if;
  if a = 'list' then
    k := case when coalesce(p->>'skip', '') ~ '^[0-9]{1,4}$' then (p->>'skip')::int else 0 end;
    select coalesce(jsonb_agg(q.x order by q.i), '[]'::jsonb) into r from (
      select row_number() over (order by case when p->>'sort' = 'like' then z.likes else 0 end desc, z.updated_at desc, z.handle) i,
        jsonb_strip_nulls(jsonb_build_object('h', z.handle, 't', left(z.d->>'title', 60), 's', left(z.d->>'sub', 80), 'o', left(z.d->>'owner', 40), 'b', left(z.d->>'bio', 160), 'g', left(z.d->>'tags', 120),
          'av', case when jsonb_typeof(z.d->'ava') = 'object' then z.d->'ava' end, 'bn', case when jsonb_typeof(z.d->'ban') = 'object' then z.d->'ban' end, 'mn', case when jsonb_typeof(z.d->'main') = 'object' then z.d->'main' end,
          'th', (select jsonb_object_agg(e.key, e.value) from jsonb_each(case when jsonb_typeof(z.d->'th') = 'object' then z.d->'th' else '{}'::jsonb end) e where e.key in ('bg', 'fr', 'bx', 'ink', 'pt', 'bi') and octet_length(e.value::text) < 400),
          'n', case when coalesce(z.d->'soc'->>'hl', '1') = '1' then z.likes end,
          'w', (select count(*) from oc_home9041.docs w where w.uid = z.uid and w.path like 'works/%'), 'c', jsonb_array_length(case when jsonb_typeof(z.d->'chars') = 'array' then z.d->'chars' else '[]'::jsonb end))) x
      from (select m.uid, m.handle, m.updated_at, oc_home9041.shown(d.data) d, (select count(*) from oc_home9041.likes l where l.home = m.uid and l.target = 'home') likes
        from oc_home9041.homes m join oc_home9041.docs d on d.uid = m.uid and d.path = 'room/home'
        where oc_home9041.around(m) and m.uid is distinct from u
          and not exists(select 1 from oc_home9041.blocks b where (b.uid = u and b.blocked = m.uid) or (b.uid = m.uid and b.blocked = u))) z
      order by 1 limit 25 offset k) q;
    return jsonb_build_object('ok', true, 'more', jsonb_array_length(r) > 24, 'rows', case when jsonb_array_length(r) > 24 then r - 24 else r end);
  end if;
  if u is null then return jsonb_build_object('ok', false, 'error', 'login'); end if;
  if a = 'set' then update oc_home9041.homes set listed = coalesce((p->>'on')::boolean, false) where uid = u;
  elsif a <> 'mine' then return jsonb_build_object('ok', false, 'error', 'invalid'); end if;
  select * into h from oc_home9041.homes where uid = u;
  if h.uid is null then return jsonb_build_object('ok', false, 'error', 'no_home'); end if;
  return jsonb_build_object('ok', true, 'asked', h.listed is not null, 'on', coalesce(h.listed, h.pf_link and exists(select 1 from oc_release8846.creator_profiles c where c.uid = u and c.visible)));
end $$;
revoke all on function public.oc_homes9052(jsonb) from public;
grant execute on function public.oc_homes9052(jsonb) to anon, authenticated;

-- 타임라인의 갠홈 글도 둘러보기에 나오는 홈의 것만 보여 준다. 프로필이 있는지도 함께 알려 준다.
do $do$
declare d text; n text;
begin
  d := pg_get_functiondef('public.oc_feed9051(jsonb)'::regprocedure);
  if position('oc_home9041.around(m)' in d) = 0 then
    n := replace(d, 'where m.open and not m.hidden and m.pf_sync', 'where oc_home9041.around(m) and m.pf_sync');
    if n = d then raise exception 'feed home rule not patched'; end if; d := n;
    n := replace(d, $a$'me', oc_tl9014.pf9051(u),$a$, $b$'me', oc_tl9014.pf9051(u), 'mp', case when u is null then null else coalesce((select case when c.visible then 'on' else 'hidden' end from oc_release8846.creator_profiles c where c.uid = u), 'none') end,$b$);
    if n = d then raise exception 'feed me not patched'; end if;
    execute n;
  end if;
end $do$;
