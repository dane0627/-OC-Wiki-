9.0.45 보안 장치

1. 요청 폭주 차단: 데이터 서버에 들어오는 요청마다 oc_shield9045.guard() 가 먼저 돈다.
   끄기: alter role authenticator reset pgrst.db_pre_request; notify pgrst,'reload config';
   켜기: alter role authenticator set pgrst.db_pre_request='oc_shield9045.guard'; notify pgrst,'reload config';
   스스로 오류가 나면 요청을 그대로 통과시키므로 서비스가 멈추지 않는다.
2. 기록: 관리자 화면(/admin) → 보안 기록. 90일 뒤 저절로 지워진다. 차단도 여기서 푼다.
3. 추적: select oc_shield9045.trace('접속 주소'); 통신사와 신고 받는 곳을 찾는다.
4. 사이트 서버(_worker.js)는 취약점을 찾는 주소를 404로 답하고 기록한다.
5. 다른 주소로 베낀 사이트에서 열리면 빨간 띠를 띄우고 그 주소를 기록한다.
6. .well-known/ 의 파일은 tools/build-worker-pages.py 가 _worker.js 에 넣는다.
