OC WIKI 8.8.65 — Google 가입 및 다국어 첫 방문 업데이트

배포 파일: index.html, sheet-maker.html, sw.js, _headers 를 반드시 함께 덮어쓰기.
refresh-security-headers.py는 향후 보안 헤더 갱신용. 기존 functions, _routes.json, servers.json, 아이콘 및 manifest 유지.
8.8.64 기준 패치입니다. 전체 ZIP은 앞선 업데이트 통합본입니다.

Google OAuth 활성화 (운영자 1회 설정 필요)
1. https://console.cloud.google.com/ 에서 프로젝트 선택 또는 생성.
2. Google Auth Platform에서 Branding / Audience / Clients 설정. 외부 이용자 대상이면 External 및 실제 공개 사용을 위한 게시 상태 확인. 기본 인증 범위(openid, email, profile)만 사용.
3. Clients → OAuth Client ID → Web application.
   Authorized JavaScript origins: https://oc-wiki-a4c.pages.dev
   Authorized redirect URIs: https://ylqcghzzdyndqkuayguz.supabase.co/auth/v1/callback
4. Supabase Authentication → Sign In / Providers → Google 활성화, Google Client ID와 Client Secret을 해당 관리자 화면에만 입력하고 저장.
   https://supabase.com/dashboard/project/ylqcghzzdyndqkuayguz/auth/providers
5. Authentication → URL Configuration: Site URL을 https://oc-wiki-a4c.pages.dev/ 로 확인하고 기존 허용 URL을 삭제하지 말고 https://oc-wiki-a4c.pages.dev/?oc_google=1 을 추가.
   https://supabase.com/dashboard/project/ylqcghzzdyndqkuayguz/auth/url-configuration
6. 실제 배포 후 한국어, 일본어, 영어 각각 일반 Chrome 탭에서 Google로 계속하기 → 계정 선택 → 자캐위키 복귀 → 새로 만든 문서 저장 → 로그아웃 → 동일 Google 계정 재로그인 확인.

Google 비밀번호 및 Client Secret을 사이트 코드, GitHub, 채팅에 입력하지 마세요. Google 공급자 활성화가 확인되지 않으면 기존 이메일 로그인은 유지됩니다. OAuth PKCE 검증 정보는 같은 탭에 10분간 임시 보관되며 인증 완료 또는 오류 처리 시 삭제됩니다.
기존 개인 서버 연결을 자동 변경하지 않습니다. 기존 로컬 계정 연동은 동의 후 진행하며 다른 Google 계정과 충돌하면 중단합니다. 게스트 문서 복사는 선택 사항이며 원본은 그대로 유지됩니다. 기기 전용 첨부 자료는 별도 백업이 필요합니다. 새 Google 계정은 서버 프로필 및 로컬 계정 연결을 자동 생성하며 기존 계정에 사용한 비밀번호와는 별개입니다.
Google 공급자의 실제 활성화 여부, 실제 Google 로그인 성공 여부는 확인하지 못했습니다. JavaScript 문법 및 모의 인증 응답 테스트만 수행했습니다. 실제 구글 로그인과 모든 UI의 완전한 번역은 배포 후 별도 검증이 필요합니다. 고정 번역은 계정 혜택·첫 방문 화면·일부 최신 메뉴·시트 편집 UI 중심이며 사용자 문서와 시트 디자인 내부 글자는 원본 그대로 유지됩니다.
추가 SQL, 도메인 구입, 유료 번역/AI API는 필요하지 않습니다.
