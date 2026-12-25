-- 계정 저장 한도 160MB→220MB, DB 안전선 약 381MB→450MB (무료 요금제 500MB 안쪽)
do $m$
declare r record; d text; e text; n int:=0;
begin
 for r in select p.oid from pg_proc p join pg_namespace s on s.oid=p.pronamespace
  where s.nspname in ('public','oc_group8861') and p.prosrc ~ 'pg_database_size' and p.prosrc ~ '\m400000000\M' loop
  d:=pg_get_functiondef(r.oid);
  e:=regexp_replace(d,'\m400000000\M','471859200','g');
  e:=regexp_replace(e,'\m167772160\M','230686720','g');
  if e=d then raise exception 'limit patch'; end if;
  execute e; n:=n+1;
 end loop;
 if n<>15 then raise exception 'expected 15 functions, got %',n; end if;
end $m$;
