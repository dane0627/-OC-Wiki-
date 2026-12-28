-- 9.0.56 지난 문서 정리: 30일이 지난 것, 문서마다 10개를 넘는 수정본, 계정마다 40MB를 넘는 오래된 수정본. 지운 문서는 30일을 꼭 채운다.
create or replace function oc_sync_private8845.purge9056() returns integer language plpgsql set search_path='' as $fn$
declare n integer;
begin
 delete from oc_sync_private8845.history9056 y where y.at<now()-interval '30 days' or y.id in (
  select q.id from (select z.id,z.kind,row_number() over(partition by z.uid,z.doc_id,z.kind order by z.at desc,z.id desc) rn,
   sum(z.bytes) over(partition by z.uid order by (z.kind='gone') desc,z.at desc,z.id desc) run from oc_sync_private8845.history9056 z) q
  where q.kind='edit' and (q.rn>10 or q.run>41943040));
 get diagnostics n=row_count; return n;
end $fn$;
revoke all on function oc_sync_private8845.purge9056() from public,anon,authenticated;
select cron.schedule('oc-history-purge-9056','23 19 * * *','select oc_sync_private8845.purge9056()');
