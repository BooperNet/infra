# Shared helpers for up.sh and update.sh. Source, don't execute.
# shellcheck shell=sh

OPS_DIR=$(cd "$(dirname "$0")" && pwd)
WORKSPACE=$(cd "$OPS_DIR/../.." && pwd)
NETWORK=boopernet-tunnel

# launchd starts us with a bare PATH.
PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"
export PATH
# Hide podman's "Executing external compose provider" banner.
PODMAN_COMPOSE_WARNING_LOGS=false
export PODMAN_COMPOSE_WARNING_LOGS

log() { printf '%s %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$*"; }
warn() { log "WARN: $*" >&2; }
die() { log "ERROR: $*" >&2; exit 1; }

stacks() { grep -vE '^[[:space:]]*(#|$)' "$OPS_DIR/stacks.conf"; }

compose() { (cd "$WORKSPACE/$1" && shift && podman compose "$@"); }

# Start the Podman machine if needed and wait until the API answers.
ensure_machine() {
  if podman info >/dev/null 2>&1; then
    return 0
  fi
  log "starting podman machine"
  podman machine start --quiet --no-info || warn "podman machine start returned non-zero"
  i=0
  until podman info >/dev/null 2>&1; do
    i=$((i + 1))
    [ "$i" -ge 60 ] && die "podman did not become ready within 120s"
    sleep 2
  done
  log "podman machine ready"
}

# Inside the VM, podman-restart.service starts containers with a restart
# policy (always / unless-stopped) at boot. It ships disabled. The VM user
# lingers, so the user unit runs without a login.
ensure_restart_service() {
  podman machine ssh systemctl --user is-enabled --quiet podman-restart.service 2>/dev/null && return 0
  log "enabling podman-restart.service in the VM"
  podman machine ssh systemctl --user enable podman-restart.service >/dev/null 2>&1 ||
    warn "could not enable podman-restart.service; containers won't start with the VM"
}

ensure_network() {
  podman network exists "$NETWORK" || {
    log "creating network $NETWORK"
    podman network create "$NETWORK" >/dev/null
  }
}

# Apps released through BooperNet/deploy. This starts the recorded images, and
# never fetches or builds anything. Run the installed copy, not a checkout.
DEPLOYER="$HOME/.local/share/boopernet-deploy/bin/deploy"
up_releases() {
  [ -x "$DEPLOYER" ] || { warn "the deployer isn't installed ($DEPLOYER)"; return 1; }
  log "up: released apps"
  "$DEPLOYER" up || { warn "one or more released apps failed to start"; return 1; }
}

up_all() {
  failed=0
  for s in $(stacks); do
    log "up: $s"
    compose "$s" up -d >/dev/null || { warn "up failed: $s"; failed=1; }
  done
  return "$failed"
}
