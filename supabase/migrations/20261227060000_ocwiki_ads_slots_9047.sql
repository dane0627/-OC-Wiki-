-- 9.0.47 광고 자리: 자리마다 켜고 끄기, 개수, 돌아가며 보이기. 운영자 광고는 여러 개를 여러 자리에 한꺼번에 건다.
alter table oc_release8846.requests add column if not exists ad_places text[];
alter table oc_release8846.requests add column if not exists ad_stat jsonb not null default '{}'::jsonb;

create table if not exists oc_release8846.ad_slots(
  slot text primary key check (slot ~ '^[a-z_]{2,20}$'),
  label text not null,
  site text not null check (site in ('wiki','home','conf')),
  n smallint not null default 1 check (n between 1 and 6),
  is_on boolean not null default false,
  turn boolean not null default true,
  promo boolean not null default false,
  sort smallint not null default 0,
  updated_at timestamptz not null default now()
);
alter table oc_release8846.ad_slots enable row level security;
revoke all on oc_release8846.ad_slots from public, anon, authenticated;
insert into oc_release8846.ad_slots(slot,label,site,n,is_on,turn,promo,sort) values
 ('home_top','대문·마이페이지 맨 위','wiki',1,false,true,false,1),
 ('home','대문·마이페이지 아래','wiki',1,true,true,true,2),
 ('doc','문서 맨 위','wiki',1,true,true,true,3),
 ('doc_end','문서 맨 아래','wiki',1,false,true,false,4),
 ('board_top','게시판 맨 위','wiki',1,false,true,false,5),
 ('board','게시판 아래','wiki',1,true,true,true,6),
 ('htop','갠홈 맨 위','home',1,false,true,false,11),
 ('hmenu','갠홈 메뉴 아래','home',1,false,true,false,12),
 ('hend','갠홈 맨 아래','home',2,true,true,true,13),
 ('hsub','갠홈 작품·캐릭터·글 화면 아래','home',1,true,true,false,14),
 ('hfind','갠홈 사이트 찾기 위','home',1,true,true,true,15),
 ('_paid','같은 시간에 받을 유료 광고 수','conf',1,true,false,false,99)
on conflict(slot) do nothing;

-- 옛 화면은 ad_placement 하나만 읽으므로 같은 뜻이 되도록 맞춘다
create or replace function oc_release8846.ad_place1(p text[]) returns text language sql immutable set search_path to '' as $$
 select case when p is null or 'all'=any(p) then 'all' when 'home'=any(p) or 'home_top'=any(p) then 'home' when 'doc'=any(p) or 'doc_end'=any(p) then 'doc' when 'board'=any(p) or 'board_top'=any(p) then 'board' else 'none' end
