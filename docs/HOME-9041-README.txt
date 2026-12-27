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

9.0.47
광고: supabase/migrations/20261227060000_ocwiki_ads_slots_9047.sql. 자리(ad_slots)마다 켜기, 개수, 돌아가며 보이기를 정한다. 운영자 콘솔 "광고 요청" 탭에서 바꾸고, 여러 광고를 여러 자리에 한 번에 올린다(oc_ads9047_admin). 화면은 /api/strip 하나만 읽는다.
글꼴: 모두 SIL OFL(구글 폰트 ofl 목록, Pretendard, Galmuri). 새 글꼴을 넣을 때도 ofl 목록에 있는지 먼저 확인한다.
배경 그림: 저작권이 끝난 명화(고흐, 뭉크, 호쿠사이)만 쓴다. AI 이미지는 넣지 않는다.
이미지로 저장: 같은 화면을 ?shot=1로 숨은 창에 열어 방문자 모습 그대로 SVG에 담아 그린다(ocSnap).
