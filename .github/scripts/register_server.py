"""Validate untrusted public issue JSON, approve only read-accessible public servers."""
import base64, json, os, re, subprocess, urllib.request, urllib.error, sys, unicodedata

REPO = os.environ.get('GITHUB_REPOSITORY','dane0627/-OC-Wiki-')
RETIRED = 'https://ylqcghzzdyndqkuayguz.supabase.co'
TITLE = '공개 서버 등록 요청:'
UUID = re.compile(r'^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$', re.I)
class Invalid(ValueError): pass
class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self,*args,**kwargs): return None
opener = urllib.request.build_opener(urllib.request.ProxyHandler({}), NoRedirect())

def validate(value):
    if not isinstance(value,dict) or set(value)!={'name','url','key'}: raise Invalid('서버 정보는 name, url, key만 포함해야 합니다.')
    if not all(isinstance(value[k],str) for k in value): raise Invalid('서버 정보 형식 오류')
    name=value['name'].strip(); url=value['url'].strip().rstrip('/').lower(); key=value['key'].strip()
    match=re.fullmatch(r'https://([a-z0-9]{20})\.supabase\.co',url)
    if not match or url==RETIRED or not name or len(name)>80 or any(unicodedata.category(c).startswith("C") for c in name): raise Invalid('서버 주소 또는 이름 오류')
    if len(key)>2000: raise Invalid('키 형식 오류')
    if not re.fullmatch(r'sb_publishable_[A-Za-z0-9_-]{10,180}',key):
        try:
            parts=key.split('.')
            if len(parts)!=3 or not all(re.fullmatch(r'[A-Za-z0-9_-]+',p) for p in parts): raise ValueError()
            payload=json.loads(base64.urlsafe_b64decode(parts[1]+'='*(-len(parts[1])%4)))
            if payload.get('role')!='anon' or payload.get('ref')!=match[1]: raise ValueError()
        except Exception: raise Invalid('공개용 Publishable 또는 anon 키만 허용합니다.') from None
    return {'name':name,'url':url,'key':key}

def unique_object(pairs):
    result = {}
    for k,v in pairs:
        if k in result: raise Invalid('JSON 중복 필드가 있습니다.')
        result[k] = v
    return result

def parse_issue(body):
    if not isinstance(body,str) or len(body)>8000: raise Invalid('요청 본문 형식 오류')
    matches=re.findall(r'```json\s*\n(.*?)\n```',body,re.S|re.I)
    if len(matches)!=1: raise Invalid('JSON 코드 블록 하나가 필요합니다.')
    try: return validate(json.loads(matches[0], object_pairs_hook=unique_object))
    except json.JSONDecodeError: raise Invalid('JSON 형식 오류') from None

