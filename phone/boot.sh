#!/bin/bash
# Runs on the cloud machine only.
set +e
export ANDROID_AVD_HOME=/home/runner/.android/avd
S=$ANDROID_HOME/cmdline-tools/latest/bin
IMG="system-images;android-34;google_apis_playstore;x86_64"
fail() { echo failed > /tmp/phone-state; exit 1; }
echo downloading > /tmp/phone-state
yes | $S/sdkmanager --licenses >/dev/null
$S/sdkmanager --install platform-tools emulator "$IMG" >/dev/null || fail
mkdir -p "$ANDROID_AVD_HOME"
echo no | $S/avdmanager create avd -n p1 -k "$IMG" -d pixel_6 >/dev/null || fail
C="$ANDROID_AVD_HOME/p1.avd/config.ini"
sed -i '/^hw.ramSize/d;/^hw.cpu.ncore/d;/^disk.dataPartition.size/d;/^PlayStore.enabled/d' "$C"
printf 'hw.ramSize=6144\nhw.cpu.ncore=4\ndisk.dataPartition.size=8G\nPlayStore.enabled=true\n' >> "$C"
export PATH="$ANDROID_HOME/platform-tools:$ANDROID_HOME/emulator:$PATH"
echo booting > /tmp/phone-state
nohup emulator -avd p1 -port 5554 -no-window -gpu swiftshader_indirect -no-audio -no-boot-anim -camera-back none -camera-front none -no-metrics -no-snapshot -timezone Asia/Jerusalem > /tmp/emulator.log 2>&1 &
up=
for i in $(seq 1 400); do
  [ "$(adb -s emulator-5554 shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = 1 ] && up=1 && break
  sleep 1
done
[ -n "$up" ] || fail
A="adb -s emulator-5554 shell"
$A wm size 720x1600
$A wm density 280
$A settings put system screen_off_timeout 2147483647
$A svc power stayon true
for k in window_animation_scale transition_animation_scale animator_duration_scale; do $A settings put global $k 0; done
$A settings put secure immersive_mode_confirmations confirmed
$A input keyevent 82
echo ready > /tmp/phone-state
