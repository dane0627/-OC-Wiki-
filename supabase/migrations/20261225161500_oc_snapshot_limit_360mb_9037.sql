-- 공유 링크 409개를 보관 서버로 옮겨 생긴 자리만큼 계정 저장 한도를 220MB에서 360MB로. DB 안전선 450MB는 그대로.
do $m$
declare d text; e text;
begin
 d:=pg_get_functiondef('public.oc_sync8845(jsonb)'::regprocedure);
 e:=replace(d,'total+size9019>230686720','total+size9019>377487360');
 if e=d then raise exception 'limit patch'; end if;
 execute e;
end $m$;
drop table if exists oc_share_bridge8879.move9037;