def public_probe(s):
    """Only anonymous directory metadata. Never request a document or raw payload."""
    headers={'apikey':s['key'],'Content-Type':'application/json','Accept':'application/json'}
    if not s['key'].startswith('sb_publishable_'): headers['Authorization']='Bearer '+s['key']
    # A correctly installed 8.5+ schema revokes anonymous access to the source table.
    # Ask for zero rows and only the ID column: no content can be returned by design.
    req=urllib.request.Request(s['url']+'/rest/v1/oc_wikis?select=id&limit=0',headers=headers)
    try:
        with opener.open(req,timeout=12):
            raise Invalid('원본 테이블의 익명 접근 권한을 차단해야 합니다. 최신 setup.sql을 확인하세요.')
    except urllib.error.HTTPError as e:
        code=e.code; e.close()
        if code not in (401,403):
            raise Invalid('원본 테이블 접근 차단을 검증할 수 없습니다. 최신 setup.sql을 확인하세요.') from None
    missing_rpc=object()
    def list_rpc(name):
        req=urllib.request.Request(s['url']+'/rest/v1/rpc/'+name,headers=headers,
            data=b'{"p_share":null}',method='POST')
        try:
            with opener.open(req,timeout=12) as res:
                data=res.read(512_001)
        except urllib.error.HTTPError as e:
            code=e.code
            try:
                error=json.loads(e.read(8192))
                missing=code==404 and isinstance(error,dict) and error.get('code')=='PGRST202'
            except (ValueError,UnicodeError): missing=False
            finally: e.close()
            if missing and name=='oc_directory88': return missing_rpc
            raise Invalid(f'공개 목록 API 검증 실패 ({code}). 공개 목록 SQL을 확인하세요.') from None
        if len(data)>512_000: raise Invalid('공개 목록 응답이 너무 큽니다.')
        try: return json.loads(data,object_pairs_hook=unique_object)
        except (ValueError,UnicodeError): raise Invalid('공개 목록 JSON 형식 오류') from None
    rows=list_rpc('oc_directory88')
    legacy=rows is missing_rpc
    if legacy:
        # 8.5+ exposes only intentionally published snapshots via this RPC.
        # Never fall back to the raw table or request a specific share ID.
        rows=list_rpc('oc_public85')
    if not isinstance(rows,list) or len(rows)>100: raise Invalid('공개 목록 형식 오류')
    allowed={'id','title','author','updated_at','allow_comments'}
    if not legacy: allowed.add('visibility')
    ids=set()
    for r in rows:
        if not isinstance(r,dict) or set(r)!=allowed or (not legacy and r.get('visibility')!='public'):
            raise Invalid('허용된 공개 메타데이터만 반환해야 합니다.')
        if not isinstance(r['id'],str) or not UUID.fullmatch(r['id']) or r['id'].lower() in ids:
            raise Invalid('공개 목록 ID 형식 오류')
        if not all(isinstance(r[k],str) for k in ('title','author','updated_at')) or not isinstance(r['allow_comments'],bool):
            raise Invalid('공개 목록 필드 형식 오류')
        ids.add(r['id'].lower())
    return 'legacy' if legacy else 'public'

def gh(path,method='GET',data=None):
    cmd=['gh','api','--method',method,path]
    if data is not None: cmd+=['--input','-']
    proc=subprocess.run(cmd,input=json.dumps(data) if data is not None else None,text=True,capture_output=True,check=False,timeout=35)
    if proc.returncode: raise RuntimeError('GitHub API 요청 실패')
    return json.loads(proc.stdout) if proc.stdout.strip() else None

def registry():
    f=gh(f'repos/{REPO}/contents/servers.json?ref=main')
    val=json.loads(base64.b64decode(f['content']))
    if not isinstance(val,dict) or not isinstance(val.get('servers'),list): raise RuntimeError('기존 servers.json 구조를 확인하세요.')
    return f,val

def approve(s):
    f,val=registry(); existing=next((r for r in val['servers'] if isinstance(r,dict) and str(r.get('url','')).rstrip('/').lower()==s['url']),None)
    if existing:
        if existing.get('key')!=s['key']: raise Invalid('이미 등록된 서버입니다. 공개용 키 교체는 운영자가 확인해야 합니다.')
        return '이미 등록된 공개 서버입니다.'
    if len(val['servers'])>=200: raise Invalid('공개 서버 목록 한도(200개)에 도달했습니다.')
    val['servers'].append(s)
    contents=(json.dumps(val,ensure_ascii=False,indent=2)+'\n').encode()
    gh(f'repos/{REPO}/contents/servers.json','PUT',{'message':'공개 서버 자동 승인','content':base64.b64encode(contents).decode(),'sha':f['sha'],'branch':'main'})
    return '공개 서버 등록이 자동 승인되었습니다. 사이트 배포가 완료되면 목록에 표시됩니다.'

def notify(number,message,close=False):
    endpoint=f'repos/{REPO}/issues/{number}'
    comments=gh(endpoint+'/comments?per_page=100')
    if not any(c.get('user',{}).get('login')=='github-actions[bot]' and c.get('body')==message for c in comments):
        gh(endpoint+'/comments','POST',{'body':message})
    if close: gh(endpoint,'PATCH',{'state':'closed','state_reason':'completed'})

