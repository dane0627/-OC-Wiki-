-- 9.0.48 광고: 대문 맨 위와 갠홈 맨 위를 켠다. 자리를 골라 건 광고는 그 자리가 꺼져 있어도 켜서 보여 준다
update oc_release8846.ad_slots set is_on = true, updated_at = now() where slot in ('home_top', 'htop');

create or replace function oc_release8846.ad_slot_on9048() returns trigger language plpgsql security definer set search_path to '' as $$
begin
  update oc_release8846.ad_slots s set is_on = true, updated_at = now() where s.slot = any(new.ad_places) and s.site <> 'conf' and not s.is_on;
  return null;
end $$;
revoke all on function oc_release8846.ad_slot_on9048() from public, anon, authenticated;
create or replace trigger ad_slot_on9048 after insert or update of state, ad_places on oc_release8846.requests
  for each row when (new.kind = 'ad' and new.state = 'approved' and new.ad_places is not null) execute function oc_release8846.ad_slot_on9048();

-- 회원이 광고를 신청할 때도 맨 위 자리를 고를 수 있다
do $do$
declare d text := pg_get_functiondef('public.oc_reserve8848(jsonb)'::regprocedure); n text;
begin
  if position('ad_place1' in d) = 0 then
    n := replace(d, $a$ad_placement=case when p->>'placement' in ('home','doc','board','all') then p->>'placement' else 'all' end,$a$,
      $b$ad_placement=case when p->>'placement' in ('home','doc','board','all') then p->>'placement' when p->>'placement' in ('home_top','htop','hend') then oc_release8846.ad_place1(array[p->>'placement']) else 'all' end, ad_places=case when p->>'placement' in ('home_top','htop','hend') then array[p->>'placement'] end,$b$);
    if n = d then raise exception 'oc_reserve8848 not patched'; end if;
    execute n;
  end if;
end $do$;
