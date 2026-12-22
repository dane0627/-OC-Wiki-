-- 9.0.14 자캐커뮤 캐릭터 대표 이미지(작은 인장)
-- 기존 커뮤 표는 그대로 두고, 대표 이미지만 새 표에 따로 둔다.
create table if not exists oc_tl9014.group_faces(
  doc_id uuid primary key references oc_group8861.docs(id) on delete cascade,
  group_id uuid not null references oc_group8861.groups(id) on delete cascade,
  author_id uuid not null references auth.users(id) on delete cascade,
  image text not null check (octet_length(image) <= 12000),
  updated_at timestamptz not null default now()
);
create index if not exists tl9014_faces_group on oc_tl9014.group_faces(group_id);
alter table oc_tl9014.group_faces enable row level security;
revoke all on oc_tl9014.group_faces from public, anon, authenticated;

create or replace function public.oc_group_faces9014(p jsonb)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  u uuid := auth.uid();
  a text := coalesce(p->>'action', '');
  g uuid;
  d uuid;
  img text := coalesce(p->>'image', '');
  uuidre constant text := '^[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}$';
begin
  if jsonb_typeof(p) is distinct from 'object' or octet_length(p::text) > 20000 then
    return jsonb_build_object('ok', false, 'error', '요청 형식이 올바르지 않아요.');
  end if;
  if u is null or not exists(select 1 from auth.users au where au.id = u and au.email_confirmed_at is not null
      and coalesce(au.is_anonymous, false) = false and (au.banned_until is null or au.banned_until < now())) then
    return jsonb_build_object('ok', false, 'error', 'login');
  end if;
  if coalesce(p->>'group', '') !~ uuidre then return jsonb_build_object('ok', false, 'error', '커뮤를 찾을 수 없어요.'); end if;
  g := (p->>'group')::uuid;
  if not exists(select 1 from oc_group8861.members m where m.group_id = g and m.uid = u) then
    return jsonb_build_object('ok', false, 'error', '커뮤 멤버만 볼 수 있어요.');
  end if;
  if a = 'list' then
    return jsonb_build_object('ok', true, 'faces', coalesce((select jsonb_object_agg(f.doc_id::text, f.image) from oc_tl9014.group_faces f where f.group_id = g), '{}'::jsonb));
  end if;
  if a = 'set' then
    if coalesce(p->>'doc', '') !~ uuidre then return jsonb_build_object('ok', false, 'error', '캐릭터를 찾을 수 없어요.'); end if;
    d := (p->>'doc')::uuid;
    if not exists(select 1 from oc_group8861.docs x where x.id = d and x.group_id = g and x.author_id = u) then
      return jsonb_build_object('ok', false, 'error', '내가 올린 캐릭터만 바꿀 수 있어요.');
    end if;
    if img = '' then
      delete from oc_tl9014.group_faces where doc_id = d;
      return jsonb_build_object('ok', true);
    end if;
    if octet_length(img) > 12000 or img !~ '^data:image/(jpeg|webp|png);base64,[A-Za-z0-9+/]+={0,2}$' then
      return jsonb_build_object('ok', false, 'error', '이미지가 너무 커요.');
    end if;
    insert into oc_tl9014.group_faces(doc_id, group_id, author_id, image) values (d, g, u, img)
      on conflict (doc_id) do update set image = excluded.image, updated_at = now();
    return jsonb_build_object('ok', true);
  end if;
  return jsonb_build_object('ok', false, 'error', '알 수 없는 요청이에요.');
end $$;
revoke all on function public.oc_group_faces9014(jsonb) from public, anon;
grant execute on function public.oc_group_faces9014(jsonb) to authenticated;
