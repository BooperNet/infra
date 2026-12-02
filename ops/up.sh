#!/bin/sh
# Start the Podman machine, released apps (their recorded images) and every
# stack in stacks.conf. Idempotent:
# running stacks with unchanged config and images are left alone.
# Use it after adding a stack or resetting the machine. At login the
# LaunchAgent only starts the VM, and the VM restarts the containers.
set -eu
# shellcheck source=common.sh
. "$(dirname "$0")/common.sh"

ensure_machine
ensure_restart_service
ensure_network
# up_all resets $failed, so use another name.
releases_ok=1
up_releases || releases_ok=0
if up_all && [ "$releases_ok" = 1 ]; then
  log "all stacks up"
else
  die "one or more stacks failed to start"
fi
