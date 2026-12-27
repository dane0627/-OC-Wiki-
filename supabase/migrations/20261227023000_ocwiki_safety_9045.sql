-- 9.0.45 내 홈페이지: 사람 차단, 신고를 운영자 신고함으로, 운영자 화면의 보안 기록
create table if not exists oc_home9041.blocks(uid uuid not null references auth.users(id) on delete cascade, blocked uuid not null references auth.users(id) on delete cascade, name text not null default '', created_at timestamptz not null default now(), primary key(uid,blocked), check(uid<>blocked));
alter table oc_home9041.blocks enable row level security; revoke all on oc_home9041.blocks from public,anon,authenticated;

create or replace function public.oc_home_block9045(p jsonb) returns jsonb language plpgsql volatile security definer set search_path to '' as $f$
declare u uuid:=auth.uid(); a text:=coalesce(p->>'action',''); w uuid; nm text; re constant text:='^[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}$';
begin
 if jsonb_typeof(p) is distinct from 'object' or octet_length(p::text)>2000 then return jsonb_build_object('ok',false,'error','invalid'); end if;
 if not oc_home9041.member(u) then return jsonb_build_object('ok',false,'error','login'); end if;
 if a='list' then return jsonb_build_object('ok',true,'items',coalesce((select jsonb_agg(jsonb_build_object('id',b.blocked,'n',b.name) order by b.created_at desc) from oc_home9041.blocks b where b.uid=u),'[]'::jsonb)); end if;
 if coalesce(p->>'handle','')<>'' then select uid into w from oc_home9041.homes where handle=lower(p->>'handle');
 elsif coalesce(p->>'comment','') ~ re then select author into w from oc_home9041.comments where id=(p->>'comment')::uuid;
 elsif coalesce(p->>'id','') ~ re then w:=(p->>'id')::uuid; end if;
 if w is null or w=u then return jsonb_build_object('ok',false,'error','none'); end if;
 if a='remove' then delete from oc_home9041.blocks where uid=u and blocked=w; return jsonb_build_object('ok',true); end if;
 if a='add' then
  if not exists(select 1 from auth.users where id=w) then return jsonb_build_object('ok',false,'error','none'); end if;
  if (select count(*) from oc_home9041.blocks where uid=u)>=500 then return jsonb_build_object('ok',false,'error','full'); end if;
  nm:=coalesce((select h.handle from oc_home9041.homes h where h.uid=w),(select nullif(btrim(coalesce(nullif(btrim(pr.nickname),''),pr.username)),'') from oc_sync_private8845.profiles pr where pr.uid=w),'회원');
  insert into oc_home9041.blocks(uid,blocked,name) values(u,w,left(nm,60)) on conflict do nothing;
  return jsonb_build_object('ok',true,'n',nm);
 end if;
 return jsonb_build_object('ok',false,'error','invalid');
end $f$;
revoke all on function public.oc_home_block9045(jsonb) from public,anon; grant execute on function public.oc_home_block9045(jsonb) to authenticated;

-- 차단당한 사람은 그 홈에 댓글, 좋아요, 방명록을 남길 수 없다
create or replace function oc_home9041.refuse9045() returns trigger language plpgsql security definer set search_path to '' as $f$
begin if new.author<>new.home and new.author=auth.uid() and exists(select 1 from oc_home9041.blocks b where b.uid=new.home and b.blocked=new.author) then raise exception 'refused' using errcode='42501'; end if; return new; end $f$;
revoke all on function oc_home9041.refuse9045() from public,anon,authenticated;
drop trigger if exists refuse9045 on oc_home9041.comments; create trigger refuse9045 before insert on oc_home9041.comments for each row execute function oc_home9041.refuse9045();
drop trigger if exists refuse9045 on oc_home9041.likes; create trigger refuse9045 before insert on oc_home9041.likes for each row execute function oc_home9041.refuse9045();
drop trigger if exists refuse9045 on oc_home9041.guests; create trigger refuse9045 before insert or update on oc_home9041.guests for each row execute function oc_home9041.refuse9045();

