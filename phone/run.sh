#!/bin/bash
# Runs on the cloud machine only. $1 = graphics mode.
exec emulator -avd p1 -port 5554 -no-window -gpu "$1" -feature -Vulkan -no-audio -no-boot-anim -camera-back none -camera-front none -no-metrics -no-snapshot -timezone Asia/Jerusalem
