#!/bin/sh
# Install (or reinstall) the LaunchAgent that starts the stacks at login.
# Rerun it after changing stacks.conf or login.sh: it copies login.sh to
# ~/Library/Application Support/BooperNet, because launchd jobs can't read
# ~/Documents, and bakes in the compose project names.
#   install-launchagent.sh            install and run it now
#   install-launchagent.sh --remove   unload and delete it
set -eu

LABEL=dev.boopernet.stack
PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"
LOG_DIR="$HOME/Library/Logs/BooperNet"
OPS_DIR=$(cd "$(dirname "$0")" && pwd)
APP_DIR="$HOME/Library/Application Support/BooperNet"
LOGIN="$APP_DIR/login.sh"
DOMAIN="gui/$(id -u)"

launchctl bootout "$DOMAIN/$LABEL" 2>/dev/null || true

if [ "${1:-}" = --remove ]; then
  rm -f "$PLIST" "$LOGIN"
  echo "removed $LABEL"
  exit 0
fi

mkdir -p "$LOG_DIR" "$APP_DIR" "$(dirname "$PLIST")"
install -m 0755 "$OPS_DIR/login.sh" "$LOGIN"

# podman-compose names a project after its directory.
args=""
for s in $(grep -vE '^[[:space:]]*(#|$)' "$OPS_DIR/stacks.conf"); do
  args="$args    <string>$(basename "$s")</string>
"
done

cat >"$PLIST" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key>
  <string>$LABEL</string>
  <key>ProgramArguments</key>
  <array>
    <string>/bin/sh</string>
    <string>$LOGIN</string>
$(printf "%b" "$args")
  </array>
  <key>RunAtLoad</key>
  <true/>
  <!-- The Podman VM is forked by this job and must outlive it. -->
  <key>AbandonProcessGroup</key>
  <true/>
  <key>ProcessType</key>
  <string>Background</string>
  <key>StandardOutPath</key>
  <string>$LOG_DIR/stack-up.log</string>
  <key>StandardErrorPath</key>
  <string>$LOG_DIR/stack-up.log</string>
</dict>
</plist>
EOF
plutil -lint "$PLIST" >/dev/null
launchctl bootstrap "$DOMAIN" "$PLIST"
echo "installed $LABEL; log: $LOG_DIR/stack-up.log"
