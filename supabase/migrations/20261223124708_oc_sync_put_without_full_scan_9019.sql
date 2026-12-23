-- 9.0.19: 계정 동기화가 저장할 때마다 전체 회원 문서를 다시 세다가 시간 초과로 실패하던 문제를 고친다.
-- 문서 내용과 수정 시각은 바꾸지 않고, 크기를 적어 두는 칸만 추가한다.
alter table oc_sync_private8845.snapshots add column if not exists bytes9019 bigint;
update oc_sync_private8845.snapshots set bytes9019=octet_length(docs::text)+octet_length(deleted_pages91::text) where bytes9019 is null;

CREATE OR REPLACE FUNCTION public.oc_sync8845(p jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare u uuid:=auth.uid(); a text:=p->>'action'; n text:=lower(btrim(p->>'username')); nick text:=btrim(p->>'nickname'); pr oc_sync_private8845.profiles%rowtype; s oc_sync_private8845.snapshots%rowtype; d jsonb; rev bigint; total bigint; size9019 bigint; marks jsonb; incoming jsonb; added jsonb; omitted jsonb; live_ids jsonb;
begin
 if u is null or not exists(select 1 from auth.users where id=u and email_confirmed_at is not null and (banned_until is null or banned_until<now())) then return jsonb_build_object('ok',false,'error','verified_email_required'); end if;
 select * into pr from oc_sync_private8845.profiles where uid=u;
 if a='link' then
 if pr.uid is null then
 if n is null or n !~ '^[a-z0-9_-]{3,32}$' or nick is null or char_length(nick) not between 1 and 40 then return jsonb_build_object('ok',false,'error','invalid_profile'); end if;
 begin insert into oc_sync_private8845.profiles(uid,username,nickname) values(u,n,nick) returning * into pr;
 exception when unique_violation then select * into pr from oc_sync_private8845.profiles where uid=u; if pr.uid is null then return jsonb_build_object('ok',false,'error','duplicate_username'); end if; end;
 end if;
 end if;
 if pr.uid is null then return jsonb_build_object('ok',false,'error','not_linked'); end if;
 if a='head' then
 return (select jsonb_build_object('ok',true,'username',pr.username,'nickname',pr.nickname,'revision',coalesce(max(x.revision),0),'updated',max(x.updated_at)) from oc_sync_private8845.snapshots x where x.uid=u);
 elsif a in ('get','link') then
 select * into s from oc_sync_private8845.snapshots where uid=u;
 return jsonb_build_object('ok',true,'username',pr.username,'nickname',pr.nickname,'revision',coalesce(s.revision,0),'docs',coalesce(s.docs,'[]'::jsonb),'deleted',coalesce(s.deleted_pages91,'{}'::jsonb),'updated',s.updated_at);
 elsif a='put' then
 d:=p->'docs';
 if d is null or jsonb_typeof(d)<>'array' then return jsonb_build_object('ok',false,'error','document_capacity'); end if;
 size9019:=octet_length(d::text);
 if size9019>8388608 then return jsonb_build_object('ok',false,'error','document_capacity'); end if;
 if jsonb_array_length(d)>3000 or exists(select 1 from jsonb_array_elements(d) x where jsonb_typeof(x)<>'object' or coalesce(x->>'id','') !~ '^[a-zA-Z0-9_-]{1,128}$' or coalesce(btrim(x->>'title'),'')='') then return jsonb_build_object('ok',false,'error','invalid_documents'); end if;
 if (select count(distinct x->>'id') from jsonb_array_elements(d) x)<>jsonb_array_length(d) then return jsonb_build_object('ok',false,'error','invalid_documents'); end if;
 if coalesce(p->>'revision','') !~ '^[0-9]{1,12}$' then return jsonb_build_object('ok',false,'error','invalid_revision'); end if;
 rev:=(p->>'revision')::bigint;
 -- 다른 회원의 저장을 기다리지 않도록 회원별로만 잠근다.
 perform pg_advisory_xact_lock(884502,hashtext(u::text));
 select * into s from oc_sync_private8845.snapshots where uid=u;
 if rev<>coalesce(s.revision,0) then return jsonb_build_object('ok',false,'error','conflict'); end if;
 -- Keep tombstones in the same revision-locked account snapshot.
 marks:=coalesce(s.deleted_pages91,'{}'::jsonb);
 incoming:=coalesce(p->'deleted','{}'::jsonb);
 if jsonb_typeof(incoming)<>'object' or octet_length(incoming::text)>4194304 then return jsonb_build_object('ok',false,'error','invalid_deletions'); end if;
 if exists(select 1 from jsonb_each(incoming) k where k.key !~ '^[a-zA-Z0-9_-]{1,128}$' or jsonb_typeof(k.value)<>'string' or (k.value#>>'{}') !~ '^([a-f0-9]{64})?$') then return jsonb_build_object('ok',false,'error','invalid_deletions'); end if;
 select coalesce(jsonb_object_agg(x->>'id',true),'{}'::jsonb) into live_ids from jsonb_array_elements(d) x;
 if exists(select 1 from jsonb_object_keys(marks) k(id) where live_ids ? k.id) then return jsonb_build_object('ok',false,'error','deleted_conflict'); end if;
 select coalesce(jsonb_object_agg(x->>'id',''::text),'{}'::jsonb) into omitted from jsonb_array_elements(coalesce(s.docs,'[]'::jsonb)) x where not (live_ids ? (x->>'id'));
 select coalesce(jsonb_object_agg(k.key,k.value),'{}'::jsonb) into added from jsonb_each(incoming) k where not(live_ids ? k.key) and coalesce(marks->>k.key,'')='';
 marks:=omitted||marks||added;
 if octet_length(marks::text)>4194304 then return jsonb_build_object('ok',false,'error','deletion_capacity'); end if;
 if s.uid is not null and s.docs=d and s.deleted_pages91=marks then return jsonb_build_object('ok',true,'revision',s.revision,'updated',s.updated_at); end if;
 size9019:=size9019+octet_length(marks::text);
 select coalesce(sum(x.bytes9019),0) into total from oc_sync_private8845.snapshots x where x.uid<>u;
 if total+size9019>167772160 or pg_database_size(current_database())>400000000 then return jsonb_build_object('ok',false,'error','server_capacity'); end if;
 insert into oc_sync_private8845.snapshots(uid,revision,docs,deleted_pages91,bytes9019) values(u,1,d,marks,size9019) on conflict(uid) do update set revision=oc_sync_private8845.snapshots.revision+1,docs=excluded.docs,deleted_pages91=excluded.deleted_pages91,bytes9019=excluded.bytes9019,updated_at=now() returning * into s;
 return jsonb_build_object('ok',true,'revision',s.revision,'updated',s.updated_at);
 end if;
 return jsonb_build_object('ok',false,'error','invalid_action');
end $function$;
