-- 9.0.51 타임라인에 프로필 글과 갠홈 공개 글도 함께 보여 준다. 동그라미를 누르면 창작자 프로필이 열린다.
-- 공개한 프로필만 이어 준다. 회원 번호는 새로 내보내지 않는다.
create or replace function oc_tl9014.pf9051(who uuid) returns jsonb language sql stable set search_path to '' as $$
  select coalesce((select jsonb_build_object('pf', c.public_id, 'av', nullif(left(md5(nullif(c.avatar, '')), 10), '')) from oc_release8846.creator_profiles c where c.uid = who and c.visible), '{}'::jsonb)
$$;
revoke all on function oc_tl9014.pf9051(uuid) from public, anon, authenticated;

create or replace function oc_tl9014.card(x oc_tl9014.posts, viewer uuid)
returns jsonb language sql stable set search_path = '' as $$
  select oc_tl9014.pf9051(x.author_id) || jsonb_build_object(
    'id', x.id, 'author_id', x.author_id, 'author_name', x.author_name,
    'oc_name', x.oc_name, 'oc_note', x.oc_note, 'oc_image', x.oc_image,
    'body', x.body, 'tags', to_jsonb(x.tags), 'reply_to', x.reply_to,
    'pinned_reply', x.pinned_reply, 'created_at', x.created_at,
    'hearts', (select count(*) from oc_tl9014.hearts h where h.post_id = x.id),
    'replies', (select count(*) from oc_tl9014.posts c where c.reply_to = x.id and not c.hidden),
    'reblogs', (select count(*) from oc_tl9014.posts b where b.reblog_of = x.id and not b.hidden),
    'liked', viewer is not null and exists(select 1 from oc_tl9014.hearts h where h.post_id = x.id and h.uid = viewer),
    'reblogged', viewer is not null and exists(select 1 from oc_tl9014.posts b where b.reblog_of = x.id and b.author_id = viewer),
    'reblog', (select oc_tl9014.pf9051(o.author_id) || jsonb_build_object('id', o.id, 'author_id', o.author_id, 'author_name', o.author_name,
                 'oc_name', o.oc_name, 'oc_note', o.oc_note, 'oc_image', o.oc_image, 'body', o.body,
                 'tags', to_jsonb(o.tags), 'created_at', o.created_at,
                 'hearts', (select count(*) from oc_tl9014.hearts h where h.post_id = o.id),
                 'liked', viewer is not null and exists(select 1 from oc_tl9014.hearts h where h.post_id = o.id and h.uid = viewer))
               from oc_tl9014.posts o where o.id = x.reblog_of and not o.hidden)
  )
$$;
revoke all on function oc_tl9014.card(oc_tl9014.posts, uuid) from public, anon, authenticated;

create or replace function public.oc_feed9051(p jsonb) returns jsonb language plpgsql stable security definer set search_path to '' as $$
declare
  u uuid := auth.uid(); a text := coalesce(p->>'action', 'feed'); mode text := coalesce(p->>'mode', 'all');
  tag text := left(btrim(coalesce(p->>'tag', '')), 20); before0 timestamptz; r jsonb;
