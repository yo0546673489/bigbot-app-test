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
if [ ! -d "$ANDROID_AVD_HOME/p1.avd" ]; then
echo no | $S/avdmanager create avd -n p1 -k "$IMG" -d pixel_6 >/dev/null || fail
C="$ANDROID_AVD_HOME/p1.avd/config.ini"
sed -i '/^hw.ramSize/d;/^hw.cpu.ncore/d;/^disk.dataPartition.size/d;/^PlayStore.enabled/d' "$C"
printf 'hw.ramSize=6144\nhw.cpu.ncore=4\ndisk.dataPartition.size=24G\nPlayStore.enabled=true\n' >> "$C"
fi
export PATH="$ANDROID_HOME/platform-tools:$ANDROID_HOME/emulator:$PATH"
A="adb -s emulator-5554 shell"
LIMIT=$(( $(date +%s) + 315*60 )) # leaves time to keep the disk before the machine is taken away
wait_up() {
  for i in $(seq 1 400); do
    [ "$($A getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = 1 ] && return 0
    pgrep -f qemu-system >/dev/null || return 1
    sleep 1
  done
  return 1
}
# Keeps the phone alive: a crash starts it again from the same disk, so accounts and apps stay.
n=0
while [ ! -f /tmp/phone-stop ] && [ $n -lt 25 ]; do
  n=$((n+1))
  echo booting > /tmp/phone-state
  GPU=$(cat /tmp/phone-gpu 2>/dev/null || echo swiftshader_indirect)
  echo "== start $n gpu=$GPU $(date +%T)" >> /tmp/emulator.log
  rm -f "$ANDROID_AVD_HOME"/p1.avd/*.lock
  nohup bash phone/run.sh "$GPU" >> /tmp/emulator.log 2>&1 &
  sleep 3
  if wait_up; then
    $A wm size 720x1600
    $A wm density 280
    $A settings put system screen_off_timeout 2147483647
    $A svc power stayon true
    for k in window_animation_scale transition_animation_scale animator_duration_scale; do $A settings put global $k 0; done
    $A settings put secure immersive_mode_confirmations confirmed
    $A input keyevent 82
    echo ready > /tmp/phone-state
  fi
  while pgrep -f qemu-system >/dev/null && [ ! -f /tmp/phone-stop ]; do
    [ "$(date +%s)" -gt $LIMIT ] && touch /tmp/phone-stop
    sleep 2
  done
  echo "== ended $(date +%T) $(df -h / | tail -1) $(free -m | sed -n 2p)" >> /tmp/emulator.log
  sleep 2
done
if [ -f /tmp/phone-stop ]; then
  echo closing > /tmp/phone-state
  $A sync
  $A reboot -p
  for i in $(seq 1 60); do pgrep -f qemu-system >/dev/null || break; sleep 1; done
  pkill -f qemu-system
  sleep 3
  exit 0
fi
echo failed > /tmp/phone-state