$$;
create or replace function oc_release8846.ad_places_ok(p jsonb) returns boolean language sql stable security definer set search_path to '' as $$
 select jsonb_typeof(p)='array' and jsonb_array_length(p) between 1 and 20 and not exists(select 1 from jsonb_array_elements(p) e where jsonb_typeof(e)<>'string' or (e#>>'{}'<>'all' and not exists(select 1 from oc_release8846.ad_slots s where s.slot=e#>>'{}' and s.site<>'conf')))
$$;
revoke all on function oc_release8846.ad_place1(text[]), oc_release8846.ad_places_ok(jsonb) from public, anon, authenticated;

-- 모두에게 같은 광고 자료: 유료 광고가 먼저, 자리 설정을 함께 준다
create or replace function public.oc_entryad8848() returns jsonb language sql stable security definer set search_path to '' as $$
select jsonb_build_object('ok',true,
 'rows',coalesce((select jsonb_agg(to_jsonb(x)-'k') from (select id,title,body,url,ends_at,ad_image,ad_language,ad_placement,coalesce(ad_places,array[ad_placement]) as ad_places,(hours=0 and price=0) as operator_ad,(price>0)::int k from oc_release8846.requests where kind='ad' and state='approved' and not ad_paused and starts_at<=now() and ends_at>now() order by (price>0) desc,starts_at limit 30)x),'[]'::jsonb),
 'slots',coalesce((select jsonb_object_agg(slot,jsonb_build_object('n',n,'on',is_on::int,'turn',turn::int,'promo',promo::int)) from oc_release8846.ad_slots where site<>'conf'),'{}'::jsonb))
$$;

create or replace function public.oc_ad_metric8867(p jsonb) returns jsonb language plpgsql security definer set search_path to '' as $$
declare e text:=p->>'event'; pl text:=p->>'place';
begin
 if e not in ('view','click') or p->>'id' is null then return jsonb_build_object('ok',false);end if;
 if pl is not null and not exists(select 1 from oc_release8846.ad_slots where slot=pl and site<>'conf') then pl:=null;end if;
 update oc_release8846.requests set ad_views=ad_views+case when e='view' then 1 else 0 end,ad_clicks=ad_clicks+case when e='click' then 1 else 0 end,
  ad_stat=case when pl is null then ad_stat else jsonb_set(ad_stat,array[pl],jsonb_build_object('v',coalesce((ad_stat->pl->>'v')::int,0)+case when e='view' then 1 else 0 end,'c',coalesce((ad_stat->pl->>'c')::int,0)+case when e='click' then 1 else 0 end)) end
  where id::text=p->>'id' and kind='ad' and state='approved' and not ad_paused and starts_at<=now() and ends_at>now() and ad_views<1000000 and ad_clicks<1000000;
 return jsonb_build_object('ok',found);
end $$;

create or replace function public.oc_ads9047_admin(p jsonb) returns jsonb language plpgsql security definer set search_path to '' as $$
declare u uuid:=auth.uid(); a text:=p->>'action'; x jsonb; ids jsonb:='[]'::jsonb; i int:=0; rid uuid; pls text[]; k text;
begin
 if not oc_operator.admin_session_allowed() then raise insufficient_privilege; end if;
 if a='get' then
  return jsonb_build_object('ok',true,
   'slots',(select jsonb_agg(jsonb_build_object('slot',s.slot,'label',s.label,'site',s.site,'n',s.n,'on',s.is_on,'turn',s.turn,'promo',s.promo,
     'live',(select count(*) from oc_release8846.requests r where r.kind='ad' and r.state='approved' and not r.ad_paused and r.starts_at<=now() and r.ends_at>now() and (coalesce(r.ad_places,array[r.ad_placement]) && array['all',s.slot])),
     'next',(select count(*) from oc_release8846.requests r where r.kind='ad' and r.state='approved' and not r.ad_paused and r.starts_at>now() and (coalesce(r.ad_places,array[r.ad_placement]) && array['all',s.slot]))) order by s.sort) from oc_release8846.ad_slots s where s.site<>'conf'),
   'paid',(select n from oc_release8846.ad_slots where slot='_paid'));
 end if;
 if a='slots' then
  if jsonb_typeof(p->'slots') is distinct from 'object' then return jsonb_build_object('ok',false,'error','invalid_slots');end if;
  for k,x in select * from jsonb_each(p->'slots') loop
   if coalesce(x->>'n','') !~ '^[1-6]$' then return jsonb_build_object('ok',false,'error','invalid_slots');end if;
   update oc_release8846.ad_slots set n=(x->>'n')::smallint,is_on=(x->>'on')='true',turn=(x->>'turn')='true',promo=(x->>'promo')='true',updated_at=now() where slot=k and site<>'conf';
  end loop;
  if coalesce(p->>'paid','') ~ '^[1-6]$' then update oc_release8846.ad_slots set n=(p->>'paid')::smallint,updated_at=now() where slot='_paid';end if;
  return jsonb_build_object('ok',true);
 end if;
 if a='save' then
  if jsonb_typeof(p->'items') is distinct from 'array' or jsonb_array_length(p->'items') not between 1 and 20 then return jsonb_build_object('ok',false,'error','invalid_ad');end if;
  -- 하나라도 틀리면 아무것도 올리지 않는다
  for x in select * from jsonb_array_elements(p->'items') loop i:=i+1;
   if length(btrim(coalesce(x->>'title',''))) not between 1 and 100 or length(btrim(coalesce(x->>'body',''))) not between 1 and 300 or length(coalesce(x->>'url',''))>500 or (btrim(coalesce(x->>'url',''))<>'' and btrim(x->>'url') !~ '^https://[^[:space:]]+$') or coalesce(x->>'language','') not in ('all','ko','en','ja','zh') or not oc_release8846.valid_ad_media8875(x->>'image') then return jsonb_build_object('ok',false,'error','invalid_ad','at',i);end if;
   if not oc_release8846.ad_places_ok(coalesce(x->'places','null'::jsonb)) then return jsonb_build_object('ok',false,'error','invalid_place','at',i);end if;
   if (x->>'start')::timestamptz is null or (x->>'end')::timestamptz is null or (x->>'end')::timestamptz<=greatest(now(),(x->>'start')::timestamptz) then return jsonb_build_object('ok',false,'error','invalid_time','at',i);end if;
   if x->>'id' is not null and not exists(select 1 from oc_release8846.requests where id::text=x->>'id' and kind='ad' and state in ('pending','approved')) then return jsonb_build_object('ok',false,'error','missing','at',i);end if;
  end loop;
  for x in select * from jsonb_array_elements(p->'items') loop
   select array_agg(e) into pls from jsonb_array_elements_text(x->'places') e; if 'all'=any(pls) then pls:=array['all'];end if;
   if x->>'id' is null then
    insert into oc_release8846.requests(uid,kind,title,body,url,price,state,starts_at,ends_at,ad_image,ad_language,ad_places,ad_placement) values(u,'ad',btrim(x->>'title'),btrim(x->>'body'),btrim(coalesce(x->>'url','')),0,'approved',(x->>'start')::timestamptz,(x->>'end')::timestamptz,coalesce(x->>'image',''),x->>'language',pls,oc_release8846.ad_place1(pls)) returning id into rid;
   else
    update oc_release8846.requests set title=btrim(x->>'title'),body=btrim(x->>'body'),url=btrim(coalesce(x->>'url','')),starts_at=(x->>'start')::timestamptz,ends_at=(x->>'end')::timestamptz,ad_image=coalesce(x->>'image',''),ad_language=x->>'language',ad_places=pls,ad_placement=oc_release8846.ad_place1(pls) where id::text=x->>'id' returning id into rid;
   end if;
   ids:=ids||to_jsonb(rid);
  end loop;
  return jsonb_build_object('ok',true,'ids',ids);
 end if;
 if a='end' then
  update oc_release8846.requests set state='completed',ends_at=least(ends_at,now()) where id::text=p->>'id' and kind='ad' and state='approved' and price=0;
  return jsonb_build_object('ok',found);
 end if;
 return jsonb_build_object('ok',false,'error','invalid_action');
exception when invalid_datetime_format or datetime_field_overflow then return jsonb_build_object('ok',false,'error','invalid_time');
end $$;
revoke all on function public.oc_ads9047_admin(jsonb) from public, anon;
grant execute on function public.oc_ads9047_admin(jsonb) to authenticated, service_role;

-- 이용자 예약: 운영자 광고와는 겹쳐도 되고, 유료 광고끼리만 정한 수까지 받는다
do $m$
declare d text:=pg_get_functiondef('public.oc_reserve8848(jsonb)'::regprocedure); n text;
begin
 n:=replace(d,$a$return jsonb_build_object('ok',true,'rows',coalesce((select jsonb_agg(jsonb_build_object('start',starts_at,'end',ends_at)) from oc_release8846.requests where kind='ad' and (state='approved' or (state='pending' and created_at>now()-interval '24 hours')) and ends_at>d::timestamp at time zone 'Asia/Seoul' and starts_at<(d+interval '1 month') at time zone 'Asia/Seoul'),'[]'::jsonb));$a$,
 $b$return jsonb_build_object('ok',true,'rows',coalesce((select jsonb_agg(jsonb_build_object('start',g.h,'end',g.h+interval '6 hours') order by g.h) from generate_series(d::timestamp at time zone 'Asia/Seoul',(d+interval '1 month')::timestamp at time zone 'Asia/Seoul'-interval '6 hours',interval '6 hours') g(h) where (select count(*) from oc_release8846.requests q where q.kind='ad' and q.price>0 and (q.state='approved' or (q.state='pending' and q.created_at>now()-interval '24 hours')) and q.starts_at<g.h+interval '6 hours' and q.ends_at>g.h)>=(select s.n from oc_release8846.ad_slots s where s.slot='_paid')),'[]'::jsonb));$b$);
 if n=d then raise exception 'calendar text not found';end if; d:=n;
 n:=replace(d,$a$if exists(select 1 from oc_release8846.requests where kind='ad' and state in ('pending','approved') and starts_at<en and ends_at>st) then$a$,
 $b$if exists(select 1 from generate_series(st,en-interval '6 hours',interval '6 hours') g(h) where (select count(*) from oc_release8846.requests q where q.kind='ad' and q.price>0 and q.state in ('pending','approved') and q.starts_at<g.h+interval '6 hours' and q.ends_at>g.h)>=(select s.n from oc_release8846.ad_slots s where s.slot='_paid')) then$b$);
 if n=d then raise exception 'overlap text not found';end if;
 execute n;
end $m$;
