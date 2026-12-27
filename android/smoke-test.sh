#!/usr/bin/env bash
# 앱이 켜지는지, 오류로 꺼지지 않는지 확인하고 화면을 찍는다.
set -u
P=app.ocwiki.android
mkdir -p out
adb install -r debug.apk
adb shell cmd uimode night yes
for a in $P com.android.chrome; do adb shell cmd locale set-app-locales $a --user 0 --locales ko-KR; done
# 시험용 앱은 스토어 서명이 없어 주소 증명을 통과할 수 없으므로, 에뮬레이터의 크롬에서만 증명을 건너뛴다.
adb shell "echo '_ --disable-fre --no-default-browser-check --no-first-run --disable-digital-asset-link-verification-for-url=\"https://oc-wiki-a4c.pages.dev\"' > /data/local/tmp/chrome-command-line"
adb shell am set-debug-app --persistent com.android.chrome
adb shell dumpsys package com.android.chrome | grep -m1 versionName | tee out/chrome.txt
adb logcat -c
shot() { adb exec-out screencap -p > "out/$1.png"; }
adb shell am start -W -n $P/.MainActivity | tee out/start.txt
shot 1-start
sleep 25; shot 2-home
adb shell dumpsys activity activities | grep -E 'topResumedActivity|mResumedActivity|Hist ' | head -20 > out/activities.txt
adb shell input keyevent KEYCODE_BACK; sleep 3; adb shell input keyevent KEYCODE_BACK; sleep 3; shot 3-back
adb shell am force-stop $P; adb shell am force-stop com.android.chrome
adb shell am start -W -a android.intent.action.VIEW -d 'https://oc-wiki-a4c.pages.dev/home/' -n $P/.MainActivity; sleep 20; shot 4-homepage
adb shell am force-stop $P; adb shell am force-stop com.android.chrome
adb shell am start -W -a android.intent.action.VIEW -d 'https://oc-wiki-a4c.pages.dev/?platform=android#board8834' -n $P/.MainActivity; sleep 16; shot 4-board
# 인터넷이 끊겼을 때
adb shell am force-stop $P; adb shell am force-stop com.android.chrome
adb shell svc wifi disable; adb shell svc data disable; sleep 4
adb shell am start -W -n $P/.MainActivity; sleep 14; shot 5-offline
adb shell svc wifi enable; adb shell svc data enable
# 브라우저가 하나도 없을 때
adb shell am force-stop $P; adb shell pm disable-user --user 0 com.android.chrome
adb shell am start -W -n $P/.MainActivity; sleep 12; shot 6-no-browser
adb shell pm enable com.android.chrome
adb logcat -d -s AndroidRuntime:E OCWikiLauncher:V TWA:V > out/logcat.txt
cat out/logcat.txt
if grep -q "Process: $P" out/logcat.txt; then exit 1; fi
