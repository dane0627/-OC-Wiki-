-- 9.0.55 운영자 콘솔에서 자캐커뮤를 멤버가 보는 그대로 확인한다. 읽기 전용.
-- 개인정보처리방침에 이미 "운영자는 그룹 문서와 참가자를 관리할 수 있습니다"라고 공개되어 있다.
create or replace function public.oc_groups8861_admin(p jsonb) returns jsonb language plpgsql security definer set search_path to '' as $do$
declare a text := coalesce(p->>'action', 'list'); g uuid; r jsonb;
  uuidre constant text := '^[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}$';
begin
  if not oc_operator.admin_session_allowed() then raise insufficient_privilege; end if;
  if jsonb_typeof(p) is distinct from 'object' then return jsonb_build_object('ok', false, 'error', 'invalid'); end if;

  if a = 'list' then
    return jsonb_build_object('ok', true,
      -- 커뮤 전체 이용량(최근 30일). 통계는 브라우저-일 기준 익명이라 어떤 멤버인지와 잇지 못한다.
      'usage', coalesce((select jsonb_object_agg(k, v) from (
        select e.key k, jsonb_build_object('n', sum((case when jsonb_typeof(e.value) = 'number' then e.value::text else '0' end)::numeric)::bigint, 'days', count(*)) v
        from oc_operator.activity8866 x, jsonb_each(to_jsonb(x.events)) e
        where x.day >= (now() at time zone 'Asia/Seoul')::date - 30 and e.key in ('page_group', 'group_save') group by 1) z), '{}'::jsonb),
      'rows', coalesce((select jsonb_agg(to_jsonb(gr) order by gr.last_at desc nulls last) from (
        select s.id, s.name, s.description, s.created_at,
          (select m.nickname from oc_group8861.members m where m.group_id = s.id and m.uid = s.owner_id) owner_nick,
          (select count(*) from oc_group8861.members m where m.group_id = s.id) members,
          (select count(*) from oc_group8861.docs d where d.group_id = s.id) docs,
          (select count(*) from oc_group8861.edges e where e.group_id = s.id) edges,
          (select max(d.updated_at) from oc_group8861.docs d where d.group_id = s.id) last_at
        from oc_group8861.groups s) gr), '[]'::jsonb));
  end if;

  if coalesce(p->>'group', '') !~ uuidre then return jsonb_build_object('ok', false, 'error', 'none'); end if;
  g := (p->>'group')::uuid;

  if a = 'read' then
    if coalesce(p->>'id', '') !~ uuidre then return jsonb_build_object('ok', false, 'error', 'none'); end if;
    select to_jsonb(x) into r from (select d.id, d.title, d.body, d.author_id, d.updated_at,
        (select m.nickname from oc_group8861.members m where m.group_id = d.group_id and m.uid = d.author_id) author
      from oc_group8861.docs d where d.group_id = g and d.id = (p->>'id')::uuid) x;
    return jsonb_build_object('ok', r is not null, 'doc', r);
  end if;

  if a = 'detail' then
    -- 멤버가 보는 그대로: 사람, 캐릭터 문서, 관계. 멤버별로 올린 문서 수도 함께.
    select to_jsonb(x) into r from (select s.id, s.name, s.description, s.owner_id, s.created_at,
        replace(encode(s.invite_hash, 'hex'), s.invite_hash::text, '') as noop from oc_group8861.groups s where s.id = g) x;
    if r is null then return jsonb_build_object('ok', false, 'error', 'none'); end if;
    return jsonb_build_object('ok', true,
      'group', jsonb_build_object('id', g, 'name', r->>'name', 'description', r->>'description', 'owner_id', r->>'owner_id', 'created_at', r->>'created_at'),
      'members', coalesce((select jsonb_agg(jsonb_build_object('uid', m.uid, 'nickname', m.nickname, 'joined_at', m.joined_at, 'owner', m.uid = (r->>'owner_id')::uuid,
          'docs', (select count(*) from oc_group8861.docs d where d.group_id = g and d.author_id = m.uid)) order by m.joined_at) from oc_group8861.members m where m.group_id = g), '[]'::jsonb),
      'docs', coalesce((select jsonb_agg(jsonb_build_object('id', d.id, 'author_id', d.author_id,
          'author', (select m.nickname from oc_group8861.members m where m.group_id = g and m.uid = d.author_id), 'title', d.title,
          'len', char_length(d.body), 'updated_at', d.updated_at,
          'face', (select f.image from oc_tl9014.group_faces f where f.doc_id = d.id)) order by d.updated_at desc) from oc_group8861.docs d where d.group_id = g), '[]'::jsonb),
      'edges', coalesce((select jsonb_agg(jsonb_build_object('source', e.source_id, 'target', e.target_id, 'label', e.label)) from oc_group8861.edges e where e.group_id = g), '[]'::jsonb));
  end if;
  return jsonb_build_object('ok', false, 'error', 'invalid');
end $do$;
revoke all on function public.oc_groups8861_admin(jsonb) from public, anon, authenticated;