begin
  if jsonb_typeof(p) is distinct from 'object' or octet_length(p::text) > 6000 then return jsonb_build_object('ok', false, 'error', 'invalid'); end if;
  if not oc_home9041.member(u) then u := null; end if;
  -- 프로필 사진은 바뀐 것만 따로 받아 전송량을 아낀다
  if a = 'faces' then
    if jsonb_typeof(p->'ids') is distinct from 'array' or jsonb_array_length(p->'ids') > 40 then return jsonb_build_object('ok', false, 'error', 'invalid'); end if;
    return jsonb_build_object('ok', true, 'faces', coalesce((select jsonb_object_agg(c.public_id, c.avatar) from oc_release8846.creator_profiles c
      where c.visible and c.avatar <> '' and c.public_id::text in (select jsonb_array_elements_text(p->'ids'))), '{}'::jsonb));
  end if;
  if a <> 'feed' or mode not in ('all', 'following', 'tag') or (mode = 'tag' and tag = '') then return jsonb_build_object('ok', false, 'error', 'invalid'); end if;
  if coalesce(p->>'before', '') <> '' then
    begin before0 := (p->>'before')::timestamptz; exception when others then return jsonb_build_object('ok', false, 'error', 'invalid'); end;
  end if;
  if mode = 'following' and u is null then return jsonb_build_object('ok', true, 'uid', null, 'rows', '[]'::jsonb); end if;
  with who as (select f.creator id from oc_social8894.follows8897 f where mode = 'following' and f.follower = u union select u where mode = 'following'),
  t as (select x.id, x.created_at from oc_tl9014.posts x
    where x.reply_to is null and not x.hidden and (before0 is null or x.created_at < before0)
      and (mode <> 'following' or x.author_id in (select id from who)) and (mode <> 'tag' or x.tags @> array[tag])
      and not exists(select 1 from oc_home9041.blocks z where z.uid = u and z.blocked = x.author_id)
    order by x.created_at desc limit 30),
  x as (select q.id, q.created_at from oc_profile9048.posts q join oc_release8846.creator_profiles c on c.uid = q.uid and c.visible
    where not q.hidden and (before0 is null or q.created_at < before0)
      and (mode <> 'following' or q.uid in (select id from who)) and (mode <> 'tag' or position('#' || tag in q.body) > 0)
      and not exists(select 1 from oc_home9041.blocks z where z.uid = u and z.blocked = q.uid)
    order by q.created_at desc limit 30),
  h as (select d.uid, d.path, to_timestamp((d.data->>'at')::bigint / 1000.0) created_at from oc_home9041.homes m join oc_home9041.docs d on d.uid = m.uid and d.path like 'posts/%'
    where m.open and not m.hidden and m.pf_sync and coalesce(d.data->>'at', '') ~ '^[0-9]{12,13}$'
      and (d.data->>'at')::bigint <= extract(epoch from now() + interval '5 minutes') * 1000
      and (before0 is null or to_timestamp((d.data->>'at')::bigint / 1000.0) < before0)
      and (mode <> 'following' or d.uid in (select id from who)) and (mode <> 'tag' or position('#' || tag in coalesce(d.data->>'t', '')) > 0)
      and not exists(select 1 from oc_home9041.blocks z where z.uid = u and z.blocked = d.uid)
    order by (d.data->>'at')::bigint desc limit 30),
  m as (select 't' k, t.id::text i, null::uuid o, t.created_at from t union all select 'x', x.id::text, null, x.created_at from x union all select 'h', h.path, h.uid, h.created_at from h
    order by 4 desc, 2 limit 30)
  select coalesce(jsonb_agg(case m.k
      when 't' then (select oc_tl9014.card(q, u) from oc_tl9014.posts q where q.id = m.i::uuid)
      when 'x' then (select oc_profile9048.out(q, u) || oc_tl9014.pf9051(q.uid) || jsonb_build_object('name', (select c.name from oc_release8846.creator_profiles c where c.uid = q.uid), 'own', coalesce(q.uid = u, false)) from oc_profile9048.posts q where q.id = m.i::uuid)
      else (select oc_profile9048.homeout(z, d, u, coalesce(b.ch, '[]'::jsonb), coalesce(b.soc, '{}'::jsonb)) || oc_tl9014.pf9051(m.o)
          || jsonb_build_object('name', coalesce((select nullif(c.name, '') from oc_release8846.creator_profiles c where c.uid = m.o and c.visible), nullif(left(b.title, 60), ''), z.handle), 'own', coalesce(m.o = u, false))
        from oc_home9041.homes z join oc_home9041.docs d on d.uid = z.uid and d.path = m.i
        left join lateral (select case when jsonb_typeof(e.data->'chars') = 'array' then e.data->'chars' end ch, case when jsonb_typeof(e.data->'soc') = 'object' then e.data->'soc' end soc, e.data->>'title' title
          from oc_home9041.docs e where e.uid = z.uid and e.path = 'room/home') b on true
        where z.uid = m.o)
    end || jsonb_build_object('k', m.k, 'created_at', m.created_at) order by m.created_at desc, m.i), '[]'::jsonb) into r from m;
  return jsonb_build_object('ok', true, 'uid', u, 'me', oc_tl9014.pf9051(u), 'rows', r);
end $$;
revoke all on function public.oc_feed9051(jsonb) from public;
grant execute on function public.oc_feed9051(jsonb) to anon, authenticated;
