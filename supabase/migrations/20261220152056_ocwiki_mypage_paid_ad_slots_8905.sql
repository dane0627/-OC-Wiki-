-- New ads cost KRW 990 for each six-hour slot. Existing requests remain unchanged.
CREATE OR REPLACE FUNCTION public.oc_reserve8848(p jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare u uuid:=auth.uid(); a text:=p->>'action'; st timestamptz; en timestamptz; h integer; d date; rid uuid; t text:=btrim(coalesce(p->>'title','')); b text:=btrim(coalesce(p->>'body','')); l text:=btrim(coalesce(p->>'url',''));
begin
 if a='calendar' then
 if coalesce(p->>'month','') !~ '^[0-9]{4}-[0-9]{2}$' then return jsonb_build_object('ok',false,'error','invalid_month');end if;
 begin d:=(p->>'month'||'-01')::date; exception when others then return jsonb_build_object('ok',false,'error','invalid_month');end;
 if d<date_trunc('month',now() at time zone 'Asia/Seoul')::date or d>(now() at time zone 'Asia/Seoul')::date+90 then return jsonb_build_object('ok',false,'error','invalid_month');end if;
 return jsonb_build_object('ok',true,'rows',coalesce((select jsonb_agg(jsonb_build_object('start',starts_at,'end',ends_at)) from oc_release8846.requests where kind='ad' and (state='approved' or (state='pending' and created_at>now()-interval '24 hours')) and ends_at>d::timestamp at time zone 'Asia/Seoul' and starts_at<(d+interval '1 month') at time zone 'Asia/Seoul'),'[]'::jsonb));
 end if;
 if a<>'book' then return jsonb_build_object('ok',false,'error','invalid_action');end if;
 if not oc_release8846.valid_ad_media8875(p->>'image') then return jsonb_build_object('ok',false,'error','invalid_ad');end if;
 if u is null or not exists(select 1 from auth.users where id=u and email_confirmed_at is not null and (banned_until is null or banned_until<now())) then return jsonb_build_object('ok',false,'error','verified_account_required');end if;
 if not exists(select 1 from oc_release8846.consents where uid=u and version='2026-12-14') then return jsonb_build_object('ok',false,'error','terms_required');end if;
 if coalesce(p->>'hours','') not in ('6','12','18','24') or char_length(t) not between 1 and 100 or char_length(b) not between 1 and 300 or char_length(l)>500 or (l<>'' and l !~ '^https://[^[:space:]]+$') then return jsonb_build_object('ok',false,'error','invalid_ad');end if;
 begin st:=(p->>'start')::timestamptz; exception when others then return jsonb_build_object('ok',false,'error','invalid_time');end;
 h:=(p->>'hours')::int;en:=st+make_interval(hours=>h);
 if coalesce(p->>'quoted_price','')<>(990*(h/6))::text then return jsonb_build_object('ok',false,'error','price_changed','price',990*(h/6));end if;
 if st is null or st<=now() or en>now()+interval '60 days' or extract(hour from st at time zone 'Asia/Seoul')::int not in (0,6,12,18) or date_trunc('hour',st)<>st then return jsonb_build_object('ok',false,'error','invalid_time');end if;
 perform pg_advisory_xact_lock(884600);
 update oc_release8846.requests set state='cancelled',operator_note='24시간 검토 기간 만료 또는 예약 시작 시각 경과' where kind='ad' and state='pending' and (created_at<=now()-interval '24 hours' or starts_at<=now());
 if exists(select 1 from oc_release8846.requests where kind='ad' and state in ('pending','approved') and starts_at<en and ends_at>st) then return jsonb_build_object('ok',false,'error','slot_taken');end if;
 if (select count(*) from oc_release8846.requests where uid=u and created_at>now()-interval '24 hours')>=10 or (select count(*) from oc_release8846.requests where state='pending')>=1000 then return jsonb_build_object('ok',false,'error','request_limit');end if;
 insert into oc_release8846.requests(uid,kind,title,body,url,hours,price,starts_at,ends_at) values(u,'ad',t,b,l,h,990*(h/6),st,en) returning id into rid; update oc_release8846.requests set ad_language=case when p->>'language' in ('all','ko','en','ja','zh') then p->>'language' else 'ko' end, ad_placement=case when p->>'placement' in ('home','doc','board','all') then p->>'placement' else 'all' end, ad_image=coalesce(p->>'image','') where id=rid;
 return jsonb_build_object('ok',true,'id',rid,'price',990*(h/6),'start',st,'end',en);
end $function$
;

CREATE OR REPLACE FUNCTION public.oc_entryad8848()
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
select jsonb_build_object('ok',true,'rows',coalesce((select jsonb_agg(to_jsonb(x)) from (select id,title,body,url,ends_at,ad_image,ad_language,ad_placement,(hours=0 and price=0) as operator_ad from oc_release8846.requests where kind='ad' and state='approved' and not ad_paused and starts_at<=now() and ends_at>now() order by starts_at limit 10)x),'[]'::jsonb))
$function$
;

CREATE OR REPLACE FUNCTION public.oc_release8846_public(p jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare a text:=p->>'action'; wid uuid;
begin
 if a='notices' then return jsonb_build_object('ok',true,'rows',coalesce((select jsonb_agg(to_jsonb(x)) from (select id,title,body,created_at from oc_release8846.notices where not hidden order by created_at desc limit 50)x),'[]'::jsonb)); end if;
 if a='ads' then
 if coalesce(p->>'wiki','') !~ '^[0-9a-fA-F-]{36}$' then return jsonb_build_object('ok',true,'rows','[]'::jsonb); end if;
 begin wid:=(p->>'wiki')::uuid; exception when invalid_text_representation then return jsonb_build_object('ok',true,'rows','[]'::jsonb); end;
 if not exists(select 1 from public.oc_catalog8834 c join public.oc_shortshare8812 s on s.id=c.id where c.id=wid and not c.hidden and s.expires_at>now()) then return jsonb_build_object('ok',true,'rows','[]'::jsonb); end if;
 return jsonb_build_object('ok',true,'rows',coalesce((select jsonb_agg(to_jsonb(x)) from (select id,title,body,url,ends_at,(hours=0 and price=0) as operator_ad from oc_release8846.requests where kind='ad' and state='approved' and starts_at<=now() and ends_at>now() order by created_at desc limit 10)x),'[]'::jsonb));
 end if;
 if a='actors' then
 if jsonb_typeof(p->'ids') is distinct from 'array' or jsonb_array_length(p->'ids')>100 then return jsonb_build_object('ok',false,'error','invalid_ids'); end if;
 return jsonb_build_object('ok',true,'rows',coalesce((select jsonb_agg(jsonb_build_object('id',m.id,'actor',encode(sha256(convert_to(m.owner_hash::text,'UTF8')),'hex'))) from public.oc_messages8834 m where not m.hidden and m.id::text in (select jsonb_array_elements_text(p->'ids'))),'[]'::jsonb));
 end if;
 return jsonb_build_object('ok',false,'error','invalid_action');
end $function$
;
