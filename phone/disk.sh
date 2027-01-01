#!/bin/bash
# The phone only obeys the adb key it first met, so that key is kept with the disk.
# restore: brings back the last kept disk, if there is one. pack: encrypts the disk, only when the save flag is on.
set -o pipefail
HOME_DIR=/home/runner/.android
mkdir -p "$HOME_DIR/avd"
if [ "$1" = restore ]; then
  RUN=$(gh api "repos/$GITHUB_REPOSITORY/actions/artifacts?name=phone-disk&per_page=20" --jq '[.artifacts[] | select(.expired == false)] | sort_by(.created_at) | last | .workflow_run.id // empty')
  [ -n "$RUN" ] || { echo "new phone"; exit 0; }
  echo restoring > /tmp/phone-state
  gh run download "$RUN" --repo "$GITHUB_REPOSITORY" -n phone-disk -D /tmp/in || exit 1
  # a file that was not made with our key does not open, and then the phone must not start from it
  gpg --batch --quiet --pinentry-mode loopback --passphrase-fd 3 -d /tmp/in/disk.gpg 3<<<"$DISK_KEY" > /tmp/disk.tar.zst || exit 1
  zstd -dcq /tmp/disk.tar.zst | tar -C "$HOME_DIR" -xf - || exit 1
  rm -rf /tmp/in /tmp/disk.tar.zst
  touch /tmp/phone-restored /tmp/phone-save
  echo "phone is back"
else
  [ -f /tmp/phone-save ] || { echo "not kept"; exit 0; }
  rm -f "$HOME_DIR"/avd/p1.avd/*.lock
  tar -C "$HOME_DIR" --sparse -cf - avd/p1.avd avd/p1.ini adbkey adbkey.pub | zstd -T0 -3 -q |
    gpg --batch --quiet --pinentry-mode loopback --passphrase-fd 3 --symmetric --cipher-algo AES256 --compress-algo none -o /tmp/disk.gpg 3<<<"$DISK_KEY" || exit 1
  ls -la /tmp/disk.gpg | awk '{print "kept", $5}'
  echo "saved=true" >> "$GITHUB_OUTPUT"
fi
