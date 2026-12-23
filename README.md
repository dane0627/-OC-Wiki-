# 자캐위키 · OC Wiki

[위키 홈](https://oc-wiki-a4c.pages.dev) · [시트 만들기](sheet-maker.html) · [관리 페이지 소스](admin.html)

## 파일 안내

| 작업 | 파일 |
| --- | --- |
| 대문과 위키 화면 | [index.html](index.html) |
| Cloudflare Pages 요청 처리 | [_worker.js](_worker.js), [경로 설정](_routes.json), [함수 모음](functions/) |
| 캐시와 앱 설치 | [sw.js](sw.js), [manifest.webmanifest](manifest.webmanifest) |
| 공개 위키 목록 | [servers.json](servers.json), [등록 워크플로](.github/workflows/public-wiki.yml) |
| 유지보수와 검사 | [tools/](tools/), [보안 헤더 갱신](refresh-security-headers.py) |

## 수정 후 확인

저장소 최상위 폴더에서 Python 3과 Node.js로 실행합니다.

```sh
python3 tools/verify-local.py
node --input-type=module --check < _worker.js
```

HTML을 수정했다면 `python3 refresh-security-headers.py`를 실행하고 [_headers](_headers) 변경 내용도 함께 확인하세요.

이용 가이드(guide/), 공식 예시(examples/), 시트 메이커, 템플릿, assets/, ads.txt, sitemap-guide.xml 파일을 수정했다면 그다음 `python3 tools/build-worker-pages.py`도 실행하세요. 지금 Cloudflare Pages 빌드가 이 파일들을 배포하지 않아 [_worker.js](_worker.js)가 사본을 대신 보여 줍니다.

## 기능별 기록

이전 버전의 배포 안내는 당시 파일 구성을 기준으로 작성되었습니다.

- [메뉴와 프로필](docs/README.txt) · [시트 작성](docs/SHEET-GUIDE-README.txt) · [Google 가입](docs/GOOGLE-ONBOARDING-README.txt)
- [협업과 검색](docs/COLLAB-SEARCH-ACCOUNT-README.txt) · [커뮤니티](docs/COMMUNITY-GROUPS-README.txt) · [활동 통계](docs/ACTIVITY-ANALYTICS-README.txt)
- [보안 설정](docs/SECURITY-README.txt) · [추가 보안 점검](docs/SECURITY-PHASE2.txt)
