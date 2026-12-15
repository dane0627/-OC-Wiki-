OC WIKI 8.8.60 — 보안 개선 2026-12-15

배포용: index.html, admin.html, sheet-maker.html, sw.js, _headers
기존 사이트의 다른 파일(아이콘, manifest, servers.json 등)을 삭제하지 마세요.
.gitignore는 GitHub 저장소의 루트에 넣되 기존 규칙이 있다면 병합하세요.

중요: _headers의 CSP는 HTML 스크립트의 SHA-256 해시를 사용합니다.
이후 index.html, admin.html, sheet-maker.html의 스크립트를 수정하면 반드시
python3 refresh-security-headers.py
를 실행하여 _headers를 새로 만들고 HTML과 함께 배포하세요.
그렇지 않으면 수정한 스크립트가 브라우저에서 차단될 수 있습니다.
Cloudflare Pages의 정적 배포를 대상으로 작성한 헤더이며 GitHub Pages에서는 동일하게 적용되지 않습니다.

공용 서버 인증 토큰을 계정별 sessionStorage로 이전합니다. 문서 데이터는 삭제하지 않습니다.
브라우저 탭을 완전히 닫거나 다른 탭에서 접속하면 공용 서버 로그인이 다시 필요할 수 있습니다.
탭 저장소도 실행 중 XSS에 노출될 수 있어 HttpOnly 서버 세션을 완전히 대체하지는 않습니다.

DB 결제 요청 상태 변경 감사 로그 트리거는 연결된 Supabase에 직접 설치 및 롤백 테스트 완료했습니다.
다른 데이터베이스에는 별도로 적용해야 합니다.

검사: JS 문법, 제한된 로컬 브라우저 렌더링, 해시 CSP의 비인가 스크립트 차단,
시트 메이커 정상 PNG와 형식 위장 SVG 업로드, DB 소유권 및 관리자 권한 검증.
실제 Cloudflare 배포·외부 API·실제 로그인·PNG 내보내기 및 광고 연동은 미검증.
Git 전체 과거 이력, 전체 API와 엣지 함수, CORS, 로그 노출, 운영자 MFA는 추가 검증 필요.
