#!/bin/bash
NETS="{ 104.16.0.0/12, 172.64.0.0/13, 188.114.96.0/20, 162.158.0.0/15, 141.101.64.0/18, 190.93.240.0/20, 2606:4700::/32, 2a06:98c0::/29 }"
now() { echo "$(date -u +%H:%M:%S) $*"; }
probe() { curl -s -m 5 -o /dev/null -w "%{http_code}" https://api.bigbotdrivers.com/ ; echo; }
for i in $(seq 1 240); do xcrun simctl spawn booted launchctl list 2>/dev/null | grep -q bigbotdrivers && break; sleep 1; done
now "app is running"; sleep 75
for how in "block drop" "block return"; do
  echo "$how out quick to $NETS" > /tmp/cut.conf
  now "CUT ($how)"; sudo pfctl -E -f /tmp/cut.conf 2>&1 | tail -2; echo "probe while cut: $(probe)"
  sleep 60
  sudo pfctl -s rules -v 2>/dev/null | head -20
  sudo pfctl -F rules 2>&1 | tail -1; now "RESTORED"; echo "probe after: $(probe)"
  sleep 75
done
now "done"
