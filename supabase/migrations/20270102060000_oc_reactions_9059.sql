-- 9.0.59: 내 문서와 내 글에 달린 반응(좋아요, 댓글, 답글)을 한곳에서 본다. 읽기만 하고 아무것도 바꾸지 않는다.
-- 좋아요는 누가 눌렀는지 알려 주지 않고 개수만 준다. 차단한 사람의 댓글은 뺀다.
create or replace function public.oc_reactions9059(p jsonb) returns jsonb
language plpgsql stable security definer set search_path to '' as $f$
declare u uuid := auth.uid(); h bytea; r jsonb;
  uuidre constant text := '^[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}$';
begin
  if jsonb_typeof(p) is distinct from 'object' or octet_length(p::text) > 40000 then return jsonb_build_object('ok', false, 'error', 'invalid'); end if;
  if not coalesce(oc_home9041.member(u), false) then return jsonb_build_object('ok', false, 'error', 'login'); end if;
  if coalesce(p->>'actor', '') ~ '^[A-Za-z0-9_-]{43}$' then h := sha256(convert_to(p->>'actor', 'UTF8')); end if;
  -- 다른 계정에 이미 연결된 기기 표시는 쓰지 않는다
  if h is not null and exists(select 1 from oc_release8846.creator_actors a where a.actor = h and a.uid <> u) then h := null; end if;
  with actors as materialized (
    select a.actor from oc_release8846.creator_actors a where a.uid = u union select h where h is not null
  ), blocked as materialized (
    select z.blocked uid from oc_home9041.blocks z where z.uid = u
  ), blockedactors as materialized (
    select a.actor from oc_release8846.creator_actors a join blocked b on b.uid = a.uid
  ), mywikis as materialized (
    select o.wiki from oc_social8894.owners8897 o where o.uid = u
    union select w.wiki from oc_release8846.creator_wikis w where w.uid = u
    union select m.wiki from oc_social8894.manage9031 m where m.uid = u
    union select s.id from jsonb_array_elements(case when jsonb_typeof(p->'wikis') = 'array' and jsonb_array_length(p->'wikis') <= 100 then p->'wikis' else '[]'::jsonb end) e
      join public.oc_shortshare8812 s on s.id = case when coalesce(e->>'id', '') ~ uuidre then (e->>'id')::uuid end
      where coalesce(e->>'manage', '') ~ '^[A-Za-z0-9_-]{43}$' and s.manage_hash = sha256(convert_to(e->>'manage', 'UTF8'))
  ), links as materialized (
    select c.id, c.title, c.link_key, c.document_index8840 ix from mywikis w join public.oc_catalog8834 c on c.id = w.wiki where oc_social8894.available('link', c.id, '')
  ), ev as (
    select 'like' k, 'doc' s, max(l.created_at) at, count(*)::int c, null::text n, null::text t,
      coalesce((select d->>'title' from jsonb_array_elements(case when jsonb_typeof(x.ix) = 'array' then x.ix else '[]'::jsonb end) d where d->>'id' = l.doc_id limit 1), x.title) title,
      x.id::text w, x.link_key key, l.doc_id d, null::text p
      from links x join oc_social8894.likes l on l.source = 'link' and l.wiki_id = x.id where l.user_id <> u and oc_social8894.available('link', x.id, l.doc_id) group by x.id, x.title, x.link_key, x.ix, l.doc_id
    union all
    select 'comment', 'doc', m.created_at, 1, m.author, left(m.body, 240),
      coalesce((select d->>'title' from jsonb_array_elements(case when jsonb_typeof(x.ix) = 'array' then x.ix else '[]'::jsonb end) d where d->>'id' = m.doc_id limit 1), x.title),
      x.id::text, x.link_key, m.doc_id, null
      from links x join public.oc_messages8834 m on m.kind = 'comment' and m.wiki_id = x.id
      where not m.hidden and m.owner_hash not in (select actor from actors) and m.owner_hash not in (select actor from blockedactors)
    union all
    select 'like', 'doc', max(l.created_at), count(*)::int, null, null, w.title, w.share85::text, null, l.doc_id, null
      from public.oc_wikis w join oc_social8894.likes l on l.source = 'server' and l.wiki_id = w.share85 where w.owner_id = u and l.user_id <> u and oc_social8894.available('server', w.share85, l.doc_id) group by w.id, w.title, w.share85, l.doc_id
    union all
    select 'comment', 'doc', m.created_at, 1, m.display_name, left(m.body, 240), w.title, w.share85::text, null, m.doc_id, null
      from public.oc_wikis w join public.oc_comments m on m.wiki_id = w.id where w.owner_id = u and m.author_id <> u and m.author_id not in (select uid from blocked) and oc_social8894.available('server', w.share85, '')
    union all
    select 'like', 'board', max(l.created_at), count(*)::int, null, null, q.title, null, null, null, q.id::text
      from public.oc_messages8834 q join oc_board_private9012.likes l on l.post_id = q.id where q.kind = 'board' and q.parent_post is null and not q.hidden and q.owner_hash in (select actor from actors) and l.user_id <> u group by q.id, q.title
    union all
    select 'comment', 'board', m.created_at, 1, m.author, left(m.body, 240), q.title, null, null, null, q.id::text
      from public.oc_messages8834 q join public.oc_messages8834 m on m.parent_post = q.id where q.kind = 'board' and q.parent_post is null and not q.hidden and not m.hidden and q.owner_hash in (select actor from actors)
        and m.owner_hash not in (select actor from actors) and m.owner_hash not in (select actor from blockedactors)
    union all
    select 'like', 'tl', max(l.created_at), count(*)::int, null, null, left(q.body, 80), null, null, null, q.id::text
      from oc_tl9014.posts q join oc_tl9014.hearts l on l.post_id = q.id where q.author_id = u and not q.hidden and l.uid <> u group by q.id, q.body
    union all
    select 'comment', 'tl', m.created_at, 1, coalesce(nullif(m.oc_name, ''), m.author_name), left(m.body, 240), left(q.body, 80), null, null, null, q.id::text
      from oc_tl9014.posts q join oc_tl9014.posts m on m.reply_to = q.id where q.author_id = u and not q.hidden and not m.hidden and m.author_id <> u and m.author_id not in (select uid from blocked)
    union all
    select 'like', 'pf', max(l.created_at), count(*)::int, null, null, left(q.body, 80), null, null, null, 'x' || replace(q.id::text, '-', '')
      from oc_profile9048.posts q join oc_profile9048.likes l on l.post = q.id where q.uid = u and l.uid <> u group by q.id, q.body
    union all
    select 'comment', 'pf', m.created_at, 1, m.name, left(m.body, 240), left(q.body, 80), null, null, null, 'x' || replace(q.id::text, '-', '')
      from oc_profile9048.posts q join oc_profile9048.talks m on m.post = q.id where q.uid = u and not m.hidden and m.uid <> u and m.uid not in (select uid from blocked)
    union all
    select 'like', 'home', max(l.created_at), count(*)::int, null, null, coalesce((select left(d.data->>'t', 80) from oc_home9041.docs d where d.uid = u and d.path = 'posts/' || substr(l.target, 3)), ''), z.handle, null, null, case when l.target like 'p/%' then substr(l.target, 3) end
      from oc_home9041.homes z join oc_home9041.likes l on l.home = z.uid where z.uid = u and l.author <> u group by z.handle, l.target
    union all
    select 'comment', 'home', m.created_at, 1, m.name, left(m.body, 240), coalesce((select left(d.data->>'t', 80) from oc_home9041.docs d where d.uid = u and d.path = 'posts/' || m.post), ''), z.handle, null, null, m.post
      from oc_home9041.homes z join oc_home9041.comments m on m.home = z.uid where z.uid = u and m.author <> u and m.author not in (select uid from blocked)
  )
  select jsonb_build_object('ok', true,
    'likes', (select coalesce(sum(c), 0) from ev where k = 'like'), 'comments', (select count(*) from ev where k = 'comment'),
    'following', (select count(*) from oc_social8894.follows8897 f where f.follower = u),
    'followers', (select count(*) from oc_social8894.follows8897 f where f.creator = u),
    'groups', (select count(*) from oc_group8861.members g where g.uid = u),
    'rows', coalesce((select jsonb_agg(jsonb_strip_nulls(to_jsonb(y)) || jsonb_build_object('at', floor(extract(epoch from y.at) * 1000)) order by y.at desc) from (select * from ev order by at desc limit 80) y), '[]'::jsonb)) into r;
  return r;
end $f$;
revoke all on function public.oc_reactions9059(jsonb) from public, anon;
grant execute on function public.oc_reactions9059(jsonb) to authenticated;
