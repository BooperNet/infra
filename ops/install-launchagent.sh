#!/bin/sh
# Install (or reinstall) the LaunchAgent that starts the Podman machine at
# login. The containers come back on their own: inside the VM,
# podman-restart.service starts every container with a restart policy
# (up.sh enables it). The agent reads nothing from this repo, so it doesn't
# depend on where the workspace lives.
#   install-launchagent.sh            install and run it now
#   install-launchagent.sh --remove   unload and delete it
set -eu

LABEL=dev.boopernet.stack
PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"
LOG_DIR="$HOME/Library/Logs/BooperNet"
PODMAN=$(PATH="/opt/homebrew/bin:/usr/local/bin:$PATH" command -v podman) ||
  { echo "podman not found" >&2; exit 1; }
DOMAIN="gui/$(id -u)"

launchctl bootout "$DOMAIN/$LABEL" 2>/dev/null || true

if [ "${1:-}" = --remove ]; then
  rm -f "$PLIST"
  echo "removed $LABEL"
  exit 0
fi

mkdir -p "$LOG_DIR" "$(dirname "$PLIST")"
cat >"$PLIST" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key>
  <string>$LABEL</string>
  <key>ProgramArguments</key>
  <array>
    <string>$PODMAN</string>
    <string>machine</string>
    <string>start</string>
    <string>--quiet</string>
    <string>--no-info</string>
  </array>
  <key>RunAtLoad</key>
  <true/>
  <!-- The VM process is forked by this job and must outlive it. -->
  <key>AbandonProcessGroup</key>
  <true/>
  <key>ProcessType</key>
  <string>Background</string>
  <key>StandardOutPath</key>
  <string>$LOG_DIR/machine-start.log</string>
  <key>StandardErrorPath</key>
  <string>$LOG_DIR/machine-start.log</string>
</dict>
</plist>
EOF
plutil -lint "$PLIST" >/dev/null
launchctl bootstrap "$DOMAIN" "$PLIST"
echo "installed $LABEL; log: $LOG_DIR/machine-start.log"
