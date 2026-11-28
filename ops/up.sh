#!/bin/sh
# Start the Podman machine and every stack in stacks.conf. Idempotent:
# running stacks with unchanged config and images are left alone.
# Use it after adding a stack or resetting the machine. At login the
# LaunchAgent only starts the VM, and the VM restarts the containers.
set -eu
. "$(dirname "$0")/common.sh"

ensure_machine
ensure_restart_service
ensure_network
if up_all; then
  log "all stacks up"
else
  die "one or more stacks failed to start"
fi
