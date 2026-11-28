#!/bin/sh
# Run at login by the dev.boopernet.stack LaunchAgent. install-launchagent.sh
# copies this file out of the workspace, because macOS privacy protection
# blocks launchd jobs from reading ~/Documents. So it must not read the
# workspace: it starts the Podman machine and the containers that already
# exist for the given compose projects. If containers are missing (e.g. after
# a machine reset), run infra/ops/up.sh from a terminal.
#
# Usage: login.sh <compose-project>...
set -u
PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"

log() { printf '%s %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$*"; }

if ! podman info >/dev/null 2>&1; then
  log "starting podman machine"
  podman machine start --quiet --no-info || log "podman machine start returned non-zero"
fi
i=0
until podman info >/dev/null 2>&1; do
  i=$((i + 1))
  [ "$i" -ge 60 ] && { log "ERROR: podman not ready after 120s"; exit 1; }
  sleep 2
done

failed=0
for project in "$@"; do
  ids=$(podman ps -aq --filter "label=com.docker.compose.project=$project")
  if [ -z "$ids" ]; then
    log "WARN: no containers for $project; run infra/ops/up.sh"
    failed=1
    continue
  fi
  # shellcheck disable=SC2086
  podman start $ids >/dev/null && log "started $project" ||
    { log "WARN: start failed: $project"; failed=1; }
done
exit "$failed"
