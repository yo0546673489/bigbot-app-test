#!/bin/bash
# Runs on the GitHub macOS runner: a real iPhone simulator + the BigBot simulator build.
# Phase 1 logs in with the phone in English (the password is Latin; a Hebrew keyboard mistypes it).
# Phase 2 switches the phone to Hebrew (like a real Israeli iPhone), reboots, and sweeps every screen.
set -x
LOC="${SIM_LOCALE:-he}"
if [ "$APP_URL_FILE" = "built" ]; then cp sim-app.tar.gz app.tar.gz   # built by the build job
else APP_URL=$(cat "${APP_URL_FILE:-ios/app-url.txt}"); curl -sL "$APP_URL" -o app.tar.gz; fi
mkdir app && tar -xzf app.tar.gz -C app
APP=$(find app -maxdepth 3 -name "*.app" | head -1)
DEV=$(xcrun simctl list devices available -j | python3 -c "
import json,sys
d=json.load(sys.stdin)['devices']
c=[(r,x) for r,v in d.items() if 'iOS' in r for x in v]
for want in ('iPhone 16 Plus','iPhone 15 Plus','iPhone 16 Pro Max','iPhone 15 Pro Max'):
    m=[t for t in c if t[1]['name']==want]
    if m: m.sort(key=lambda t:t[0]); print(m[-1][1]['udid']); break
else:
    c=[t for t in c if t[1]['name'].startswith('iPhone')]; c.sort(key=lambda t:t[0]); print(c[-1][1]['udid'])
")
xcrun simctl boot "$DEV"; xcrun simctl bootstatus "$DEV" -b
xcrun simctl install "$DEV" "$APP"
curl -Ls "https://get.maestro.mobile.dev" | bash
export PATH="$PATH:$HOME/.maestro/bin"
export MAESTRO_DRIVER_STARTUP_TIMEOUT=300000
mkdir -p shots video
mrun() { # retry once when the XCTest driver is slow to start
  for try in 1 2; do
    maestro --device "$DEV" test "$@" -e DEMO_PASSWORD="$DEMO_PASSWORD" -e DEMO_CODE="$DEMO_CODE" 2>&1 | tee maestro-out.txt
    MRC=${PIPESTATUS[0]}
    grep -q -E "driver not ready|became unreachable" maestro-out.txt || break
    sleep 15
  done
}
# the login code on the simulator clipboard: the app's "הדבק קוד מוואטסאפ" button pastes it
printf '%s' "$DEMO_CODE" | xcrun simctl pbcopy "$DEV"
if [ "${DO_LOGIN:-1}" = "1" ]; then
  xcrun simctl list runtimes | cat
  xcrun simctl io "$DEV" recordVideo --codec=h264 --force shots/login.mp4 > /tmp/reclogin.log 2>&1 & LREC=$!
  sleep 3; mrun flows/00_login.yaml
  [ "$MRC" = 0 ] || mrun flows/00_login.yaml   # one more try from a clean start
  kill -INT "$LREC"; wait "$LREC" 2>/dev/null
  # not logged in: every later screenshot would only show the welcome screen, and some sweeps would still "pass"
  if [ "$MRC" != 0 ]; then echo "LOGIN FAILED"; exit 1; fi
fi
if [ "$LOC" = "he" ]; then
  xcrun simctl spawn "$DEV" defaults write "Apple Global Domain" AppleLanguages -array he-IL en-US
  xcrun simctl spawn "$DEV" defaults write "Apple Global Domain" AppleLocale -string he_IL
  xcrun simctl shutdown "$DEV"; xcrun simctl boot "$DEV"; xcrun simctl bootstatus "$DEV" -b
  sleep 45
fi
# RECORD=1: a video of the whole sweep (shows flashes that a still screenshot misses)
if [ "${RECORD:-0}" = "1" ]; then xcrun simctl io "$DEV" recordVideo --codec=h264 --force shots/motion.mp4 > /tmp/rec.log 2>&1 & RECPID=$!; sleep 3; fi
# NETCUT=1: cut the way to our server (Cloudflare only, the runner itself stays online) twice while the app is open:
# round 1 drops packets silently (dead Wi-Fi), round 2 refuses at once. The server's ws_connect times are the result.
if [ "${NETCUT:-0}" = "1" ]; then bash ios/netcut.sh > shots/netcut.txt 2>&1 & CUTPID=$!; fi
mrun flows/ --config "${FLOW_CONFIG:-flows/config.yaml}" --format junit --output shots/report.xml
if [ -n "$RECPID" ]; then kill -INT "$RECPID"; wait "$RECPID" 2>/dev/null; ls -la shots/motion.mp4; fi
if [ -n "$CUTPID" ]; then sudo pfctl -d; kill "$CUTPID" 2>/dev/null; cat shots/netcut.txt; fi
# red when the test failed; the next steps still collect and keep the screenshots (if: always)
exit "$MRC"
