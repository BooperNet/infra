#!/bin/sh
# Install (or reinstall) the LaunchAgent that deploys approved releases. Every
# 5 minutes it runs `deploy auto`, which asks GitHub for the commit on
# BooperNet/deploy's main and only deploys when that changed, or when a release
# is waiting for a workbench run to end. Merging a release PR approves it, and
# it goes live within about 5 minutes. It also runs when the workbench control
# plane asks for a release PR (a file in $REQUESTS), so the answer comes quickly.
#   install-deploy-agent.sh            install and run it now
#   install-deploy-agent.sh --remove   unload and delete it
# `deploy pause` and `deploy resume` stop and start it without uninstalling.
set -eu

LABEL=dev.boopernet.deploy
PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"
LOG_DIR="$HOME/Library/Logs/BooperNet"
DEPLOY="$HOME/.local/share/boopernet-deploy/bin/deploy"
INTERVAL=300
REQUESTS="$HOME/.local/share/boopernet-workbench/ops/requests"
DOMAIN="gui/$(id -u)"

launchctl bootout "$DOMAIN/$LABEL" 2>/dev/null || true

if [ "${1:-}" = --remove ]; then
  rm -f "$PLIST"
  echo "removed $LABEL"
  exit 0
fi

[ -x "$DEPLOY" ] || { echo "the deployer isn't installed at $DEPLOY" >&2; exit 1; }
# launchd's PATH is minimal: the deployer needs Homebrew's python3, podman and git.
path="/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin"
PATH="$path" command -v podman >/dev/null || { echo "podman not found" >&2; exit 1; }

mkdir -p "$LOG_DIR" "$(dirname "$PLIST")"
mkdir -p "$REQUESTS"
chmod 700 "$REQUESTS"
cat >"$PLIST" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key>
  <string>$LABEL</string>
  <key>ProgramArguments</key>
  <array>
    <string>$DEPLOY</string>
    <string>auto</string>
  </array>
  <key>EnvironmentVariables</key>
  <dict>
    <key>PATH</key>
    <string>$path</string>
  </dict>
  <key>StartInterval</key>
  <integer>$INTERVAL</integer>
  <key>WatchPaths</key>
  <array>
    <string>$REQUESTS</string>
  </array>
  <key>RunAtLoad</key>
  <true/>
  <key>ProcessType</key>
  <string>Background</string>
  <key>StandardOutPath</key>
  <string>$LOG_DIR/deploy.log</string>
  <key>StandardErrorPath</key>
  <string>$LOG_DIR/deploy.log</string>
</dict>
</plist>
PLIST
plutil -lint "$PLIST" >/dev/null
launchctl bootstrap "$DOMAIN" "$PLIST"
echo "installed $LABEL; checks every $((INTERVAL / 60)) minutes; log: $LOG_DIR/deploy.log"
