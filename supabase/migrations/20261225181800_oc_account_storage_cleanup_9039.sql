-- 9.0.39: 계정 저장 공간 현황과, 어느 문서에도 연결되지 않은 사진 사본 정리. 문서는 바꾸지 않는다.

-- 지우기 직전에 저장(put)과 같은 잠금을 잡고, 그때의 최신 저장본에서 쓰지 않는 사진인지 확인한다.
create or replace function public.oc_image_unused9039(p_name text) returns boolean
language plpgsql volatile security definer set search_path to '' as $f$
declare u uuid:=auth.uid();
begin
 if u is null or coalesce(p_name,'') !~ ('^'||u::text||'/[0-9a-f]{64}\.(jpg|png|webp|gif)$') then return false; end if;
 perform pg_advisory_xact_lock(884502,hashtext(u::text));
 return not exists(select 1 from oc_sync_private8845.snapshots s where s.uid=u and position('ocimg9036:'||split_part(p_name,'/',2) in s.docs::text)>0);
end $f$;
revoke all on function public.oc_image_unused9039(text) from public,anon;
grant execute on function public.oc_image_unused9039(text) to authenticated;

drop policy if exists oc_image9038_delete_unused on storage.objects;
create policy oc_image9038_delete_unused on storage.objects for delete to authenticated
 using (case when bucket_id='oc-image9038' and owner_id=(auth.uid())::text and created_at<now()-interval '10 minutes' then public.oc_image_unused9039(name) else false end);

create or replace function public.oc_storage9039() returns jsonb
language plpgsql stable security definer set search_path to '' as $f$
declare u uuid:=auth.uid(); r jsonb;
begin
 if u is null then return jsonb_build_object('ok',false,'error','login_required'); end if;
 with s as (select docs::text t, bytes9019 b from oc_sync_private8845.snapshots where uid=u),
 refs as (select distinct m[1] f from s, regexp_matches(s.t,'ocimg9036:([0-9a-f]{64}\.(?:jpg|png|webp|gif))','g') m),
 files as (select o.bucket_id k, o.name, coalesce((o.metadata->>'size')::bigint,0) z, o.created_at c from storage.objects o where o.bucket_id in ('oc-image9038','oc-sound9026') and o.owner_id=u::text),
 loose as (select name,z from files where k='oc-image9038' and c<now()-interval '10 minutes' and split_part(name,'/',2) not in (select f from refs))
 select jsonb_build_object('ok',true,
  'text',coalesce((select b from s),0),'textMax',8388608,
  'photos',(select count(*) from files where k='oc-image9038'),'photoBytes',(select coalesce(sum(z),0) from files where k='oc-image9038'),'photoMax',31457280,'photoCountMax',400,
  'soundBytes',(select coalesce(sum(z),0) from files where k='oc-sound9026'),'soundMax',62914560,
  'unused',coalesce((select jsonb_agg(name) from loose),'[]'::jsonb),'unusedBytes',(select coalesce(sum(z),0) from loose)) into r;
 return r;
end $f$;
revoke all on function public.oc_storage9039() from public,anon;
grant execute on function public.oc_storage9039() to authenticated;

-- 사진이 있는지 확인하는 일을 잠금 뒤로 옮긴다 (정리와 저장이 동시에 일어나도 연결이 끊기지 않게)
do $m$
declare d text; chk text; lk text:='perform pg_advisory_xact_lock(884502,hashtext(u::text));'; a int; b int;
begin
 d:=pg_get_functiondef('public.oc_sync8845(jsonb)'::regprocedure);
 a:=position('if position(''ocimg9036:'' in d::text)>0 and exists(' in d);
 b:=position('''image_missing''); end if;' in d);
 if a=0 or b=0 or position(lk in d)=0 then raise exception 'put patch: anchor'; end if;
 if a>position(lk in d) then return; end if;
 chk:=substr(d,a,b+length('''image_missing''); end if;')-a);
 d:=replace(d,chk,'');
 d:=replace(d,lk,lk||E'\n '||chk);
 execute d;
end $m$;