def main():
    if REPO != 'dane0627/-OC-Wiki-': raise RuntimeError('Unexpected repository')
    issues=[]
    for page in range(1,11):
        rows=gh(f'repos/{REPO}/issues?state=open&per_page=100&page={page}&sort=created&direction=asc')
        issues.extend(i for i in rows if 'pull_request' not in i and str(i.get('title','')).startswith(TITLE))
        if len(rows)<100: break
    for issue in issues[:50]:
        n=int(issue['number'])
        try:
            s=parse_issue(issue.get('body')); mode=public_probe(s); msg=approve(s)
            if mode=='legacy': msg+=' (기존 공개 목록 API 호환 모드)'
            notify(n,msg,True); print(f'#{n}: approved')
        except Invalid as e:
            notify(n,'자동 승인 보류: '+str(e)+' 요청 정보를 수정하거나 운영자에게 문의하세요.'); print(f'#{n}: pending validation')
        except (urllib.error.URLError,TimeoutError,json.JSONDecodeError,OSError):
            print(f'#{n}: remote unavailable; retry on next run')
        except RuntimeError:
            print(f'#{n}: repository update failed; retry on next run'); raise

def self_test():
    import unittest, io
    from unittest.mock import patch, MagicMock
    ref='abcdefghijklmnopqrst'
    example={'name':'공개 테스트','url':'https://'+ref+'.supabase.co','key':'sb_publishable_abcdefghijk1234'}
    def block(value): return '전체 공개 위키 서버 등록을 요청합니다.\n\n```json\n'+json.dumps(value)+'\n```'
    def jwt(role, project=ref):
        encode=lambda x:base64.urlsafe_b64encode(json.dumps(x).encode()).decode().rstrip('=')
        return encode({'alg':'HS256'})+'.'+encode({'role':role,'ref':project})+'.fakeSignature'
    def forbidden(): return urllib.error.HTTPError(example['url'],403,'Forbidden',{},io.BytesIO(b''))
    def response(value):
        r=MagicMock(); r.__enter__.return_value=r; r.read.return_value=json.dumps(value).encode(); return r
    row={'id':'12345678-1234-1234-1234-123456789abc','title':'Public','author':'Example','updated_at':'2026-12-07T00:00:00Z','allow_comments':False,'visibility':'public'}
    class Tests(unittest.TestCase):
        def test_parse(self): self.assertEqual(parse_issue(block(example)),example)
        def test_reject_private_key(self):
            for key in ['sb_secret_abcdefghijk1234',jwt('service_role'),jwt('authenticated'),jwt('anon','wrong')]:
                with self.subTest(key=key[:9]), self.assertRaises(Invalid): validate(dict(example,key=key))
        def test_anon(self): self.assertEqual(validate(dict(example,key=jwt('anon')))['key'],jwt('anon'))
        def test_reject_urls(self):
            for url in ['http://'+ref+'.supabase.co','https://127.0.0.1','https://'+ref+'.supabase.co.evil.test','https://'+ref+'.supabase.co/path',RETIRED]:
                with self.subTest(url=url), self.assertRaises(Invalid): validate(dict(example,url=url))
        def test_reject_extra_or_duplicate(self):
            with self.assertRaises(Invalid): parse_issue(block(dict(example,payload={'docs':[]})))
            with self.assertRaises(Invalid): parse_issue(block(example).replace('"name":','"name":"duplicate","name":'))
        def test_public(self):
            with patch.object(opener,'open',side_effect=[forbidden(),response([row])]) as m:
                public_probe(example)
                self.assertEqual(m.call_count,2)
                self.assertIn('select=id&limit=0',m.call_args_list[0].args[0].full_url)
                self.assertEqual(m.call_args_list[1].args[0].data,b'{"p_share":null}')
        def test_empty_directory(self):
            with patch.object(opener,'open',side_effect=[forbidden(),response([])]): public_probe(example)
        def test_raw_access_rejected(self):
            with patch.object(opener,'open',return_value=response([])),self.assertRaises(Invalid): public_probe(example)
        def test_private_partial_link_and_payload_rejected(self):
            for data in [[dict(row,visibility=x)] for x in ('private','partial','link')]+[[dict(row,payload={})],[row,row]]:
                with patch.object(opener,'open',side_effect=[forbidden(),response(data)]),self.assertRaises(Invalid): public_probe(example)
        def missing_directory(self):
            return urllib.error.HTTPError(example['url'],404,'Not Found',{},io.BytesIO(b'{"code":"PGRST202"}'))
        def test_legacy_public(self):
            legacy={k:v for k,v in row.items() if k!='visibility'}
            with patch.object(opener,'open',side_effect=[forbidden(),self.missing_directory(),response([legacy])]) as m:
                self.assertEqual(public_probe(example),'legacy')
                self.assertTrue(m.call_args.args[0].full_url.endswith('/rpc/oc_public85'))
                self.assertEqual(m.call_args.args[0].data,b'{"p_share":null}')
        def test_legacy_empty(self):
            with patch.object(opener,'open',side_effect=[forbidden(),self.missing_directory(),response([])]):
                self.assertEqual(public_probe(example),'legacy')
        def test_legacy_reject_unexpected_fields(self):
            legacy={k:v for k,v in row.items() if k!='visibility'}
            for data in [[dict(legacy,payload={})],[dict(legacy,visibility='private')],[dict(legacy,owner_id='secret')],[legacy,legacy],None]:
                with patch.object(opener,'open',side_effect=[forbidden(),self.missing_directory(),response(data)]),self.assertRaises(Invalid): public_probe(example)
        def test_legacy_missing_no_raw_fallback(self):
            with patch.object(opener,'open',side_effect=[forbidden(),self.missing_directory(),self.missing_directory()]) as m,self.assertRaises(Invalid): public_probe(example)
            self.assertEqual(m.call_count,3)
        def test_no_fallback_on_other_errors(self):
            for code in (401,403,404,500):
                err=urllib.error.HTTPError(example['url'],code,'Error',{},io.BytesIO(b''))
                with patch.object(opener,'open',side_effect=[forbidden(),err]) as m,self.assertRaises(Invalid): public_probe(example)
                self.assertEqual(m.call_count,2)
        def test_no_fallback_on_null(self):
            with patch.object(opener,'open',side_effect=[forbidden(),response(None)]) as m,self.assertRaises(Invalid): public_probe(example)
            self.assertEqual(m.call_count,2)
        def test_registry_preserved(self):
            old=dict(example,url='https://bbbbbbbbbbbbbbbbbbbb.supabase.co')
            with patch(__name__+'.registry',return_value=({'sha':'base'},{'servers':[old],'extra':'keep'})),patch(__name__+'.gh') as g:
                approve(example); data=g.call_args.args[2]
                self.assertEqual(data['sha'],'base'); self.assertEqual(data['branch'],'main')
                self.assertEqual(json.loads(base64.b64decode(data['content'])),{'servers':[old,example],'extra':'keep'})
        def test_duplicate_no_write(self):
            with patch(__name__+'.registry',return_value=({'sha':'base'},{'servers':[example]})),patch(__name__+'.gh') as g:
                approve(example); g.assert_not_called()
                with self.assertRaises(Invalid): approve(dict(example,key='sb_publishable_newkey12345'))
                g.assert_not_called()
        def test_close_after_success(self):
            issue={'number':1,'title':TITLE+' test','body':block(example)}
            with patch(__name__+'.gh',return_value=[issue]),patch(__name__+'.public_probe'),patch(__name__+'.approve',return_value='approved'),patch(__name__+'.notify') as n:
                main(); n.assert_called_once_with(1,'approved',True)
        def test_failure_keeps_issue_open(self):
            issue={'number':1,'title':TITLE+' test','body':block(example)}
            with patch(__name__+'.gh',return_value=[issue]),patch(__name__+'.public_probe',side_effect=Invalid('blocked')),patch(__name__+'.approve') as a,patch(__name__+'.notify') as n:
                main(); a.assert_not_called(); self.assertEqual(len(n.call_args.args),2)
    result=unittest.TextTestRunner(verbosity=2).run(unittest.defaultTestLoader.loadTestsFromTestCase(Tests))
    return 0 if result.wasSuccessful() else 1

if __name__=='__main__':
    if sys.argv[1:]==['--self-test']: sys.exit(self_test())
    if sys.argv[1:]: sys.exit('Unknown option')
    main()