-- 내 홈페이지 신고를 운영자 신고함에 넣는다
create or replace function oc_home9041.report_up9045() returns trigger language plpgsql security definer set search_path to '' as $f$
begin
 insert into public.oc_reports8834 as r(reporter_hash,target,reason) select extensions.digest(new.reporter::text,'sha256'),'home:'||h.handle,coalesce(nullif(btrim(new.reason),''),'(내용 없음)') from oc_home9041.homes h where h.uid=new.home
 on conflict(reporter_hash,target) do update set reason=left(r.reason||E'\n'||excluded.reason,500),state='pending',created_at=now();
 return new;
end $f$;
revoke all on function oc_home9041.report_up9045() from public,anon,authenticated;
drop trigger if exists report_up9045 on oc_home9041.reports; create trigger report_up9045 after insert or update on oc_home9041.reports for each row execute function oc_home9041.report_up9045();

-- 사이트 앞에서 본 것: 취약점 찾는 주소를 두드린 흔적(scan)과 복제 사이트(clone). 누구나 부를 수 있으므로 하루 개수를 막아 둔다
create or replace function public.oc_probe9045(p jsonb) returns jsonb language plpgsql volatile security definer set search_path to '' as $f$
declare k text:=p->>'kind'; h jsonb:=nullif(current_setting('request.headers',true),'')::jsonb; src text:=coalesce(h->>'cf-connecting-ip',''); a text:=left(coalesce(p->>'ip',''),45); pt text:=left(coalesce(p->>'path',''),120);
begin
 if jsonb_typeof(p) is distinct from 'object' or octet_length(p::text)>2000 then return jsonb_build_object('ok',false); end if;
 if k='scan' then
  if src not like '2a06:98c0:3600:%' or a !~ '^[0-9a-fA-F:.]{3,45}$' then return jsonb_build_object('ok',false); end if;
  update oc_shield9045.events e set n=coalesce(e.n,1)+1, info=case when jsonb_array_length(e.info->'paths')<20 and not (e.info->'paths') ? pt then jsonb_set(e.info,'{paths}',(e.info->'paths')||to_jsonb(pt)) else e.info end where e.id=(select id from oc_shield9045.events where kind='scan' and ip=a and at>now()-interval '6 hours' order by at desc limit 1);
  if found then return jsonb_build_object('ok',true); end if;
  if (select count(*) from oc_shield9045.events where kind='scan' and at>now()-interval '1 day')>=300 then return jsonb_build_object('ok',false); end if;
  insert into oc_shield9045.events(kind,ip,path,ua,country,n,info) values('scan',a,pt,left(p->>'ua',200),left(p->>'country',2),1,jsonb_build_object('asn',left(p->>'asn',12),'org',left(p->>'org',80),'paths',jsonb_build_array(pt)));
 elsif k='clone' then
  if coalesce(p->>'host','') !~ '^[A-Za-z0-9.-]{3,120}(:[0-9]{1,5})?$' then return jsonb_build_object('ok',false); end if;
  if exists(select 1 from oc_shield9045.events where kind='clone' and info->>'host'=lower(p->>'host') and at>now()-interval '1 day') or (select count(*) from oc_shield9045.events where kind='clone' and at>now()-interval '1 day')>=50 then return jsonb_build_object('ok',true); end if;
  insert into oc_shield9045.events(kind,n,info) values('clone',1,jsonb_build_object('host',lower(p->>'host')));
 else return jsonb_build_object('ok',false); end if;
 return jsonb_build_object('ok',true);
end $f$;
revoke all on function public.oc_probe9045(jsonb) from public; grant execute on function public.oc_probe9045(jsonb) to anon,authenticated;

