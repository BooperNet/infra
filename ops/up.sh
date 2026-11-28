#!/bin/sh
# Start the Podman machine and every stack in stacks.conf. Idempotent:
# running stacks with unchanged config and images are left alone.
# Also use it after adding a stack or resetting the machine. At login,
# login.sh starts the existing containers instead (see README.md).
set -eu
. "$(dirname "$0")/common.sh"

ensure_machine
ensure_network
if up_all; then
  log "all stacks up"
else
  die "one or more stacks failed to start"
fi
