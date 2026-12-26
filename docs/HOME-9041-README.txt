OC WIKI 9.0.41 - 내 홈페이지

주소: /home/ (내 홈), /home/아이디 (다른 사람의 홈)
화면: home.html  그림: home-assets/  서버: supabase/migrations/20261226130000_ocwiki_home_9041.sql

배포 순서
1. 위 SQL을 공용 서버(ylqcghzzdyndqkuayguz)에 먼저 적용한다. 새 스키마 oc_home9041, 함수 public.oc_home9041, 공개 그림 보관함 oc-home9041만 만들고 기존 표는 바꾸지 않는다.
2. main에 올린다. /home/ 과 /home-assets/ 는 _worker.js가 사본으로 보여 준다.
3. home.html을 고치면 python3 refresh-security-headers.py 다음에 python3 tools/build-worker-pages.py 를 실행한다.

한도: 홈마다 글 자료 2MB, 그림 300장·30MB(한 장 5MB). 음악과 영상은 기존 oc-sound9026 보관함(한 개 15MB)을 같이 쓴다.
공개: 기본은 비공개. 주인이 "공개와 주소"에서 켠다. 나만 보는 링크(prv/)와 메모(priv/)는 서버가 방문자에게 보내지 않는다.
신고: oc_home9041.reports에 쌓인다. 가리려면 oc_home9041.homes.hidden을 true로 바꾼다(관리 화면은 아직 없음).
메뉴: 자캐커뮤, 타임라인, 페어 문답은 실험 기능으로 게시판 탭에만 둔다.
