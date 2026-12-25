-- 9.0.34: 게시판 이름 변경·추가, 운영자 게시판 삭제 (글은 지우지 않고 일반으로 옮긴다)
alter table public.oc_board_categories8839 add column if not exists sort9034 integer not null default 1000;
update public.oc_messages8834 set board_category='자캐 게시판' where board_category='데스티니 소울 하츠 시리즈/캐릭터';
update public.oc_board_categories8839 set name='자캐 게시판' where name='데스티니 소울 하츠 시리즈/캐릭터';
insert into public.oc_board_categories8839(name) values('자캐 게시판'),('창작 게시판'),('세계관 게시판'),('그림 게시판'),('홍보 게시판'),('자캐 프로필 게시판') on conflict do nothing;
update public.oc_board_categories8839 c set sort9034=v.n from (values('일반',0),('질문',5),('자캐 게시판',10),('창작 게시판',20),('세계관 게시판',30),('그림 게시판',40),('홍보 게시판',50),('자캐 프로필 게시판',60)) v(name,n) where c.name=v.name;
do $m$
declare d text; e text;
begin
 d:=pg_get_functiondef('public.oc_community8834_before8840(jsonb)'::regprocedure);
 if position('sort9034' in d)=0 then
  e:=replace(d,$q$order by case when name='일반' then 0 else 1 end,name)$q$,$q$order by case when name='일반' then 0 else 1 end,sort9034,name)$q$);
  if e=d then raise exception 'order patch'; end if; execute e;
 end if;
 d:=pg_get_functiondef('public.oc_operator8844(jsonb)'::regprocedure);
 if position('board_delete' in d)=0 then
  e:=replace(d,$q$ elsif a='content' then$q$,$q$ elsif a='boards' then
 select coalesce(jsonb_agg(to_jsonb(x) order by x.sort,x.name),'[]'::jsonb) into rows from (select c.name,c.sort9034 as sort,c.created_at,(select count(*) from public.oc_messages8834 m where m.kind='board' and m.parent_post is null and m.board_category=c.name) as posts from public.oc_board_categories8839 c order by c.sort9034,c.name limit 50 offset ofs)x;
 elsif a='board_delete' then
 if target='일반' then raise exception '일반 게시판은 삭제할 수 없습니다.';end if;
 perform pg_advisory_xact_lock(8834001);
 delete from public.oc_board_categories8839 where name=target;
 if not found then raise exception '이미 없는 게시판입니다.';end if;
 update public.oc_messages8834 set board_category='일반' where board_category=target;
 insert into oc_operator.audit(admin_id,action,target) values(u,a,target);
 return jsonb_build_object('ok',true);
 elsif a='content' then$q$);
  if e=d then raise exception 'operator patch'; end if; execute e;
 end if;
end $m$;