do $m$ declare d text; a text; x text[]; begin
 d:=pg_get_functiondef('public.oc_home9041'::regproc);
 if position('blocks b' in d)=0 then
  a:=replace(d,E'    mine := coalesce(h.uid = u, false);',E'    if u is not null and h.uid is not null and exists(select 1 from oc_home9041.blocks b where b.uid = u and b.blocked = h.uid) then return jsonb_build_object(''ok'', false, ''error'', ''blocked''); end if;\n    mine := coalesce(h.uid = u, false);');
  if a=d then raise exception 'open'; end if; d:=a;
  a:=replace(d,'from oc_home9041.guests g where g.home = h.uid)','from oc_home9041.guests g where g.home = h.uid and not exists(select 1 from oc_home9041.blocks b where b.blocked = g.author and b.uid in (h.uid, u)))');
  if a=d then raise exception 'guests'; end if; d:=a;
  a:=replace(d,'where x.home = h.uid and x.post = pid order by','where x.home = h.uid and x.post = pid and not exists(select 1 from oc_home9041.blocks b where b.blocked = x.author and b.uid in (h.uid, u)) order by');
  if a=d then raise exception 'comments'; end if; execute a;
 end if;
 if to_regproc('public.oc_operator8844') is null then return; end if;
 d:=pg_get_functiondef('public.oc_operator8844'::regproc);
 if position('home9041.homes hm' in d)=0 then
  a:=replace(d,'c.title as wiki_title,c.author as wiki_author,c.hidden as wiki_hidden from public.oc_reports8834 r','coalesce(c.title,''내 홈페이지 ''||hm.handle) as wiki_title,coalesce(c.author,hm.handle) as wiki_author,coalesce(c.hidden,hm.hidden) as wiki_hidden from public.oc_reports8834 r left join oc_home9041.homes hm on r.target=''home:''||hm.handle');
  if a=d then raise exception 'reports'; end if; d:=a;
  a:=replace(d,' elsif a in (''hide'',''restore'') then',E' elsif a in (''hide'',''restore'') and target ~ ''^home:[a-z0-9_-]{3,32}$'' then\n update oc_home9041.homes set hidden=(a=''hide'') where handle=split_part(target,'':'',2);if not found then raise exception ''target missing'';end if;\n elsif a in (''hide'',''restore'') then');
  if a=d then raise exception 'hide'; end if; d:=a;
  a:=replace(d,' elsif a=''audit'' then',E' elsif a=''shield'' then\n select coalesce(jsonb_agg(to_jsonb(x)),''[]''::jsonb) into rows from (select e.id,e.at,e.kind,e.ip,e.path,e.ua,e.country,e.n,e.info,b.until as blocked_until from oc_shield9045.events e left join oc_shield9045.blocks b on b.ip=e.ip and b.until>now() order by e.at desc,e.id desc limit 50 offset ofs)x;\n elsif a=''shield_free'' then\n update oc_shield9045.blocks set until=now() where ip=left(coalesce(p->>''ip'',''''),45);\n insert into oc_operator.audit(admin_id,action,target) values(u,a,left(coalesce(p->>''ip'',''''),45));\n return jsonb_build_object(''ok'',true);\n elsif a=''audit'' then');
  if a=d then raise exception 'shield'; end if; execute a;
 end if;
end $m$;

-- 내 홈의 댓글과 방명록도 운영자에게 신고할 수 있다
do $m$ declare d text; a text; begin
 d:=pg_get_functiondef('public.oc_home9041'::regproc);
 if position('(댓글|방명록)' in d)=0 then
 a:=replace(d,'if h.uid is null or h.uid = u then return jsonb_build_object(''ok'', false, ''error'', ''none''); end if;
    insert into oc_home9041.reports','if h.uid is null or (h.uid = u and coalesce(p->>''reason'', '''') !~ ''^\[(댓글|방명록)\]'') then return jsonb_build_object(''ok'', false, ''error'', ''none''); end if;
    insert into oc_home9041.reports');
 if a=d then raise exception 'report'; end if; execute a; end if; end $m$;
