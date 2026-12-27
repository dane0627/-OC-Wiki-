# 자캐위키 안드로이드 앱

공식 사이트를 앱 화면으로 여는 앱(TWA)이다. 글과 기능은 사이트를 고치면 앱에도 바로 반영된다.

- 앱 이름표(package): `app.ocwiki.android`. 스토어에 올린 뒤에는 바꿀 수 없다.
- 만들기: `android/` 를 고쳐 main 에 올리면 GitHub Actions 가 만들고 안드로이드 16 에서 켜 본다. 결과는 `android-build` 가지의 `out/` 에 있다(서명 안 됨).
- 새 버전: `app/build.gradle` 의 `versionCode` 를 1 키우고 `versionName` 을 바꾼다.
- 서명 키는 이 저장소에 절대 넣지 않는다. 운영자가 따로 보관한다.
- 주소창이 보이면 `/.well-known/assetlinks.json` 에 Play Console 의 앱 서명 키 지문(SHA-256)이 들어 있는지 본다. 고친 뒤 `python3 tools/build-worker-pages.py` 를 돌린다.
- 해마다 8월 말까지 `targetSdk` 를 구글이 정한 숫자로 올려야 새 버전을 올릴 수 있다.
