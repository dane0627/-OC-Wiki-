-- 9.0.50 광고: 내용 없이도 올리기, 그림만 있으면 제목도 비워 두기, 접기 단추는 고른 광고에만
alter table oc_release8846.requests add column if not exists ad_fold boolean not null default false;

do $do$
declare d text; n text;
begin
  d := pg_get_functiondef('public.oc_entryad8848()'::regprocedure);
  if position('ad_fold' in d) = 0 then
    n := replace(d, 'as ad_places,(hours=0 and price=0) as operator_ad,', 'as ad_places,ad_fold,(hours=0 and price=0) as operator_ad,');
    if n = d then raise exception 'oc_entryad8848 not patched'; end if;
    execute n;
  end if;

  d := pg_get_functiondef('public.oc_reserve8848(jsonb)'::regprocedure);
  if position('char_length(b) not between 1 and 300' in d) > 0 then
    execute replace(d, 'char_length(b) not between 1 and 300', 'char_length(b)>300');
  elsif position('char_length(b)>300' in d) = 0 then raise exception 'oc_reserve8848 not patched'; end if;

  d := pg_get_functiondef('public.oc_ads9047_admin(jsonb)'::regprocedure);
  if position('ad_fold' in d) = 0 then
    n := replace(d, $a$if length(btrim(coalesce(x->>'title',''))) not between 1 and 100 or length(btrim(coalesce(x->>'body',''))) not between 1 and 300 or$a$,
      $b$if length(btrim(coalesce(x->>'title','')))>100 or length(btrim(coalesce(x->>'body','')))>300 or (btrim(coalesce(x->>'title',''))='' and coalesce(x->>'image','')='') or$b$);
    if n = d then raise exception 'oc_ads9047_admin check not patched'; end if; d := n;
    n := replace(d, $a$ad_image,ad_language,ad_places,ad_placement) values(u,'ad',btrim(x->>'title'),btrim(x->>'body'),$a$, $b$ad_image,ad_language,ad_fold,ad_places,ad_placement) values(u,'ad',btrim(coalesce(x->>'title','')),btrim(coalesce(x->>'body','')),$b$);
    if n = d then raise exception 'oc_ads9047_admin insert not patched'; end if; d := n;
    n := replace(d, $a$coalesce(x->>'image',''),x->>'language',pls,$a$, $b$coalesce(x->>'image',''),x->>'language',coalesce(x->>'fold','')='true',pls,$b$);
    if n = d then raise exception 'oc_ads9047_admin values not patched'; end if; d := n;
    n := replace(d, $a$set title=btrim(x->>'title'),body=btrim(x->>'body'),$a$, $b$set title=btrim(coalesce(x->>'title','')),body=btrim(coalesce(x->>'body','')),ad_fold=coalesce(x->>'fold','')='true',$b$);
    if n = d then raise exception 'oc_ads9047_admin update not patched'; end if; d := n;
    -- 운영자가 유료 광고도 일찍 내릴 수 있다
    n := replace(d, $a$and state='approved' and price=0;$a$, $b$and state='approved';$b$);
    if n = d then raise exception 'oc_ads9047_admin end not patched'; end if;
    execute n;
  end if;
end $do$;
